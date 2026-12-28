import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_reader.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/mac/tcx.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';

/// The exchange as the app does it, with an Apple Health and a Mac in memory.
void main() {
  final morning = DateTime(2030, 5, 20, 8);
  const hour = Duration(hours: 1);
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late HealthStore store;
  late HealthController shown;
  late MacController controller;

  /// Starts the app again; what is stored stays.
  void start() {
    shown = HealthController(health, store, now: () => now);
    controller = MacController(
      health: shown,
      profile: profileOf(shown, health, store),
      source: health,
      healthStore: store,
      access: mac.access,
      background: inTest,
    );
  }

  setUp(() {
    now = DateTime(2030, 5, 20, 15);
    health = FakeHealth();
    mac = FakeMac(now: () => now)..pair();
    store = memoryStore(now: () => now);
    start();
  });

  /// Everything a run has.
  void addRun(String id, DateTime start, {int meters = 10000}) {
    health.allWorkouts.add(workout(id, start, distanceMeters: meters));
    health.allRoutes.add(route(start, hour));
    (health.allSamples[HealthKind.heartRate] ??= []).addAll([
      sample(start, 100),
      sample(start.add(hour - const Duration(seconds: 5)), 150),
    ]);
  }

  /// Later the button is tapped; returns what was sent, received, deleted and failed.
  Future<(int, int, int, int)> sync() async {
    now = now.add(const Duration(minutes: 1));
    mac.requests.clear();
    final outcome = await controller.readAndSync();
    final (:sent, :received, :deleted, :failed) =
        (outcome! as SyncDone).exchanged;
    return (sent, received, deleted, failed);
  }

  const nothing = (0, 0, 0, 0);

  Future<Workout> stored(String id) async =>
      (await store.activities()).singleWhere((activity) => activity.id == id);
  Future<Set<String>> ids() async => {
    for (final activity in await store.activities()) activity.id,
  };

  void lose(String id) =>
      health.allWorkouts.removeWhere((workout) => workout.id == id);

  /// Apple Health is read, but the Mac is not there.
  Future<void> readAlone() async {
    now = now.add(const Duration(minutes: 1));
    mac.isReachable = false;
    expect(await controller.readAndSync(), isA<MacNotReached>());
    mac.isReachable = true;
  }

  /// What a second exchange asks: only for changes.
  Future<void> expectNothingLeft() async {
    final before = await ids();
    final last = mac.seconds;
    expect(await sync(), nothing);
    expect(mac.requests, [
      // Since it was paired in the app.
      if (controller.profile.profile.matching.isOn) 'GET details',
      'GET since $last',
      'GET captions',
      'GET entries/shoes',
      'GET entries/bikes',
      'GET gear',
      'GET entries/goals',
      'GET goals',
      'GET entries/plans',
      'GET entries/sessions',
      'GET segments',
    ]);
    expect(await ids(), before);
  }

  test('a run of the iPhone appears on the Mac', () async {
    addRun('a', morning);
    expect(await sync(), (1, 0, 0, 0));

    final there = mac.activities.single;
    expect(there.origins.single.source, 'healthkit');
    expect(there.origins.single.id, 'a');
    expect((there.start, there.distanceMeters), (morning, 10000));
    // Not when it was sent: a correction on the Mac before that would lose.
    expect(there.changed, morning.add(hour).millisecondsSinceEpoch ~/ 1000);
    final track = readTcx(there.tcx);
    expect(track.route, hasLength(2));
    expect([for (final beat in track.heartRate) beat.bpm], [100, 150]);
    expect((await stored('a')).mac, (state: MacState.there, at: now));
    await expectNothingLeft();
  });

  test('an activity of the Mac appears on the iPhone', () async {
    mac.add(
      const Origin('garmin', '7'),
      morning,
      sport: 'Cycling',
      distanceMeters: 20000,
    );
    expect(await sync(), (0, 1, 0, 0));

    final activity = await stored('garmin/7');
    expect(
      (activity.sport, activity.start, activity.distanceMeters),
      ('biking', morning, 20000),
    );
    expect((activity.duration, activity.end), (hour, morning.add(hour)));
    expect(activity.inHealth, isFalse);
    expect(activity.mac, (state: MacState.there, at: now));
    expect(
      [for (final shown in shown.activities!.activities) shown.id],
      ['garmin/7'],
    );
    final details = await shown.details(activity);
    expect((details.route.length, details.heartRate.length), (5, 5));
    await expectNothingLeft();
    // Apple Health does not have it, and is not a reason to remove it.
    addRun('a', morning.add(const Duration(hours: 3)));
    await sync();
    expect(await ids(), {'garmin/7', 'a'});
    expect(mac.activities, hasLength(2));
  });

  test('only what arrives after the first exchange is new', () async {
    mac.add(const Origin('garmin', '7'), morning);
    addRun('a', DateTime(2030, 5, 19, 8));
    await shown.comeBack();
    await controller.sync();
    now = now.add(const Duration(hours: 1));
    await shown.leave();
    now = now.add(const Duration(hours: 1));
    await shown.comeBack();
    mac.add(const Origin('garmin', '8'), DateTime(2030, 5, 20, 16));
    await controller.sync();
    expect(shown.newIds, {'garmin/8'});
  });

  test('nothing of the first exchange is new, however long the app is '
      'used', () async {
    final paired = mac.stored!;
    mac.stored = null;
    addRun('a', DateTime(2030, 5, 19, 8));
    await shown.comeBack();
    await shown.leave();
    now = now.add(hour);
    await shown.comeBack();
    mac.add(const Origin('garmin', '7'), morning);
    await controller.pair(paired);
    await controller.sync();
    expect(await ids(), contains('garmin/7'));
    expect(shown.newIds, isEmpty);
  });

  group('the last change wins:', () {
    test('that of the Mac, also over what Apple Health still has', () async {
      addRun('a', morning);
      await sync();
      final corrected = DateTime(2030, 5, 19, 8);
      now = now.add(hour);
      mac.find('a')!
        ..start = corrected
        ..distanceMeters = 9000
        ..sport = 'Cycling'
        ..tcx = trackOf(morning, hour, latitude: 1)
        ..changed = mac.seconds;
      expect(await sync(), (0, 1, 0, 0));
      for (var i = 0; i < 2; i++) {
        final activity = await stored('a');
        expect(
          (activity.start, activity.distanceMeters, activity.sport),
          (corrected, 9000, 'biking'),
        );
        expect(activity.inHealth, isTrue);
        final route = (await shown.details(activity)).route;
        expect((route.first.latitude, route.first.time), (1, corrected));
        await expectNothingLeft();
      }
    });

    test('that of the iPhone', () async {
      addRun('a', morning);
      final heartRate = health.allSamples.remove(HealthKind.heartRate)!;
      await sync();
      expect(readTcx(mac.find('a')!.tcx).heartRate, isEmpty);
      // The watch hands it over later.
      now = now.add(hour);
      health.allSamples[HealthKind.heartRate] = heartRate;
      expect(await sync(), (1, 0, 0, 0));
      expect(readTcx(mac.find('a')!.tcx).heartRate, hasLength(2));
      await expectNothingLeft();
    });

    test('a changed distance in Apple Health is sent', () async {
      addRun('a', morning);
      await sync();
      now = now.add(hour);
      health.allWorkouts = [workout('a', morning, distanceMeters: 12000)];
      expect(await sync(), (1, 0, 0, 0));
      expect(mac.find('a')!.tcx, contains('12000'));
      await expectNothingLeft();
    });

    test('a new title on the Mac changes nothing here', () async {
      addRun('a', morning);
      await sync();
      now = now.add(hour);
      // In the second of the exchange, so that the Mac lists it twice.
      mac.find('a')!.changed = mac.seconds + 60;
      expect(await sync(), nothing);
      expect((await stored('a')).distanceMeters, 10000);
      await expectNothingLeft();
    });
  });

  test('a newer version of the iPhone stays if it cannot be sent', () async {
    addRun('a', morning);
    await sync();
    now = now.add(hour);
    mac.find('a')!
      ..distanceMeters = 9000
      ..tcx = trackOf(morning, hour, latitude: 1)
      ..changed = mac.seconds;
    now = now.add(hour);
    health.allWorkouts = [workout('a', morning, distanceMeters: 12000)];
    mac.onRequest = (request) {
      if (request.startsWith('PUT')) throw const MacRefusal(500);
    };
    expect(await sync(), (0, 0, 0, 1));
    expect((await stored('a')).distanceMeters, 12000);
    mac.onRequest = null;
    expect(await sync(), (1, 0, 0, 0));
    await expectNothingLeft();
  });

  test('after a new installation nothing is doubled, and corrections of the '
      'Mac stay', () async {
    addRun('a', morning);
    addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
    await sync();
    now = now.add(hour);
    mac.find('b')!
      ..distanceMeters = 4000
      ..tcx = trackOf(DateTime(2030, 5, 19, 8), hour, latitude: 1)
      ..changed = mac.seconds;
    store = memoryStore(now: () => now);
    start();
    expect(await sync(), (0, 1, 0, 0));
    expect((await stored('a')).mac, (state: MacState.there, at: null));
    expect((await stored('b')).distanceMeters, 4000);
    expect(mac.find('b')!.distanceMeters, 4000);
    expect(mac.activities, hasLength(2));
    await expectNothingLeft();
  });

  group('the summary for the trend', () {
    /// The heart rates of the splits, as the analysis reads them.
    Future<List<int>> beats() async => [
      for (final (activity: _, :summary) in await shown.summaries(
        from: null,
        upTo: now,
        goOn: () => true,
      ))
        for (final split in summary.splits) split.bpm,
    ];

    test('of an activity of the Mac follows a new recording there', () async {
      final there = mac.add(const Origin('garmin', '7'), morning);
      await sync();
      final before = await beats();
      expect(before.toSet(), hasLength(1));
      expect(before.first, greaterThan(0));
      expect(await store.summaries(), hasLength(1));
      now = now.add(hour);
      there
        ..tcx = trackOf(morning, hour, withHeartRate: false)
        ..changed = mac.seconds;
      await sync();
      expect((await beats()).toSet(), {0});
    });

    test('goes when the activity is deleted on the Mac', () async {
      mac.add(const Origin('garmin', '7'), morning);
      await sync();
      expect(await beats(), isNotEmpty);
      now = now.add(hour);
      mac.remove('garmin/7');
      await sync();
      expect(await beats(), isEmpty);
      expect(await store.summaries(), isEmpty);
    });
  });

  group('deleting beats changing:', () {
    test('deleted on the Mac just now', () async {
      addRun('a', morning);
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      now = now.add(hour);
      health.allWorkouts[0] = workout('a', morning, distanceMeters: 12000);
      mac.onRequest = (request) {
        if (request.startsWith('PUT')) mac.remove('a');
      };
      expect(await sync(), (0, 0, 1, 0));
      mac.onRequest = null;
      expect(await ids(), {'b'});
      expect(mac.find('a'), isNull);
    });

    test('one the Mac never had is told once', () async {
      health.allWorkouts = [workout('a', morning, sport: 'yoga')];
      addRun('b', DateTime(2030, 5, 19, 8));
      await sync();
      health.allWorkouts.removeAt(0);
      expect(await sync(), nothing);
      expect(mac.requests, contains('DELETE healthkit/a'));
      await expectNothingLeft();
    });

    test('deleted on the Mac, changed on the iPhone', () async {
      addRun('a', morning);
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      now = now.add(hour);
      mac.remove('a');
      health.allWorkouts[0] = workout('a', morning, distanceMeters: 12000);
      expect(await sync(), (0, 0, 1, 0));
      expect(await ids(), {'b'});
      // Apple Health still has it.
      await expectNothingLeft();
      await expectNothingLeft();
      expect(mac.find('a'), isNull);
    });

    test('deleted on the iPhone, changed on the Mac', () async {
      addRun('a', morning);
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      now = now.add(hour);
      health.allWorkouts.removeAt(0);
      mac.find('a')!
        ..tcx = trackOf(morning, hour, latitude: 1)
        ..changed = mac.seconds;
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.requests, contains('DELETE healthkit/a'));
      expect([for (final a in mac.activities) a.origins.single.id], ['b']);
      expect(await ids(), {'b'});
      await expectNothingLeft();
    });

    test('told once, although the Mac has another start', () async {
      health.allWorkouts = [workout('a', morning, distanceMeters: 10000)];
      // The first point of the route, where the recording begins for the Mac.
      health.allRoutes = [
        route(
          morning.add(const Duration(seconds: 30)),
          const Duration(minutes: 59),
        ),
      ];
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      expect(mac.find('a')!.start, isNot(morning));
      health.allWorkouts.removeAt(0);
      expect(await sync(), (0, 0, 1, 0));
      await expectNothingLeft();
    });

    test('deleted on the Mac before Apple Health had it', () async {
      mac
        ..add(const Origin('healthkit', 'a'), morning)
        ..remove('a');
      await sync();
      addRun('a', morning);
      await sync();
      expect(mac.requests, [
        startsWith('GET since'),
        'GET captions',
        'GET entries/shoes',
        'GET entries/bikes',
        'GET gear',
        'GET entries/goals',
        'GET goals',
        'GET entries/plans',
        'GET entries/sessions',
        'GET segments',
      ]);
      expect(await ids(), isEmpty);
      expect(mac.activities, isEmpty);
    });

    test('an activity that came from the Mac', () async {
      mac.add(const Origin('garmin', '7'), morning);
      await sync();
      now = now.add(hour);
      mac.remove('garmin/7');
      expect(await sync(), (0, 0, 1, 0));
      expect(await ids(), isEmpty);
      await expectNothingLeft();
    });

    test('another file of the same name is another activity', () async {
      const file = Origin('file', 'track.tcx');
      mac.add(file, morning);
      await sync();
      now = now.add(hour);
      mac.remove(file.key);
      await sync();
      now = now.add(hour);
      mac.add(file, morning.add(const Duration(hours: 5)));
      // The Mac goes on listing the deletion of the first.
      expect(await sync(), (0, 1, 0, 0));
      expect(await ids(), {file.key});
    });
  });

  group('a recording both have from different sources', () {
    test('is not shown or sent twice', () async {
      mac.add(
        const Origin('garmin', '7'),
        morning.add(const Duration(minutes: 1)),
        distanceMeters: 10040,
      );
      addRun('a', morning);
      expect(await sync(), nothing);
      expect(await ids(), {'a'});
      expect((await stored('a')).mac, (state: MacState.there, at: null));
      expect(mac.activities, hasLength(1));
      // Nothing of it had to be fetched, and nor does a new version.
      expect(mac.requests, isNot(contains('GET garmin/7')));
      await expectNothingLeft();
      now = now.add(hour);
      mac.find('garmin/7')!.changed = mac.seconds;
      expect(await sync(), nothing);
      expect(mac.requests, [
        startsWith('GET since'),
        'GET captions',
        'GET entries/shoes',
        'GET entries/bikes',
        'GET gear',
        'GET entries/goals',
        'GET goals',
        'GET entries/plans',
        'GET entries/sessions',
        'GET segments',
      ]);
    });

    test('is one when only the Mac can tell', () async {
      mac.add(
        const Origin('garmin', '7'),
        morning,
        sport: 'Cycling',
        distanceMeters: 10000,
      );
      await sync();
      // Another sport and no distance.
      health
        ..allWorkouts = [workout('a', morning)]
        ..allRoutes = [route(morning, hour)];
      mac.measures = 10000;
      expect(await sync(), nothing);
      expect(await ids(), {'a'});
      expect((await stored('a')).mac?.state, MacState.there);
      await expectNothingLeft();
    });

    test('is one when the Mac gets it later', () async {
      // The iPhone sent nothing, as it has no route.
      health.allWorkouts = [
        workout('a', morning, sport: 'yoga', distanceMeters: 10000),
      ];
      await sync();
      now = now.add(hour);
      mac.add(const Origin('garmin', '7'), morning, distanceMeters: 10000);
      expect(await sync(), nothing);
      expect(await ids(), {'a'});
      expect((await stored('a')).mac?.state, MacState.there);
      await expectNothingLeft();
    });

    test('is one when Apple Health gets it later, and still is deleted with '
        'that of the Mac', () async {
      mac.add(const Origin('garmin', '7'), morning, distanceMeters: 10000);
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      addRun('a', morning);
      expect((await sync()).$2, 0);
      expect(await ids(), {'a', 'b'});
      await expectNothingLeft();
      now = now.add(hour);
      mac.remove('garmin/7');
      expect(await sync(), (0, 0, 1, 0));
      expect(await ids(), {'b'});
    });

    test('is deleted on the Mac with that of Apple Health', () async {
      mac.add(const Origin('garmin', '7'), morning, distanceMeters: 10000);
      addRun('a', morning);
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      now = now.add(hour);
      health.allWorkouts.removeAt(0);
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.activities.single.origins.single.id, 'b');
      expect(await ids(), {'b'});
      await expectNothingLeft();
    });

    test('is not one of another time with the same distance', () async {
      mac.add(
        const Origin('garmin', '7'),
        DateTime(2030, 5, 20, 13),
        distanceMeters: 10000,
      );
      addRun('a', morning);
      expect(await sync(), (0, 1, 0, 0));
      expect(await ids(), {'a', 'garmin/7'});
      expect((await stored('a')).mac?.state, MacState.similar);
      await expectNothingLeft();
    });
  });

  group('Apple Health is read while the Mac is not reached:', () {
    test('it gets what came from the Mac, which is one at once', () async {
      mac.add(const Origin('garmin', '7'), morning, distanceMeters: 10000);
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      await shown.comeBack();
      await shown.leave();
      now = now.add(hour);
      await shown.comeBack();
      addRun('a', morning);
      await readAlone();
      expect(await ids(), {'a', 'b'});
      expect((await stored('a')).mac?.state, MacState.there);
      // It has been there since before the app was opened.
      expect(shown.newIds, isEmpty);
      // Then it is deleted there.
      health.allWorkouts.removeLast();
      await readAlone();
      await sync();
      expect([for (final a in mac.activities) a.origins.single.id], ['b']);
      expect(await ids(), {'b'});
    });

    test('one that is gone for a while is not deleted', () async {
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      addRun('a', morning);
      await sync();
      final gone = health.allWorkouts.removeLast();
      await readAlone();
      expect(await ids(), {'b'});
      health.allWorkouts.add(gone);
      expect(await sync(), nothing);
      expect(mac.find('a'), isNotNull);
      expect(await ids(), {'a', 'b'});
      await expectNothingLeft();
    });
  });

  group('an activity of Apple Health that only the Mac has', () {
    test('stays, until Apple Health had it and lost it', () async {
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      mac.add(const Origin('healthkit', 'a'), morning, distanceMeters: 10000);
      expect(await sync(), (1, 1, 0, 0));
      await expectNothingLeft();
      expect((await stored('a')).inHealth, isFalse);
      addRun('a', morning);
      await sync();
      expect((await stored('a')).inHealth, isTrue);
      health.allWorkouts.removeLast();
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('a'), isNull);
    });

    test('does not keep earlier ones from being read once Apple Health may '
        'be', () async {
      mac.add(const Origin('garmin', '7'), DateTime(2030, 5, 18, 8));
      await sync();
      now = now.add(const Duration(days: 1));
      addRun('a', morning);
      addRun('old', DateTime(2028, 5, 20, 8), meters: 3000);
      await sync();
      expect(await ids(), {'garmin/7', 'a', 'old'});
    });

    test('is not taken for one that Apple Health hides', () async {
      mac.add(const Origin('garmin', '7'), DateTime(2030, 5, 18, 8));
      await sync();
      expect(await refreshActivities(health, store, now), isNotNull);
    });
  });

  test('one whose day was corrected is not taken for deleted', () async {
    now = DateTime(2030, 1, 20, 15);
    addRun('a', DateTime(2030, 1, 20, 8));
    await sync();
    mac.find('a')!
      ..start = DateTime(2030, 5, 10, 8)
      ..changed = mac.seconds + 60;
    now = DateTime(2030, 5, 20, 15);
    addRun('b', morning, meters: 5000);
    await sync();
    expect((await stored('a')).start, DateTime(2030, 5, 10, 8));
    // Apple Health is only read from April on, where it has none of that day.
    await expectNothingLeft();
    expect(mac.find('a'), isNotNull);
  });

  test(
    'one whose day was corrected to long ago is deleted all the same',
    () async {
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      addRun('a', morning);
      await sync();
      now = now.add(hour);
      mac.find('a')!
        ..start = DateTime(2029, 5, 20, 8)
        ..changed = mac.seconds;
      await sync();
      health.allWorkouts.removeLast();
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('a'), isNull);
    },
  );

  for (final onlyOnMac in [false, true]) {
    test('one from the edge of what is read again is not taken for deleted'
        '${onlyOnMac ? ', also if the Mac had it first' : ''}', () async {
      // The route, and with it the recording for the Mac, begins on the next day.
      final late = DateTime(2030, 4, 19, 23, 58);
      final recorded = DateTime(2030, 4, 20, 0, 2);
      now = DateTime(2030, 4, 20, 15);
      if (onlyOnMac) {
        mac.add(const Origin('healthkit', 'a'), recorded);
        await sync();
      }
      health
        ..allWorkouts.add(workout('a', late, distanceMeters: 5000))
        ..allRoutes.add(route(recorded, const Duration(minutes: 40)));
      addRun('b', DateTime(2030, 5, 19, 8), meters: 9000);
      await sync();
      mac.find('a')!
        ..tcx = trackOf(recorded, hour, latitude: 1)
        ..changed = mac.seconds + 60;
      await sync();
      // From April 20 on.
      now = DateTime(2030, 5, 20, 15);
      await sync();
      await sync();
      expect(await ids(), {'a', 'b'});
      expect(mac.find('a'), isNotNull);
    });
  }

  group('two copies of a run in Apple Health', () {
    setUp(() async {
      addRun('other', DateTime(2030, 5, 19, 8), meters: 5000);
      addRun('a', morning);
      await sync();
      health.allWorkouts.add(
        workout(
          'b',
          morning.add(const Duration(minutes: 1)),
          distanceMeters: 10040,
        ),
      );
    });

    for (final (gone, left) in [('b', 'a'), ('a', 'b')]) {
      test('are one: without $gone the run stays on both', () async {
        expect(await sync(), nothing);
        expect(mac.activities, hasLength(2));
        lose(gone);
        for (var i = 0; i < 2; i++) {
          expect(await sync(), nothing);
          expect(await ids(), {'other', left});
          expect(mac.find('a'), isNotNull);
          await expectNothingLeft();
        }
        lose(left);
        expect(await sync(), (0, 0, 1, 0));
        expect(mac.find('a'), isNull);
        expect(await ids(), {'other'});
        await expectNothingLeft();
      });
    }

    test('are one before the second was sent, too', () async {
      await readAlone();
      lose('a');
      expect(await sync(), nothing);
      expect(mac.find('a'), isNotNull);
      expect(await ids(), {'other', 'b'});
      await expectNothingLeft();
    });

    test('are one if the second takes the place of the first', () async {
      lose('a');
      expect(await sync(), nothing);
      expect(mac.find('a'), isNotNull);
      expect(await ids(), {'other', 'b'});
      await expectNothingLeft();
    });

    test('that one was deleted on the Mac is none that is left', () async {
      await sync();
      // It only knew this one.
      mac.find('a')!.origins.removeWhere((origin) => origin.id == 'b');
      mac.add(const Origin('healthkit', 'b'), morning);
      mac.remove('b');
      await sync();
      lose('a');
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('a'), isNull);
    });

    test('are gone together, and count as one', () async {
      await sync();
      lose('a');
      lose('b');
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('a'), isNull);
      await expectNothingLeft();
    });

    for (final back in ['a', 'b']) {
      test('are gone for a while, and only $back comes back', () async {
        await sync();
        final before = [...health.allWorkouts];
        lose('a');
        lose('b');
        await readAlone();
        expect(await ids(), {'other'});
        health.allWorkouts = [
          for (final workout in before)
            if (workout.id == back || workout.id == 'other') workout,
        ];
        expect(await sync(), nothing);
        expect(mac.find('a'), isNotNull);
        expect(await ids(), {'other', back});
        await expectNothingLeft();
      });
    }

    test('are gone one after the other, and the first comes back', () async {
      await sync();
      final first = health.allWorkouts.singleWhere((run) => run.id == 'a');
      lose('a');
      await sync();
      lose('b');
      await readAlone();
      expect(await ids(), {'other'});
      health.allWorkouts.add(first);
      expect(await sync(), nothing);
      expect(mac.find('a'), isNotNull);
      expect(await ids(), {'other', 'a'});
    });

    test('are two if the Mac has both', () async {
      // It measures another distance.
      mac.measures = 12000;
      expect(await sync(), (1, 0, 0, 0));
      lose('b');
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('b'), isNull);
      expect(mac.find('a'), isNotNull);
    });
  });

  test('two copies of a run of Garmin are one, too', () async {
    mac.add(const Origin('garmin', '7'), morning, distanceMeters: 10000);
    addRun('other', DateTime(2030, 5, 19, 8), meters: 5000);
    addRun('a', morning);
    health.allWorkouts.add(workout('b', morning, distanceMeters: 10040));
    await sync();
    lose('a');
    expect(await sync(), nothing);
    expect(mac.find('garmin/7'), isNotNull);
    expect(await ids(), {'other', 'b'});
    lose('b');
    expect(await sync(), (0, 0, 1, 0));
    expect(mac.find('garmin/7'), isNull);
    await expectNothingLeft();
  });

  test('one linked to a run of Garmin that is gone for a while is not '
      'deleted', () async {
    mac.add(const Origin('garmin', '7'), morning, distanceMeters: 10000);
    addRun('other', DateTime(2030, 5, 19, 8), meters: 5000);
    addRun('a', morning);
    await sync();
    final all = [...health.allWorkouts];
    lose('a');
    await readAlone();
    expect(await ids(), {'other'});
    health.allWorkouts = all;
    expect(await sync(), nothing);
    expect(mac.find('garmin/7'), isNotNull);
    expect(await ids(), {'other', 'a'});
    await expectNothingLeft();
  });

  test(
    'a run of Garmin is not fetched again while its deletion waits',
    () async {
      // Not sent, so that the Mac does not know it.
      health.allWorkouts = [
        workout('a', morning, sport: 'yoga', distanceMeters: 10000),
      ];
      addRun('other', DateTime(2030, 5, 19, 8), meters: 5000);
      await sync();
      now = now.add(hour);
      mac.add(const Origin('garmin', '7'), morning, distanceMeters: 10000);
      await sync();
      lose('a');
      mac.find('garmin/7')!.changed = mac.seconds + 60;
      mac.refuses['garmin/7'] = 500;
      expect((await sync()).$4, 1);
      expect(await ids(), {'other'});
      mac.refuses.clear();
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('garmin/7'), isNull);
      expect(await ids(), {'other'});
    },
  );

  group('after pairing', () {
    Future<void> pairAgain() async {
      final paired = mac.stored!;
      await controller.disconnect();
      now = now.add(const Duration(minutes: 1));
      await controller.pair(paired);
      while (controller.isSyncing) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(controller.outcome, isA<SyncDone>());
    }

    setUp(() async {
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      addRun('a', morning);
      await sync();
    });

    /// Apple Health gets it, and only then its absence says something.
    Future<void> expectDeletedOnceItWasThere(Workout run) async {
      expect(mac.find('a'), isNotNull);
      expect(await ids(), {'a', 'b'});
      expect((await stored('a')).inHealth, isFalse);
      await expectNothingLeft();
      health.allWorkouts.add(run);
      expect(await sync(), nothing);
      expect((await stored('a')).inHealth, isTrue);
      lose('a');
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('a'), isNull);
      expect(await ids(), {'b'});
      await expectNothingLeft();
    }

    test('what Apple Health does not have yet is not deleted', () async {
      final run = health.allWorkouts.last;
      lose('a');
      await pairAgain();
      await expectDeletedOnceItWasThere(run);
    });

    test('nor what was missing before', () async {
      final run = health.allWorkouts.last;
      lose('a');
      await readAlone();
      expect(await ids(), {'b'});
      await pairAgain();
      await expectDeletedOnceItWasThere(run);
    });

    test('what Apple Health did have is deleted', () async {
      await pairAgain();
      lose('a');
      expect(await sync(), (0, 0, 1, 0));
      expect(mac.find('a'), isNull);
    });
  });

  group('heart rate that Apple Health gets later', () {
    late List<HealthSample> heartRate;
    setUp(() async {
      addRun('a', morning);
      heartRate = health.allSamples.remove(HealthKind.heartRate)!;
      await sync();
      now = now.add(hour);
    });
    void arrives() => health.allSamples[HealthKind.heartRate] = heartRate;
    Future<List<double>> beats() async => [
      for (final beat in (await shown.details(await stored('a'))).heartRate)
        beat.bpm,
    ];
    List<double> beatsOnMac() => [
      for (final beat in readTcx(mac.find('a')!.tcx).heartRate) beat.bpm,
    ];

    void correct({bool withHeartRate = false}) => mac.find('a')!
      ..tcx = trackOf(morning, hour, latitude: 1, withHeartRate: withHeartRate)
      ..changed = mac.seconds;
    Future<void> expectCorrected() async {
      final here = (await shown.details(await stored('a'))).route;
      final there = readTcx(mac.find('a')!.tcx).route;
      expect((here.length, there.length), (5, 5));
      expect((here.first.latitude, there.first.latitude), (1, 1));
    }

    test('joins a route that was corrected on the Mac', () async {
      correct();
      now = now.add(hour);
      arrives();
      expect(await sync(), (1, 1, 0, 0));
      await expectCorrected();
      expect(await beats(), [100, 150]);
      expect(beatsOnMac(), [100, 150]);
      await expectNothingLeft();
    });

    test('joins one that was corrected and exchanged before', () async {
      correct();
      expect(await sync(), (0, 1, 0, 0));
      now = now.add(hour);
      arrives();
      expect(await sync(), (1, 0, 0, 0));
      await expectCorrected();
      expect(beatsOnMac(), [100, 150]);
      await expectNothingLeft();
    });

    test('does not replace one that the Mac has', () async {
      correct(withHeartRate: true);
      now = now.add(hour);
      arrives();
      expect(await sync(), (0, 1, 0, 0));
      await expectCorrected();
      expect(await beats(), hasLength(5));
      expect(beatsOnMac(), hasLength(5));
      await expectNothingLeft();
    });

    test('goes to the Mac although only its title changed since', () async {
      arrives();
      expect(await beats(), [100, 150]);
      now = now.add(hour);
      mac.find('a')!
        // As it calculates it from the route.
        ..distanceMeters = 10020
        ..changed = mac.seconds;
      expect(await sync(), (1, 0, 0, 0));
      expect((await stored('a')).distanceMeters, 10000);
      expect(await beats(), [100, 150]);
      expect(beatsOnMac(), [100, 150]);
      await expectNothingLeft();
    });

    test('goes there although the clock of the Mac is ahead', () async {
      mac.find('a')!.changed = mac.seconds + 3600;
      await sync();
      arrives();
      expect(await sync(), (1, 0, 0, 0));
      expect(beatsOnMac(), [100, 150]);
    });

    test('goes there although the title changed by a clock that is '
        'ahead', () async {
      arrives();
      expect(await beats(), [100, 150]);
      mac.find('a')!.changed = mac.seconds + 3600;
      expect(await sync(), (1, 0, 0, 0));
      expect(beatsOnMac(), [100, 150]);
    });

    test('goes there if it is found with a change of the Mac', () async {
      // Apple Health is no longer asked for it on its own.
      now = now.add(const Duration(days: 40));
      addRun('b', DateTime(2030, 6, 20, 8), meters: 5000);
      arrives();
      health.allSamples[HealthKind.heartRate] = [
        ...heartRate,
        sample(DateTime(2030, 6, 20, 8), 90),
      ];
      mac.find('a')!.changed = mac.seconds;
      expect(await sync(), (2, 0, 0, 0));
      expect(beatsOnMac(), [100, 150]);
      expect(await beats(), [100, 150]);
      await expectNothingLeft();
    });

    test('goes there after a new installation, too', () async {
      mac.find('a')!.changed = mac.seconds;
      arrives();
      store = memoryStore(now: () => now);
      start();
      expect(await sync(), (1, 0, 0, 0));
      expect(await beats(), [100, 150]);
      expect(beatsOnMac(), [100, 150]);
      await expectNothingLeft();
    });

    test('moves with a day that was corrected on the Mac', () async {
      arrives();
      expect(await beats(), [100, 150]);
      final corrected = DateTime(2030, 5, 18, 8);
      now = now.add(hour);
      mac.find('a')!
        ..start = corrected
        ..changed = mac.seconds;
      expect(await sync(), (0, 1, 0, 0));
      final activity = await shown.details(await stored('a'));
      expect(activity.start, corrected);
      expect(activity.route.first.time, corrected);
      expect(activity.heartRate.first.time, corrected);
      expect(await beats(), [100, 150]);
      await expectNothingLeft();
    });

    test('is not looked for at a day that was corrected', () async {
      mac.find('a')!
        ..start = DateTime(2030, 5, 18, 8)
        ..changed = mac.seconds;
      await sync();
      health.allSamples[HealthKind.heartRate] = [
        sample(DateTime(2030, 5, 18, 8, 10), 60),
      ];
      expect(await beats(), isEmpty);
    });

    test('waits if the version of the Mac cannot be had', () async {
      correct();
      now = now.add(hour);
      arrives();
      mac.refuses['a'] = 500;
      expect(await sync(), (0, 0, 0, 1));
      expect(mac.requests, isNot(contains('PUT healthkit/a')));
      mac.refuses.clear();
      expect(await sync(), (1, 1, 0, 0));
      await expectCorrected();
    });

    test('replaces no version of the Mac that cannot be read', () async {
      mac.find('a')!
        ..tcx = '<Training'
        ..changed = mac.seconds;
      now = now.add(hour);
      arrives();
      expect(await sync(), (0, 0, 0, 1));
      expect(mac.requests, isNot(contains('PUT healthkit/a')));
    });
  });

  test('heart rate removed on the Mac is removed here, too', () async {
    addRun('a', morning);
    await sync();
    now = now.add(hour);
    mac.find('a')!
      ..tcx = trackOf(morning, hour, latitude: 1, withHeartRate: false)
      ..changed = mac.seconds;
    expect(await sync(), (0, 1, 0, 0));
    expect((await shown.details(await stored('a'))).heartRate, isEmpty);
    await expectNothingLeft();
  });

  test('a distance changed in Apple Health is sent although the title on the '
      'Mac changed later', () async {
    addRun('a', morning);
    await sync();
    now = now.add(hour);
    health.allWorkouts = [workout('a', morning, distanceMeters: 12000)];
    await readAlone();
    now = now.add(hour);
    mac.find('a')!.changed = mac.seconds;
    expect(await sync(), (1, 0, 0, 0));
    expect(mac.find('a')!.tcx, contains('12000'));
    expect((await stored('a')).distanceMeters, 12000);
    await expectNothingLeft();
  });

  test('one the Mac has with a new title is there after a new '
      'installation', () async {
    addRun('a', morning);
    await sync();
    now = now.add(hour);
    mac.find('a')!.changed = mac.seconds;
    store = memoryStore(now: () => now);
    start();
    expect(await sync(), nothing);
    expect((await stored('a')).mac, (state: MacState.there, at: null));
    await expectNothingLeft();
  });

  group('without a route', () {
    test('a run waits on the Mac', () async {
      health.allWorkouts = [workout('a', morning, distanceMeters: 10000)];
      expect(await sync(), (1, 0, 0, 0));
      expect(mac.activities, hasLength(1));
      expect((await stored('a')).mac?.state, MacState.needsRoute);
      await expectNothingLeft();
    });

    test('yoga is not sent', () async {
      health.allWorkouts = [workout('a', morning, sport: 'yoga')];
      expect(await sync(), nothing);
      expect(mac.activities, isEmpty);
      expect((await stored('a')).mac?.state, MacState.noRoute);
      await expectNothingLeft();
    });
  });

  group('an error', () {
    test('with one activity keeps none of the others', () async {
      addRun('a', morning);
      addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
      mac
        ..add(const Origin('garmin', '7'), DateTime(2030, 5, 18, 8))
        ..add(const Origin('garmin', '8'), DateTime(2030, 5, 17, 8))
        ..refuses.addAll({'a': 500, 'garmin/7': 500});
      expect(await sync(), (1, 1, 0, 2));
      expect(await ids(), {'a', 'b', 'garmin/8'});
      expect((await stored('a')).mac, isNull);
      // It is caught up on, although the Mac changed neither since.
      mac.refuses.clear();
      now = now.add(hour);
      expect(await sync(), (1, 1, 0, 0));
      expect(await ids(), {'a', 'b', 'garmin/7', 'garmin/8'});
      await expectNothingLeft();
    });

    test('that would come again is not asked for again', () async {
      addRun('a', morning);
      mac.refuses['a'] = 422;
      expect(await sync(), (0, 0, 0, 1));
      expect((await stored('a')).mac?.state, MacState.refused);
      await expectNothingLeft();
    });

    test('with a recording that cannot be read is one with that', () async {
      mac
        ..add(const Origin('garmin', '7'), morning, tcx: '<Training')
        ..add(const Origin('garmin', '8'), DateTime(2030, 5, 19, 8));
      expect(await sync(), (0, 1, 0, 1));
      expect(await ids(), {'garmin/8'});
      await expectNothingLeft();
    });
  });

  test('goes on where it was interrupted', () async {
    addRun('a', morning);
    addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
    mac.onRequest = (request) {
      if (request == 'PUT healthkit/b') mac.isReachable = false;
    };
    expect(await controller.readAndSync(), isA<MacNotReached>());
    expect((await stored('a')).mac?.state, MacState.there);
    expect((await stored('b')).mac, isNull);
    expect(controller.syncedAt, isNull);
    // Shown, too.
    expect(
      shown.activities!.activities
          .singleWhere((activity) => activity.id == 'a')
          .mac
          ?.state,
      MacState.there,
    );

    mac
      ..onRequest = null
      ..isReachable = true;
    expect(await sync(), (1, 0, 0, 0));
    expect(mac.requests, isNot(contains('PUT healthkit/a')));
    expect(controller.syncedAt, now);
    await expectNothingLeft();
  });

  test('stops when it is disconnected on the Mac meanwhile', () async {
    addRun('a', morning);
    mac.onRequest = (request) {
      if (request.startsWith('PUT')) mac.token = null;
    };
    expect(await controller.readAndSync(), isA<DisconnectedByMac>());
  });

  test(
    'a restored iPhone, without its keychain, forgets the old Mac',
    () async {
      addRun('a', morning);
      await sync();
      final other = FakeMac(now: () => now, seed: 9)..pair();
      final paired = other.stored!;
      // Older than the last exchange with the first Mac.
      other.add(
        const Origin('garmin', '9'),
        DateTime(2030, 5, 18, 8),
        changed: mac.seconds - 3600,
      );
      mac = other..stored = null;
      start();
      await controller.pair(paired);
      while (controller.isSyncing) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(mac.activities, hasLength(2));
      expect(await ids(), {'a', 'garmin/9'});
    },
  );

  test('another Mac gets everything, and what was deleted stays so', () async {
    addRun('a', morning);
    addRun('b', DateTime(2030, 5, 19, 8), meters: 5000);
    await sync();
    now = now.add(hour);
    mac.remove('a');
    await sync();
    await controller.disconnect();
    final other = FakeMac(now: () => now, seed: 9)..pair();
    other.add(const Origin('healthkit', 'a'), morning, distanceMeters: 10000);
    final paired = other.stored!;
    mac = other..stored = null;
    start();
    await controller.pair(paired);
    await controller.sync();
    expect([for (final a in other.activities) a.origins.single.id], ['b']);
    expect(await ids(), {'b'});
    expect((await stored('b')).mac?.state, MacState.there);
  });

  test('a received activity keeps its state through a start', () async {
    mac.add(const Origin('garmin', '7'), morning);
    await sync();
    final at = now;
    start();
    await shown.comeBack();
    await controller.open();
    expect(controller.syncedAt, at);
    expect(shown.activities!.activities.single.mac, (
      state: MacState.there,
      at: at,
    ));
  });

  test('a refusal says what it means', () {
    expect(const MacRefusal(503).isTemporary, isTrue);
    expect(const MacRefusal(422).isTemporary, isFalse);
  });
}
