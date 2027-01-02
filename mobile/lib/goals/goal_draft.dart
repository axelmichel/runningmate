import '../health/period.dart';
import 'goals.dart';
import 'mac_names.dart';

/// The periods to choose from. A [day] is a number of days, namely one.
enum GoalSpan {
  day(GoalPeriod.days),
  week(GoalPeriod.week),
  month(GoalPeriod.month),
  year(GoalPeriod.year),
  days(GoalPeriod.days),
  open(GoalPeriod.open);

  const GoalSpan(this.period);

  final GoalPeriod period;

  /// Those a goal for [metric] can have: steps only have a day, a week and a month.
  static List<GoalSpan> of(GoalMetric metric) =>
      metric == GoalMetric.steps ? const [day, week, month] : values;
}

/// What has to be said next before a [GoalDraft] is a goal.
enum GoalGap { metric, target, span, days }

/// A goal as far as the user has entered it. A new one begins without kind, value and period: the app
/// never suggests them.
class GoalDraft {
  GoalDraft({required DateTime today}) : _start = dayOf(today), before = null;

  GoalDraft.of(Goal goal)
    : before = goal,
      _metric = goal.metric,
      sport = goal.sport,
      target = goal.target,
      perActivity = goal.perActivity,
      maxDuration = goal.maxDuration,
      span = GoalSpan.values.firstWhere(
        (span) =>
            span.period == goal.period &&
            (span != GoalSpan.day || goal.days == 1),
      ),
      days = goal.days == 0 ? null : goal.days,
      // Without a period it says nothing about the next one.
      repeats = goal.repeats || goal.period == GoalPeriod.open,
      _start = goal.start,
      end = goal.end;

  /// The goal that is changed; null for a new one.
  final Goal? before;

  static const mostDays = 3650;

  GoalMetric? get metric => _metric;
  GoalMetric? _metric;

  /// What was entered for another kind means nothing for this one.
  set metric(GoalMetric? metric) {
    if (metric == _metric) return;
    _metric = metric;
    target = null;
    maxDuration = null;
    if (metric != null && !GoalSpan.of(metric).contains(span)) span = null;
  }

  GoalSport sport = GoalSport.all;

  /// In the unit of [metric]; null for none.
  double? target;
  bool perActivity = false;

  /// Seconds; null for no limit.
  int? maxDuration;
  GoalSpan? span;

  /// For [GoalSpan.days].
  int? days;
  bool repeats = true;

  DateTime _start;
  DateTime get start => _start;
  set start(DateTime day) => _start = dayOf(day);
  DateTime? end;

  bool get hasSport => metric != null && metric != GoalMetric.steps;
  bool get canBeInOne => hasSport && metric != GoalMetric.count;
  bool get _isInOne => canBeInOne && perActivity;
  bool get canHaveLimit => _isInOne && metric != GoalMetric.duration;
  bool get canRepeat => span != GoalSpan.open;

  /// Null if this is a goal.
  GoalGap? get gap => switch ((metric, target, span)) {
    (null, _, _) => GoalGap.metric,
    (_, null, _) => GoalGap.target,
    (_, _, null) => GoalGap.span,
    (_, _, GoalSpan.days) when goal == null => GoalGap.days,
    _ => null,
  };

  static String _day(DateTime day) => day.toIso8601String().substring(0, 10);

  Map<String, dynamic>? _value(String name) {
    final (metric, target, span) = (this.metric, this.target, this.span);
    if (metric == null || target == null || span == null) return null;
    final before = this.before?.value;
    return {
      ...?before,
      'name': name,
      'view': (hasSport ? sport : GoalSport.all).onMac,
      'spec': {
        // What a newer version added stays.
        for (final MapEntry(:key, :value)
            in ((before?['spec'] as Map<String, dynamic>?) ?? const {}).entries)
          if (key != 'maxDuration' && key != 'days') key: value,
        'metric': metric.name,
        'target': target,
        'perActivity': _isInOne,
        'maxDuration': ?(canHaveLimit ? maxDuration : null),
        'period': span.period.name,
        'days': ?switch (span) {
          GoalSpan.day => 1,
          GoalSpan.days => days ?? 0,
          _ => null,
        },
        'repeat': repeats && canRepeat,
      },
      'start': _day(start),
      'end': switch (end) {
        final end? => _day(end),
        null => null,
      },
    };
  }

  /// The goal as entered; null as long as something is missing or impossible, by the one rule there is
  /// for that.
  Goal? get goal => Goal.tryParse(_value(before?.name ?? '-'));

  /// Whether the user or a training plan named the goal, which stays.
  bool get isNamed =>
      before != null &&
      !const {GoalNaming.target, GoalNaming.race}.contains(goalNaming(before!));

  /// What to store, null as long as it is no [goal]. Without a name of its own the goal is named after
  /// what it asks for, as the desktop app does it in [language].
  Map<String, dynamic>? toStore(String language, DateTime now) {
    final goal = this.goal;
    if (goal == null) return null;
    if (before case final before? when _isAsBefore(goal, before)) {
      return before.value;
    }
    return {
      ..._value(isNamed ? before!.name : macNameOf(goal, language))!,
      if (before == null) ...{
        'archived': false,
        'created': now.millisecondsSinceEpoch ~/ 1000,
      },
    };
  }

  static bool _isAsBefore(Goal goal, Goal before) {
    Object all(Goal goal) => (
      goal.sport,
      goal.metric,
      goal.target,
      goal.perActivity,
      goal.maxDuration,
      goal.period,
      goal.days,
      goal.repeats,
      goal.start,
      goal.end,
    );
    return all(goal) == all(before);
  }
}
