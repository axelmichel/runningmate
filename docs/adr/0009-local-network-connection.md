---
id: ADR-0009
title: Connection with the iPhone in the local network
status: proposed
date: 2026-12-25
supersedes:
superseded-by:
scope: ["app/src-tauri/src/iphone/**", "app/src-tauri/src/commands/iphone.rs", "app/src-tauri/src/db/details.rs", "app/src/features/connectors/iphone-*", "mobile/lib/mac/**", "mobile/lib/profile/matching.dart"]
enforced-by: []
revisit-when:
---

# Connection with the iPhone in the local network

## Context

The iPhone app works without the desktop app. Whoever uses both wants the same activities on both, without an account
and without a server. Health and location data cross the Wi-Fi, which other people may use too. A six-digit code is
easy to type, but far too short to be a key: anyone who recorded the exchange could try all million codes at home.

## Decision

The desktop app runs a small service in its Rust backend (`app/src-tauri/src/iphone`). There is no server outside the
Mac and no second process. It listens only while pairing is switched on under **Connections → iPhone**.

**Finding.** Bonjour, type `_runningmate._tcp`, on a free port that is used again the next time if it can be, IPv4 only. The announcement holds the first 16 hex
digits of the certificate's fingerprint (`id`) and the protocol version (`v`), no name of the person or the Mac.

**Encryption.** TLS 1.3 with a self-signed certificate the Mac makes once and keeps in the system keychain. The iPhone
can't check it against an authority. The pairing vouches for it, and from then on the iPhone accepts only this one.

**One pairing for each data folder.** Certificate and paired iPhone belong to the data folder. A copy to develop against
(`RUNNINGMATE_DATA_DIR`) is another Mac for the iPhone. With one pairing for both, the iPhone skipped activities that only
the other one had, and took the zones of the other one for a change.

**Pairing.** SPAKE2, a password-authenticated key exchange: each exchange allows one guess, and a recording allows none.
The iPhone shows the code and it is entered on the Mac, as in screen 08.

1. The iPhone makes a random six-digit code and three SPAKE2 messages for it, one per try, each with fresh randomness.
   It sends them with its name: `POST /v1/pairing` `{device, messages}` → `201 {id, expiresIn}`.
2. The Mac shows the name and asks for the code. The iPhone asks `GET /v1/pairing/{id}` → `{"state": "waiting"}` until
   a code was entered, then `{"state": "answered", message, confirmation}`.
3. The iPhone checks the Mac's confirmation, then sends its own **even if that check failed**, so the Mac learns that
   the code was wrong: `POST /v1/pairing/{id}/confirmation` `{confirmation}` → `204` paired, or `403 {triesLeft}`. The
   next try uses the next message. If the Mac's confirmation was wrong, the iPhone must never treat itself as paired,
   whatever the answer says.

The code is valid for five minutes and three tries and is gone once used (`410`). The iPhone must keep the same limits
for its code, since a stranger could also pose as the Mac. While an iPhone is paired, others get `409`.

**Details for the iPhone side.** All binary values are Base64 (standard alphabet, with padding).

| Value | Definition |
|---|---|
| SPAKE2 | as in BoringSSL and AWS-LC (`spake25519.c`); the iPhone is Alice, the Mac is Bob, the password is the code as ASCII |
| Name of the iPhone | `runningmate iphone` |
| Name of the Mac | `runningmate mac ` (with the space) followed by the 32 bytes SHA-256 of the certificate (DER) |
| Keys | HKDF-SHA256 of the 64-byte SPAKE2 key, salt `runningmate pairing v1`, 32 bytes each, info `iphone confirms`, `mac confirms`, `token` |
| Confirmation | HMAC-SHA256 with `iphone confirms` or `mac confirms` over the iPhone's message followed by the Mac's |

The certificate is part of the Mac's name, so someone in between with a certificate of their own ends up with another
key and the pairing fails.

**Later requests** carry `Authorization: Bearer <token>`. The Mac keeps only the token's SHA-256, in the keychain.
**Disconnect** deletes it; from then on the iPhone gets `401`.

| Request | Answer |
|---|---|
| `GET /v1/activities?since=` | `{until, activities: [{source, id, start, sport, distance, duration, changed}], deleted: [{source, id, start, deleted}]}`; `until` is the next `since` |
| `GET /v1/activities/{source}/{id}` | the TCX file |
| `PUT /v1/activities/{source}/{id}?changed=` with the TCX file | `{"status": …}`: `imported`, `replaced`, `unchanged`, `similar` (with the `source` and `id` kept), `needsRoute` or `deleted` |
| `DELETE /v1/activities/{source}/{id}?start=` | `204` |
| `GET /v1/details` | `{birthday, sex, weight, maximumHeartRate, minimumHeartRate, restingHeartRate, zones}`, each `{value, changed}`; `restingHeartRate` is the minimum under its [old name](0019-heart-rate-basis.md) |
| `PUT /v1/details` with what is to change, each `{value, seen}` | `204`, or `422` if a value is impossible; then nothing is stored |
| `GET /v1/goals` | `{goals: [{id, name, view, spec, start, end, archived, created}], activities: [{view, date, distance, duration, elevation}]}` |

Times are Unix seconds, distances kilometres, durations seconds. The `duration` in the list of activities leaves out
pauses, as in Apple Health, so that both show the same time; the one for the goals is the elapsed time. Source and ID are percent-encoded. A file name can
belong to two activities, so the iPhone deletes one of its own only if it also starts within ten minutes of `start`.

**Conflicts.** The last change wins; deleting beats changing, whichever came later. New activities go through the same
import and duplicate check as every other source.

**Personal details.** A birthday is `YYYY-MM-DD`, the weight is in kg, heart rates are in bpm. `zones` is
`{method, bounds}`: the method and the own limits, never the zones calculated from them. `changed` is null if it isn't
known. A null `value` with a time was removed; with neither the Mac says nothing about it.

The iPhone compares and decides, so the rule is in one place (`mobile/lib/profile/matching.dart`):

- The first time, what only one side has applies to both, even if the other one removed it earlier. Where both differ,
  the user chooses on the iPhone (screen 20). Until then nothing changes on either side.
- After that the iPhone knows what both had. What only one side changed or removed since applies, whatever the clocks
  say. If both did, the later change wins, and that of the Mac if they are equally late.
- A side that says nothing never deletes anything: it gets what the other one has.
- The same method with own limits on one side only isn't a difference; the limits are added.
- If the heart rates of both sides don't go together (maximum not above minimum), both come from one side: the first
  time from the Mac, later from the side that changed one of them last.
- The Mac only takes a change if its own value still has the time `seen`. Otherwise it keeps its value, which arrives
  with the next exchange.
- Turning matching off or disconnecting leaves both as they are. After that the rule for the first time applies again.
- A Mac that doesn't know these requests answers `404`; activities are exchanged all the same.

**Goals.** They are exchanged by [ADR-0015](0015-sync-in-both-directions.md). `GET /v1/goals` has the numbers for them,
and the goals of the Mac without archived ones for an iPhone app from before that. `spec` is what the desktop app
stores (`GoalSpec` in `db/goals.rs`), `view` is `All`, `Running`, `Cycling` or `Walking`, the elevation is in metres. The iPhone calculates progress and streak itself, so that they are right when a new period
begins without the Mac. It does so from the activities in this answer and not from its own: distance, elapsed time and
climb of the same activity can differ on both, and then the goals would, too. Without a goal the list of activities is
empty. Then, without a Mac, or if the Mac answers `404` as it doesn't know this request, the iPhone counts its own.

## Consequences

- `activities.changed_at` (migration 68) records the last change. Triggers keep it, so every writer is covered.
- Changes are compared by the clocks of both devices. A time in the future counts as now.
- `users.*_changed` (migration 69) records the last change of each detail, also of removed ones, with triggers as well.
  What was entered before has no time.
- Name, height and own VO2max stay on the Mac. Shoes and bikes are exchanged by ADR-0015.
- Only the recording travels as TCX. A title or comment edited on the Mac changes `changed`, but isn't transferred
  with it; [ADR-0018](0018-title-and-description.md) exchanges both.
- One iPhone can be paired at a time.
- SPAKE2 is called in `aws-lc-sys`, which the app already links for TLS, through a few lines of `unsafe` in
  `spake2.rs`. The iPhone needs the same variant; the messages of the RustCrypto crate `spake2` don't fit it.

## Rejected alternatives

- **Key derived from the code**: could be guessed offline.
- **TLS with a pre-shared key from the code**: the same problem.
- **Crate `spake2` (RustCrypto)**: also possible, but one more implementation of cryptography in the app. It wasn't
  available where this was built.
- **iCloud or a server of our own**: an account or a third party between the devices.

## Open

ADR-0001 to ADR-0008 are on the branch `fix/ai-coach`, which wasn't available when this was written. The number, the
folder and the agreement with ADR-0001 have to be checked when the branches come together. That branch uses number 67
of the migrations for something else; [ADR-0016](0016-daily-values-from-the-iphone.md) says how that is resolved.

## For agents

- Reach the other device only in the local network: IPv4, TLS 1.3, the certificate pinned by the pairing. No server and no account in between.
- Put every new request in `iphone/server.rs` behind `authorize`; only pairing works without the token.
- Keep the token, its hash and the certificate in the keychain, never in the database, a log or an error message.
- Never treat the iPhone as paired if the confirmation of the Mac was wrong. Five minutes and three tries for a code, on both sides.
- Answer an unknown request with `404` and let the rest of the exchange go on, so that older apps keep working.

## Sources

- Decision basis: O4 (direct connection in the local Wi-Fi with a short code, as in screen 08)
- Extended by [ADR-0015](0015-sync-in-both-directions.md): goals and gear in both directions, segments from the Mac, then training
- Extended by [ADR-0016](0016-daily-values-from-the-iphone.md): daily values to the Mac, if the user agrees
- Extended by [ADR-0017](0017-sync-progress-and-result.md): progress and result of a sync
- Extended by [ADR-0019](0019-heart-rate-basis.md): the minimum heart rate takes the place of the resting one
- Extended by [ADR-0023](0023-the-mac-asks-for-a-sync.md): the Mac can ask for an exchange
