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

    test('are read for the last 14 days at first, then from a week before the last one', () async {
      health.stepsFrom = {day(20): 100, day(12): 5000};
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
        for (var date = 13; date < 22; date++) (day(date), day(date + 1)),
        (day(22), now),
      ]);
      expect(
        health.sampleRanges,
        containsAll([
          (HealthKind.weight, day(3), now),
          (HealthKind.sleep, DateTime(2030, 5, 12, 12), now),
          // Never found any, so all of these days are looked through.
          (HealthKind.hrv, day(9), now),
        ]),
      );
      final days = await testStore.days(day(1));
      expect(
        [
          for (final date in [12, 20, 21, 22]) days[day(date)]!.steps,
        ],
        [5000, 9000, 8000, 50],
      );
      expect(days[day(20)]!.sleep, const Duration(hours: 7));
      expect(days[day(10)]!.weightKg, 70);
    });

    test('have no gap after a long time, however seldom a kind is', () async {
      health.stepsFrom = {day(20): 100};
      health.allSamples = {
        HealthKind.weight: [sample(day(10), 70)],
      };
      await refresh();
      now = DateTime(2030, 7, 20, 9);
      await refresh();
      expect(health.stepRanges.first.$1, day(13));
      expect(health.sampleRanges, contains((HealthKind.weight, day(3), now)));
    });

    group('without new steps for years', () {
      setUp(() async {
        health.stepsFrom = {day(18): 300, day(20): 100};
        await refresh();
        now = DateTime(2032, 5, 20, 9);
      });

      test('do not ask for each day since', () async {
        for (var i = 0; i < 2; i++) {
          await refresh();
          expect(health.stepRanges.length, lessThan(40));
        }
        final days = await testStore.days();
        expect((days[day(18)]!.steps, days[day(20)]!.steps), (300, 100));
      });

      test('ask once if they may no longer be read', () async {
        health.stepsFrom = {};
        await refresh();
        expect(health.stepRanges, [(day(13), now)]);
        expect((await testStore.days())[day(20)]!.steps, 100);
      });

      test('miss none when there are some again', () async {
        final again = {
          DateTime(2031, 2, 3): 700,
          DateTime(2031, 12, 31, 23, 59): 60,
          DateTime(2032, 5, 20, 8): 50,
        };
        health.stepsFrom.addAll(again);
        await refresh();
        final days = await testStore.days();
        expect(
          {for (final day in days.values) day.day: day.steps},
          {
            day(18): 300,
            day(20): 100,
            DateTime(2031, 2, 3): 700,
            DateTime(2031, 12, 31): 60,
            DateTime(2032, 5, 20): 50,
          },
        );
      });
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
          day(12).add(const Duration(hours: 9)),
          length: const Duration(hours: 5),
        ),
        entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 7)),
      ];
      await refresh();
      // On the day before those that are read again, of which only the afternoon is read.
      health.sleep.addAll([
        entry(DateTime(2030, 5, 12, 15), length: const Duration(hours: 1)),
        entry(DateTime(2030, 5, 20, 19), length: const Duration(hours: 1)),
      ]);
      now = DateTime(2030, 5, 20, 21);
      await refresh();
      final days = await testStore.days(day(1));
      expect(days[day(12)]!.sleep, const Duration(hours: 5));
      expect(days[day(20)]!.sleep, const Duration(hours: 7));
      expect(days, isNot(contains(day(21))));
    });

    test('that arrive up to a week late are not missed', () async {
      health.stepsFrom = {day(20): 100, day(14): 3000};
      await refresh();
      health.stepsFrom = {
        day(20): 100,
        // Each before what was already there.
        day(14): 3000,
        day(14).add(const Duration(hours: 20)): 900,
      };
      now = DateTime(2030, 5, 21, 9);
      await refresh();
      expect((await testStore.days(day(1)))[day(14)]!.steps, 3900);
    });

    group('of earlier days', () {
      Future<List<(DateTime, DateTime)>> readAllDays({
        Set<HealthKind> except = const {},
      }) async {
        final read = <(DateTime, DateTime)>[];
        while (true) {
          final next = await readEarlierDays(
            health,
            testStore,
            await testStore.daysReadSoFar(),
            except: except,
          );
          if (next == null) break;
          read.add((next.from, next.to));
        }
        return read;
      }

      test('are read quarter by quarter, once', () async {
        health.stepsFrom = {
          day(20): 100,
          DateTime(2030, 4, 2, 9): 700,
          DateTime(2029, 12, 31, 23, 59): 60,
        };
        health.sleep = [
          entry(DateTime(2029, 12, 31, 23), length: const Duration(hours: 7)),
        ];
        await refresh();
        health.stepRanges.clear();
        final read = await readAllDays();
        // Each day only in the three quarters that have steps.
        expect(health.stepRanges.length, lessThan(300));
        expect(read.take(3), [
          (DateTime(2030, 4), day(7)),
          (DateTime(2030), DateTime(2030, 4)),
          (DateTime(2029, 10), DateTime(2030)),
        ]);
        expect(read.last, (DateTime(2014, 9), DateTime(2014, 10)));
        final days = await testStore.days();
        expect(days[DateTime(2030, 4, 2)]!.steps, 700);
        expect(days[DateTime(2029, 12, 31)]!.steps, 60);
        // The night across the turn of the year.
        expect(days[DateTime(2030)]!.sleep, const Duration(hours: 7));
        expect(days[DateTime(2029, 12, 31)]!.sleep, isNull);
        await refresh();
        expect(await readAllDays(), isEmpty);
      });

      test('are read again for a kind that is allowed only later', () async {
        health.stepsFrom = {day(20): 100};
        await refresh();
        await readAllDays();
        final weight = [sample(day(20), 70), sample(DateTime(2028, 3, 4), 75)];
        health.allSamples = {HealthKind.weight: weight};
        await refresh();
        await readAllDays();
        expect(
          {for (final (kind, _, _) in health.sampleRanges.skip(5)) kind},
          {HealthKind.weight},
        );
        expect((await testStore.days())[DateTime(2028, 3, 4)]!.weightKg, 75);
      });

      test('wait for a kind that may no longer be read', () async {
        health.allSamples = {
          HealthKind.weight: [
            sample(day(20), 70),
            sample(DateTime(2028, 3, 4), 75),
          ],
        };
        await refresh();
        final weight = health.allSamples;
        health.allSamples = {};
        expect(await refreshDays(health, testStore, now), {HealthKind.weight});
        await readAllDays(except: {HealthKind.weight});
        health.allSamples = weight;
        expect(await refreshDays(health, testStore, now), isEmpty);
        await readAllDays();
        expect((await testStore.days())[DateTime(2028, 3, 4)]!.weightKg, 75);
      });

      test('are read in every time zone once they are in one', () async {
        await inTimeZone('Europe/Berlin', () async {
          await refresh();
          await readAllDays();
        });
        await inTimeZone('Asia/Tokyo', () async {
          expect(await readAllDays(), isEmpty);
        });
      });
    });

    test('of a day with a clock change are read once each', () async {
      await inTimeZone('Europe/Berlin', () async {
        now = DateTime(2030, 4, 2, 9);
        await refresh();
        // Only until today: earlier quarters without steps are asked for as a whole.
        expect(health.stepRanges, hasLength(14));
        expect(
          health.stepRanges,
          contains((DateTime(2030, 3, 31), DateTime(2030, 4))),
        );
      });
    });
  });
}
