---
id: ADR-0022
title: The effect score can be corrected per activity
status: proposed
date: 2026-12-29
supersedes:
superseded-by:
scope: ["app/src-tauri/src/analysis/effect_score.rs", "app/src-tauri/src/db/captions.rs", "app/src/features/detail/effect-card.tsx", "mobile/lib/screens/effect_card.dart", "mobile/lib/health/effect_score.dart"]
enforced-by: []
revisit-when:
---

# The effect score can be corrected per activity

## Context

The effect score from 1 to 12 compares the splits of an activity with those of the 90 days before. It can miss how hard an
activity felt, such as after a bad heart-rate recording or on a day of heat. The training effect from 0 to 5 comes from the heart
rate and is another scale.

## Decision

1. **Both scales stay.** Only the effect score can be corrected, to a whole number from 1 to 12. The training effect, its recovery
   time and the fitness curve don't change with it.
2. **The correction wins** over the calculated score wherever the score is shown, and the suggested rest follows it. The score is
   still calculated, but never stored: clearing the correction brings back what it is by then.
3. **The card marks it** as **Edited**, also if the correction is the same as the calculated score.
4. **It is synced with title and description**, as a third part with its own time of change. `GET /v1/captions` and
   `PUT /v1/captions/{source}/{id}` get the field `effectScore`: `{value, changed}` with a number from 1 to 12, or `null` for a cleared
   one; the field is `null` or missing if it was never changed.

| Case | Then |
|---|---|
| never corrected | the calculated score, without a mark |
| corrected, also to the calculated score | the correction, with the mark |
| cleared | the calculated score again; a change like any other for the sync |
| not from 1 to 12 | refused (`422`), nothing of the request is stored |
| saved without another score | no change |
| corrected on both | both have the later one, that of the Mac at the same time |
| corrected on one, title changed on the other | both changes stay |
| activity without a calculated score, without heart rate or without a route | it can be corrected all the same, on both |
| the app on the Mac knows titles, but not this | it ignores the field; the iPhone tells it with every sync, so it arrives after the update |
| the app on the Mac knows neither | `404`, as in ADR-0018 |
| the iPhone app is too old | it ignores the field, and the Mac keeps its correction |
| activity deleted, replaced by another version, or imported again | as in ADR-0018: it goes, moves along, or stays |

## Consequences

- Migration 81 adds `effect_score` and `effect_score_changed` to `activities`. On the iPhone it is a further part in
  `activity_captions`, so its database stays as it is.
- Taking over a correction leaves `changed_at` as it is, so the recording isn't fetched again for it.
- Without heart rate the card on the iPhone has only the effect score. It is in the analysis or, for an activity without any curve and so
  without an analysis, on the screen of the activity. The Mac counts such an activity as 1; the iPhone says that there is no calculated
  score.
- `analysis/effect_score.rs` has the rule on the Mac, `mobile/lib/screens/effect_card.dart` the one on the iPhone.

## Rejected alternatives

- **Storing the calculated score, too**: it would be out of date with every activity added before.
- **A request of its own**: the same rules again, and one more round for each sync.
- **Correcting the training effect as well**: its peak EPOC is the load of the fitness curve, which then wouldn't fit any more.

## For agents

- Let the correction win wherever the score is shown, with the mark **Edited**. Never store the calculated score.
- Take only whole numbers from 1 to 12.
- Do not let the correction change the training effect, its recovery time or the fitness curve.
- Sync it as a part of the captions with its own time of change.

## Sources

- Decision basis: Axel's decision of 2026-12-28 (ADR-D of the plan for sync and heart rates)
- Extends [ADR-0018](0018-title-and-description.md) (title and description of an activity in both directions)
