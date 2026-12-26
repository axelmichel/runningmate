/// The goals, their progress and their stars, calculated as `app/src-tauri/src/db/goals.rs` of the
/// desktop app does (`docs/ui/goals.md`); a change there belongs here, too.
library;

import 'dart:math';

import '../health/period.dart';

enum GoalMetric {
  /// km.
  distance,

  /// Seconds, the elapsed time of the activities.
  duration,

  /// Metres climbed.
  elevation,

  /// Number of activities.
  count,

  /// Of a day, week or month, without a sport. Never those of an activity.
  steps,
}

enum GoalPeriod {
  /// From the start date to the end date, or for good without one.
  open,

  /// Monday to Sunday.
  week,

  /// Of the calendar.
  month,
  year,

  /// [Goal.days] days from the start date.
  days,
}

/// The sport of a goal or an activity. For a goal, [all] is every sport; an activity has it if it
/// is none of the others.
enum GoalSport {
  all('All'),
  running('Running'),
  cycling('Cycling'),
  walking('Walking');

  const GoalSport(this.onMac);

  /// What the Mac calls it.
  final String onMac;

  static GoalSport? _of(Object? name) =>
      values.where((sport) => sport.onMac == name).firstOrNull;
}

T _named<T extends Enum>(List<T> values, Object? name) =>
    values.asNameMap()[name] ??
    (throw FormatException('unknown ${values.first.runtimeType}', name));

/// A day as `yyyy-MM-dd`, at local midnight.
DateTime _day(Object? text) => dayOf(DateTime.parse(text! as String));

/// A target the user set.
class Goal {
  Goal._({
    required this.id,
    required this.value,
    required this.isArchived,
    required this.name,
    required this.sport,
    required this.metric,
    required this.target,
    required this.perActivity,
    required this.maxDuration,
    required this.period,
    required this.days,
    required this.repeats,
    required this.start,
    required this.end,
  });

  /// Null for a goal this version cannot use: of a kind only a newer app knows, or with values
  /// that make no sense. It is left out, but stays stored.
  static Goal? tryParse(Object? json, {String? id}) {
    try {
      final goal = Goal._fromJson(json! as Map<String, dynamic>, id);
      return goal._isPossible ? goal : null;
    } on FormatException {
      return null;
      // ignore: avoid_catching_errors, a missing or different field
    } on TypeError {
      return null;
    }
  }

  /// The rules of `validate` in `db/goals.rs`.
  bool get _isPossible =>
      name.trim().isNotEmpty &&
      target.isFinite &&
      target > 0 &&
      !(perActivity && metric == GoalMetric.count) &&
      (maxDuration == null ||
          maxDuration! > 0 && perActivity && metric != GoalMetric.duration) &&
      (period != GoalPeriod.days || days >= 1 && days <= 3650) &&
      !(period == GoalPeriod.open && repeats) &&
      (metric != GoalMetric.steps || _isForSteps) &&
      !(end?.isBefore(start) ?? false);

  bool get _isForSteps =>
      sport == GoalSport.all && !perActivity && shownIn != null;

  factory Goal._fromJson(Map<String, dynamic> json, String? id) {
    final spec = json['spec'] as Map<String, dynamic>;
    return Goal._(
      id: id,
      value: json,
      isArchived: json['archived'] == true,
      name: json['name'] as String,
      sport:
          GoalSport._of(json['view']) ??
          (throw FormatException('unknown sport', json['view'])),
      metric: _named(GoalMetric.values, spec['metric']),
      target: (spec['target'] as num).toDouble(),
      perActivity: spec['perActivity'] as bool,
      maxDuration: spec['maxDuration'] as int?,
      period: _named(GoalPeriod.values, spec['period']),
      days: spec['days'] as int? ?? 0,
      repeats: spec['repeat'] as bool,
      start: _day(json['start']),
      end: json['end'] == null ? null : _day(json['end']),
    );
  }

  /// Of its entry, see `mac/entry_store.dart`; null for one that only an older app on the Mac has.
  final String? id;

  /// As it is stored, also with what a newer version added.
  final Map<String, dynamic> value;

  /// Left out of the lists, but its stars stay.
  final bool isArchived;
  final String name;
  final GoalSport sport;
  final GoalMetric metric;

  /// In the unit of [metric].
  final double target;

  /// One activity has to reach the target; otherwise the total of a period counts.
  final bool perActivity;

  /// Seconds, the most that one activity may take.
  final int? maxDuration;
  final GoalPeriod period;

  /// The length of a period of [GoalPeriod.days].
  final int days;

  /// It starts over in the next period, until [end] if there is one.
  final bool repeats;

  /// The first and the last day counted. The period of the calendar holding one counts in full.
  final DateTime start;
  final DateTime? end;

  /// Where the goal belongs on the screens that show a day, a week or a month; null for a year, several
  /// days or no period.
  PeriodKind? get shownIn => switch (period) {
    GoalPeriod.week => PeriodKind.week,
    GoalPeriod.month => PeriodKind.month,
    GoalPeriod.days when days == 1 => PeriodKind.day,
    GoalPeriod.days || GoalPeriod.year || GoalPeriod.open => null,
  };

  /// The first day of the period holding [start].
  DateTime get firstDay => switch (period) {
    GoalPeriod.week => Period.week(start).start,
    GoalPeriod.month => Period.month(start).start,
    GoalPeriod.year => DateTime(start.year),
    GoalPeriod.open || GoalPeriod.days => start,
  };

  /// The first day after the period that begins on [first]; null if it never ends.
  DateTime? _after(DateTime first) => switch (period) {
    GoalPeriod.open => switch (end) {
      final end? => daysAfter(end, 1),
      null => null,
    },
    GoalPeriod.week => daysAfter(first, 7),
    GoalPeriod.month => DateTime(first.year, first.month + 1),
    GoalPeriod.year => DateTime(first.year + 1),
    GoalPeriod.days => daysAfter(first, days),
  };

  /// The periods up to the one holding [today] or [end], whichever comes first.
  Iterable<(DateTime, DateTime?)> _periods(DateTime today) sync* {
    final end = this.end;
    final last = end != null && end.isBefore(today) ? end : today;
    for (DateTime? first = firstDay; first != null;) {
      final after = _after(first);
      yield (first, after);
      first = repeats && after != null && !after.isAfter(last) ? after : null;
    }
  }
}

/// What goals look at of an activity. [id] is that of the activity on the iPhone; null if it has none
/// for it.
typedef GoalActivity = ({
  GoalSport sport,
  DateTime start,
  double kilometers,

  /// From the start to the end, with pauses.
  int seconds,
  double climbed,
  String? id,
});

/// What is counted for the goals, all oldest first.
class GoalNumbers {
  const GoalNumbers({this.activities = const [], this.steps = const []});

  final List<GoalActivity> activities;

  /// Of whole days, by their local midnight, and of today so far.
  final List<({DateTime day, int steps})> steps;

  /// What adds to [goal], in its unit; without what is over its time limit.
  List<_Part> _of(Goal goal) => goal.metric == GoalMetric.steps
      ? [
          for (final (:day, :steps) in steps)
            (start: day, value: steps.toDouble(), activity: null),
        ]
      : [
          for (final activity in activities)
            if ((goal.sport == GoalSport.all || activity.sport == goal.sport) &&
                activity.seconds <= (goal.maxDuration ?? activity.seconds))
              (
                start: activity.start,
                value: switch (goal.metric) {
                  GoalMetric.distance => activity.kilometers,
                  GoalMetric.duration => activity.seconds.toDouble(),
                  GoalMetric.elevation => activity.climbed,
                  GoalMetric.count || GoalMetric.steps => 1.0,
                },
                activity: activity.id,
              ),
        ];
}

typedef _Part = ({DateTime start, double value, String? activity});

/// The answer of the paired Mac: the activities that count for the goals. The iPhone uses these
/// numbers: its own of the same activity can differ, and then so would the progress.
class MacGoals {
  /// Throws a [TypeError] if [json] is not as agreed in ADR-0009.
  MacGoals.fromJson(this.json)
    : goals = (json['goals'] as List).cast(),
      activities = [
        for (final activity
            in (json['activities'] as List).cast<Map<String, dynamic>>())
          (
            sport: GoalSport._of(activity['view']) ?? GoalSport.all,
            start: DateTime.fromMillisecondsSinceEpoch(
              (activity['date'] as int) * 1000,
            ),
            kilometers: (activity['distance'] as num).toDouble(),
            seconds: activity['duration'] as int,
            climbed: (activity['elevation'] as num).toDouble(),
            id: null,
          ),
      ];

  /// As the Mac sent it, to be stored.
  final Map<String, dynamic> json;

  /// As the Mac has them. An older app there hands them over only here.
  final List<Map<String, dynamic>> goals;
  final List<GoalActivity> activities;

  /// Whether the Mac counted: without a goal it sends no activities.
  bool get hasCounted => goals.isNotEmpty;
}

/// One period of a goal with what was done in it.
class GoalWindow {
  factory GoalWindow._(
    Goal goal,
    DateTime start,
    DateTime? end,
    Iterable<_Part> parts,
  ) {
    var value = 0.0;
    DateTime? reachedAt;
    final hits = <String>[];
    for (final part in parts) {
      value = goal.perActivity ? max(value, part.value) : value + part.value;
      final hit = goal.perActivity
          ? part.value + _epsilon >= goal.target
          : reachedAt == null && value + _epsilon >= goal.target;
      if (!hit) continue;
      reachedAt ??= part.start;
      if (part.activity case final activity?) hits.add(activity);
    }
    return GoalWindow._of(goal, start, end, value, reachedAt, hits);
  }

  GoalWindow._of(
    this._goal,
    this.start,
    this.end,
    this.value,
    this.reachedAt,
    this.hits,
  );

  final Goal _goal;
  final DateTime start;

  /// Midnight after the last day; null if it never ends.
  final DateTime? end;

  /// The total, or the best activity within the time limit, in the unit of the goal's metric.
  final double value;

  /// When the activity began that reached the target, or the day with the steps that did; null if it
  /// is not reached.
  final DateTime? reachedAt;
  bool get reached => reachedAt != null;

  /// The ids of the activities that reached the target: every one that did it alone, or the one that
  /// filled the total.
  final List<String> hits;

  /// How much of the target was reached, from 0 to 1.
  double get share => reached ? 1 : value / _goal.target;

  /// Stored distances have two decimals; a target of 21.1 km is reached by 21.1 km.
  static const _epsilon = 1e-9;

  bool _isOver(DateTime now) => end != null && !end!.isAfter(now);

  /// The days left at [now], with the current one; null if it never ends.
  int? daysLeft(DateTime now) {
    final end = this.end;
    if (end == null) return null;
    // In UTC every day has 24 hours.
    DateTime utc(DateTime day) => DateTime.utc(day.year, day.month, day.day);
    return utc(end).difference(utc(now)).inDays;
  }
}

enum GoalStatus {
  /// The start date is still ahead.
  upcoming,
  active,

  /// A goal without repeat that was reached.
  achieved,

  /// A goal without repeat whose period is over without reaching it.
  missed,

  /// A repeating goal past its end date.
  ended,
}

/// How a goal stands at [now].
class GoalProgress {
  GoalProgress(this.goal, GoalNumbers numbers, this.now)
    : _windows = _windowsOf(goal, numbers._of(goal), now);

  /// Goes through the [parts] once, however many periods there are.
  static List<GoalWindow> _windowsOf(
    Goal goal,
    List<_Part> parts,
    DateTime now,
  ) {
    var next = 0;
    List<_Part> until(bool Function(DateTime start) isIn) {
      final from = next;
      while (next < parts.length && isIn(parts[next].start)) {
        next++;
      }
      return parts.sublist(from, next);
    }

    return [
      for (final (start, end) in goal._periods(dayOf(now)))
        () {
          until((time) => time.isBefore(start));
          return GoalWindow._(
            goal,
            start,
            end,
            until(
              (time) =>
                  !time.isAfter(now) && (end == null || time.isBefore(end)),
            ),
          );
        }(),
    ];
  }

  /// The earlier periods that are shown.
  static const _shown = 12;

  final Goal goal;
  final DateTime now;

  /// Oldest first; there is always one.
  final List<GoalWindow> _windows;

  /// The running period, or the last one once the goal is over.
  GoalWindow get current => _windows.last;

  /// Whether the target is reached in a period that is still running.
  bool get reachedNow =>
      current.reached && !current._isOver(now) && status != GoalStatus.ended;

  /// The periods before [current], oldest first: the last twelve.
  List<GoalWindow> get history => _windows.sublist(
    max(0, _windows.length - 1 - _shown),
    _windows.length - 1,
  );

  /// The periods in which the target was reached.
  int get achieved => _windows.where((window) => window.reached).length;

  /// The periods that are over or reached.
  int get windows => _windows.where(_counts).length;

  bool _counts(GoalWindow window) => window.reached || window._isOver(now);

  /// Reached periods in a row up to now. A running one not reached yet does not break it.
  int get streak => _windows.reversed
      .skip(_counts(current) ? 0 : 1)
      .takeWhile((window) => window.reached)
      .length;

  GoalStatus get status {
    final end = goal.end;
    if (!goal.repeats && current.reached) return GoalStatus.achieved;
    if (now.isBefore(goal.start)) return GoalStatus.upcoming;
    if (!goal.repeats && current._isOver(now)) return GoalStatus.missed;
    if (goal.repeats && end != null && !now.isBefore(daysAfter(end, 1))) {
      return GoalStatus.ended;
    }
    return GoalStatus.active;
  }

  /// The period of the goal that is [shown]; null if it has none there, or another kind of period.
  GoalWindow? windowIn(Period shown, PeriodKind kind) => goal.shownIn != kind
      ? null
      : _windows.where((window) => window.start == shown.start).firstOrNull;

  /// The ids of the activities with a star for this goal.
  Iterable<String> get hits => _windows.expand((window) => window.hits);
}
