---
id: ADR-0021
title: What the fitness curve is made of
status: accepted
date: 2026-12-29
supersedes:
superseded-by:
scope: ["app/src-tauri/src/analysis/fitness.rs", "app/src-tauri/src/analysis/epoc.rs", "mobile/lib/health/fitness.dart", "mobile/lib/health/training_effect.dart"]
enforced-by: []
revisit-when:
---

# What the fitness curve is made of

## Context

Fitness, fatigue and form came from a load of heart rate, pace and speed with a weight per sport: 1.0 for runs, 0.8 for rides, 0.5
for walks. A slow kilometre got more load than a fast one at the same heart rate, and a swim or yoga had no weight of its own. The averages
only moved on days with training, so after two weeks off nobody had lost any fitness. And the days were those of UTC: a run
late in the evening or just after midnight could count for the wrong day.

## Decision

1. **The load is the peak EPOC, for every sport.** A day's load is the sum of the peak EPOCs (ml/kg) of its activities, from the
   model of the [training effect](../metrics/trainings-effect.md) with the same maximum and resting heart rate. No sport has a weight:
   the heart rate says how hard it was.
2. **Fitness and fatigue move every day**, over 42 and 7 days. A day of rest has load 0, so both fall. They start at 0 before the
   first day with a load.
3. **Days are local ones**, by the time zone of the Mac or iPhone. This also holds for the day on which the training effect looks
   up the heart rates and the VO2max.

| Case | Then |
|---|---|
| an activity with heart rate, whatever its sport | its peak EPOC counts in full |
| an activity without heart rate, or never above the resting one | no load; the curve doesn't start with it |
| several activities on one day | their peaks are added up |
| a day without activity | load 0, fitness and fatigue fall |
| late in the evening, just after midnight, or the clocks change | the local day counts, and each day once |
| no load up to the end of the period | no curve, and the apps say so |
| the period ends in the future | the curve ends today |
| the track is corrected, or the heart rates for the day change | the peaks this concerns are calculated anew |
| the track file is missing or can't be read (Mac) | the splits count instead |

**The peaks are stored**, so that showing the curve doesn't read every track. Each is kept with what it was calculated from: the maximum
and resting heart rate, and on the Mac when the track file was written. If one of these is another now, that activity is calculated
anew. On the iPhone, a changed activity, route or heart rate removes its peak.

## Consequences

- Migration 80 adds `activity_epoc` on the Mac, version 17 of the iPhone's database adds `peak_epocs`. Both only hold what can be
  calculated again, and aren't part of the sync.
- The first time after the update, and after another maximum heart rate, all tracks are read once. With many activities this takes
  a moment.
- All values differ from before, also those of the past. The loads are smaller, but the pages show shares.
- As the curve starts at 0, fatigue is far above fitness at first: with steady training, form says **High risk** for about the first two
  months of all.
- The iPhone also has activities without a route, such as yoga, which don't all reach the Mac. Then its curve is higher.
- The effect score from 1 to 12 keeps its own load of heart rate and pace.
- `analysis/epoc.rs` and `analysis/fitness.rs` have the rules of the Mac, `mobile/lib/health/fitness.dart` those of the iPhone. The tests
  of both read `app/src-tauri/tests/fixtures/fitness/curve.expected.json`.

## Rejected alternatives

- **TRIMP** (minutes times intensity): simpler, but a second measure of how hard an activity was beside the training effect.
- **Weights per sport on top of the EPOC**: the heart rate already knows that yoga is easier than a swim.
- **The curve starts with the first load as its value**, as before: with days of rest in the average, fitness would fall from there, and
  the first day would stay the personal best for long.
- **Calculating the peaks each time**: every track would be read whenever the page opens.

## For agents

- Take the peak EPOC as load for every sport, without a weight for any of them.
- Let fitness and fatigue move every day, also on days of rest, by local calendar days.
- Empty `activity_epoc` and `peak_epocs` when the EPOC model changes.
- Change both apps together; both are tested against `app/src-tauri/tests/fixtures/fitness/curve.expected.json`.

## Sources

- Decision basis: Axel's request (ADR-E of the plan for sync and heart rates)
- Builds on [ADR-0019](0019-heart-rate-basis.md) (maximum and resting heart rate) and [ADR-0020](0020-vo2max-sources.md) (one set of examples for both apps)
