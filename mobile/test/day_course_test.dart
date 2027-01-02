import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/daily.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';

import 'fake_health.dart';
import 'fake_store.dart';
import 'time_zone.dart';

/// The course of a day, from Apple Health through the store to what the screens get.
void main() {
  late FakeHealth health;
  late DateTime now;
  final today = DateTime(2030, 5, 20);
  setUp(() {
    health = FakeHealth();
    now = DateTime(2030, 5, 20, 15);
  });

  /// Starts the app anew; what it stored stays.
  Future<HealthController> open() async {
    final controller = HealthController(health, testStore, now: () => now);
    await controller.refresh();
    expect(controller.error, isNull);
    return controller;
  }

  void clearRanges() {
    health.stepRanges.clear();
    health.hourRanges.clear();
    health.sampleRanges.clear();
  }

  /// The hours that have steps.
  Map<int, int> some(List<int>? hours) => {
    for (final (hour, steps) in (hours ?? const <int>[]).indexed)
      if (steps > 0) hour: steps,
  };

  test('splits the steps of an activity over a full hour', () async {
    health
      ..allWorkouts = [
        workout(
          'run',
          DateTime(2030, 5, 20, 7, 30),
          length: const Duration(minutes: 90),
        ),
      ]
      ..stepsFrom = {
        DateTime(2030, 5, 20, 7, 10): 200,
        DateTime(2030, 5, 20, 7, 40): 4000,
        DateTime(2030, 5, 20, 8, 5): 7000,
        // The moment it ends no longer belongs to it.
        DateTime(2030, 5, 20, 9): 30,
      };
    final controller = await open();
    final course = await controller.course(today);
    expect(some(course.hours), {7: 4200, 8: 7000, 9: 30});
    expect(some(course.training), {7: 4000, 8: 7000});
    expect(some(course.everyday), {7: 200, 9: 30});
    final steps = DaySteps(
      controller.history.stepsOn(today)!,
      course.trainingSteps!,
    );
    expect((steps.total, steps.training, steps.everyday), (11230, 11000, 230));
    expect(await controller.trainingSteps(Period.week(today)), {today: 11000});
  });

  test('splits an activity across midnight between both days', () async {
    health
      ..allWorkouts = [workout('late', DateTime(2030, 5, 18, 23, 30))]
      ..stepsFrom = {
        DateTime(2030, 5, 18, 23, 45): 1000,
        DateTime(2030, 5, 19, 0, 10): 2000,
        DateTime(2030, 5, 19, 12): 500,
      };
    final controller = await open();
    expect(await controller.trainingSteps(Period.week(DateTime(2030, 5, 18))), {
      DateTime(2030, 5, 18): 1000,
      DateTime(2030, 5, 19): 2000,
    });
  });

  test('has 23 or 25 hours when the clocks change', () async {
    await inTimeZone('Europe/Berlin', () async {
      for (final (day, hours, index) in [
        (DateTime(2030, 3, 31), 23, 8),
        (DateTime(2030, 10, 27), 25, 10),
      ]) {
        testStore = memoryStore();
        now = DateTime(day.year, day.month, day.day + 1, 9);
        health.stepsFrom = {
          DateTime(day.year, day.month, day.day - 1, 9): 300,
          DateTime(day.year, day.month, day.day, 9, 30): 700,
          DateTime(day.year, day.month, day.day, 23, 30): 20,
        };
        final controller = await open();
        expect(controller.history.stepsOn(day), 720);
        final course = await controller.course(day);
        expect(course.hours, hasLength(hours));
        expect(some(course.hours), {index: 700, hours - 1: 20});
      }
    });
  });

  group('what is usual', () {
    setUp(() {
      health.stepsFrom = {
        for (var back = 0; back <= 80; back++)
          DateTime(2030, 5, 20 - back, 9, 30): back == 0 ? 50 : 100,
      };
    });

    test('is read for the 60 days before, once', () async {
      final controller = await open();
      final course = await controller.course(today);
      expect(course.usualHours![9], 100);
      expect(health.hourRanges, [(DateTime(2030, 3, 21), now)]);
      clearRanges();
      await controller.course(today);
      expect(health.hourRanges, isEmpty);
      // One more day before the ones known.
      await controller.course(DateTime(2030, 5, 19));
      expect(health.hourRanges, [
        (DateTime(2030, 3, 20), DateTime(2030, 3, 21)),
      ]);
    });

    test('leaves out the day itself', () async {
      final day = DateTime(2030, 5, 19);
      health.stepsFrom[DateTime(2030, 5, 19, 9, 40)] = 9000;
      final course = await (await open()).course(day);
      expect(some(course.hours), {9: 9100});
      expect(course.usualHours![9], 100);
    });

    test('and the hours are there after another start', () async {
      await (await open()).course(today);
      clearRanges();
      health.accessError = const HealthLocked();
      final controller = HealthController(health, testStore, now: () => now);
      await controller.comeBack();
      final course = await controller.course(today);
      expect(some(course.hours), {9: 50});
      expect(course.usualHours![9], 100);
      expect(health.hourRanges, isEmpty);
    });

    test('is not read for days without steps', () async {
      health.stepsFrom = {DateTime(2030, 5, 20, 9): 50};
      await (await open()).course(today);
      expect(health.hourRanges, [(today, now)]);
    });

    test('stays while earlier daily values are read', () async {
      health
        ..allSamples = {
          HealthKind.weight: [sample(DateTime(2030, 5, 20, 7), 70)],
        }
        ..daysGate = Completer();
      final controller = HealthController(health, testStore, now: () => now);
      final reading = controller.refresh();
      await pumpEventQueue();
      await controller.course(today);
      clearRanges();
      health.daysGate!.complete();
      await reading;
      await controller.course(today);
      // The day itself and those before it are not read again.
      expect(health.hourRanges, [
        (DateTime(2030, 3, 21), DateTime(2030, 5, 7)),
      ]);
    });

    test('is not said from fewer than 14 days', () async {
      health.stepsFrom.removeWhere(
        (time, _) => time.isBefore(DateTime(2030, 5, 7)),
      );
      expect((await (await open()).course(today)).usualHours, isNull);
      health.stepsFrom[DateTime(2030, 5, 6, 9)] = 100;
      testStore = memoryStore();
      expect((await (await open()).course(today)).usualHours, isNotNull);
    });
  });

  group('follows', () {
    final morning = DateTime(2030, 5, 20, 8);
    setUp(() {
      health
        ..allWorkouts = [workout('run', morning)]
        ..stepsFrom = {
          morning.add(const Duration(minutes: 5)): 6000,
          DateTime(2030, 5, 20, 10): 400,
        };
    });

    Future<int?> training(HealthController controller) async =>
        (await controller.course(today)).trainingSteps;

    test('what Apple Health counts later that day', () async {
      final controller = await open();
      expect(some((await controller.course(today)).hours), {8: 6000, 10: 400});
      health.stepsFrom = {
        ...health.stepsFrom,
        DateTime(2030, 5, 20, 8, 30): 500,
        DateTime(2030, 5, 20, 16): 90,
      };
      now = DateTime(2030, 5, 20, 17);
      await controller.refresh();
      final course = await controller.course(today);
      expect(some(course.hours), {8: 6500, 10: 400, 16: 90});
      expect(course.trainingSteps, 6500);
    });

    test('only the last week again', () async {
      final earlier = DateTime(2030, 5, 4, 8);
      health
        ..allWorkouts = [workout('run', morning), workout('old', earlier)]
        ..stepsFrom = {...health.stepsFrom, earlier: 3000};
      final controller = await open();
      await controller.trainingSteps(Period.month(today));
      await controller.refresh();
      clearRanges();
      expect(await controller.trainingSteps(Period.month(today)), {
        DateTime(2030, 5, 4): 3000,
        today: 6000,
      });
      expect(health.stepRanges, [
        (morning, morning.add(const Duration(hours: 1))),
      ]);
    });

    test('no answer that came without access', () async {
      final controller = await open();
      final steps = health.stepsFrom;
      final sleep = [
        entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 7)),
      ];
      health.stepsFrom = {};
      final without = await controller.course(today);
      expect(without.hours, isNull);
      expect(without.asleep, isEmpty);
      health
        ..stepsFrom = steps
        ..sleep = sleep;
      final course = await controller.course(today);
      expect(some(course.hours), {8: 6000, 10: 400});
      expect(course.trainingSteps, 6000);
      expect(course.asleep, hasLength(1));
    });

    test('an activity that is deleted', () async {
      final controller = await open();
      expect(await training(controller), 6000);
      health.allWorkouts = [workout('other', DateTime(2030, 5, 18))];
      final before = controller.changes;
      await controller.refresh();
      expect(controller.changes, greaterThan(before));
      expect(await training(controller), 0);
    });

    test('an activity whose times are changed', () async {
      final controller = await open();
      expect(await training(controller), 6000);
      health.allWorkouts = [workout('run', DateTime(2030, 5, 20, 9, 30))];
      await controller.refresh();
      expect(await training(controller), 400);
    });

    test('an activity the exchange with the Mac removed', () async {
      final controller = await open();
      expect(await training(controller), 6000);
      await (await testStore.database).delete('activities');
      final before = controller.changes;
      await controller.reload();
      expect(controller.changes, greaterThan(before));
      expect(await training(controller), 0);
    });

    test('nothing that was read before the last read', () async {
      final controller = await open();
      final gate = health.hoursGate = Completer();
      final old = controller.course(today);
      await pumpEventQueue();
      health.hoursGate = null;
      now = DateTime(2030, 5, 20, 17);
      health.stepsFrom = {...health.stepsFrom, DateTime(2030, 5, 20, 16): 90};
      await controller.refresh();
      gate.complete();
      await old;
      expect(some((await controller.course(today)).hours), {
        8: 6000,
        10: 400,
        16: 90,
      });
    });
  });

  group('without an answer from Apple Health', () {
    final yesterday = DateTime(2030, 5, 19);
    setUp(() {
      health
        ..allWorkouts = [workout('run', DateTime(2030, 5, 19, 8))]
        ..stepsFrom = {DateTime(2030, 5, 19, 8, 5): 6000};
    });

    test('does not take training for everyday steps', () async {
      await open();
      final steps = health.stepsFrom;
      health.stepsFrom = {};
      final controller = await open();
      expect(controller.history.stepsOn(yesterday), 6000);
      var course = await controller.course(yesterday);
      expect(
        (course.hours, course.training, course.everyday),
        (null, null, null),
      );
      expect(await controller.trainingSteps(Period.week(yesterday)), isEmpty);
      // With access again it is made up for.
      health.stepsFrom = steps;
      await controller.refresh();
      course = await controller.course(yesterday);
      expect(course.trainingSteps, 6000);
      expect(some(course.hours), {8: 6000});
    });

    test('says why', () async {
      final controller = await open();
      health.stepsError = const HealthLocked();
      await expectLater(
        controller.course(yesterday),
        throwsA(isA<HealthLocked>()),
      );
    });

    test('does not split before the activities of the day are read', () async {
      health.historyError = const HealthLocked();
      final day = DateTime(2030, 5, 19);
      final controller = HealthController(health, testStore, now: () => now);
      expect((await controller.course(day)).training, isNull);
      await controller.refresh();
      // April 20 is read at once, April 19 is not yet.
      expect(
        (await controller.course(DateTime(2030, 4, 20))).training,
        isNotNull,
      );
      expect((await controller.course(DateTime(2030, 4, 19))).training, isNull);
    });
  });

  group('sleep', () {
    /// As from midnight of May 20 in minutes.
    Future<List<(int, int)>> blocks(DateTime day) async => [
      for (final (:from, :to) in (await (await open()).course(day)).asleep)
        (from.difference(day).inMinutes, to.difference(day).inMinutes),
    ];

    test(
      'is drawn on the day it was, without the time before midnight',
      () async {
        health.sleep = [
          entry(DateTime(2030, 5, 18, 23), length: const Duration(hours: 7)),
          // Awake for half an hour.
          entry(DateTime(2030, 5, 19, 6, 30), length: const Duration(hours: 1)),
          entry(DateTime(2030, 5, 19, 14), length: const Duration(minutes: 20)),
          entry(DateTime(2030, 5, 19, 22), length: const Duration(hours: 8)),
        ];
        expect(await blocks(DateTime(2030, 5, 19)), [
          (0, 450),
          (840, 860),
          (1320, 1440),
        ]);
        expect(await blocks(today), [(0, 360)]);
      },
    );

    test('is read once, and again with new values', () async {
      health.sleep = [
        entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 7)),
      ];
      final controller = await open();
      expect((await controller.course(today)).asleep, hasLength(1));
      clearRanges();
      expect((await controller.course(today)).asleep, hasLength(1));
      expect(health.sampleRanges, isEmpty);
      health.sleep.add(
        entry(DateTime(2030, 5, 20, 22), length: const Duration(hours: 8)),
      );
      now = DateTime(2030, 5, 21, 9);
      await controller.refresh();
      expect((await controller.course(today)).asleep, hasLength(2));
    });

    test('of the evening before what is read again is read again', () async {
      final day = DateTime(2030, 5, 12);
      health.sleep = [
        entry(DateTime(2030, 5, 12, 23), length: const Duration(hours: 7)),
        entry(DateTime(2030, 5, 19, 23), length: const Duration(hours: 7)),
      ];
      expect(await blocks(day), [(23 * 60, 24 * 60)]);
      // Only the two nights that touch the day.
      expect(health.sampleRanges.last, (
        HealthKind.sleep,
        DateTime(2030, 5, 11, 12),
        DateTime(2030, 5, 14),
      ));
      health.sleep.add(
        entry(DateTime(2030, 5, 12, 22), length: const Duration(hours: 1)),
      );
      expect(await blocks(day), [(22 * 60, 24 * 60)]);
    });

    test('is none on a day without sleep', () async {
      health.stepsFrom = {DateTime(2030, 5, 20, 9): 10};
      expect(await blocks(today), isEmpty);
    });
  });
}
