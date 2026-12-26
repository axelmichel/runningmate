import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/segments/segment.dart';

import 'fake_mac.dart';
import 'provider_setup.dart';

/// The segments the iPhone gets from the Mac, with both in memory.
void main() {
  late ProviderSetup app;
  late FakeMac mac;
  late DateTime morning;
  late SegmentOnMac hill;

  EffortOnMac pass(
    String? activity,
    double seconds, {
    DateTime? start,
    double at = 1,
  }) => (
    activity: activity,
    start: start ?? morning,
    seconds: seconds,
    startKm: at,
    endKm: at + 1.05,
  );

  setUp(() {
    app = ProviderSetup()..mac.pair();
    mac = app.mac;
    morning = app.morning;
    app.addRun('a', morning);
    hill = SegmentOnMac(1, 'Hill', [pass('a', 372.4)]);
    mac.segments.add(hill);
  });

  MacController controller() => app.macController;

  Future<SyncDone> sync() async {
    app.now = app.now.add(const Duration(minutes: 1));
    final done = await controller().readAndSync();
    await pumpEventQueue();
    return done! as SyncDone;
  }

  Workout activity([String id = 'a']) =>
      app.shown.allActivities.singleWhere((activity) => activity.id == id);

  /// What the activity shows: number, name, time and place of each pass.
  List<(int, String, double, int)> shown([String id = 'a']) => [
    for (final (:number, :segment, :effort) in controller().segments.passesIn(
      activity(id),
    ))
      (number, segment.title, effort.seconds, effort.rank),
  ];

  List<String> titles() => [
    for (final segment in controller().segments.all) segment.title,
  ];

  test(
    'come with the first exchange, after the Mac got the activities',
    () async {
      expect((await sync()).hasSegments, isTrue);
      expect(shown(), [(1, 'Hill', 372.4, 1)]);
      expect(controller().segments.at, app.now);
      expect(controller().segments.isOfMac, isTrue);
      expect(
        mac.requests.indexOf('GET segments'),
        greaterThan(mac.requests.indexOf('PUT healthkit/a')),
      );
      final segment = controller().segments.all.single;
      expect((segment.meters, segment.grade), (1050, 3.9));
      expect(segment.points, hasLength(11));
      expect(segment.efforts.single.bpm, 150);
    },
  );

  test('one passed twice in an activity shows both passes', () async {
    hill.efforts.add(pass('a', 360, at: 4));
    mac.segments.add(SegmentOnMac(2, 'Alley', [pass('a', 500, at: 2.5)]));
    await sync();
    // In the order they were run, and with one number for each segment.
    expect(shown(), [
      (1, 'Hill', 372.4, 2),
      (2, 'Alley', 500, 1),
      (1, 'Hill', 360, 1),
    ]);
  });

  test('equal times share a place, as the Mac says', () async {
    hill.efforts.addAll([pass('a', 372.4, at: 3), pass('a', 380, at: 5)]);
    await sync();
    expect([for (final (_, _, _, place) in shown()) place], [1, 1, 3]);
  });

  test('one renamed on the Mac is renamed', () async {
    await sync();
    hill.title = 'Steep hill';
    await sync();
    expect(titles(), ['Steep hill']);
    expect(shown().single.$2, 'Steep hill');
  });

  test('one deleted on the Mac is gone', () async {
    await sync();
    mac.segments.clear();
    await sync();
    expect(titles(), isEmpty);
    expect(shown(), isEmpty);
  });

  test('an activity deleted on the iPhone is no longer counted', () async {
    app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
    hill.efforts.add(pass('b', 300, start: DateTime(2030, 5, 19, 8)));
    await sync();
    expect(shown(), [(1, 'Hill', 372.4, 2)]);
    app.lose('b');
    await sync();
    expect(shown(), [(1, 'Hill', 372.4, 1)]);
    expect(controller().segments.all.single.efforts, hasLength(1));
  });

  test('until the Mac was reached a deleted one is only not there', () async {
    app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
    hill.efforts.add(pass('b', 300, start: DateTime(2030, 5, 19, 8)));
    await sync();
    app.lose('b');
    mac.isReachable = false;
    await controller().readAndSync();
    await pumpEventQueue();
    final [fastest, other] = controller().segments.all.single.efforts;
    expect(controller().segments.activityOf(fastest), isNull);
    expect(controller().segments.activityOf(other)!.id, 'a');
    expect(shown(), [(1, 'Hill', 372.4, 2)]);
  });

  test('an activity deleted on the Mac is no longer counted', () async {
    mac.add(const Origin('garmin', '7'), DateTime(2030, 5, 19, 8));
    hill.efforts.add(pass('garmin/7', 300, start: DateTime(2030, 5, 19, 8)));
    await sync();
    expect(shown('garmin/7'), [(1, 'Hill', 300, 1)]);
    expect(shown(), [(1, 'Hill', 372.4, 2)]);
    mac.remove('garmin/7');
    await sync();
    expect(shown(), [(1, 'Hill', 372.4, 1)]);
  });

  test(
    'a pass of an activity without a file is there, but leads nowhere',
    () async {
      hill.efforts.add(pass(null, 300));
      await sync();
      final [without, own] = controller().segments.all.single.efforts;
      expect(without.activity, isNull);
      expect(controller().segments.activityOf(without), isNull);
      expect(controller().segments.activityOf(own)!.id, 'a');
      expect(shown(), [(1, 'Hill', 372.4, 2)]);
    },
  );

  test('one that the Mac has from another source is found here', () async {
    // The same run, which the Mac had first.
    mac.add(const Origin('garmin', '7'), morning);
    hill.efforts[0] = pass('garmin/7', 372.4);
    await sync();
    expect(app.shown.allActivities, hasLength(1));
    final id = app.shown.allActivities.single.id;
    expect(id, 'a');
    expect(shown(id), [(1, 'Hill', 372.4, 1)]);
  });

  test('another version of the activity takes the passes over', () async {
    // The Mac has the run of a provider, and Apple Health gets it later.
    app.lose('a');
    mac.add(const Origin('garmin', '7'), morning);
    hill.efforts[0] = pass('garmin/7', 372.4);
    await sync();
    expect(shown('garmin/7'), [(1, 'Hill', 372.4, 1)]);
    app.addRun('b', morning);
    mac.isReachable = false;
    await controller().readAndSync();
    await pumpEventQueue();
    final id = app.shown.allActivities.single.id;
    expect(shown(id), [(1, 'Hill', 372.4, 1)]);
  });

  group('without the Mac', () {
    test('they are there after a start', () async {
      await sync();
      final at = controller().segments.at;
      mac.isReachable = false;
      app.start();
      await controller().open();
      expect(titles(), ['Hill']);
      expect(controller().segments.at, at);
      expect(controller().segments.isOfMac, isTrue);
      await app.shown.refresh();
      await pumpEventQueue();
      expect(shown(), [(1, 'Hill', 372.4, 1)]);
    });

    test('they stay after disconnecting, with the date', () async {
      await sync();
      final at = app.now;
      app.now = app.now.add(const Duration(days: 3));
      await controller().disconnect();
      for (var i = 0; i < 2; i++) {
        expect(shown(), [(1, 'Hill', 372.4, 1)]);
        expect(controller().segments.at, at);
        expect(controller().segments.isOfMac, isFalse);
        app.start();
        await controller().open();
        await app.shown.refresh();
        await pumpEventQueue();
      }
    });

    test('they stay when the Mac disconnected the iPhone', () async {
      await sync();
      mac.token = null;
      app.now = app.now.add(const Duration(minutes: 1));
      expect(await controller().readAndSync(), isA<DisconnectedByMac>());
      expect(titles(), ['Hill']);
      expect(controller().segments.isOfMac, isFalse);
    });
  });

  test('a Mac with an older app has none, and that is no error', () async {
    mac.refusesSegments = 404;
    final done = await sync();
    expect(done.hasSegments, isTrue);
    expect(titles(), isEmpty);
    expect(controller().segments.isOfMac, isFalse);
  });

  for (final error in [const MacRefusal(500), const MacUnreachable()]) {
    test('an error of $error leaves them as they were, and is said', () async {
      await sync();
      final at = controller().segments.at;
      hill.title = 'Steep hill';
      mac.onRequest = (asked) {
        if (asked == 'GET segments') throw error;
      };
      final done = await sync();
      expect(
        (done.hasSegments, done.hasGoals, done.hasGear),
        (false, true, true),
      );
      expect(titles(), ['Hill']);
      expect(controller().segments.at, at);
      mac.onRequest = null;
      expect((await sync()).hasSegments, isTrue);
      expect(titles(), ['Steep hill']);
    });
  }

  test('a disconnection noticed there counts', () async {
    await sync();
    mac.onRequest = (asked) {
      if (asked == 'GET segments') throw const MacRefusal(401);
    };
    app.now = app.now.add(const Duration(minutes: 1));
    expect(await controller().readAndSync(), isA<DisconnectedByMac>());
  });

  test('new places among the first three are counted', () async {
    await app.shown.comeBack();
    await sync();
    expect(controller().segments.newTrophies, 0);
    app.now = app.now.add(const Duration(hours: 1));
    await app.shown.leave();
    app.now = app.now.add(const Duration(hours: 1));
    await app.shown.comeBack();
    final evening = DateTime(2030, 5, 20, 16);
    app.addRun('b', evening, meters: 7000);
    hill.efforts.addAll([
      pass('b', 380, start: evening),
      pass('b', 390, start: evening, at: 3),
      // The fourth.
      pass('b', 400, start: evening, at: 5),
    ]);
    await sync();
    expect(app.shown.newIds, {'b'});
    expect(controller().segments.newTrophies, 2);
  });

  test('they are there as soon as the exchange is over', () async {
    await controller().readAndSync();
    expect(titles(), ['Hill']);
    // Nothing else has to change for that.
    hill.title = 'Steep hill';
    mac.onRequest = (asked) async {
      if (asked == 'GET segments') await controller().segments.load();
    };
    await controller().readAndSync();
    expect(titles(), ['Steep hill']);
  });

  test('who shows them is told by the controller of the Mac', () async {
    await sync();
    var told = 0;
    controller().addListener(() => told++);
    await controller().segments.load();
    expect(told, 1);
  });

  test('can be closed while they are read', () async {
    await sync();
    final segments = controller().segments;
    final reading = segments.load();
    controller().dispose();
    await reading;
    expect(() => segments.addListener(() {}), throwsFlutterError);
  });

  test('come in the order of the Mac', () async {
    mac.segments.addAll([
      SegmentOnMac(5, 'Alley', []),
      SegmentOnMac(3, 'Zoo', [
        pass('a', 300, start: DateTime(2030, 5, 20)),
        pass('a', 200, at: 3),
        pass('a', 250, start: DateTime(2030, 5, 19), at: 5),
      ]),
    ]);
    await sync();
    expect(titles(), ['Alley', 'Hill', 'Zoo']);
    expect(
      [
        for (final effort in controller().segments.all.last.efforts)
          effort.seconds,
      ],
      [200, 250, 300],
    );
  });

  test('pace and speed are those of the length of the segment', () {
    final effort = Effort(
      activity: null,
      start: morning,
      seconds: 372.4,
      bpm: null,
      startKm: 0,
      endKm: 1,
      rank: 1,
    );
    expect(effort.time, const Duration(minutes: 6, seconds: 12));
    expect(effort.paceOn(1050), const Duration(minutes: 5, seconds: 55));
    expect(effort.speedOn(1050), closeTo(10.15, 0.01));
  });
}
