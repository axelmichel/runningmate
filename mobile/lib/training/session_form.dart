import 'dart:math';

import '../health/model.dart';
import '../health/period.dart';
import 'matching.dart';
import 'new_plan.dart';
import 'plan.dart';
import 'training.dart';

/// Which run is to count for a session: the one with the id [run], none if [isNone], else the one that
/// is matched automatically.
typedef RunChoice = ({String? run, bool isNone});

/// What a [SessionForm] still lacks.
enum SessionGap { distance, pace, repetitions, each }

typedef _Task = ({
  SessionKind kind,
  DateTime day,
  double? kilometers,
  PaceRange? pace,
  Structure? structure,
  String note,
});

/// A session of a plan while it is changed or added, by the rules of `session_week` and
/// `update_session` in `app/src-tauri/src/db/training.rs`.
class SessionForm {
  SessionForm.of(this._progress, SessionStatus status)
    : _before = status,
      kind = status.session.kind,
      day = status.session.day,
      kilometers = status.session.kilometers,
      fast = status.session.pace?.fast,
      slow = status.session.pace?.slow,
      note = status.session.note {
    if (status.session.structure case final structure?) _setWork(structure);
    _taskBefore = _task;
  }

  /// A new one in a [week] of the plan, from 0 on: on its first free day from today on, or on the last
  /// one if there is none.
  SessionForm.add(this._progress, int week)
    : kind = SessionKind.easy,
      day = _freeDay(_progress, week);

  static const mostKilometers = 200.0;

  /// The plan it is in, as it stands.
  PlanProgress get progress => _progress;
  PlanProgress _progress;

  /// The session as it is stored, null for a new one.
  SessionStatus? get before => _before;
  SessionStatus? _before;

  /// Goes on with what the plan is now: runs are read, and the Mac changes something. What is entered
  /// stays.
  void update(PlanProgress progress) {
    _progress = progress;
    _before =
        progress.sessions
            .where((status) => status.session.id == _before?.session.id)
            .firstOrNull ??
        _before;
  }

  SessionKind kind;

  /// Local midnight.
  DateTime day;
  double? kilometers;

  /// The ends of the pace in seconds per km.
  double? fast;
  double? slow;
  String note = '';

  /// What was picked, else what is stored.
  RunChoice get run => _run ?? _storedRun;
  set run(RunChoice run) => _run = run;
  RunChoice? _run;

  RunChoice get _storedRun => switch (_before) {
    SessionStatus(:final linkedRun?) => (run: linkedRun, isNone: false),
    final before => (run: null, isNone: before?.session.isUnlinked ?? false),
  };

  /// The fast parts, for a kind that has some. They begin as in the desktop app.
  int? reps = 4;
  int? rest = 120;
  double? _minutes = 10;
  int? _metres = 1000;
  bool? _isTimed;

  _Task? _taskBefore;

  /// Whether the fast parts are as long as a time instead of a distance. Those that are there stay so
  /// if the kind changes.
  bool get isTimed => _isTimed ?? kind == SessionKind.tempo;

  /// How long each fast part is: minutes if [isTimed], else metres.
  double? get each => isTimed ? _minutes : _metres?.toDouble();
  set each(double? value) =>
      isTimed ? _minutes = value : _metres = value?.round();

  void _setWork(Structure structure) {
    reps = structure.reps;
    rest = structure.rest;
    _isTimed = structure.metres == null;
    _metres = structure.metres ?? _metres;
    _minutes = structure.seconds == null ? _minutes : structure.seconds! / 60;
  }

  static DateTime _freeDay(PlanProgress progress, int week) {
    final start = daysAfter(progress.plan.start, 7 * week);
    final last = _lastDay(progress, null);
    final days = [
      for (var day = 0; day < 7; day++)
        if (daysAfter(start, day) case final day when !day.isAfter(last)) day,
    ];
    if (days.isEmpty) return last;
    return days
            .where(
              (day) =>
                  !day.isBefore(progress.today) &&
                  progress.sessions.every(
                    (status) => status.session.day != day,
                  ),
            )
            .firstOrNull ??
        days.last;
  }

  /// The day of the race, unless the session [without] this ID is the only one; then that of the last
  /// week. After it the plan is over.
  static DateTime _lastDay(PlanProgress progress, String? without) =>
      [
        for (final SessionStatus(:session) in progress.sessions)
          if (session.kind == SessionKind.race && session.id != without)
            session.day,
      ].fold(
        null,
        (DateTime? last, day) => last == null || day.isAfter(last) ? day : last,
      ) ??
      daysAfter(progress.plan.start, 7 * progress.plan.weeks - 1);

  /// The days to choose from. The one it is on is always among them.
  DateTime get firstDay {
    final start = progress.plan.start;
    return day.isBefore(start) ? day : start;
  }

  DateTime get lastDay {
    final last = _lastDay(progress, before?.session.id);
    return day.isAfter(last) ? day : last;
  }

  /// The week of the plan [day] is in, from 0 on.
  int get week => min(
    max(0, daysBetween(day, progress.plan.start)) ~/ 7,
    progress.plan.weeks - 1,
  );

  /// What to enter before it can be stored; null for nothing.
  SessionGap? get gap => switch (kilometers) {
    null => SessionGap.distance,
    > mostKilometers => SessionGap.distance,
    _ when (fast == null) != (slow == null) => SessionGap.pace,
    _ when kind.hasWork && reps == null => SessionGap.repetitions,
    _ when kind.hasWork && _structure == null => SessionGap.each,
    _ => null,
  };

  /// From the faster to the slower end, whichever was entered first; null without both.
  PaceRange? get _pace => switch ((fast, slow)) {
    (final fast?, final slow?) => (
      fast: min(fast, slow),
      slow: max(fast, slow),
    ),
    _ => null,
  };

  /// Null without fast parts, or if they have no length.
  Structure? get _structure {
    if (!kind.hasWork) return null;
    final seconds = isTimed ? ((_minutes ?? 0) * 60).round() : null;
    final metres = isTimed ? null : _metres ?? 0;
    if (seconds == 0 || metres == 0) return null;
    return (reps: reps ?? 0, metres: metres, seconds: seconds, rest: rest ?? 0);
  }

  _Task get _task => (
    kind: kind,
    day: day,
    kilometers: kilometers,
    pace: _pace,
    structure: _structure,
    note: note.trim(),
  );

  /// What changes in the stored session; empty if nothing does. Only a change of what it asks for makes
  /// it one that was changed by hand. A run chosen for a session means that it is not skipped.
  Map<String, Object?> get changes => {
    if (_task != _taskBefore) ...{
      'date': storedDay(day),
      'week': week,
      'kind': kind.name,
      'distance': kilometers,
      'pace': storedPace(_pace),
      'structure': storedStructure(_structure),
      'note': note.trim(),
      'edited': true,
    },
    if (_before == null || run != _storedRun) ...{
      'activity': switch (run.run) {
        final run? => linkTo(Origin.of(run)),
        null => null,
      },
      'unlinked': run.isNone,
      'skipped': false,
    },
  };

  /// The same for a session that is skipped, or not any longer. One that is has no run.
  Map<String, Object?> skipping(bool isSkipped) => {
    ...changes,
    'skipped': isSkipped,
    if (isSkipped) 'activity': null,
  };

  /// A new session as it is stored; without a phase of its week it is in the build phase, as in the
  /// desktop app.
  Map<String, dynamic> get added => {
    'plan': progress.plan.id,
    'phase':
        (progress.sessions
                    .where((status) => status.session.week == week)
                    .firstOrNull
                    ?.session
                    .phase ??
                Phase.build)
            .name,
    ...changes,
  };
}

/// The runs that can be chosen for a session: the one that is matched [automatic]ally, and the others
/// around its day, each with the session it did so far.
class RunChoices {
  const RunChoices(this.automatic, this.others);

  /// [sessions] are those of the plan, matched with [runs] as [PlanProgress.of] does it.
  factory RunChoices.of(
    SessionForm form,
    List<MatchedRun> runs,
    Map<String, String> linked,
  ) {
    final session = form.before!.session;
    final wanted = TrainingSession.tryParse((
      id: session.id,
      changed: 0,
      value: {
        ...session.value,
        'date': storedDay(form.day),
        'distance': form.kilometers ?? session.kilometers,
        'activity': null,
        'unlinked': false,
        'skipped': false,
      },
    ))!;
    // Also if it was just deleted.
    final sessions = [
      wanted,
      for (final SessionStatus(session: other) in form.progress.sessions)
        if (other.id != session.id) other,
    ]..sort(TrainingSession.inOrder);
    final assigned = assign([
      for (final session in sessions) plannedOf(session, linked),
    ], runs);
    final automatic = switch (assigned[sessions.indexOf(wanted)]) {
      final index? => runs[index],
      null => null,
    };
    final chosen = form.run.run;
    return RunChoices(automatic, [
      for (final run in runs)
        if (run.id == chosen ||
            run.id != automatic?.id &&
                daysBetween(run.day, form.day).abs() <= linkDays)
          (
            run,
            form.progress.sessions
                .where(
                  (status) =>
                      status.session.id != session.id &&
                      status.run?.id == run.id,
                )
                .firstOrNull
                ?.session,
          ),
    ]);
  }

  final MatchedRun? automatic;

  /// Oldest first.
  final List<(MatchedRun run, TrainingSession? other)> others;
}
