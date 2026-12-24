# RunningMate companion

The iPhone app beside [RunningMate](../README.md). It reads Apple Health, where the Apple Watch and
many other apps write, and shows in English or German:

- the activities month by month: a calendar with a circle per active day, larger the longer the
  distance, the totals of the month and its activities; tapping a day filters them (day and week
  views and the **Connections** tab are not there yet; the sync button leads to **What is in Apple
  Health**),
- an activity with its values, the shape of its route (no map), its heart rate curve and its source;
  route and heart rate are read when it is shown. A calendar strip leads to every other day and
  reads a week each time you page to it. The elevation gain is the sum of all climbs, as in the
  [desktop app](../docs/metrics/activity-data.md#elevation-gain). Pace and speed are the distance
  over the duration in Apple Health, which leaves pauses out; the desktop app
  [calculates them differently](../docs/metrics/pace.md#values-of-an-activity). **Analysis**,
  **Open map** and **Connect** (Mac, Garmin Connect, Strava) are there as designed but do nothing
  yet,
- resting heart rate, HRV, sleep, weight, VO2max and steps of the last 14 days,
- **What is in Apple Health**: how many entries of each kind every app and device wrote, and how
  many of its activities have a route.

It reads when it opens or comes back from the background, when you turn to another month and when
you pull down. It only asks for
read access and sends nothing anywhere. If nothing shows up or a kind is missing, allow the access in
the Health app: profile picture > Privacy > Apps > RunningMate. (iOS does not tell apps what was denied.)

## Layout
- `lib/health/model.dart`: workouts and daily values, free of plugin types.
- `lib/health/period.dart`: the activities of a day, a week (from Monday) or a month and their
  totals.
- `lib/health/values.dart`: pace, speed, elevation gain, heart rate range and the gaps of a route.
- `lib/health/health_source.dart`: the interface to Apple Health. `health_kit_source.dart`
  implements it with the [health](https://pub.dev/packages/health) plugin, `test/fake_health.dart`
  in memory.
- `lib/theme`: colours, type, radii and spacing of the design, in light and dark as the system is
  set. The font is Geist (`assets/fonts`, with its OFL licence).
- `lib/widgets`: the building blocks of the design: card, segmented switch, value tile, sport icon
  and tab bar. The icons are line icons drawn with `flutter_svg`.
- `lib/screens`: the screens; `lib/texts.dart` and `lib/sport_names.dart`: all texts. The reason iOS
  shows when asking for access is in `ios/Runner/*.lproj/InfoPlist.strings`. The one for writing is
  never shown; App Store Connect can ask for it because the plugin contains code that writes.

## Development
```sh
flutter pub get
flutter analyze && flutter test   # also on Linux
flutter test --update-goldens test/activity_golden_test.dart test/golden_test.dart   # Linux only
```

`test/goldens` shows screens at 390 x 844 in light and dark, with made-up values, to compare with
the drafts of the design. They are only compared on Linux, because macOS draws text differently.

Building needs macOS; the **iPhone app - TestFlight** workflow does it on every change on `main`.
