# RunningMate companion

The iPhone app beside [RunningMate](../README.md). It reads Apple Health, where the Apple Watch and
many other apps write, exchanges activities with RunningMate on the Mac, and shows in English or German:

- the activities by day, week or month, each with its totals:
  - **Month**: a calendar with a circle per active day, larger the longer the distance.
  - **Week**: a bar per day, by distance relative to the longest day of the week; days without
    distance keep a low one.
  - **Day**: a calendar strip and a timeline from 6 to 22 h, wider when an activity lies before or
    after, and the activities with the shape of their route (no map).

  Activities added since the app was last opened carry a **New** label, and their days a dot in the
  month calendar. The label stays until the next opening; coming back within 30 minutes is not one.
  Nothing is new before the first opening after the app has once read all activities.

  Tapping a day of the month or week filters the list,
- an activity with its values, the shape of its route (no map), its heart rate curve and its source;
  route and heart rate are read when it is shown for the first time, and stored. A calendar strip
  leads to every other day. The elevation gain is the sum of all climbs, as in the
  [desktop app](../docs/metrics/activity-data.md#elevation-gain). Pace and speed are the distance
  over the duration in Apple Health, which leaves pauses out; the desktop app
  [calculates them differently](../docs/metrics/pace.md#values-of-an-activity). **Synced with**
  says where it comes from and when it was exchanged with the Mac, or why not. **Open map** and
  **Connect** at Garmin Connect and Strava are there as designed but do nothing yet,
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
- the **Connections**: the [paired Mac](#with-the-mac) with the last sync, and Apple Health with the
  last read. The settings, **Connect** at Garmin Connect and Strava, and **Choose** for TCX and GPX
  files are there as designed but do nothing yet.

It stores what it has read in a database on the iPhone and shows that at once when it starts. Turning
to another day, week or month shows what is stored; only one that began after the last read is read
then. The app reads when it opens or comes back
from the background, when you pull down and with the button beside the title:

- **The first time** it reads all activities, without route and heart rate, month by month from the
  newest to the oldest, and the daily values of the last 14 days. A bar shows how far it is; each
  month is there as soon as it is stored. If this is interrupted, it goes on from there. If it finds
  no activity at all, the access can have been missing: as soon as one from 30 days before that read
  or later is there, the earlier ones are read once more.
- **After that** it reads the activities from 30 days before the last read on, as the watch and other
  apps can write them late, and each kind of daily value from its last stored day, or for the last
  14 days if there is none. An activity that is no longer in Apple Health is removed if it lies in
  that time. What is added or deleted with an earlier date is not noticed.
- **Route and heart rate** of an activity are read once, when the activity or its day is shown. Only
  if there were none they are looked for again.

Apple Health answers with nothing both when there is nothing and when it may not be read. An empty
answer therefore removes nothing: if the only activities of the last 30 days are deleted, they stay
until there is another one. If the iPhone is locked while the app reads, it goes on when the app is
shown again. After any other failed read a message says why; pull down to try again.

It only asks for read access, and sends activities only to the Mac you pair. If nothing shows up or a
kind is missing, allow the access in the Health app: profile picture > Privacy > Apps > RunningMate.
(iOS does not tell apps what was denied.)

## With the Mac
**Connections > Pair** shows a code to enter on the Mac;
[Sync](../docs/ui/sync.md#iphone) describes both sides. From then on both exchange activities
directly in the local Wi-Fi ([ADR-0009](../docs/adr/0009-local-network-connection.md)): when the
app opens or comes back from the background, with the button beside the title, and with **Sync now**
or by pulling down under **Connections**. The button then says what happened, such as
"3 sent to the Mac, 2 received". Without the Mac everything else works as before.

- Activities from Apple Health go to the Mac as TCX files with route and heart rate, all of them the
  first time. Without a route, a run, ride, walk or hike waits on the Mac for one to be drawn; other
  sports are not sent.
- Activities the iPhone does not have come from the Mac and are shown like the others. They are not
  written to Apple Health.
- The last change wins, and deleting beats changing. What was changed or deleted on the Mac stays so,
  even though Apple Health still has the old version. For a version from the iPhone the end of the
  activity counts as its change, until it is changed in Apple Health; then the time the app notices
  it. A new title on the Mac is no change to the recording.
- A route or heart rate that Apple Health gets later is sent, too, but replaces nothing that was
  corrected on the Mac. Heart rate the Mac never had is added to the corrected version.
- An activity that disappears from Apple Health is deleted on the Mac, with its title, notes and
  photos, unless Apple Health has another copy of the same recording. This counts only for what
  Apple Health had since the pairing: a new iPhone gets its activities from iCloud little by little.
  What was deleted in Apple Health before can come back from the Mac.
- The same recording from two sources (starts at most 10 minutes apart, distance within 1 %, at least
  50 m) is shown once, as Apple Health has it. If the Mac finds an activity of that day with about
  the same distance but another time, it does not take the one from the iPhone.
- What fails for a moment is caught up on the next time. What the Mac could not use is only sent
  again after it changed.

**Disconnect** keeps the activities on both. The iPhone cannot tell the Mac, so before pairing again
it has to be disconnected there, too. If it is disconnected on the Mac, the app says so at the next
sync.

If the Mac is not found, check that RunningMate is open on it and allows the connection, that both are
in the same Wi-Fi, and that the iPhone may use the local network: Settings > Apps > RunningMate >
Local Network.

## Layout
- `lib/health/model.dart`: workouts and daily values, free of plugin types.
- `lib/health/period.dart`: the activities of a day, a week (from Monday) or a month and their
  totals.
- `lib/health/health_store.dart`: the database, with [sqflite](https://pub.dev/packages/sqflite):
  activities, daily values, how far they were read, which activities are new and which were deleted.
- `lib/health/health_reader.dart`: what is read from Apple Health, and when it is read again.
- `lib/health/health_controller.dart`: what the screens show, and when the app reads.
- `lib/health/values.dart`: pace, speed, elevation gain, heart rate range and the gaps of a route.
- `lib/health/course.dart`: which curves an activity has and their points. `track.dart` and
  `grade.dart` calculate pace and GAP as `importer/track.rs` and `importer/grade.rs` of the desktop
  app do; a change there belongs here, too.
- `lib/health/health_source.dart`: the interface to Apple Health. `health_kit_source.dart`
  implements it with the [health](https://pub.dev/packages/health) plugin, `test/fake_health.dart`
  in memory. Tests keep the database in memory too, with the SQLite of the system.
- `lib/health/same_recording.dart`: when two activities are the same recording.
- `lib/mac/mac_link.dart`: the interfaces to the Mac: finding it, the keychain, the requests.
  `mac_on_device.dart` implements them with [bonsoir](https://pub.dev/packages/bonsoir) and
  [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage), `https_mac_link.dart`
  the requests; `test/fake_mac.dart` is a Mac in memory.
- `lib/mac/mac_pairing.dart`: pairing with a code. `pairing_keys.dart` and `spake2.dart` calculate
  the keys as `iphone/pairing.rs` of the desktop app does; a change there belongs here, too.
- `lib/mac/mac_sync.dart`: one exchange with the Mac. `mac_store.dart`: what it keeps in the database;
  `tcx.dart`: writes and reads TCX files. `mac_controller.dart`: the paired Mac, and how the last
  exchange went.
- `lib/theme`: colours, type, radii and spacing of the design, in light and dark as the system is
  set. The font is Geist (`assets/fonts`, with its OFL licence).
- `lib/widgets`: the building blocks of the design: card, segmented switch, value tile, sport icon,
  tab bar and the lines between iPhone and Mac. The icons are line icons drawn with `flutter_svg`.
- `lib/screens`: the screens; `lib/texts.dart` and `lib/sport_names.dart`: all texts. The reasons iOS
  shows when asking for access to Apple Health and the local network are in
  `ios/Runner/*.lproj/InfoPlist.strings`. The one for writing is never shown; App Store Connect can
  ask for it because the plugin contains code that writes.

## Development
```sh
flutter pub get
flutter analyze && flutter test   # also on Linux
flutter test --update-goldens test/activity_golden_test.dart test/analysis_golden_test.dart test/connections_golden_test.dart test/golden_test.dart   # Linux only
```

`test/goldens` shows screens at 390 x 844 in light and dark, with made-up values, to compare with
the drafts of the design. They are only compared on Linux, because macOS draws text differently.

Building needs macOS; the **iPhone app - TestFlight** workflow does it on every change on `main`.
