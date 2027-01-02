/// Plans the rest of a plan again from the runs of the last weeks. The desktop app does the same in
/// `adapt_in` in `app/src-tauri/src/db/training.rs`: a change here belongs there, too.
library;

import 'dart:math';

import '../mac/entry_store.dart';
import 'baseline.dart';
import 'generator.dart';
import 'new_plan.dart';
import 'plan.dart';
import 'training.dart';

/// A plan goes on with this many times the km a week of late, and with at least [_leastWeek].
const _more = 1.1;
const _leastWeek = 10.0;

/// What [plan] was made from; null if this version cannot make one from it.
PlanInput? inputOf(TrainingPlan plan) {
  final TrainingPlan(:value, :target, :kilometers, :targetTime) = plan;
  if ((value['days'], value['longDay']) case (
    final List<dynamic> days,
    final int longDay,
  )) {
    final input = PlanInput(
      target: target,
      kilometers: kilometers,
      targetSeconds: targetTime?.round(),
      start: plan.start,
      weeks: plan.weeks,
      days: [...days.whereType<int>()],
      longDay: longDay,
    );
    return input.gaps.isEmpty ? input : null;
  }
  return null;
}

/// Whether there is something to plan again: not once it is over.
bool canAdapt(PlanProgress progress) =>
    progress.state != PlanState.finished && inputOf(progress.plan) != null;

/// The sessions from today on as [now] would have them. It goes on with what was run lately, but not
/// with more than the plan had for this week.
List<SessionDraft> adapted(PlanProgress progress, Baseline now) {
  final PlanProgress(:plan, :today) = progress;
  final input = inputOf(plan)!;
  final week = progress.week;
  final planned = generate(Baseline.fromJson(plan.value['baseline']), input)
      .sessions
      .where((session) => session.week == week)
      .fold(0.0, (sum, session) => sum + session.kilometers);
  return [
    for (final session in generate(
      now,
      input,
      resume: (
        week: week,
        kilometers: min(planned, max(now.weeklyNow * _more, _leastWeek)),
        longest: now.longest,
      ),
    ).sessions)
      if (!session.day.isBefore(today)) session,
  ];
}

/// Puts the [sessions] of [adapted] in the place of those of the plan from [today] on. What the user
/// decided something about stays, and nothing else is planned for its day.
Future<void> storeAdapted(
  EntryStore entries,
  String plan,
  List<SessionDraft> sessions, {
  required DateTime today,
}) {
  final first = storedDay(today);
  bool isAhead(Entry entry) =>
      entry.value['plan'] == plan &&
      switch (entry.value['date']) {
        final String day => day.compareTo(first) >= 0,
        _ => false,
      };
  return entries.replace(
    EntryKind.sessions,
    // One of a later version of the app stays, too.
    isGone: (entry) =>
        isAhead(entry) && TrainingSession.tryParse(entry)?.isKept == false,
    next: (left) {
      final taken = {
        for (final entry in left.where(isAhead)) entry.value['date'],
      };
      return [
        for (final session in sessions)
          if (!taken.contains(storedDay(session.day)))
            newSession(session, plan: plan),
      ];
    },
  );
}
