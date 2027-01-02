/// How the training plans stand: which run did which session, how it did, and what the plans add up
/// to. Nothing of it is stored or exchanged, as with goals.
library;

import '../health/period.dart';
import 'matching.dart';
import 'plan.dart';

/// So many days before and after a session a run can be linked to it by hand.
const linkDays = 3;

/// [session] as it is matched, with the runs that are [linked] by hand by the key the Mac has them under.
Planned plannedOf(TrainingSession session, Map<String, String> linked) =>
    Planned(
      day: session.day,
      kind: session.kind,
      kilometers: session.kilometers,
      pace: session.pace,
      structure: session.structure,
      isSkipped: session.isSkipped,
      // A run that is gone leaves no link, as on the Mac.
      activity: linked[session.activityKey],
      isUnlinked: session.isUnlinked,
    );

/// A session with the run that did it.
class SessionStatus {
  const SessionStatus(
    this.plan,
    this.session,
    this.run,
    this._check, {
    this.linkedRun,
  });

  final TrainingPlan plan;
  final TrainingSession session;
  final MatchedRun? run;

  /// The id of the run that was linked by hand, unless it is gone.
  final String? linkedRun;

  /// Null as long as it would look missed, but not all runs that could have done it are known.
  final SessionCheck? _check;

  SessionCheck? get check => _check;

  /// Null for a session of an earlier day that cannot be rated yet: it would look missed.
  Verdict? get verdict => _check?.verdict;

  /// The day it stands on in calendars and lists: that of its run, else the one it was planned for.
  DateTime get day => run?.day ?? session.day;

  /// Whether it is still ahead.
  bool get isPlanned => verdict == Verdict.planned;
}

enum PlanState { planned, active, finished }

/// A week of a plan.
class PlanWeek {
  const PlanWeek({
    required this.number,
    required this.start,
    required this.phase,
    required this.isEasier,
    required this.sessions,
  });

  /// From 0 on.
  final int number;
  final DateTime start;
  DateTime get lastDay => daysAfter(start, 6);
  final Phase phase;

  /// Whether it is planned lighter than the week before to recover.
  final bool isEasier;
  final List<SessionStatus> sessions;

  double get plannedKilometers => _planned(sessions);

  /// Null while it is not known.
  double? get kilometers => _done(sessions);
}

double _planned(List<SessionStatus> sessions) =>
    sessions.fold(0, (sum, status) => sum + status.session.kilometers);

double? _done(List<SessionStatus> sessions) =>
    sessions.any((status) => status.verdict == null)
    ? null
    : sessions.fold(0, (sum, status) => sum! + (status.run?.kilometers ?? 0));

/// A plan and how it stands on a day.
class PlanProgress {
  PlanProgress(this.plan, this.sessions, this.today);

  /// Matches [sessions] with [runs], which are null as long as they are not known. They are those up to
  /// [readAt], when Apple Health was read for them.
  factory PlanProgress.of(
    TrainingPlan plan,
    List<TrainingSession> sessions,
    List<MatchedRun>? runs, {
    required DateTime? readAt,
    required Map<String, String> linked,
    required DateTime today,
    required int? zoneTwo,
  }) {
    final sorted = [...sessions]..sort(TrainingSession.inOrder);
    final planned = [for (final session in sorted) plannedOf(session, linked)];

    /// Whether all runs that could have done a session of [day] are known, up to the day after it.
    /// Of today those since the last read are left out, as they come with the next one.
    bool isKnown(DateTime day) {
      if (runs == null || readAt == null) return false;
      final end = daysAfter(day, 2);
      return !readAt.isBefore(end.isBefore(today) ? end : today);
    }

    final assigned = assign(planned, runs ?? const []);
    return PlanProgress(plan, [
      for (final (index, session) in sorted.indexed)
        () {
          final run = switch (assigned[index]) {
            final match? => runs![match],
            null => null,
          };
          final wanted = planned[index];
          final result = check(
            wanted,
            run,
            today: today,
            workPace: run == null || !session.kind.hasWork
                ? null
                : bestSplits(run.splits, workSplits(wanted)),
            zoneTwo: zoneTwo,
          );
          return SessionStatus(
            plan,
            session,
            run,
            result.verdict == Verdict.missed && !isKnown(session.day)
                ? null
                : result,
            linkedRun: wanted.activity,
          );
        }(),
    ], today);
  }

  final TrainingPlan plan;

  /// By the day they were planned for.
  final List<SessionStatus> sessions;
  final DateTime today;

  /// The day of the race, or the last day of the last week.
  late final DateTime end = switch (sessions.where(
    (status) => status.session.kind == SessionKind.race,
  )) {
    final races when races.isNotEmpty => races.last.session.day,
    _ => daysAfter(plan.start, plan.weeks * 7 - 1),
  };

  PlanState get state => today.isBefore(plan.start)
      ? PlanState.planned
      : today.isAfter(end)
      ? PlanState.finished
      : PlanState.active;

  int count(bool Function(Verdict verdict) isCounted) => sessions
      .where(
        (status) => switch (status.verdict) {
          null => false,
          final verdict => isCounted(verdict),
        },
      )
      .length;

  /// Whether every session is rated, or still ahead.
  bool get isRated => sessions.every((status) => status.verdict != null);

  double get plannedKilometers => _planned(sessions);

  /// Null while it is not known.
  double? get kilometers => _done(sessions);

  /// The week of [today], from 0 on: the first one before the plan, the last one after it.
  int get week =>
      (daysBetween(today, plan.start) / 7).floor().clamp(0, plan.weeks - 1);

  late final List<PlanWeek> weeks = () {
    final byWeek = [
      for (var week = 0; week < plan.weeks; week++)
        [
          for (final status in sessions)
            if (status.session.week == week) status,
        ],
    ];
    final taper = byWeek.indexWhere(
      (sessions) =>
          sessions.any((status) => status.session.phase == Phase.taper),
    );
    return [
      for (final (index, sessions) in byWeek.indexed)
        PlanWeek(
          number: index,
          start: daysAfter(plan.start, 7 * index),
          phase: sessions.firstOrNull?.session.phase ?? Phase.base,
          // As `generator.rs` of the desktop app plans it: every fourth week before the race weeks. One
          // the user filled up again is none.
          isEasier:
              sessions.firstOrNull?.session.phase == Phase.recovery ||
              plan.target == TrainingTarget.race &&
                  (index + 1) % 4 == 0 &&
                  (taper < 0 || index + 1 < taper) &&
                  _planned(sessions) < _planned(byWeek[index - 1]),
          sessions: sessions,
        ),
    ];
  }();
}

/// The plans in the order in which they stand side by side: the active ones, then those planned, the
/// next one first, then those that ended, the newest first.
List<PlanProgress> inRow(List<PlanProgress> plans) {
  List<PlanProgress> of(PlanState state) => [
    for (final plan in plans)
      if (plan.state == state) plan,
  ]..sort((a, b) => TrainingPlan.newestFirst(a.plan, b.plan));
  return [
    ...of(PlanState.active),
    ...of(PlanState.planned).reversed,
    ...of(PlanState.finished),
  ];
}

/// Which plan is shown first: the active one, else the next that is planned, else the newest. Null
/// without any.
PlanProgress? firstPlan(List<PlanProgress> plans) => inRow(plans).firstOrNull;
