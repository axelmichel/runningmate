---
id: ADR-0017
title: The iPhone tells the Mac how far a sync is and how it ended
status: proposed
date: 2026-12-28
supersedes:
superseded-by:
scope: ["app/src-tauri/src/iphone/progress.rs", "app/src-tauri/src/iphone/failure.rs", "app/src-tauri/src/iphone/server.rs", "mobile/lib/mac/sync_report.dart", "mobile/lib/mac/mac_controller.dart", "app/src/features/connectors/sync-state.ts"]
enforced-by: []
revisit-when:
---

# The iPhone tells the Mac how far a sync is and how it ended

## Context

The iPhone starts and runs every exchange. The Mac only sees single requests: it can't tell how many follow, whether
the exchange went to its end, or why no daily values came. It took the request for the segments for the end, although
the daily values come after it. An iPhone that skipped the daily values because the app on the Mac was too old counted
that as done.

## Decision

**One more request**, only for the paired iPhone; others get `401`.

| Request | Answer |
|---|---|
| `PUT /v1/sync` with `{id, phase, done, total, startedAt}` while an exchange runs | `204` |
| `PUT /v1/sync` with `{id, finishedAt, outcome, counts, dailyValues, days}` at its end | `204` |

- `id` is random and tells one exchange from others.
- `phase` is `details`, `activities`, `gear`, `goals`, `training`, `segments` or `dailyValues`. `total` is 0 if there is
  nothing to count.
- `outcome` is `complete`, `incomplete` (it went to its end, but something is left for the next one) or `interrupted`.
  After `interrupted` the counts are 0 and mean nothing.
- `counts` is `{sent, received, deleted, failed}`, in activities and as the iPhone sees it: `sent` went to the Mac.
- `dailyValues` is `sent`, `tooOld`, `off` or `failed`. `days` is how many days the Mac was sent in all exchanges so far,
  not only in this one. `sent` with 0 days means that they are still to come.
- Times are Unix seconds by the clock of the iPhone.

**The exchange never depends on it.** The iPhone tells the progress beside its other requests, at most ten times a second and one after
the other, leaving out what is out of date by then. If one isn't taken, no further progress is told. Only the end is waited for, a few seconds at most.

| Case | Then |
|---|---|
| the app on the Mac is too old (`404`) | the iPhone doesn't ask again in this exchange, and syncs as before |
| the iPhone app is too old | it never tells anything; the Mac syncs as before and shows no progress |
| the Mac is gone, or the iPhone isn't paired any more | nothing is told |
| the iPhone is locked, or an error ends the exchange | `interrupted` |
| nothing is heard from the iPhone for 90 seconds | the Mac no longer shows the exchange as running |
| progress arrives after the end of the same exchange | the Mac ignores it |
| the Mac can't read what it is told, such as a phase of a later app | `422`; that is no failure of the sync |
| disconnected | the Mac forgets progress and result |

**Last sync.** The Mac notes the time, by its own clock, when the iPhone says that an exchange went to its end,
`complete` or `incomplete`. The request for the segments no longer counts.

**A Mac too old for the daily values** still is no error, and the other parts go on. But the exchange isn't complete then. The iPhone
keeps that, with the number of days sent and the time, in its database, so that it says so after a restart, too. Disconnecting forgets it.

## Consequences

- With an iPhone app from before this, the Mac no longer notes when it last synced.
- `iphone/progress.rs` keeps progress and result, only until the app is quit. The windows hear of it by the event `iphone://sync`.
- On the iPhone `mobile/lib/mac/sync_report.dart` tells it, and `daily_store.dart` keeps the state of the daily values.

## Rejected alternatives

- **The Mac guesses from the requests**: works with older iPhone apps, but it knows neither totals nor the end.
- **A total first, then counting requests on the Mac**: fewer requests, but activities that need none wouldn't count.
- **A connection that stays open**: one more thing that can break, for a few numbers.

## For agents

- Never let an exchange fail or wait because progress cannot be told; only the end is waited for, a few seconds.
- Note the last sync when the iPhone says that the exchange went to its end, not at a request.
- Give a new part of the exchange a phase both apps know; an older Mac refuses an unknown one.
- Keep progress and result in memory only and forget them when the iPhone is disconnected.

## Sources

- Decision basis: decisions of 2026-12-28 (progress on both devices); plan `plans/2026-12-28-sync-heart-rates-python-cleanup.md`, ADR-A
- Extends [ADR-0009](0009-local-network-connection.md), [ADR-0015](0015-sync-in-both-directions.md) and [ADR-0016](0016-daily-values-from-the-iphone.md)
