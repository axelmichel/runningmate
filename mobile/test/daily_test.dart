import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/daily.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/period.dart';

import 'fake_health.dart';
import 'time_zone.dart';

/// What is calculated from the daily values.
void main() {
  final today = DateTime(2030, 5, 20);
  DateTime ago(int days) => daysAfter(today, -days);

  /// Weights by how many days ago they were measured, and steps.
  DailyHistory history({
    Map<int, double> weights = const {},
    Map<int, int> steps = const {},
    DateTime? readAt,
  }) => DailyHistory({
    for (final back in {...weights.keys, ...steps.keys})
      ago(back): DailyValues(
        day: ago(back),
        weightKg: weights[back],
        steps: steps[back],
      ),
  }, readAt: readAt ?? today.add(const Duration(hours: 15)));

  group('what is usual', () {
    test('needs 14 values from the 60 days before', () {
      Map<int, double> weights(int count, {int from = 1}) => {
        for (var i = 0; i < count; i++) from + i: 70.0 + i,
      };
      ValueRange? usual(Map<int, double> weights) =>
          history(weights: weights).usual(HealthKind.weight, today);
      expect(usual(weights(13)), isNull);
      expect(usual(weights(14)), (low: 71, high: 82));
      // Neither the day itself nor the 61st before counts.
      expect(usual(weights(14, from: 0)), isNull);
      expect(usual(weights(14, from: 47)), isNotNull);
      expect(usual(weights(14, from: 48)), isNull);
    });

    test('is the same value if there is only one', () {
      final usual = history(weights: {for (var i = 1; i < 20; i++) i: 70})
          .usual(HealthKind.weight, today)!;
      expect(usual, (low: 70, high: 70));
      expect(positionIn(usual, 70), Position.within);
    });

    test('includes both of its ends', () {
      const usual = (low: 50.0, high: 60.0);
      expect(
        [
          for (final value in [49.9, 50.0, 60.0, 60.1])
            positionIn(usual, value),
        ],
        [Position.below, Position.within, Position.within, Position.above],
      );
    });

    test('are the average steps of whole days, from 14 on', () {
      Map<int, int> steps(int count) => {
        for (var i = 1; i <= count; i++) i: i.isEven ? 8000 : 10000,
      };
      expect(history(steps: steps(13)).usualSteps(today), isNull);
      expect(history(steps: steps(14)).usualSteps(today), 9000);
    });
  });

  group('the last value', () {
    test('is that of the day, or the one before with its day', () {
      final values = history(weights: {0: 70, 3: 71, 9: 72});
      expect(values.latest(HealthKind.weight, today), (day: today, value: 70));
      expect(values.latest(HealthKind.weight, ago(1)), (
        day: ago(3),
        value: 71,
      ));
      expect(values.latest(HealthKind.weight, ago(10)), isNull);
      expect(values.latest(HealthKind.hrv, today), isNull);
    });
  });

  group('steps of a day that is not over', () {
    final values = history(steps: {0: 300, 1: 9000, 2: 11000});
    final week = Period.day(ago(2));

    test('are left out of averages, but not of the days', () {
      final all = Period.month(today);
      expect(values.average(HealthKind.steps, all), 10000);
      expect(values.allIn(HealthKind.steps, all), hasLength(3));
      expect(values.average(HealthKind.steps, week), 11000);
      expect(values.average(HealthKind.steps, Period.day(today)), isNull);
    });

    test('count once it was read after its end', () {
      expect(values.isOver(today), isFalse);
      expect(
        history(steps: {0: 300}, readAt: daysAfter(today, 1)).isOver(today),
        isTrue,
      );
    });
  });

  test('a change needs values in both periods', () {
    final values = history(weights: {0: 70, 1: 71, 7: 72});
    double? change(int back) => values.change(
      HealthKind.weight,
      Period.week(ago(back)),
      Period.week(ago(back + 7)),
    );
    // May 20 is a Monday.
    expect(change(0), 70 - 71.5);
    expect(change(7), isNull);
    expect(change(14), isNull);
  });

  group('training', () {
    Workout from(String id, DateTime start, int minutes) =>
        workout(id, start, length: Duration(minutes: minutes));
    DateTime at(int hour, [int minute = 0]) =>
        DateTime(2030, 5, 20, hour, minute);
    final evening = DateTime(2030, 5, 21);

    /// The minutes of each part by its hour.
    Map<int, List<int>> minutes(
      List<Workout> activities, {
      DateTime? day,
      DateTime? until,
    }) => {
      for (final (hour, parts) in trainingHours(
        day ?? today,
        activities,
        until ?? evening,
      ).indexed)
        if (parts.isNotEmpty)
          hour: [
            for (final (:from, :to) in parts) to.difference(from).inMinutes,
          ],
    };

    test('is split at every full hour', () {
      expect(minutes([from('a', at(7, 40), 150)]), {
        7: [20],
        8: [60],
        9: [60],
        10: [10],
      });
      expect(minutes([from('a', at(8), 60)]), {
        8: [60],
      });
      expect(minutes([]), isEmpty);
    });

    test('counts once where two activities overlap', () {
      expect(
        minutes([
          from('a', at(8), 30),
          from('b', at(8, 20), 20),
          from('c', at(8, 50), 5),
        ]),
        {
          8: [40, 5],
        },
      );
    });

    test('across midnight belongs to both days', () {
      final late = from('a', at(23, 30), 90);
      expect(minutes([late]), {
        23: [30],
      });
      expect(minutes([late], day: evening, until: DateTime(2030, 5, 22)), {
        0: [60],
      });
    });

    test('ends where the steps were read', () {
      final run = from('a', at(8), 60);
      expect(minutes([run], until: at(8, 15)), {
        8: [15],
      });
      expect(minutes([run], until: at(8)), isEmpty);
    });

    test('and everyday steps add up to exactly the total', () {
      for (final (total, training, everyday) in [
        (12669, 12029, 640),
        (5000, 0, 5000),
        (0, 0, 0),
        // Apple Health can count an hour a little differently than its parts.
        (5000, 5003, 0),
      ]) {
        final steps = DaySteps(total, training);
        expect(steps.everyday, everyday);
        expect(steps.everyday + steps.training, total);
      }
    });

    test('is taken from the steps of its hours, never below zero', () {
      CourseOfDay course({List<int>? training}) =>
          CourseOfDay(day: today, hours: [100, 50, 7], training: training);
      expect(course(training: [30, 60]).everyday, [70, 0, 7]);
      expect(course(training: [30, 60]).trainingSteps, 90);
      expect(course().everyday, isNull);
      expect(course().trainingSteps, isNull);
    });
  });

  group('the usual hours', () {
    test('need 14 days', () {
      Map<DateTime, List<int>> days(int count) => {
        for (var i = 1; i <= count; i++)
          ago(i): [for (var hour = 0; hour < 24; hour++) hour == 9 ? i : 0],
      };
      expect(usualHoursOf(days(13)), isNull);
      expect(usualHoursOf(days(14))![9], 7.5);
      expect(usualHoursOf(days(14))![8], 0);
    });

    test('go by the clock on days with a clock change', () async {
      await inTimeZone('Europe/Berlin', () async {
        final spring = DateTime(2030, 3, 31);
        final autumn = DateTime(2030, 10, 27);
        expect(hourStarts(spring), hasLength(23));
        expect(hourStarts(autumn), hasLength(25));
        // All steps between 9 and 10 h, which is one hour earlier or later in the day.
        final hours = usualHoursOf({
          for (final (day, index) in [
            (spring, 8),
            (autumn, 10),
            for (var i = 1; i <= 12; i++) (DateTime(2030, 6, i), 9),
          ])
            day: [
              for (var i = 0; i < hourStarts(day).length; i++)
                i == index ? 140 : 0,
            ],
        })!;
        expect(hours[9], closeTo(140, 1e-9));
        expect(usualUntil(hours), closeTo(140, 1e-9));
      });
    });

    test('add up to now, with a part of the hour', () {
      final hours = [for (var hour = 0; hour < 24; hour++) 100.0];
      expect(usualUntil(hours, DateTime(2030, 5, 20)), 0);
      expect(usualUntil(hours, DateTime(2030, 5, 20, 9, 30)), 950);
      expect(usualUntil(hours), 2400);
    });
  });

  group('a trend', () {
    Trend trend(
      DailyHistory history, {
      HealthKind kind = HealthKind.weight,
      TrendSpan span = TrendSpan.month,
    }) => Trend(history, kind, span, today.add(const Duration(hours: 9)));

    test('ends today and covers its days', () {
      for (final (span, days) in [
        (TrendSpan.month, 30),
        (TrendSpan.quarter, 90),
        (TrendSpan.halfYear, 180),
        (TrendSpan.year, 364),
      ]) {
        final shown = trend(history(), span: span);
        expect(shown.days, hasLength(days));
        expect(shown.days.last, today);
        expect(shown.days.first, ago(days - 1));
        expect(shown.line, everyElement(isNull));
        expect(shown.change, isNull);
      }
    });

    test('averages 7 days, 14 of what is measured seldom', () {
      final values = DailyHistory({
        for (final (back, value) in [
          (0, 10.0),
          (6, 20.0),
          (7, 60.0),
          (13, 70.0),
        ])
          ago(back): DailyValues(
            day: ago(back),
            weightKg: value,
            vo2max: value,
            hrvMs: value,
          ),
      });
      double? last(HealthKind kind) => trend(values, kind: kind).line.last;
      expect(last(HealthKind.hrv), 15);
      expect(last(HealthKind.weight), 40);
      expect(last(HealthKind.vo2max), 40);
    });

    test('begins with the days before it, and breaks without values', () {
      final shown = trend(history(weights: {31: 80, 5: 70}));
      expect(shown.line.first, 80);
      // Two weeks after the first one.
      expect(shown.line[11], 80);
      expect(shown.line[12], isNull);
      expect(shown.line.last, 70);
      expect(shown.measured, [(day: ago(5), value: 70.0)]);
      expect(shown.change, -10);
    });

    test('of a single day has no change', () {
      expect(trend(history(weights: {0: 70})).change, isNull);
    });

    test('knows what is usual from 14 values within it', () {
      Map<int, double> weights(int count) => {
        for (var i = 0; i < count; i++) i: 70.0 + i,
      };
      expect(trend(history(weights: weights(13))).usual, isNull);
      expect(trend(history(weights: weights(14))).usual, (low: 71, high: 82));
      expect(trend(history(weights: {...weights(13), 30: 70})).usual, isNull);
    });
  });

  test('kilometres per week count runs and walks back from today', () {
    final days = [for (var back = 9; back >= 0; back--) ago(back)];
    Workout of(int back, String sport, {int? meters = 1000}) => workout(
      '$back$sport',
      ago(back).add(const Duration(hours: 23)),
      sport: sport,
      distanceMeters: meters,
    );
    expect(
      kilometersPerWeek(days, [
        of(0, 'running'),
        of(6, 'hiking'),
        of(3, 'biking'),
        of(3, 'running_treadmill', meters: null),
        of(7, 'walking', meters: 2500),
        of(10, 'running'),
      ]),
      [(from: 0, to: 3, kilometers: 2.5), (from: 3, to: 10, kilometers: 2.0)],
    );
  });
}
