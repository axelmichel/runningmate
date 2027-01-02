/// The activities of a day, a week or a month, with their totals.
library;

import 'model.dart';

/// The calendar day of [time], as local midnight.
DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);

/// By calendar date, not by adding 24 hours: days with a clock change are shorter or longer.
DateTime daysAfter(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

/// When the hours of [day] begin: 24 of them, or 23 or 25 when the clocks change.
List<DateTime> hourStarts(DateTime day) {
  final end = daysAfter(day, 1);
  return [
    for (
      var hour = day;
      hour.isBefore(end);
      hour = hour.add(const Duration(hours: 1))
    )
      hour,
  ];
}

/// The lengths of a period.
enum PeriodKind { day, week, month }

/// A day, a week from Monday to Sunday, or a month of the calendar.
class Period {
  factory Period.of(PeriodKind kind, DateTime date) => switch (kind) {
    PeriodKind.day => Period.day(date),
    PeriodKind.week => Period.week(date),
    PeriodKind.month => Period.month(date),
  };

  Period.day(DateTime date) : start = dayOf(date), end = daysAfter(date, 1);

  Period.week(DateTime date)
    : start = daysAfter(date, DateTime.monday - date.weekday),
      end = daysAfter(date, DateTime.monday - date.weekday + 7);

  Period.month(DateTime date)
    : start = DateTime(date.year, date.month),
      end = DateTime(date.year, date.month + 1);

  /// The week with this [weekNumber].
  Period.weekNumbered(int number)
    : this.week(daysAfter(_firstMonday, 7 * number));

  static final _firstMonday = DateTime(1970, 1, 5);

  /// Counts the weeks from the first one that began in 1970, as Apple Health has nothing before.
  static int weekNumber(DateTime date) {
    // In UTC every day has 24 hours.
    final days = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(1970, 1, 5)).inDays;
    return (days / 7).floor();
  }

  /// Midnight of the first day.
  final DateTime start;

  /// Midnight after the last day.
  final DateTime end;

  /// Midnight of the last day.
  DateTime get lastDay => daysAfter(end, -1);

  List<DateTime> get days => [
    for (var day = start; day.isBefore(end); day = daysAfter(day, 1)) day,
  ];

  /// The calendar rows that show the period, each from Monday to Sunday: the first and last one
  /// of a month can also hold days of the months next to it.
  List<List<DateTime>> get weeks => [
    for (
      var monday = Period.week(start).start;
      monday.isBefore(end);
      monday = daysAfter(monday, 7)
    )
      Period.week(monday).days,
  ];

  bool contains(DateTime time) => !time.isBefore(start) && time.isBefore(end);

  bool sameAs(Period other) => start == other.start && end == other.end;
}

/// The activities that start in a period; one across midnight counts for the day it starts on.
class PeriodActivities {
  PeriodActivities(this.period, Iterable<Workout> activities)
    : activities = [
        for (final activity in activities)
          if (period.contains(activity.start)) activity,
      ]..sort((a, b) => b.start.compareTo(a.start));

  final Period period;

  /// Newest first.
  final List<Workout> activities;

  int get distanceMeters => activities.fold(
    0,
    (sum, activity) => sum + (activity.distanceMeters ?? 0),
  );

  Duration get duration => activities.fold(
    Duration.zero,
    (sum, activity) => sum + activity.duration,
  );

  /// Those of them that start on [day].
  PeriodActivities on(DateTime day) =>
      PeriodActivities(Period.day(day), activities);

  /// How many of them have one of the [ids] of the new activities.
  int newCount(Set<String> ids) =>
      activities.where((activity) => ids.contains(activity.id)).length;

  /// Days with at least one activity, with or without distance.
  int get activeDays =>
      {for (final activity in activities) dayOf(activity.start)}.length;
}
