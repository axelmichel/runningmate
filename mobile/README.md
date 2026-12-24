# RunningMate companion

The iPhone app beside [RunningMate](../README.md). It reads Apple Health, where the Apple Watch and
many other apps write, and shows in English or German:

- the activities by day, week or month, each with its totals:
  - **Month**: a calendar with a circle per active day, larger the longer the distance.
  - **Week**: a bar per day, by distance relative to the longest day of the week; days without
    distance keep a low one.
  - **Day**: a calendar strip and a timeline from 6 to 22 h, wider when an activity lies before or
    after, and the activities with the shape of their route (no map).

  Activities added since the app was last opened carry a **New** label, and their days a dot in the
  month calendar. The label stays until the next opening; coming back within 30 minutes is not one.
  On the very first start nothing is new, and nothing is marked before the app has once read all
  activities. To tell them apart, it keeps the ids of the activities it has seen on the iPhone.

  Tapping a day of the month or week filters the list. The **Connections** tab is not there yet; the
  sync button leads to **What is in Apple Health**,
- an activity with its values, the shape of its route (no map), its heart rate curve and its source;
  route and heart rate are read when it is shown. A calendar strip leads to every other day and
  reads a week each time you page to it. The elevation gain is the sum of all climbs, as in the
  [desktop app](../docs/metrics/activity-data.md#elevation-gain). Pace and speed are the distance
  over the duration in Apple Health, which leaves pauses out; the desktop app
  [calculates them differently](../docs/metrics/pace.md#values-of-an-activity). **Open map** and
  **Connect** (Mac, Garmin Connect, Strava) are there as designed but do nothing yet,
- the **Analysis** of an activity: elevation, heart rate and pace above each other on one axis. A
  finger moves one line through all of them and shows the values there. The row that leads there is
  missing if there is nothing to draw.
  - The axis is the distance along the recorded route, which can differ a little from the distance
    in Apple Health. Heart rate measured before or after the route is left out; the screen of the
    activity shows all of it. Without a route, with one shorter than 100 m, or with nothing to draw
    along it, the axis is the time, with the whole heart rate as the only curve.
  - Runs, walks and hikes have the pace and, with altitude, the
    [grade-adjusted pace](../docs/metrics/pace.md#grade-adjusted-pace-gap) (GAP); every other sport
    has a speed. Pace and GAP at each point are calculated from the recorded times and positions
    as in the desktop app, with the same
    [limits](../docs/metrics/activity-data.md#speed-and-pace-per-point) for what is plausible; where
    nothing is, the line breaks. After more than 10 seconds without a point there is no GAP, so a
    route recorded that sparsely has none. A hike counts as a walk everywhere, as in the
    desktop app; sports other than these and cycling keep whatever is plausible for one of them.
  - A curve has at most 300 points, each the mean of its neighbours. The ranges of elevation and
    heart rate are those of all values recorded along the axis. A chart spans at least 20 m, 20 bpm,
    1 min/km or 5 km/h, so that small changes look small,
- resting heart rate, HRV, sleep, weight, VO2max and steps of the last 14 days,
- **What is in Apple Health**: how many entries of each kind every app and device wrote, and how
  many of its activities have a route.

It reads when it opens or comes back from the background and when you pull down; then it also goes
through all activities in Apple Health, without route and heart rate, to find the new ones. It holds one week
or month at a time (a day comes with its week), so turning or switching to another one reads that,
also if it was read before. After a failed read, the next tap on a view, or on a day that can be picked, tries again, also when
it leads back to what is still held. Routes are also read for the activities of the day view. It only asks for read access and sends nothing
anywhere. If nothing shows up or a kind is missing, allow the access in
the Health app: profile picture > Privacy > Apps > RunningMate. (iOS does not tell apps what was denied.)

## Layout
- `lib/health/model.dart`: workouts and daily values, free of plugin types.
- `lib/health/period.dart`: the activities of a day, a week (from Monday) or a month and their
  totals.
- `lib/health/new_activities.dart`: which activities are new, stored with
  [shared_preferences](https://pub.dev/packages/shared_preferences).
- `lib/health/values.dart`: pace, speed, elevation gain, heart rate range and the gaps of a route.
- `lib/health/course.dart`: which curves an activity has and their points. `track.dart` and
  `grade.dart` calculate pace and GAP as `importer/track.rs` and `importer/grade.rs` of the desktop
  app do; a change there belongs here, too.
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
flutter test --update-goldens test/activity_golden_test.dart test/analysis_golden_test.dart test/golden_test.dart   # Linux only
```

`test/goldens` shows screens at 390 x 844 in light and dark, with made-up values, to compare with
the drafts of the design. They are only compared on Linux, because macOS draws text differently.

Building needs macOS; the **iPhone app - TestFlight** workflow does it on every change on `main`.
