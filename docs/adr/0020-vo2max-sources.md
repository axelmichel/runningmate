---
id: ADR-0020
title: Where the VO2max comes from
status: accepted
date: 2026-12-28
supersedes:
superseded-by:
scope: ["app/src-tauri/src/analysis/cardio.rs", "app/src-tauri/src/db/garmin_vo2max.rs", "app/src-tauri/src/training/baseline.rs", "mobile/lib/health/fitness.dart", "mobile/lib/profile/training.dart"]
enforced-by: []
revisit-when:
---

# Where the VO2max comes from

## Context

Both apps estimated the VO2max from the pace of the runs alone, with the VDOT of Daniels and Gilbert. That formula is made for
races: it takes every run as an all-out effort. Someone who mostly runs easily was called "Poor". Apple Watch and Garmin measure
better, but the value of Apple Health was only the last resort on the iPhone and unused on the Mac, and that of Garmin wasn't read.

## Decision

The first one there is counts, for the training effect on the day of the activity, for the Fitness page at the end of the period:

| | VO2max | Shown as |
|---|---|---|
| 1 | measured: the latest value of Apple Health and the latest one of Garmin, each at most 90 days old. With both their mean, else the one there is | Apple Health & Garmin, Apple Health, or Garmin |
| 2 | estimated from the heart rate of the runs of the last 90 days | estimated from heart rate |
| 3 | the one entered in the user settings of the Mac | from the profile |
| 4 | none: an average fitness level for the training effect | |

**The estimate.** For each run of at least 3 km, from its whole 1 km splits with a heart rate, without the first one (warm-up):

- the oxygen the speed takes on the flat after the ACSM, \(3.5 + 0.2 v\), with \(v\) in m/min,
- over the intensity, \((HR - HR_{rest}) / (HR_{max} - HR_{rest})\), with the heart rates of ADR-0019,
- only for intensities from 0.5 to 0.95.

The median of these is the value of the run, the median of the runs the estimate. One run is enough.

**Garmin.** Garmin's list of activities has `vO2MaxValue` with each activity. The Mac stores it with the activity, whatever its
sport.

| Case | Then |
|---|---|
| a sync lists an activity | its value is stored, also if the activity itself came from elsewhere |
| activities from before this was read | the next sync reads the list once more from the earliest of them on. If that fails, the sync counts all the same, and the next one tries again |
| Garmin names no value, or no longer has the activity | noted, so that it isn't asked for again. A value read before stays |
| the activity is deleted, or gets another date | its value goes with it, or counts for the new day |

**The VDOT** stays for the paces of the training plans, which are made for it.

## Consequences

- Migration 79 adds `activities.garmin_vo2max`. It is no change of the activity for the sync with the iPhone.
- The training effect of earlier activities changes, as it is calculated anew each time it is shown.
- The iPhone doesn't know the value of Garmin, nor the one entered on the Mac. With both watches the Mac shows the mean, the iPhone the
  value of Apple Health.
- A training plan can name another VO2max than the Fitness page.
- `analysis/cardio.rs` has the rules of the Mac, `mobile/lib/health/fitness.dart` those of the iPhone. The tests of both read
  `app/src-tauri/tests/fixtures/cardio/vo2max.expected.json`.

## Rejected alternatives

- **The newer one of Apple Health and Garmin**: the value would jump between two scales with every run.
- **VDOT with the grade-adjusted pace or only for hard runs**: it still wouldn't know how hard a run was.
- **Estimates and measured values mixed**: then nobody could say what the value is.

## For agents

- Take the VO2max in this order: measured, estimated from the heart rate, from the profile. Always show where it comes from.
- Use the VDOT only for the paces of training plans.
- Do not treat `garmin_vo2max` as a change of the activity in the sync.
- Change `analysis/cardio.rs` and `mobile/lib/health/fitness.dart` together; both are tested against `app/src-tauri/tests/fixtures/cardio/vo2max.expected.json`.

## Sources

- Decision basis: Axel's request of 2026-12-28 (ADR-C of the plan for sync and heart rates)
- Builds on [ADR-0016](0016-daily-values-from-the-iphone.md) (the VO2max of Apple Health on the Mac) and [ADR-0019](0019-heart-rate-basis.md) (maximum and resting heart rate)
