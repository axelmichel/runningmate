/// What is calculated from the daily values: what is usual, averages, changes and trends. Free of
/// screens and of Apple Health.
library;

import 'dart:math';

import 'model.dart';
import 'period.dart';
import 'values.dart';

/// The kinds shown as measured values, in the order of the day and the week.
const measuredKinds = [
  HealthKind.sleep,
  HealthKind.restingHeartRate,
  HealthKind.hrv,
  HealthKind.vo2max,
  HealthKind.weight,
];

/// The kinds the month shows and explains, in its order.
const monthKinds = [
  HealthKind.steps,
  HealthKind.sleep,
  HealthKind.restingHeartRate,
  HealthKind.hrv,
  HealthKind.weight,
  HealthKind.vo2max,
];

/// What is usual on a day is taken from this many days before it.
const usualDays = 60;

/// From this many values on it can be said what is usual.
const leastForUsual = 14;

/// The value of [kind] on a day, sleep in minutes.
double? valueOf(DailyValues day, HealthKind kind) => switch (kind) {
  HealthKind.restingHeartRate => day.restingHeartRate,
  HealthKind.hrv => day.hrvMs,
  HealthKind.sleep => switch (day.sleep) {
    final sleep? => sleep.inMilliseconds / Duration.millisecondsPerMinute,
    null => null,
  },
  HealthKind.weight => day.weightKg,
  HealthKind.vo2max => day.vo2max,
  HealthKind.steps => day.steps?.toDouble(),
  HealthKind.workouts || HealthKind.routes || HealthKind.heartRate => null,
};

typedef Measured = ({DateTime day, double value});

typedef ValueRange = ({double low, double high});

/// Where a value lies, without judging whether that is good.
enum Position { below, within, above }

Position positionIn(ValueRange range, double value) => value < range.low
    ? Position.below
    : value > range.high
    ? Position.above
    : Position.within;

/// From the 10th to the 90th percentile; null with fewer than [leastForUsual] values.
ValueRange? usualRange(Iterable<Measured> measured) {
  if (measured.length < leastForUsual) return null;
  final sorted = [for (final (day: _, :value) in measured) value]..sort();
  double at(double share) => sorted[((sorted.length - 1) * share).round()];
  return (low: at(0.1), high: at(0.9));
}

double? averageOf(Iterable<Measured> measured) =>
    mean([for (final (day: _, :value) in measured) value]);

/// The first of the lowest; null without any.
Measured? lowestOf(Iterable<Measured> measured) => measured.isEmpty
    ? null
    : measured.reduce((a, b) => b.value < a.value ? b : a);

/// The first of the highest; null without any.
Measured? highestOf(Iterable<Measured> measured) => measured.isEmpty
    ? null
    : measured.reduce((a, b) => b.value > a.value ? b : a);

/// The daily values that are stored.
class DailyHistory {
  const DailyHistory(this._days, {this.readAt});

  final Map<DateTime, DailyValues> _days;

  /// When they were read; null before that.
  final DateTime? readAt;

  /// With more [days], which take the place of those it has.
  DailyHistory withDays(Map<DateTime, DailyValues> days) =>
      DailyHistory({..._days, ...days}, readAt: readAt);

  bool get isEmpty => _days.values.every((day) => day.isEmpty);

  /// The value of [kind] on [day], also of a day that is not over.
  double? on(HealthKind kind, DateTime day) => switch (_days[day]) {
    final values? => valueOf(values, kind),
    null => null,
  };

  DailyValues valuesOf(DateTime day) => _days[day] ?? DailyValues(day: day);

  int? stepsOn(DateTime day) => _days[day]?.steps;

  /// The steps of every day that has any, oldest first.
  List<({DateTime day, int steps})> get steps => [
    for (final MapEntry(key: day, value: DailyValues(:steps)) in _days.entries)
      if (steps != null) (day: day, steps: steps),
  ]..sort((a, b) => a.day.compareTo(b.day));

  /// Whether [day] was over when it was read.
  bool isOver(DateTime day) => switch (readAt) {
    final readAt? => !daysAfter(day, 1).isAfter(readAt),
    null => false,
  };

  /// The values of the days from [from] up to but without [to], oldest first. The steps of a day
  /// that is not over are left out: next to whole days they would always be few.
  List<Measured> measured(HealthKind kind, DateTime from, DateTime to) => [
    for (var day = from; day.isBefore(to); day = daysAfter(day, 1))
      if (kind != HealthKind.steps || isOver(day))
        if (on(kind, day) case final value?) (day: day, value: value),
  ];

  /// All values of [period], also the steps of a day that is not over.
  List<Measured> allIn(HealthKind kind, Period period) => [
    for (final day in period.days)
      if (on(kind, day) case final value?) (day: day, value: value),
  ];

  double? average(HealthKind kind, Period period) =>
      averageOf(measured(kind, period.start, period.end));

  /// How much the average of [period] differs from that of the one [before]; null if one of them
  /// has none.
  double? change(HealthKind kind, Period period, Period before) =>
      switch ((average(kind, period), average(kind, before))) {
        (final now?, final then?) => now - then,
        _ => null,
      };

  /// The value of [day], or the last one before it.
  Measured? latest(HealthKind kind, DateTime day) {
    Measured? latest;
    for (final MapEntry(key: other, value: values) in _days.entries) {
      if (other.isAfter(day)) continue;
      if (latest != null && other.isBefore(latest.day)) continue;
      if (valueOf(values, kind) case final value?) {
        latest = (day: other, value: value);
      }
    }
    return latest;
  }

  List<Measured> _before(HealthKind kind, DateTime day) =>
      measured(kind, daysAfter(day, -usualDays), day);

  /// What is usual on [day]: the range of the [usualDays] before it.
  ValueRange? usual(HealthKind kind, DateTime day) =>
      usualRange(_before(kind, day));

  /// The usual steps of a whole day, from the [usualDays] before [day].
  double? usualSteps(DateTime day) {
    final before = _before(HealthKind.steps, day);
    return before.length < leastForUsual ? null : averageOf(before);
  }
}

/// The [ranges], oldest first, with those joined that overlap or follow within [gap].
List<TimeRange> joined(
  Iterable<TimeRange> ranges, {
  Duration gap = Duration.zero,
}) {
  final found = <TimeRange>[];
  for (final range in [...ranges]..sort((a, b) => a.from.compareTo(b.from))) {
    if (found.isEmpty || range.from.isAfter(found.last.to.add(gap))) {
      found.add(range);
    } else if (range.to.isAfter(found.last.to)) {
      found.last = (from: found.last.from, to: range.to);
    }
  }
  return found;
}

/// The part of [activity] on [day], also if it began the day before; null if there is none.
TimeRange? partOn(DateTime day, Workout activity) {
  final end = daysAfter(day, 1);
  final from = activity.start.isBefore(day) ? day : activity.start;
  final to = activity.end.isAfter(end) ? end : activity.end;
  return from.isBefore(to) ? (from: from, to: to) : null;
}

/// When there was training in each hour of [day], up to [until]. Activities that overlap count
/// once.
List<List<TimeRange>> trainingHours(
  DateTime day,
  Iterable<Workout> activities,
  DateTime until,
) {
  final training = joined([
    for (final activity in activities)
      if (partOn(day, activity) case final part? when part.from.isBefore(until))
        (from: part.from, to: part.to.isAfter(until) ? until : part.to),
  ]);
  return [
    for (final hour in hourStarts(day))
      [
        for (final (:from, :to) in training)
          if (hour.add(const Duration(hours: 1)) case final next
              when from.isBefore(next) && to.isAfter(hour))
            (
              from: from.isBefore(hour) ? hour : from,
              to: to.isAfter(next) ? next : to,
            ),
      ],
  ];
}

/// The steps of a day, split so that both parts are exactly the [total] of Apple Health.
class DaySteps {
  DaySteps(this.total, int training) : training = min(total, training);

  final int total;

  /// Those during an activity.
  final int training;

  /// All others.
  int get everyday => total - training;
}

/// The course of a day, as far as it could be read.
class CourseOfDay {
  const CourseOfDay({
    required this.day,
    this.hours,
    this.training,
    this.asleep = const [],
    this.usualHours,
  });

  final DateTime day;

  /// The steps of each hour, one after the other.
  final List<int>? hours;

  /// Those of them during an activity.
  final List<int>? training;

  final List<TimeRange> asleep;

  /// The usual steps from 0 to 23 h.
  final List<double>? usualHours;

  int? get trainingSteps => training?.fold<int>(0, (sum, steps) => sum + steps);

  /// The steps of each hour outside of activities; null while they are not known.
  List<int>? get everyday => switch ((hours, training)) {
    (final hours?, final training?) => [
      for (final (index, steps) in hours.indexed)
        max(0, steps - (index < training.length ? training[index] : 0)),
    ],
    _ => null,
  };
}

/// The average steps from 0 to 23 h on the clock of the days in [hours], each with the steps of its
/// hours one after the other; null for fewer than [leastForUsual] days.
List<double>? usualHoursOf(Map<DateTime, List<int>> hours) {
  if (hours.length < leastForUsual) return null;
  final sums = List.filled(24, 0.0);
  for (final MapEntry(key: day, value: steps) in hours.entries) {
    for (final (index, hour) in hourStarts(day).indexed) {
      if (index < steps.length) sums[hour.hour] += steps[index];
    }
  }
  return [for (final sum in sums) sum / hours.length];
}

/// The usual steps up to [time] on the clock, or of the whole day.
double usualUntil(List<double> usualHours, [DateTime? time]) {
  var sum = 0.0;
  for (final (hour, steps) in usualHours.indexed) {
    final share = time == null
        ? 1.0
        : (time.hour + time.minute / 60 - hour).clamp(0.0, 1.0);
    sum += steps * share;
  }
  return sum;
}

/// How far back a trend goes. A year is 52 whole weeks.
enum TrendSpan {
  month(30),
  quarter(90),
  halfYear(180),
  year(364);

  const TrendSpan(this.days);

  final int days;
}

/// One kind over the days of a [TrendSpan] up to today.
class Trend {
  Trend(DailyHistory history, this.kind, this.span, DateTime today)
    : days = [
        for (var i = span.days - 1; i >= 0; i--) daysAfter(dayOf(today), -i),
      ] {
    final width = averagedDays(kind);
    measured = history.measured(kind, days.first, daysAfter(days.last, 1));
    line = [
      for (final day in days)
        averageOf(
          history.measured(kind, daysAfter(day, 1 - width), daysAfter(day, 1)),
        ),
    ];
  }

  final HealthKind kind;
  final TrendSpan span;
  final List<DateTime> days;

  /// The values of single days.
  late final List<Measured> measured;

  /// The average of the days up to each day; null where none of them has a value.
  late final List<double?> line;

  /// How many days up to a day make its place on the line: more for what is measured seldom.
  static int averagedDays(HealthKind kind) => switch (kind) {
    HealthKind.weight || HealthKind.vo2max => 14,
    _ => 7,
  };

  /// What is usual within the days shown.
  ValueRange? get usual => usualRange(measured);

  /// From the beginning of the line to its end; null if it is a single point.
  double? get change {
    final known = [
      for (final (index, value) in line.indexed)
        if (value != null) index,
    ];
    return known.length < 2 ? null : line[known.last]! - line[known.first]!;
  }
}

/// The kilometres run and walked in the weeks that end with the last of [days], oldest first, as
/// parts of these days; the first week can be shorter.
List<({int from, int to, double kilometers})> kilometersPerWeek(
  List<DateTime> days,
  Iterable<Workout> activities,
) {
  final onFoot = [
    for (final activity in activities)
      if (const [
        SportFamily.running,
        SportFamily.walking,
      ].contains(sportFamily(activity.sport)))
        activity,
  ];
  return [
    for (var to = days.length; to > 0; to -= 7)
      if (max(0, to - 7) case final from)
        (
          from: from,
          to: to,
          kilometers: onFoot.fold(
            0.0,
            (sum, activity) =>
                activity.start.isBefore(days[from]) ||
                    !activity.start.isBefore(daysAfter(days[to - 1], 1))
                ? sum
                : sum + (activity.distanceMeters ?? 0) / 1000,
          ),
        ),
  ].reversed.toList();
}
