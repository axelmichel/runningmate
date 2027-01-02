import 'dart:math';

import '../health/period.dart';
import 'generator.dart';
import 'plan.dart';

/// The races to choose from; [other] has the distance the user enters.
enum PlanRace {
  five(5),
  ten(10),
  half(21.0975),
  marathon(42.195),
  other(null);

  const PlanRace(this.kilometers);

  final double? kilometers;
}

/// The Monday after [today], or that day if it is one.
DateTime nextMonday(DateTime today) =>
    daysAfter(dayOf(today), (8 - today.weekday) % 7);

/// A new plan as far as the user has entered it. It begins as in the desktop app, without a target time
/// and without a goal.
class PlanDraft {
  PlanDraft({required DateTime today}) : start = nextMonday(today);

  TrainingTarget target = TrainingTarget.race;
  PlanRace race = PlanRace.ten;

  /// For [PlanRace.other]; null for none.
  double? otherKilometers;

  /// Where the button for more begins without a target time: 6:00 per km, in full 5 minutes. Null as long
  /// as the distance is not known.
  double? get firstTargetSeconds => switch (kilometers) {
    final km? => max(1, (km * 360 / 300).round()) * 300,
    null => null,
  };

  /// Null for no target time.
  int? targetSeconds;

  /// Local midnight.
  DateTime start;

  /// Null for none.
  int? weeks = 8;
  bool hasGoal = false;

  /// The weekdays to train on, from 0 for Monday on.
  List<int> get days => _days;
  List<int> _days = const [1, 3, 6];

  /// The weekday of the long run and the race, one of [days].
  int longDay = 6;

  /// Adds the [day] or takes it away. One day always stays, and the long run moves to the last one if
  /// its day goes.
  void toggle(int day) {
    final days = _days.contains(day)
        ? [
            for (final other in _days)
              if (other != day) other,
          ]
        : ([..._days, day]..sort());
    if (days.isEmpty) return;
    _days = days;
    if (!days.contains(longDay)) longDay = days.last;
  }

  bool get isRace => target == TrainingTarget.race;

  /// Of the race; null without one, or as long as it is not entered.
  double? get kilometers => isRace ? race.kilometers ?? otherKilometers : null;

  /// What is entered. What only a race has is left out for another target.
  PlanInput get input => PlanInput(
    target: target,
    kilometers: kilometers,
    targetSeconds: isRace ? targetSeconds : null,
    start: start,
    weeks: weeks ?? 0,
    days: days,
    longDay: longDay,
  );
}
