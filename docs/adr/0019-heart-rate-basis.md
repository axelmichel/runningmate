---
id: ADR-0019
title: Minimum, maximum and resting heart rate
status: proposed
date: 2026-12-28
supersedes:
superseded-by:
scope: ["app/src-tauri/src/db/users.rs", "app/src-tauri/src/analysis/zones.rs", "app/src-tauri/src/analysis/training_effect.rs", "app/src/features/settings/zones*", "mobile/lib/health/heart_range.dart", "mobile/lib/profile/zones.dart", "mobile/lib/screens/zones_screen.dart"]
enforced-by: []
revisit-when:
---

# Minimum, maximum and resting heart rate

## Context

The Mac kept two heart rates in the profile, called resting and maximum. Whoever entered none had no zones, except their own
bounds, and each place had its own substitute for the maximum: the zone 5 bound, 220 − age or 185 bpm. The resting heart
rate from Apple Health wasn't used, although the iPhone sends it every day. Some profiles hold 110 and 220 bpm, the examples
that an earlier form showed.

## Decision

**Three heart rates.** The minimum is where zone 1 starts, the maximum where zone 5 ends. Both can be entered, on the zones
page of the Mac and in the settings of the iPhone. The resting heart rate is a third one: it is measured and never entered.

| Heart rate | First | Else | Else |
|---|---|---|---|
| Maximum | the entered one, from 100 bpm on | by age and sex: men 208 − 0.7 · age (Tanaka), women 206 − 0.88 · age (Gulati), rounded, 120 to 230 bpm | 180 bpm |
| Minimum | the entered one, if it is below the maximum | half of the maximum, rounded down | |
| Resting | the latest one from Apple Health, if it is at least 20 bpm below the maximum | 60 bpm | |

Age and sex are both needed: without one of them the maximum is 180 bpm. For an activity, age and resting heart rate are
those of its day, for the zones those of today.

| Used for | Heart rates |
|---|---|
| Zones in percent of the maximum | maximum, and the minimum as the start of zone 1 |
| Karvonen | maximum and resting; zone 1 starts at 50 % and the minimum isn't used |
| Own bounds | the minimum as the start of zone 1; the maximum for the suggestion |
| Training effect | maximum and resting |

A minimum above the end of zone 1 doesn't move the other zones: zone 1 then starts at its own end.

**Limits.** 40 to 150 bpm for the minimum, 120 to 230 bpm for the maximum, and the minimum below the maximum. They hold for
what is entered; a value from before stays and counts.

**In the sync.** The minimum is matched like every detail.

| Mac | iPhone app | Then |
|---|---|---|
| current | current | `minimumHeartRate` |
| current | older | the Mac hands out the minimum as `restingHeartRate`, too, and takes it under that name |
| older | current | the iPhone reads `restingHeartRate` if there is no `minimumHeartRate`, and sends both names |

If a request has both names, `minimumHeartRate` counts.

**110 and 220 bpm** are removed once on the Mac, but only as a pair: one of them alone was entered.

## Consequences

- There are always zones once there is a profile, and always on the iPhone, if need be with an assumed maximum. Both apps
  say which heart rates weren't entered.
- What was entered as the resting heart rate is the minimum from now on. The zones in percent then start there instead of at
  50 %, and the Karvonen zones and the training effect take the measured one.
- The zone 5 bound of one's own bounds is no substitute for the maximum any more.
- The Karvonen zones move with the latest resting heart rate. The iPhone doesn't offer the average of the last 7 days any
  more, as both apps would differ.
- The Mac only has a resting heart rate if the iPhone sends the daily values ([ADR-0016](0016-daily-values-from-the-iphone.md)).
  Otherwise it calculates with 60 bpm, while the iPhone knows the measured one.
- `heart_range` and `resting_heart_rate` in `db/users.rs` have the rules of the Mac, `mobile/lib/health/heart_range.dart`
  those of the iPhone. The tests of both read `app/src-tauri/tests/fixtures/heart_range.expected.json`.
- Version 16 of the iPhone's database renames the stored detail, together with what is noted about it for the sync.
- 110 and 220 bpm removed on the Mac count as a change there, so the next sync removes them on the iPhone, too.

## Rejected alternatives

- **220 − age**: too low for older people, and it doesn't tell men from women.
- **The resting heart rate as the start of zone 1**: hardly any training is that low, and it would move the zone every day.
- **A new version of the protocol**: older apps couldn't match any detail until both are updated.

## For agents

- Use `heart_range` and `resting_heart_rate` (`db/users.rs`, `mobile/lib/health/heart_range.dart`); calculate no maximum, minimum or resting heart rate elsewhere.
- Never take the minimum for the resting heart rate. The resting one is measured and cannot be entered.
- Change both apps together; both are tested against `app/src-tauri/tests/fixtures/heart_range.expected.json`.
- Say in the app which heart rate was not entered.

## Sources

- Decision basis: Axel's request of 2026-12-28 (ADR-B of the plan for sync and heart rates)
- Extends [ADR-0009](0009-local-network-connection.md): the detail `restingHeartRate` is called `minimumHeartRate`
