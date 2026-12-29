---
id: ADR-0016
title: Daily values go from the iPhone to the Mac, if the user agrees
status: proposed
date: 2026-12-27
supersedes:
superseded-by:
scope: ["app/src-tauri/src/db/daily_values.rs", "app/src-tauri/src/analysis/daily.rs", "app/src-tauri/src/commands/daily_values.rs", "app/src/features/daily-values/**", "mobile/lib/mac/daily_*.dart", "mobile/lib/health/daily.dart"]
enforced-by: []
revisit-when:
---

# Daily values go from the iPhone to the Mac, if the user agrees

## Context

The iPhone reads steps, sleep, resting heart rate, HRV, weight and VO2max of each day from Apple Health. The desktop app
has none of them, so it can't say how a goal for steps stands. These are health data that have been on the iPhone only. They
are more than what is needed to sync activities, so pairing alone isn't an agreement to send them.

## Decision

**Direction.** Only from the iPhone to the Mac. The Mac shows and counts them, and never changes them.

**Consent.**

- The switch **Send daily values to the Mac** is on the iPhone under **Connections**, below the Mac. It is off at first.
- The app asks once, right after pairing. Closing the question counts as no. A Mac paired earlier isn't asked about: there the switch
  is off until the user finds it.
- Switched off, nothing more is sent, not even the rest of a running exchange. The app then asks whether the values on
  the Mac are to be deleted.
- The consent is for this Mac. After disconnecting or pairing again it is off, and the question comes again.

**What is sent.** For each calendar day of the iPhone: steps, in total and per hour, those in training per hour, sleep with its duration and when it
began and ended, resting heart rate, HRV, weight and VO2max. These are the numbers the iPhone shows: the Mac
calculates none of them. The steps in training are sent because the Mac can't tell them from those of the hour around. What Apple Health doesn't have, or may not give, is `null`. A day without any value is sent, too, so that the
Mac knows the difference between "none" and "not known".

**When.** As the last step of a normal exchange.

| Case | Sent |
|---|---|
| switched on for the first time | today and the year before it, or all days since the oldest goal for steps began if that is earlier; the newest days first |
| a goal for steps that began before the days sent so far | the days since its beginning, too |
| later | the last seven days, days never sent, and earlier ones whose values changed |
| update to the first version that sends the steps in training | all of them, once |
| an activity arrives late | the days whose steps in training it changes |
| Apple Health got an earlier value late, or access to another kind | the days it changes |
| iPhone hasn't read all days yet | those it has read; the others follow |
| interrupted, or the Mac wasn't there | the missing days follow with the next exchange |
| switched off and on again | all of them, as they can have been deleted on the Mac |
| the Mac deleted them while the switch is on | the last seven days and those that change |

**Requests**, only for the paired iPhone; others get `401`.

| Request | Answer |
|---|---|
| `PUT /v1/daily-values` with `{readAt, days: [{day, steps, hours, training, sleep, restingHeartRate, hrv, weight, vo2max}]}` | `204`, or `422` if a value is impossible; then none of these days is stored |
| `DELETE /v1/daily-values` | `204`, also without any |

- `readAt` is when Apple Health was read, in Unix seconds. The steps of that day are those until then.
- `day` is `YYYY-MM-DD`, `hours` is `[[start, steps]]` with the hours that have steps, `training` the same for the steps in runs and walks, `sleep` is `{milliseconds, periods: [[from, to]]}`,
  all times in Unix seconds. HRV is in ms, the weight in kg, VO2max in ml/kg/min.
- `training` is empty on a day without such steps, and `null` or missing while the iPhone can't tell. The Mac then shows
  the total only.
- An hour is told by its start and not by its number: when the clocks change, a day has 23 or 25 of them.
- A day that is sent again takes the place of the old one, with all its hours.
- A `404` says that the app on the Mac is too old: the step is skipped without an error, and tried again with the next
  exchange. The iPhone says so beside the switch.

**Place of storage.** The tables `daily_values` (one row per day) and `daily_steps` (one per hour) in the database in
`~/RunningData`. They never go to a service, and never into what is given to the AI model.

**Deleting.** All of them at once:

- on the iPhone after switching off. If the Mac isn't within reach, that is done with the next exchange,
- on the Mac under **Settings > Storage**, at any time,
- on the Mac when disconnecting the iPhone, if the user wants that. Otherwise they stay, as activities do.

**Goals for steps.** The Mac calculates them by the same rules as the iPhone, up to `readAt`: a day counts with all its
steps. It doesn't judge what it doesn't know:

| Case | The Mac shows |
|---|---|
| no daily values | **State on the iPhone**, as before |
| the last exchange was a while ago | the state of that time, with its date |
| days are missing, as after deleting them on the Mac, pairing again or an interruption | the periods after the last missing day |
| the running period has missing days | **State on the iPhone** |
| goal began after the last exchange | **State on the iPhone** |

**Pages.** The Mac calculates what is usual, averages, trends and changes itself, by the rules of the iPhone, so that its pages
work for any day without the iPhone. The last day sent stands for today: it isn't over, and nothing is shown after it. Hours
go by the clock of the Mac.

## Consequences

- Migration 72 adds the two tables, migration 74 the steps in training. Migration 67 is used twice, by the sources of activities here and by a table on
  the branch `fix/ai-coach`. A database that ran the other one gets the sources when it is opened. The other branch has to move its own
  migration to the end of the list when it is merged.
- `db/daily_values.rs` stores and deletes them, `db/goals.rs` counts the steps. On the iPhone `mobile/lib/mac/daily_sync.dart`
  chooses the days, and `daily_store.dart` remembers what was sent and whether the user agreed.
- The rules exist twice, in `app/src-tauri/src/analysis/daily.rs` and `mobile/lib/health/daily.dart`. The made-up days in
  `app/src-tauri/tests/fixtures/daily_values` keep them alike: both apps are tested against the same expected numbers. A
  change to a rule belongs into both.
- A goal for steps that began long ago makes the first exchange longer, and more than a year of health data goes to the Mac.
  The question after pairing and the switch say so.
- Until the next exchange a steps goal on the Mac can be behind the iPhone.
- The Mac finds the same day whatever its own time zone is, as days are sent as dates.

## Rejected alternatives

- **Part of pairing, without a question**: less to do, but nobody expects sleep and weight to be copied when syncing
  runs.
- **A switch for each kind of value**: more control, and more to explain. Apple Health already has one for each kind.
- **Only the progress of the goals**: enough for goals, but not for the daily values the Mac is to show next.
- **Never more than a year**: less to send, but an older goal for steps would show fewer periods on the Mac than on the
  iPhone.
- **Sending the finished pages**: one calculation only, but the Mac could show just the days and spans sent.
- **Sending all days each time**: no memory needed, but a year with its hours in each exchange.
- **Only the last seven days after the first time**: simpler, but values that arrive later would differ for good.

## For agents

- Send daily values only from the iPhone to the Mac, and only while the user has the switch on.
- Never give them to a service or to the AI model.
- Say that a value is not known instead of showing 0; the Mac never changes one.
- Change `analysis/daily.rs` and `mobile/lib/health/daily.dart` together; both are tested against `app/src-tauri/tests/fixtures/daily_values`.

## Sources

- Decision basis: decisions of 2026-12-26 (steps goals on both devices, daily values on the Mac); plans, iPhone phase 14 and desktop phase D3
- Extends [ADR-0009](0009-local-network-connection.md) and [ADR-0015](0015-sync-in-both-directions.md)
- Extended by [ADR-0017](0017-sync-progress-and-result.md): a sync with a Mac that is too old for them isn't complete
