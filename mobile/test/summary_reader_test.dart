import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/summary_reader.dart';

import 'fake_health.dart';
import 'fake_store.dart';

void main() {
  final now = DateTime(2030, 5, 20, 12);
  final recent = DateTime(2030, 5, 19, 8);
  final old = DateTime(2030, 3, 1, 8);
  final older = DateTime(2030, 2, 1, 8);
  late FakeHealth health;
  late SummaryReader reader;

  setUp(() {
    health = FakeHealth();
    reader = SummaryReader(health, testStore);
  });

  HealthRoute kilometers(DateTime start) => HealthRoute(
    start: start,
    end: start.add(const Duration(minutes: 20)),
    sourceId: watch,
    sourceName: 'Watch',
    points: [
      for (var i = 0; i <= 200; i++)
        RoutePoint(
          time: start.add(Duration(seconds: 6 * i)),
          latitude: i * 0.0001,
          longitude: 0,
          altitude: 10,
        ),
    ],
  );
  List<HealthSample> beats(DateTime start) => [
    for (var i = 0; i < 200; i++)
      sample(start.add(Duration(seconds: 6 * i)), 150),
  ];

  Future<void> add(
    String id,
    DateTime start, {
    bool route = true,
    bool heartRate = true,
    String sport = 'running',
  }) async {
    health.allWorkouts.add(
      workout(id, start, sport: sport, length: const Duration(minutes: 20)),
    );
    if (route) health.allRoutes.add(kilometers(start));
    if (heartRate) {
      (health.allSamples[HealthKind.heartRate] ??= []).addAll(beats(start));
    }
    await testStore.mergeActivities(
      DateTime(2030),
      now,
      health.allWorkouts,
      readAt: now,
    );
  }

  /// The heart rates of the first splits, by id.
  Future<Map<String, int?>> read({
    int reads = 1,
    bool Function()? goOn,
    void Function(SummariesRead read)? onRead,
  }) async => {
    for (final (:activity, :summary) in await reader.read(
      await testStore.activities(),
      now: now,
      reads: reads,
      goOn: goOn ?? () => true,
      onRead: onRead,
    ))
      activity.id: summary.splits.firstOrNull?.bpm,
  };

  test('reads route and heart rate once, from the newest on', () async {
    await add('old', old);
    await add('recent', recent);
    final progress = <SummariesRead>[];
    expect(await read(onRead: progress.add), {'recent': 150, 'old': 150});
    expect(progress, [(from: recent, share: 0.5), (from: old, share: 1.0)]);
    final asked = health.routeReads;
    expect(asked, greaterThan(0));
    // Also when the app was started again.
    reader = SummaryReader(health, testStore);
    progress.clear();
    expect(await read(reads: 2, onRead: progress.add), hasLength(2));
    expect(health.routeReads, asked);
    expect(progress, isEmpty);
  });

  test('looks again after a read for what can still arrive', () async {
    await add('recent', recent, heartRate: false);
    expect(await read(), {'recent': 0});
    expect(await testStore.summaries(), isEmpty);
    health.allSamples[HealthKind.heartRate] = beats(recent);
    // Nothing new was read since.
    expect(await read(), {'recent': 0});
    expect(await read(reads: 2), {'recent': 150});
    expect(await testStore.summaries(), hasLength(1));
  });

  test('an old one without heart rate is not looked at again', () async {
    await add('old', old, heartRate: false);
    await add('recent', recent);
    expect(await read(), {'recent': 150, 'old': 0});
    final asked = health.heartRateReads;
    await read(reads: 2);
    expect(health.heartRateReads, asked);
  });

  for (final (what, route, heartRate) in [
    ('heart rate', true, false),
    ('route', false, true),
    ('route and heart rate', false, false),
  ]) {
    test('old ones are read once if none has a $what', () async {
      await add('old', old, route: route, heartRate: heartRate);
      await add('older', older, route: route, heartRate: heartRate);
      expect(await read(), hasLength(2));
      final asked = (health.routeReads, health.heartRateReads);
      // Also after more reads of Apple Health, and when the app was started again.
      final progress = <SummariesRead>[];
      await read(reads: 2, onRead: progress.add);
      reader = SummaryReader(health, testStore);
      expect(await read(onRead: progress.add), hasLength(2));
      expect((health.routeReads, health.heartRateReads), asked);
      expect(progress, isEmpty);
    });
  }

  test('the very first route and heart rate of all make old ones read once '
      'more: access could have been missing', () async {
    await add('old', old, heartRate: false, route: false);
    await add('older', older, heartRate: false, route: false);
    expect(await read(), {'old': null, 'older': null});
    health.allSamples[HealthKind.heartRate] = beats(old);
    await add('recent', recent, route: false);
    await read(reads: 2);
    // Nothing had a route, so only the heart rate counts as found.
    expect(await testStore.heartRate('old'), isNull);
    await read(reads: 3);
    expect(await testStore.heartRate('old'), isNotNull);
    health.allRoutes = [kilometers(old), kilometers(recent)];
    await read(reads: 4);
    expect(await read(reads: 5), {'recent': 150, 'old': 150, 'older': null});
    // From then on, the one that never had any is not looked at again.
    final asked = (health.routeReads, health.heartRateReads);
    await add('new', recent.add(const Duration(hours: 3)));
    await read(reads: 6);
    await read(reads: 7);
    expect(health.heartRateReads, asked.$2 + 1);
    expect(await testStore.summaries(), hasLength(4));
  });

  test('but not those whose route and heart rate are from the Mac', () async {
    await add('old', old);
    await (await testStore.database).update('activities', {
      'route': HealthStore.routeJson(kilometers(old).points),
      'heart_rate': HealthStore.heartRateJson([
        for (final beat in beats(old)) HeartRatePoint(beat.start, 140),
      ]),
    });
    expect(await read(), {'old': 140});
    await testStore.saveRoute('other', kilometers(older).points);
    await testStore.saveHeartRate('other', (points: const [], source: null));
    expect(await testStore.summaries(), hasLength(1));
  });

  test('stops, and goes on where it was', () async {
    await add('old', old);
    await add('recent', recent);
    var left = 1;
    expect(await read(goOn: () => left-- > 0), {'recent': 150});
    expect(await testStore.summaries(), hasLength(1));
    expect(await read(), hasLength(2));
  });

  test('two at once read the same only once', () async {
    await add('recent', recent);
    final gate = health.detailsGate = Completer();
    final both = [read(), read()];
    await pumpEventQueue();
    gate.complete();
    expect(await Future.wait(both), [
      {'recent': 150},
      {'recent': 150},
    ]);
    expect(health.routeReads, 1);
  });

  test('a failed read fails, and the next one works', () async {
    await add('recent', recent);
    health.routesError = Exception('no');
    await expectLater(read(), throwsException);
    health.routesError = null;
    expect(await read(), {'recent': 150});
  });

  group('a stored summary', () {
    setUp(() async {
      await add('recent', recent);
      await read();
      expect(await testStore.summaries(), hasLength(1));
    });

    test('goes with its activity', () async {
      health.allWorkouts = [];
      await add('other', old);
      expect(await testStore.activities(), hasLength(1));
      expect(await testStore.summaries(), isEmpty);
      expect(await read(), {'other': 150});
    });

    test('is made anew when the activity changed', () async {
      health.allWorkouts = [
        workout(
          'recent',
          recent.add(const Duration(minutes: 10)),
          length: const Duration(minutes: 10),
        ),
      ];
      await testStore.mergeActivities(
        DateTime(2030),
        now,
        health.allWorkouts,
        readAt: now,
      );
      expect(await testStore.summaries(), isEmpty);
      expect(await read(reads: 2), hasLength(1));
    });

    test('is made anew when route or heart rate changed', () async {
      await testStore.saveHeartRate('recent', (
        points: [
          for (final beat in beats(recent)) HeartRatePoint(beat.start, 120),
        ],
        source: null,
      ));
      expect(await testStore.summaries(), isEmpty);
      expect(await read(), {'recent': 120});
      await testStore.saveRoute('recent', const []);
      expect(await testStore.summaries(), isEmpty);
    });

    test('stays when only something else changed', () async {
      await testStore.show(now, allRead: true);
      await testStore.mergeActivities(DateTime(2030), now, [
        workout(
          'recent',
          recent,
          length: const Duration(minutes: 20),
          energyKcal: 99,
        ),
      ], readAt: now);
      expect((await testStore.activities()).single.energyKcal, 99);
      expect(await testStore.summaries(), hasLength(1));
    });
  });
}
