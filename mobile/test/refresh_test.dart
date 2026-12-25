import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_reader.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';

import 'fake_health.dart';
import 'fake_store.dart';
import 'time_zone.dart';

/// What is read from Apple Health and what is stored of it.
void main() {
  late FakeHealth health;
  late DateTime now;
  setUp(() {
    health = FakeHealth();
    now = DateTime(2030, 5, 20, 15);
  });

  Future<DateTime?> refresh() async {
    health.workoutRanges.clear();
    health.stepRanges.clear();
    health.sampleRanges.clear();
    await refreshDays(health, testStore, now);
    return refreshActivities(health, testStore, now);
  }

  Future<void> readAll() async {
    await refresh();
    while (await readEarlier(health, testStore) != null) {}
  }

  Future<Set<String>> stored() async => {
    for (final activity in await testStore.activities()) activity.id,
  };

  group('the first read', () {
    test('goes back month by month to 2014 and then reads the rest', () async {
      health.allWorkouts = [
        workout('now', DateTime(2030, 5, 19)),
        workout('march', DateTime(2030, 3, 31, 23, 59)),
        workout('old', DateTime(2009, 6, 1)),
      ];
      await refresh();
      expect(health.workoutRanges, [
        (DateTime(2030, 4, 20), now.add(const Duration(days: 1))),
      ]);
      expect(await stored(), {'now'});
      expect(await readEarlier(health, testStore), (
        from: DateTime(2030, 4),
        to: DateTime(2030, 4, 20),
      ));
      await readEarlier(health, testStore);
      expect(health.workoutRanges.last, (DateTime(2030, 3), DateTime(2030, 4)));
      expect(await stored(), {'now', 'march'});
      while (await readEarlier(health, testStore) != null) {}
      final [..., september, rest] = health.workoutRanges;
      expect(september, (DateTime(2014, 9), DateTime(2014, 10)));
      expect(rest.$1.isAtSameMomentAs(DateTime.utc(1970)), isTrue);
      expect(rest.$2, DateTime(2014, 9));
      expect(await stored(), {'now', 'march', 'old'});
      expect(allRead(await testStore.readSoFar()), isTrue);
    });

    test('goes on where it ended', () async {
      health.allWorkouts = [workout('now', DateTime(2030, 5, 19))];
      await refresh();
      await readEarlier(health, testStore);
      health.historyError = const HealthLocked();
      await expectLater(
        readEarlier(health, testStore),
        throwsA(isA<HealthLocked>()),
      );
      health.historyError = null;
      now = now.add(const Duration(days: 2));
      await refresh();
      expect((await readEarlier(health, testStore))!.from, DateTime(2030, 3));
    });

    test('is not repeated if there is nothing', () async {
      await readAll();
      for (var i = 0; i < 2; i++) {
        now = now.add(const Duration(days: 1));
        await readAll();
        expect(health.workoutRanges, [
          (DateTime(2030, 4, 20), now.add(const Duration(days: 1))),
        ]);
        expect(allRead(await testStore.readSoFar()), isTrue);
      }
    });

    test('goes on where it ended, also if nothing was found yet', () async {
      await refresh();
      await readEarlier(health, testStore);
      await refresh();
      expect((await readEarlier(health, testStore))!.from, DateTime(2030, 3));
    });

    test('is made up for once when the first activity appears', () async {
      // As without access.
      await readAll();
      health.allWorkouts = [
        workout('old', DateTime(2029, 6, 1)),
        workout('new', DateTime(2030, 8, 1)),
      ];
      now = DateTime(2030, 9, 1, 9);
      await readAll();
      expect(await stored(), {'old', 'new'});
      now = DateTime(2030, 9, 2, 9);
      await readAll();
      expect(health.workoutRanges, hasLength(1));
    });

    test('without anything recent is followed up from its day on', () async {
      health.allWorkouts = [workout('old', DateTime(2029, 6, 1))];
      await readAll();
      now = DateTime(2030, 9, 1, 9);
      await refresh();
      expect(health.workoutRanges.single.$1, DateTime(2030, 4, 20));
    });

    test('says how much of it is done', () {
      expect(shareRead(now, now), 0);
      expect(shareRead(DateTime(2014, 9), now), closeTo(1, 0.01));
      expect(shareRead(DateTime(2014, 9), now), lessThan(1));
      expect(shareRead(DateTime.utc(1970), now), 1);
      expect(
        shareRead(DateTime(2014, 9), DateTime(2010)),
        inInclusiveRange(0, 1),
      );
    });

    test('is done in every time zone once it is in one', () async {
      health.allWorkouts = [workout('now', DateTime(2030, 5, 19))];
      await inTimeZone('Asia/Tokyo', readAll);
      await inTimeZone('America/New_York', () async {
        expect(allRead(await testStore.readSoFar()), isTrue);
      });
    });
  });

  group('activities', () {
    setUp(() async {
      health.allWorkouts = [
        workout('a', DateTime(2030, 5, 18, 8), distanceMeters: 5000),
        workout('edge', DateTime(2030, 5, 4)),
        workout('before', DateTime(2030, 5, 3, 23, 59)),
      ];
      await readAll();
    });

    test('are read from 30 days before the last read', () async {
      now = DateTime(2030, 6, 3, 9);
      await refresh();
      expect(health.workoutRanges, [
        (DateTime(2030, 4, 20), DateTime(2030, 6, 4, 9)),
      ]);
      await refresh();
      expect(health.workoutRanges.single.$1, DateTime(2030, 5, 4));
    });

    test('are added, replaced and removed there, and only there', () async {
      now = DateTime(2030, 6, 3, 9);
      await refresh();
      health.allWorkouts = [
        workout(
          'a',
          DateTime(2030, 5, 18, 8),
          sport: 'yoga',
          distanceMeters: 6000,
          energyKcal: 5,
        ),
        // Arrived late.
        workout('late', DateTime(2030, 5, 10), sport: 'running_treadmill'),
      ];
      await refresh();
      expect(await stored(), {'a', 'late', 'before'});
      final activities = await testStore.activities();
      final a = activities.singleWhere((activity) => activity.id == 'a');
      expect((a.sport, a.distanceMeters, a.energyKcal), ('yoga', 6000, 5));
    });

    test('stay when Apple Health has nothing, and are caught up on', () async {
      final all = health.allWorkouts;
      health.allWorkouts = [];
      now = DateTime(2030, 8, 1, 9);
      expect(await refresh(), isNull);
      expect(await stored(), {'a', 'edge', 'before'});
      // Access is back much later: what came meanwhile is not missed.
      now = DateTime(2030, 9, 1, 9);
      health.allWorkouts = [...all, workout('may', DateTime(2030, 5, 25))];
      await refresh();
      expect(await stored(), contains('may'));
      expect((await testStore.readSoFar()).readAt, now);
    });

    test('are read up to the last read if the clock was turned back', () async {
      now = DateTime(2030, 3, 1, 9);
      await refresh();
      expect(health.workoutRanges.single.$1, DateTime(2030, 1, 30));
    });

    test('keep what the source says', () async {
      final original = Workout(
        id: 'x',
        sport: 'biking',
        start: DateTime(2030, 5, 19, 8),
        end: DateTime(2030, 5, 19, 10),
        duration: const Duration(milliseconds: 3000500),
        sourceId: other,
        sourceName: "Ride's app",
      );
      health.allWorkouts = [original];
      await refresh();
      final [read] = await testStore.activities(
        DateTime(2030, 5, 19),
        DateTime(2030, 5, 20),
      );
      expect(
        (read.id, read.sport, read.start, read.end, read.duration),
        ('x', 'biking', original.start, original.end, original.duration),
      );
      expect((read.sourceId, read.sourceName), (other, "Ride's app"));
      expect((read.distanceMeters, read.energyKcal), (null, null));
    });
  });

  group('route and heart rate', () {
    final start = DateTime(2030, 5, 20, 8);
    final run = workout('a', start);

    test(
      'are kept as they were read, also when the activity is read again',
      () async {
        health.allWorkouts = [run];
        final points = [
          RoutePoint(
            time: start,
            latitude: 1.23456789012345,
            longitude: -2,
            altitude: 12.5,
          ),
          RoutePoint(
            time: start.add(const Duration(milliseconds: 1500)),
            latitude: 1,
            longitude: 2,
          ),
        ];
        health.allRoutes = [
          HealthRoute(
            start: start,
            end: start.add(const Duration(hours: 1)),
            sourceId: watch,
            sourceName: 'Watch',
            points: points,
          ),
        ];
        health.allSamples[HealthKind.heartRate] = [
          sample(start, 120.5, sourceId: other, sourceName: 'Strap'),
        ];
        await refresh();
        await readDetails(health, testStore, run);
        await refresh();
        health.allRoutes = [];
        health.allSamples = {};
        final read = await readDetails(health, testStore, run);
        expect(
          [
            for (final point in read.route)
              (point.time, point.latitude, point.longitude, point.altitude),
          ],
          [
            for (final point in points)
              (point.time, point.latitude, point.longitude, point.altitude),
          ],
        );
        expect(
          (read.heartRate.single.time, read.heartRate.single.bpm),
          (start, 120.5),
        );
        expect(read.heartRateSource, 'Strap');
        expect((health.routeReads, health.heartRateReads), (1, 1));
      },
    );

    test('are looked for again as long as there is none', () async {
      health.allWorkouts = [run];
      await refresh();
      expect((await readDetails(health, testStore, run)).hasRoute, isFalse);
      health.allRoutes = [route(start, const Duration(hours: 1))];
      health.allSamples[HealthKind.heartRate] = [sample(start, 120)];
      final read = await readDetails(health, testStore, run);
      expect((read.hasRoute, read.hasHeartRate), (true, true));
    });

    test('go with their activity', () async {
      health.allWorkouts = [run, workout('b', DateTime(2030, 5, 19))];
      health.allRoutes = [route(start, const Duration(hours: 1))];
      await refresh();
      await readRoute(health, testStore, run);
      health.allWorkouts.removeAt(0);
      await refresh();
      await testStore.saveRoute('a', const []);
      expect(await testStore.route('a'), isNull);
    });
  });

  group('daily values', () {
    DateTime day(int day) => DateTime(2030, 5, day);

    test(
      'are read for the days shown at first, then from the last one',
      () async {
        health.stepsFrom = {day(20): 100, day(19): 5000};
        health.allSamples = {
          HealthKind.weight: [sample(day(10), 70)],
        };
        health.sleep = [
          entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 7)),
        ];
        await refresh();
        expect(health.stepRanges.first.$1, day(7));
        expect(health.sampleRanges, contains((HealthKind.weight, day(7), now)));

        now = DateTime(2030, 5, 22, 9);
        health.stepsFrom = {day(20): 9000, day(21): 8000, day(22): 50};
        await refresh();
        expect(health.stepRanges, [
          (day(20), day(21)),
          (day(21), day(22)),
          (day(22), now),
        ]);
        expect(
          health.sampleRanges,
          containsAll([
            (HealthKind.weight, day(10), now),
            (HealthKind.sleep, DateTime(2030, 5, 19, 12), now),
            // Never found any, so all days shown are looked through.
            (HealthKind.hrv, day(9), now),
          ]),
        );
        final days = await testStore.days(day(1));
        expect(
          [
            for (final date in [19, 20, 21, 22]) days[day(date)]!.steps,
          ],
          [5000, 9000, 8000, 50],
        );
        expect(days[day(20)]!.sleep, const Duration(hours: 7));
        expect(days[day(10)]!.weightKg, 70);
      },
    );

    test('have no gap after a long time, however seldom a kind is', () async {
      health.stepsFrom = {day(20): 100};
      health.allSamples = {
        HealthKind.weight: [sample(day(10), 70)],
      };
      await refresh();
      now = DateTime(2030, 7, 20, 9);
      await refresh();
      expect(health.stepRanges.first.$1, day(20));
      expect(health.sampleRanges, contains((HealthKind.weight, day(20), now)));
    });

    test('are read for today if the clock was turned back', () async {
      health.stepsFrom = {day(20): 100, day(18): 700};
      await refresh();
      now = DateTime(2030, 5, 18, 9);
      health.stepsFrom = {day(18): 800};
      await refresh();
      expect((await testStore.days(day(1)))[day(18)]!.steps, 800);
    });

    test('that are gone are taken away, unless nothing is there', () async {
      health.allSamples = {
        HealthKind.weight: [sample(day(20), 700)],
        HealthKind.hrv: [sample(day(20), 50)],
      };
      await refresh();
      now = DateTime(2030, 5, 21, 9);
      health.allSamples = {
        HealthKind.weight: [sample(day(21), 70)],
      };
      await refresh();
      final days = await testStore.days(day(1));
      expect((days[day(20)]!.weightKg, days[day(21)]!.weightKg), (null, 70));
      expect(days[day(20)]!.hrvMs, 50);
    });

    test('do not count a nap of the day before or the coming night', () async {
      health.sleep = [
        entry(
          day(19).add(const Duration(hours: 9)),
          length: const Duration(hours: 5),
        ),
        entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 7)),
      ];
      await refresh();
      // The nap began before the noon from which sleep is read again.
      health.sleep.addAll([
        entry(DateTime(2030, 5, 19, 15), length: const Duration(hours: 1)),
        entry(DateTime(2030, 5, 20, 19), length: const Duration(hours: 1)),
      ]);
      now = DateTime(2030, 5, 20, 21);
      await refresh();
      final days = await testStore.days(day(1));
      expect(days[day(19)]!.sleep, const Duration(hours: 5));
      expect(days[day(20)]!.sleep, const Duration(hours: 7));
      expect(days, isNot(contains(day(21))));
    });

    test('of a day with a clock change are read once each', () async {
      await inTimeZone('Europe/Berlin', () async {
        now = DateTime(2030, 4, 2, 9);
        await refresh();
        expect(health.stepRanges, hasLength(14));
        expect(
          health.stepRanges,
          contains((DateTime(2030, 3, 31), DateTime(2030, 4))),
        );
      });
    });
  });
}
