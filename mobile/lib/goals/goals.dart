/// The goals and their progress, calculated as `app/src-tauri/src/db/goals.rs` of the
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
  static Goal? _tryParse(Object? json) {
    try {
      final goal = Goal._fromJson(json! as Map<String, dynamic>);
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
      !(end?.isBefore(start) ?? false);

  factory Goal._fromJson(Map<String, dynamic> json) {
    final spec = json['spec'] as Map<String, dynamic>;
    return Goal._(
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

  /// The first day of the period holding [start].
  DateTime get _firstDay => switch (period) {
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
    for (DateTime? first = _firstDay; first != null;) {
      final after = _after(first);
      yield (first, after);
      first = repeats && after != null && !after.isAfter(last) ? after : null;
    }
  }
}

/// What goals look at of an activity, as the Mac has it.
typedef GoalActivity = ({
  GoalSport sport,
  DateTime start,
  double kilometers,
  int seconds,
  double climbed,
});

/// The goals and the activities of the paired Mac that count for them. The iPhone uses the numbers
/// of the Mac: its own of the same activity can differ, and then so would the progress.
class MacGoals {
  /// Without archived goals and those this version cannot use. Throws a [TypeError] if [json] is not
  /// as agreed in ADR-0009.
  MacGoals.fromJson(this.json)
    : goals = [
        for (final goal in json['goals'] as List)
          if (!(goal is Map && goal['archived'] == true)) ?Goal._tryParse(goal),
      ],
      _activities = [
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
          ),
      ];

  static final none = MacGoals.fromJson(const {
    'goals': <Object>[],
    'activities': <Object>[],
  });

  /// As the Mac sent it, to be stored.
  final Map<String, dynamic> json;

  /// In the order in which they came.
  final List<Goal> goals;

  /// Oldest first.
  final List<GoalActivity> _activities;

  /// The progress of every goal at [now].
  List<GoalProgress> progress(DateTime now) => [
    for (final goal in goals) GoalProgress._(goal, _activities, now),
  ];
}

/// One period of a goal with what was done in it.
class GoalWindow {
  GoalWindow._(this._goal, this.start, this.end, List<GoalActivity> activities)
    : _done = _reach(_goal, activities);

  final Goal _goal;
  final DateTime start;

  /// Midnight after the last day; null if it never ends.
  final DateTime? end;
  final ({double value, bool reached}) _done;

  /// The total, or the best activity within the time limit, in the unit of the goal's metric.
  double get value => _done.value;
  bool get reached => _done.reached;

  /// How much of the target was reached, from 0 to 1.
  double get share => reached ? 1 : value / _goal.target;

  /// Stored distances have two decimals; a target of 21.1 km is reached by 21.1 km.
  static const _epsilon = 1e-9;

  static ({double value, bool reached}) _reach(
    Goal goal,
    List<GoalActivity> activities,
  ) {
    var value = 0.0;
    for (final activity in activities) {
      if (goal.sport != GoalSport.all && activity.sport != goal.sport) continue;
      final own = switch (goal.metric) {
        GoalMetric.distance => activity.kilometers,
        GoalMetric.duration => activity.seconds.toDouble(),
        GoalMetric.elevation => activity.climbed,
        GoalMetric.count => 1.0,
      };
      if (!goal.perActivity) {
        value += own;
      } else if (activity.seconds <= (goal.maxDuration ?? activity.seconds)) {
        value = max(value, own);
      }
    }
    return (value: value, reached: value + _epsilon >= goal.target);
  }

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
  GoalProgress._(this.goal, List<GoalActivity> activities, this.now)
    : _windows = _windowsOf(goal, activities, now);

  /// Goes through the [activities] once, however many periods there are.
  static List<GoalWindow> _windowsOf(
    Goal goal,
    List<GoalActivity> activities,
    DateTime now,
  ) {
    var next = 0;
    List<GoalActivity> until(bool Function(DateTime start) isIn) {
      final from = next;
      while (next < activities.length && isIn(activities[next].start)) {
        next++;
      }
      return activities.sublist(from, next);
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
  GoalWindow? windowIn(Period shown, GoalPeriod kind) => goal.period != kind
      ? null
      : _windows.where((window) => window.start == shown.start).firstOrNull;
}
