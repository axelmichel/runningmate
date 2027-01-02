---
id: ADR-0015
title: One way to sync goals, training and gear in both directions
status: proposed
date: 2026-12-26
supersedes:
superseded-by:
scope: ["app/src-tauri/src/db/synced.rs", "app/src-tauri/src/db/training_sync.rs", "app/src-tauri/src/db/gear.rs", "app/src-tauri/src/db/goals.rs", "app/src-tauri/src/db/route_segments.rs", "app/src-tauri/src/training/matching.rs", "mobile/lib/mac/entry_*.dart", "mobile/lib/gear/**", "mobile/lib/goals/**", "mobile/lib/training/**", "mobile/lib/segments/**"]
enforced-by: []
revisit-when:
---

# One way to sync goals, training and gear in both directions

## Context

ADR-0009 exchanges activities and details, and hands the goals of the Mac to the iPhone. Goals, training plans with
their sessions, shoes and bikes are to be kept on both devices. On the Mac they only have running numbers, which mean
something else on every device, and nothing tells when one was changed or that one was deleted.

## Decision

**What goes where**, in the order of one exchange:

| Step | Kind | Direction |
|---|---|---|
| 1 | Activities (ADR-0009) | both |
| 2 | Shoes, bikes, and which activity used them | both |
| 3 | Goals | both |
| 4 | Training plans, then their sessions | both |
| 5 | Route segments with their efforts | only from the Mac |

What refers to something else comes after it. The kilometres of gear and the run that did a session are never exchanged: both devices work
them out from the activities. The personal details keep their own rules (ADR-0009).

**An entry** is a goal, plan, session, shoe or bike. All of them have

- an ID that is the same on both devices: 32 random hex digits, given by the device that makes the entry,
- the time of the last change in Unix seconds. A change is always later than the one before it, whatever the clock says:
  the time is at least one second after the last one,
- a memory of deletions: the ID stays, without a limit in time.

**Rules.** The last change wins; deleting beats changing, whichever came later.

| iPhone | Mac | Then |
|---|---|---|
| has it | never had it | the Mac gets it |
| never had it | has it | the iPhone gets it |
| has it | has it, changed at another time | both have the later one |
| has it | has it, changed at the same time | both have that of the Mac |
| deleted it | has it, changed or not | both deleted it |
| has it, changed or not | deleted it | both deleted it |
| has it under one ID | has the same under another ID | one entry, under the ID of the Mac |

The last row is for goals set on both by hand and for a Mac restored from a backup. It counts only if neither side knows
the other's ID, and one entry stands for one only. Goals are the same if name, sport, target and dates are; gear if name
and kind are; plans if name, target and schedule are; sessions if plan, day and kind are. What refers to an entry that
takes the ID of the Mac follows it.

**Requests.** `{kind}` is `goals`, `shoes`, `bikes`, `plans` or `sessions`. Each exchange compares
everything there is: these are few and small, and nobody has to remember what the other side had. The iPhone compares
and decides; the Mac checks again when something arrives, as it can have changed meanwhile.

| Request | Answer |
|---|---|
| `GET /v1/entries/{kind}` | `{entries: [{id, changed, value}], deleted: [id]}` |
| `PUT /v1/entries/{kind}/{id}` with `{changed, value}` | `204`, also if the Mac keeps a later version or deleted it |
| `DELETE /v1/entries/{kind}/{id}` | `204`, also if the Mac never had it |

A `404` says that the app on the Mac is too old for this kind: it is skipped without an error. A `422` says that the
request is not as agreed.

**Goals.** `value` is `{name, view, spec, start, end, archived, created}`, archived goals included. What a later version
adds goes into `spec`.

**Shoes and bikes.** `value` is `{name, weight, inUse}`, the weight in kg and only for bikes, else `null`. Names are the
same if they are letter for letter, without spaces around them. The Mac refuses fields it doesn't know with `422`, as it
has no place to keep them: a later version has to add a way for that first.

**Training plans.** `value` is `{name, target, distance, targetTime, start, weeks, days, longDay, baseline, goal, archived,
created}`: the distance in km and the time in seconds, only for a race, else `null`; `goal` is the ID of the matching goal.
A deleted plan takes its sessions along on both. The notes of the AI coach stay on the Mac.

**Sessions.** `value` is `{plan, date, week, phase, kind, distance, pace, structure, note, edited, skipped, activity,
unlinked}`, with a time of change for each session. `activity` is `{source, id}` of a run linked by hand, `unlinked` says
that it is to have none. Which run did a session otherwise is worked out by both, by the rules of
[Matching runs to sessions](../ui/training.md#matching-runs-to-sessions). For the same result both go through plans by
start, then by the time they were made, the newest first, and through sessions of one day by their ID. The iPhone names a
linked run as the Mac knows it.

| Case | Then |
|---|---|
| the Mac lacks the plan or the linked run of a session | `404`: the session waits on the iPhone, without an error |
| a session came before its plan | the iPhone keeps it, and shows it once the plan is there |
| the linked run is deleted | each removes the link, as a change; until then the iPhone matches as if there was none. On the iPhone this counts as only just later than the change before it, so what the user changed on the Mac since then wins |
| a run was deleted on the iPhone, and sessions were changed there | goals, plans and sessions are exchanged before step 1, too: the Mac would else remove the link last, and its version would win |
| a field, target or kind the Mac doesn't know | `422`, as with shoes |

**What an activity was done with** is a choice with the time it was made, by the clock rules above. It is no entry: it
belongs to the activity and goes with it.

| Request | Answer |
|---|---|
| `GET /v1/gear` | `{choices: [{source, id, gear, changed}]}`: activity, ID of the shoe or bike or `null` for none |
| `PUT /v1/gear/{source}/{id}` with `{gear, changed}` | `204`, also if the Mac keeps its own; `404` without this activity |

| Case | Then |
|---|---|
| chosen on one side only | the other gets it |
| chosen on both, at another time | both have the later one |
| chosen on both, at the same time | both have that of the Mac |
| the same shoe set on both by hand | the choices follow to the ID of the Mac |
| shoe or bike deleted | the activity has none; that is no choice, so the time stays |
| ride becomes a run or walk, or the other way round | the same; between run and walk the shoe stays |
| activity deleted | its choice goes, too |
| another version takes the place of the activity on the iPhone | the choice goes along, of two the later one |
| the Mac doesn't have the activity, or it waits there for its route | the choice waits on the iPhone, without an error |
| the shoe or bike is unknown to the Mac, or not for this sport | the Mac keeps its own |
| the app on the Mac is too old | skipped without an error |

**Segments** are marked, named and deleted on the Mac, and only the Mac searches for efforts. So they are no entries: the
iPhone gets all of them with each exchange, in place of those before.

| Request | Answer |
|---|---|
| `GET /v1/segments` | `{segments: [{id, title, view, created, distance, elevationGain, elevationLoss, avgGrade, maxGrade, minElevation, maxElevation, points, efforts}]}` by title |

- `id` is the running number on this Mac, `distance` and the elevations are in metres, the grades in percent.
- `points` are `[latitude, longitude, elevation, metres from the start]`.
- `efforts` are `{source, id, date, elapsed, avgHeartRate, startKm, endKm, rank}`, the fastest first: the activity (`id` is
  `null` if it has no file), its start, the seconds the pass took, its place in the activity, and its rank among all.
  Equal times share a rank. The iPhone shows the ranks as they come and calculates none.

| Case | Then |
|---|---|
| a new activity from the iPhone | the Mac searches it when it arrives, so its efforts come at the end of the same exchange |
| segment renamed, deleted or added on the Mac | the same on the iPhone after the next exchange |
| segment passed several times in one activity | each pass is an effort |
| activity deleted on one device | its efforts are gone and the ranks move after the next exchange |
| activity only on the Mac, or without a file | the effort counts and is shown, but leads to no activity |
| the Mac has the activity from another source | the effort belongs to that activity on the iPhone |
| another version takes the place of the activity on the iPhone | the efforts go along |
| the request fails | the iPhone keeps those from before and says so |
| the app on the Mac is too old | skipped without an error |
| disconnected | the segments stay on the iPhone as of the last exchange, until a Mac hands over its own |

**What the other side doesn't know.** A goal of an unknown metric, period or sport, or with values that are impossible by
the rules of this version, is stored as it came, left out everywhere, and handed over unchanged. After an update of the
app it is there.

**`GET /v1/goals` stays** for the numbers and for older apps:

- The iPhone still calculates progress from the activities in this answer (ADR-0009). It asks after the goals were
  exchanged.
- An older iPhone app takes its goals from it. It stops at a kind it doesn't know, so kinds added after this ADR must be
  left out of this answer.
- Goals for steps are left out of it for that reason, and as they don't count activities.
- With an older app on the Mac the iPhone shows the goals in this answer, as before, and doesn't change them.

**Disconnecting** leaves the entries on both, as with activities. The next Mac to be paired gets them, too. Without
a Mac, and until its numbers are there, the iPhone counts its own activities.

## Consequences

- Migration 70 adds `uid` and `changed_at` to `goals`, `training_plans`, `training_sessions`, `shoes` and `bikes`, and
  the table `deleted_entries`. Triggers keep them, so every writer is covered. Entries from before
  get an ID and count as changed when they were made, or at 0 if that isn't known.
- Migration 71 adds `gear_changed` to `activities`, with triggers as well. What was chosen before counts as chosen at 0.
  `db/gear.rs` has the rules of the Mac for it, `mobile/lib/gear/` those of the iPhone.
- `route_segments::hand_over` in `db/` makes the answer with the segments, `mobile/lib/segments/` keeps it.
- The kilometres of gear are no change: every run would be one otherwise.
- `db/synced.rs` has the rules of the Mac, `mobile/lib/mac/entry_store.dart` and `entry_sync.dart` those of the iPhone. A
  kind only says how its value is read and stored, and what makes two of them the same. `db/training_sync.rs` says it for
  plans and sessions.
- `training/matching.rs` and `mobile/lib/training/matching.dart` have the same rules and the same tests.
- Changes made on both between two exchanges are compared by the clocks of both devices.
- `deleted_entries` only grows, by 32 characters for each deletion.

## Rejected alternatives

- **An ID made from the content**: changes with it, and two equal goals made on purpose would be one.
- **Only what changed since the last exchange**, as for activities: smaller answers, but it needs a mark for each side,
  and a restored backup makes it wrong without anybody noticing.
- **Asking the user when both changed**, as for the details: too much for something that is changed often.
- **A request for each kind**: the same rules three times.

## For agents

- Sync a new kind of entry through `db/synced.rs` and `entry_store.dart`; do not write its rules a second time.
- Let the last change win and deleting beat changing. Triggers keep `uid`, `changed_at` and `deleted_entries`; do not set them by hand.
- Store what this version does not know as it came, and hand it over unchanged.
- Keep segments on the Mac only: the iPhone shows them and changes nothing.
- Change `training/matching.rs` and `mobile/lib/training/matching.dart` together, with their tests.

## Sources

- Decision basis: decisions of 2026-12-26 (kept on both devices); plan, "Zu den Phasen 10, 11 und 13: Abgleich"
- Extends [ADR-0009](0009-local-network-connection.md), and replaces there that goals only go from the Mac to the iPhone and that shoes and bikes stay on the Mac
- Extended by [ADR-0017](0017-sync-progress-and-result.md): progress and result of a sync, and [ADR-0018](0018-title-and-description.md): title and description of an activity
