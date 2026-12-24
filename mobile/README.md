# RunningMate companion

The iPhone app beside [RunningMate](../README.md). It reads Apple Health, where the Apple Watch and
many other apps write, and shows in English or German:

- the activities month by month: a calendar with a circle per active day, larger the longer the
  distance, the totals of the month and its activities; tapping a day filters them, and opening one
  reads its route and heart rate curve (day and week views and the **Connections** tab are not there
  yet; the sync button leads to **What is in Apple Health**),
- resting heart rate, HRV, sleep, weight, VO2max and steps of the last 14 days,
- **What is in Apple Health**: how many entries of each kind every app and device wrote, and how
  many of its activities have a route.

It reads when it opens or comes back from the background, and when you pull down. It only asks for
read access and sends nothing anywhere. If nothing shows up or a kind is missing, allow the access in
the Health app: profile picture > Privacy > Apps > RunningMate. (iOS does not tell apps what was denied.)

## Layout
- `lib/health/model.dart`: workouts and daily values, free of plugin types.
- `lib/health/period.dart`: the activities of a day, a week (from Monday) or a month and their
  totals.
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
flutter test --update-goldens test/golden_test.dart   # after a change of a screen, Linux only
```

The pictures in `test/goldens` show the screens with made-up data, to compare with the drafts of the
design. They are only compared on Linux.

Building needs macOS; the **iPhone app - TestFlight** workflow does it on every change on `main`.
