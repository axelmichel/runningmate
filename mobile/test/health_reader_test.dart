import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_reader.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';

import 'fake_health.dart';
import 'fake_store.dart';

void main() {
  final now = DateTime(2030, 5, 20, 15);
  late FakeHealth health;
  setUp(() => health = FakeHealth());

  /// All activities and the recent daily values, newest first, as read by a new app.
  Future<({List<Workout> activities, List<DailyValues> days})> read() async {
    testStore = memoryStore();
    await refreshDays(health, testStore, now);
    await refreshActivities(health, testStore, now);
    final days = await testStore.days(firstRecentDay(dayOf(now)));
    return (
      activities: PeriodActivities(
        Period.month(now),
        await testStore.activities(),
      ).activities,
      days: [
        for (var i = 0; i < recentDays; i++)
          if (DateTime(now.year, now.month, now.day - i) case final day)
            days[day] ?? DailyValues(day: day),
      ],
    );
  }

  /// The listed workouts with what their screen reads.
  Future<List<Workout>> readDetailed() async => [
    for (final workout in (await read()).activities)
      await readDetails(health, testStore, workout),
  ];
  Future<DailyValues> readDay(int daysAgo) async =>
      (await read()).days[daysAgo];

  group('workouts', () {
    final morning = DateTime(2030, 5, 20, 8);

    test('keep what the source says, newest first', () async {
      health.allWorkouts = [
        workout(
          'b',
          morning,
          sport: 'biking',
          duration: const Duration(minutes: 50),
          distanceMeters: 20000,
          energyKcal: 400,
          sourceName: 'Other app',
        ),
        workout('a', DateTime(2030, 5, 18, 8)),
      ];
      final workouts = (await read()).activities;
      expect(workouts.map((workout) => workout.id), ['b', 'a']);
      final first = workouts.first;
      expect(first.sport, 'biking');
      expect(first.start, morning);
      expect(first.end, DateTime(2030, 5, 20, 9));
      expect(first.duration, const Duration(minutes: 50));
      expect(first.distanceMeters, 20000);
      expect(first.energyKcal, 400);
      expect(first.sourceId, watch);
      expect(first.sourceName, 'Other app');
      expect(first.hasRoute, isFalse);
      expect(first.hasHeartRate, isFalse);
      expect((health.routeReads, health.heartRateReads), (0, 0));
    });

    test('keep what the source says when their details are read', () async {
      health.allWorkouts = [
        workout(
          'a',
          morning,
          sport: 'biking',
          duration: const Duration(minutes: 50),
          distanceMeters: 20000,
          energyKcal: 400,
        ),
      ];
      final found = (await readDetailed()).single;
      expect((found.id, found.sport), ('a', 'biking'));
      expect((found.start, found.end), (morning, DateTime(2030, 5, 20, 9)));
      expect(found.duration, const Duration(minutes: 50));
      expect((found.distanceMeters, found.energyKcal), (20000, 400));
      expect((found.sourceId, found.sourceName), (watch, 'Watch'));
    });

    test(
      'get the route of the same source they overlap, all parts oldest first',
      () async {
        health.allWorkouts = [
          workout('b', morning),
          workout('a', DateTime(2030, 5, 18, 8)),
        ];
        health.allRoutes = [
          route(
            DateTime(2030, 5, 20, 8, 30),
            const Duration(minutes: 30),
            latitude: 2,
          ),
          // Began before the workout.
          route(
            DateTime(2030, 5, 20, 7, 58),
            const Duration(minutes: 30),
            latitude: 1,
          ),
          route(
            morning,
            const Duration(hours: 1),
            sourceId: other,
            latitude: 9,
          ),
          route(
            DateTime(2030, 5, 19, 8),
            const Duration(hours: 1),
            latitude: 9,
          ),
        ];
        final workouts = (await readDetailed());
        expect(workouts.first.route.map((point) => point.latitude), [
          1,
          1,
          2,
          2,
        ]);
        expect(workouts.last.hasRoute, isFalse);
      },
    );

    test('take one of several recordings of the same time', () async {
      for (final (distance, latitude) in [(150, 1.0), (60, 2.0)]) {
        health.allWorkouts = [workout('a', morning, distanceMeters: distance)];
        health.allRoutes = [
          // About 111 m.
          route(morning, const Duration(hours: 1), latitude: 1),
          // About 55 m.
          HealthRoute(
            start: morning,
            end: morning.add(const Duration(minutes: 50)),
            sourceId: watch,
            sourceName: watch,
            points: [
              for (final (minute, longitude) in [(0, 0.0), (50, 0.0005)])
                RoutePoint(
                  time: morning.add(Duration(minutes: minute)),
                  latitude: 2,
                  longitude: longitude,
                ),
            ],
          ),
        ];
        final found = (await readDetailed()).single;
        expect(found.route.map((point) => point.latitude), [
          latitude,
          latitude,
        ], reason: '$distance m');
      }
    });

    test('get a route that began before it, also after an older one', () async {
      health.allWorkouts = [
        workout('a', morning),
        workout('b', DateTime(2030, 5, 18, 8)),
      ];
      health.allRoutes = [
        route(DateTime(2030, 5, 20, 7, 50), const Duration(minutes: 70)),
      ];
      final workouts = await readDetailed();
      expect(workouts.map((workout) => workout.hasRoute), [true, false]);
    });

    test(
      'leave a route to the next one, also if that starts after them',
      () async {
        health.allWorkouts = [
          workout('a', morning),
          workout('b', DateTime(2030, 5, 20, 9, 2)),
        ];
        health.allRoutes = [
          route(DateTime(2030, 5, 20, 8, 58), const Duration(hours: 1)),
        ];
        final workouts = await readDetailed();
        // Newest first: b has the route.
        expect(workouts.map((workout) => workout.hasRoute), [true, false]);
      },
    );

    test('leave a route to the one before that it overlaps more', () async {
      health.allWorkouts = [
        workout('b', DateTime(2030, 5, 20, 9)),
        workout('a', morning),
      ];
      health.allRoutes = [
        route(DateTime(2030, 5, 20, 8, 56), const Duration(minutes: 6)),
      ];
      final workouts = await readDetailed();
      expect(workouts.map((workout) => workout.hasRoute), [false, true]);
    });

    test('a route goes to the workout it overlaps most', () async {
      health.allWorkouts = [
        workout('b', DateTime(2030, 5, 20, 9)),
        workout('a', morning),
      ];
      for (final (start, hasRoute) in [
        (DateTime(2030, 5, 20, 8, 55), [true, false]),
        (DateTime(2030, 5, 20, 8, 5), [false, true]),
      ]) {
        health.allRoutes = [route(start, const Duration(hours: 1))];
        final workouts = (await readDetailed());
        expect(workouts.map((workout) => workout.hasRoute), hasRoute);
      }
    });

    test('use their own heart rate, oldest first, rather than that of another source', () async {
      health.allWorkouts = [workout('a', morning)];
      health.allSamples[HealthKind.heartRate] = [
        // Every two minutes, against every minute.
        for (var minute = 58; minute >= 0; minute -= 2)
          sample(DateTime(2030, 5, 20, 8, minute), 100.0 + minute),
        for (var minute = 0; minute < 60; minute++)
          sample(DateTime(2030, 5, 20, 8, minute), 99, sourceId: other),
        sample(DateTime(2030, 5, 20, 10), 70),
      ];
      final read0 = (await readDetailed()).single;
      expect(read0.heartRate.map((point) => point.bpm), [
        for (var minute = 0; minute < 60; minute += 2) 100 + minute,
      ]);
      expect(read0.heartRateSource, isNull);
    });

    test(
      'without own heart rate use the source that measured most and name it',
      () async {
        health.allWorkouts = [workout('a', morning, sourceId: other)];
        health.allSamples[HealthKind.heartRate] = [
          sample(
            DateTime(2030, 5, 20, 8, 1),
            80,
            sourceId: phone,
            sourceName: 'Phone',
          ),
          sample(DateTime(2030, 5, 20, 8, 10), 120),
          sample(DateTime(2030, 5, 20, 8, 20), 130),
        ];
        final read0 = (await readDetailed()).single;
        expect(read0.heartRate.map((point) => point.bpm), [120, 130]);
        expect(read0.heartRateSource, 'Watch');
      },
    );
  });

  test('a single own value, such as the average, does not replace a measured heart rate', () async {
    final morning = DateTime(2030, 5, 20, 8);
    health.allWorkouts = [workout('a', morning, sourceId: other)];
    final average = sample(morning, 125, sourceId: other);
    final measured = [
      sample(DateTime(2030, 5, 20, 8, 10), 120),
      sample(DateTime(2030, 5, 20, 8, 20), 130),
    ];
    health.allSamples[HealthKind.heartRate] = [average, ...measured];
    var found = (await readDetailed()).single;
    expect(found.heartRate.map((point) => point.bpm), [120, 130]);
    expect(found.heartRateSource, 'Watch');

    // It is still better than a single value of another source.
    health.allSamples[HealthKind.heartRate] = [measured.first, average];
    found = (await readDetailed()).single;
    expect(found.heartRate.single.bpm, 125);
    expect(found.heartRateSource, isNull);
  });

  test('few own values do not replace a measured heart rate', () async {
    final morning = DateTime(2030, 5, 20, 8);
    for (final (length, own) in [
      // Minimum and maximum; also with the average, in a workout of any length.
      (const Duration(hours: 1), 2),
      (const Duration(minutes: 5), 3),
      // More than a summary, but all at the start.
      (const Duration(hours: 1), 29),
    ]) {
      health.allWorkouts = [
        workout('a', morning, duration: length, sourceId: other),
      ];
      health.allSamples[HealthKind.heartRate] = [
        for (var i = 0; i < own; i++)
          sample(morning.add(Duration(seconds: i)), 180, sourceId: other),
        for (var i = 0; i < 40; i++)
          sample(morning.add(Duration(seconds: 5 * i)), 120),
      ];
      final found = (await readDetailed()).single;
      expect(found.heartRate.map((point) => point.bpm), List.filled(40, 120));
      expect(found.heartRateSource, 'Watch');
    }
  });

  group('the heart rate comes from a source that covers the workout:', () {
    final morning = DateTime(2030, 5, 20, 8);
    List<HealthSample> every(
      Duration interval,
      int count, {
      String sourceId = watch,
    }) => [
      for (var i = 0; i < count; i++)
        sample(
          morning.add(interval * i),
          100,
          sourceId: sourceId,
          sourceName: sourceId,
        ),
    ];

    /// The source chosen for a workout of [other], whatever the order of the entries.
    Future<String> chosen(
      List<HealthSample> a,
      List<HealthSample> b, {
      Duration length = const Duration(hours: 1),
    }) async {
      final found = <String>{};
      for (final samples in [
        [...a, ...b],
        [...b, ...a],
      ]) {
        health.allWorkouts = [
          workout('a', morning, length: length, sourceId: other),
        ];
        health.allSamples[HealthKind.heartRate] = samples;
        final read0 = (await readDetailed()).single;
        found.add(read0.heartRateSource ?? other);
      }
      return found.single;
    }

    test('more values of just the start do not count', () async {
      expect(
        await chosen(
          every(const Duration(minutes: 3), 20, sourceId: other),
          every(const Duration(seconds: 5), 21),
        ),
        other,
      );
      expect(
        await chosen(
          every(const Duration(seconds: 10), 30, sourceId: other),
          every(const Duration(minutes: 2), 30),
        ),
        watch,
      );
    });

    test('its own needs three quarters of what another covers', () async {
      for (final (count, source) in [(23, other), (22, watch)]) {
        expect(
          await chosen(
            every(const Duration(minutes: 2), count, sourceId: other),
            every(const Duration(minutes: 1), 60),
          ),
          source,
        );
      }
    });

    test(
      'its own summary does not count, even across a short workout',
      () async {
        expect(
          await chosen(
            every(const Duration(minutes: 2), 3, sourceId: other),
            every(const Duration(seconds: 5), 60),
            length: const Duration(minutes: 5),
          ),
          watch,
        );
      },
    );

    test(
      'of two others with as many values, the one that covers more',
      () async {
        // The phone covers 25 stretches, the watch 30.
        expect(
          await chosen(
            every(const Duration(seconds: 100), 30, sourceId: phone),
            every(const Duration(minutes: 2), 30),
          ),
          watch,
        );
      },
    );

    test('its own summary is preferred to an equal one', () async {
      health.allWorkouts = [workout('a', morning)];
      health.allSamples[HealthKind.heartRate] = [
        ...every(const Duration(minutes: 2), 3, sourceId: other),
        ...every(const Duration(minutes: 2), 3),
      ];
      final read0 = (await readDetailed()).single;
      expect(read0.hasHeartRate, isTrue);
      expect(read0.heartRateSource, isNull);
    });

    test('of two equal others, always the same one', () async {
      expect(
        await chosen(
          every(const Duration(minutes: 2), 30, sourceId: phone),
          every(const Duration(minutes: 2), 30),
        ),
        phone,
      );
    });
  });

  group('daily values', () {
    test('cover the last 14 days, newest first, also without values', () async {
      final days = (await read()).days;
      expect(days.map((day) => day.day), [
        for (var i = 0; i < 14; i++) DateTime(2030, 5, 20 - i),
      ]);
      expect(days.every((day) => day.isEmpty), isTrue);
    });

    test('take the latest resting heart rate, weight and VO2max and the mean HRV of a day', () async {
      final early = DateTime(2030, 5, 19, 6);
      final late = DateTime(2030, 5, 19, 20);
      health.allSamples = {
        HealthKind.restingHeartRate: [sample(late, 51), sample(early, 50)],
        HealthKind.weight: [sample(early, 70), sample(late, 71)],
        HealthKind.vo2max: [sample(late, 45.5), sample(early, 45)],
        HealthKind.hrv: [sample(early, 40), sample(late, 60)],
      };
      final day = await readDay(1);
      expect(day.restingHeartRate, 51);
      expect(day.weightKg, 71);
      expect(day.vo2max, 45.5);
      expect(day.hrvMs, 50);
      expect(day.isEmpty, isFalse);
      expect((await readDay(0)).isEmpty, isTrue);
    });

    test('include the start of the first day', () async {
      health.allSamples[HealthKind.weight] = [
        sample(DateTime(2030, 5, 7), 70),
        sample(DateTime(2030, 5, 6, 23), 90),
      ];
      expect((await readDay(13)).weightKg, 70);
    });

    test(
      'count steps from midnight to midnight, today until now; 0 is no value',
      () async {
        health.stepsFrom = {
          DateTime(2030, 5, 20): 1234,
          DateTime(2030, 5, 7): 99,
        };
        final days = (await read()).days;
        expect(days.first.steps, 1234);
        expect(days[1].steps, isNull);
        expect(days.last.steps, 99);
        expect(health.stepRanges.last, (DateTime(2030, 5, 20), now));
        expect(health.stepRanges[12], (
          DateTime(2030, 5, 19),
          DateTime(2030, 5, 20),
        ));
      },
    );

    test(
      'count sleep for the day of waking up, overlapping periods once',
      () async {
        health.sleep = [
          entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 4)),
          entry(
            DateTime(2030, 5, 19, 23, 30),
            length: const Duration(hours: 1),
          ),
          entry(DateTime(2030, 5, 20, 2), length: const Duration(hours: 2)),
          // Follows without a gap.
          entry(DateTime(2030, 5, 20, 4), length: const Duration(hours: 1)),
          // After lying awake.
          entry(DateTime(2030, 5, 20, 6), length: const Duration(minutes: 30)),
        ];
        expect((await readDay(0)).sleep, const Duration(hours: 6, minutes: 30));
        expect((await readDay(1)).sleep, isNull);
      },
    );

    test('take the sleep of a day from the source with most detail', () async {
      final wholeNight = entry(
        DateTime(2030, 5, 19, 23),
        length: const Duration(hours: 8),
        sourceId: phone,
      );
      final stages = [
        entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 3)),
        entry(DateTime(2030, 5, 20, 3), length: const Duration(hours: 3)),
      ];
      final onlyPhone = entry(
        DateTime(2030, 5, 18, 23),
        length: const Duration(hours: 7),
        sourceId: phone,
      );
      for (final sleep in [
        [onlyPhone, wholeNight, ...stages],
        [...stages, onlyPhone, wholeNight],
      ]) {
        health.sleep = sleep;
        expect((await readDay(0)).sleep, const Duration(hours: 6));
        expect((await readDay(1)).sleep, const Duration(hours: 7));
      }
    });

    test('the detail of a source is its number of entries', () async {
      health.sleep = [
        for (final hour in [0, 3, 6])
          entry(
            DateTime(2030, 5, 20, hour),
            length: const Duration(hours: 2),
            sourceId: phone,
          ),
        // Without gaps in between.
        for (final hour in [1, 2, 3, 4, 5])
          entry(DateTime(2030, 5, 20, hour), length: const Duration(hours: 1)),
      ];
      expect((await readDay(0)).sleep, const Duration(hours: 5));
    });

    test(
      'a detailed nap does not replace the night of another source',
      () async {
        final night = entry(
          DateTime(2030, 5, 19, 23),
          length: const Duration(hours: 8),
          sourceId: phone,
        );
        final nap = [
          for (final minute in [0, 15, 30])
            entry(
              DateTime(2030, 5, 20, 14, minute),
              length: const Duration(minutes: 10),
            ),
        ];
        for (final sleep in [
          [night, ...nap],
          [...nap, night],
        ]) {
          health.sleep = sleep;
          expect((await readDay(0)).sleep, const Duration(hours: 8));
        }
      },
    );

    test(
      'a detailed source needs three quarters of the sleep of another',
      () async {
        for (final (second, slept) in [
          (const Duration(hours: 3), const Duration(hours: 6)),
          // Stopped before the night was over.
          (const Duration(hours: 2, minutes: 59), const Duration(hours: 8)),
          (const Duration(hours: 1), const Duration(hours: 8)),
        ]) {
          health.sleep = [
            entry(
              DateTime(2030, 5, 19, 23),
              length: const Duration(hours: 8),
              sourceId: phone,
            ),
            entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 3)),
            entry(DateTime(2030, 5, 20, 3), length: second),
          ];
          expect((await readDay(0)).sleep, slept);
        }
      },
    );

    test(
      'of two sources with the same detail, take the longer sleep',
      () async {
        final long = entry(
          DateTime(2030, 5, 19, 23),
          length: const Duration(hours: 8),
          sourceId: phone,
        );
        final short = entry(
          DateTime(2030, 5, 19, 23),
          length: const Duration(hours: 7),
        );
        for (final sleep in [
          [long, short],
          [short, long],
        ]) {
          health.sleep = sleep;
          expect((await readDay(0)).sleep, const Duration(hours: 8));
        }
      },
    );

    test('count a nap into the evening for its own day', () async {
      health.sleep = [
        entry(
          DateTime(2030, 5, 19, 17),
          length: const Duration(hours: 1, minutes: 15),
        ),
        entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 7)),
      ];
      expect((await readDay(1)).sleep, const Duration(hours: 1, minutes: 15));
      expect((await readDay(0)).sleep, const Duration(hours: 7));
    });

    test('count sleep that begins in the evening for the next day', () async {
      health.sleep = [
        entry(DateTime(2030, 5, 18, 21), length: const Duration(hours: 2)),
      ];
      expect((await readDay(1)).sleep, const Duration(hours: 2));
      expect((await readDay(2)).sleep, isNull);
    });

    test('include the night before the first day', () async {
      health.sleep = [
        entry(DateTime(2030, 5, 6, 23), length: const Duration(hours: 7)),
      ];
      expect((await readDay(13)).sleep, const Duration(hours: 7));
    });
  });
}
