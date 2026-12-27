/// Which run did which session, and whether it did what the session was for. The desktop app works out
/// the same in `app/src-tauri/src/training/matching.rs`: a change here belongs there, too.
library;

import 'dart:math';

import '../health/splits.dart';

/// Below this share of the planned km a run only did part of the session.
const _partial = 0.8;

/// Above this share an easy run went on too long.
const _tooLong = 1.3;

/// Seconds per km faster than the easy range before an easy run counts as too hard.
const _easyMargin = 10;

/// Seconds per km slower than planned before the work of a tempo or interval run counts as too easy.
const _workMargin = 15;

/// A race is done from this share of its distance on, as GPS measures a little short.
const _raceDone = 0.97;

/// Shorter splits say little: only the last one of a run is.
const _wholeKilometer = 0.9;

enum SessionKind {
  easy,
  recovery,
  long,
  tempo,
  intervals,
  race;

  /// Whether it is to be run slowly.
  bool get isEasy => switch (this) {
    easy || recovery || long => true,
    _ => false,
  };

  /// Whether it has fast parts, which its whole pace does not show.
  bool get hasWork => this == tempo || this == intervals;
}

/// Seconds per km; `fast` is the lower number.
typedef PaceRange = ({double fast, double slow});

/// The work of a tempo or interval session: `reps` times `metres` or `seconds`, with `rest` seconds of
/// jogging in between.
typedef Structure = ({int reps, int? metres, int? seconds, int rest});

enum Verdict {
  /// Still ahead, or today without a run yet.
  planned,
  done,

  /// Less than 80 % of the planned km.
  partial,

  /// An easy, recovery or long run that was too fast, too long or in too high a zone.
  tooHard,

  /// The work of a tempo or interval run was slower than planned.
  tooEasy,
  missed,
  skipped;

  /// Whether there was a run, but not as planned.
  bool get differs => switch (this) {
    partial || tooHard || tooEasy => true,
    _ => false,
  };
}

/// What a session asks for, as far as matching goes.
class Planned {
  const Planned({
    required this.day,
    required this.kind,
    required this.kilometers,
    this.pace,
    this.structure,
    this.isSkipped = false,
    this.activity,
    this.isUnlinked = false,
  });

  /// Local midnight.
  final DateTime day;
  final SessionKind kind;
  final double kilometers;
  final PaceRange? pace;
  final Structure? structure;
  final bool isSkipped;

  /// The id of the run linked by hand.
  final String? activity;

  /// No automatic match.
  final bool isUnlinked;
}

class MatchedRun {
  const MatchedRun({
    required this.id,
    required this.day,
    required this.kilometers,
    this.pace,
    this.bpm,
    this.splits = const [],
  });

  /// Of the activity.
  final String id;

  /// Local midnight.
  final DateTime day;
  final double kilometers;

  /// Seconds per km without pauses; null without distance or time.
  final double? pace;

  /// The average heart rate; null without any.
  final double? bpm;
  final List<Split> splits;
}

/// How a run did against its session.
typedef SessionCheck = ({
  Verdict verdict,

  /// Done km over planned km.
  double? ratio,

  /// Seconds per km of the fastest kilometres, as many as the session's work.
  double? workPace,

  /// The average heart rate was above zone 2.
  bool isAboveZoneTwo,

  /// It was faster than the range of an easy session, by more than the margin.
  bool isTooFast,

  /// It went on too long for an easy session.
  bool isTooLong,

  /// The fast parts of a tempo or interval session were too slow.
  bool isTooSlow,
});

/// The days from [other] to [one] by the calendar: days with a clock change are shorter or longer.
int daysBetween(DateTime one, DateTime other) => DateTime.utc(
  one.year,
  one.month,
  one.day,
).difference(DateTime.utc(other.year, other.month, other.day)).inDays;

/// The run (index into [runs]) each session took: its own link first, then a run on the same day, then
/// one a day before or after that no other session took. [runs] are oldest first.
List<int?> assign(List<Planned> sessions, List<MatchedRun> runs) {
  final taken = <int>{};
  final matched = <int?>[
    for (final session in sessions)
      switch (session.activity) {
        null => null,
        final id => switch (runs.indexWhere((run) => run.id == id)) {
          -1 => null,
          final index => index,
        },
      },
  ];
  taken.addAll(matched.nonNulls);
  // By day, and of one day as they come; the sort of Dart may mix equal ones.
  final order = [for (var i = 0; i < sessions.length; i++) i]
    ..sort((a, b) {
      final byDay = sessions[a].day.compareTo(sessions[b].day);
      return byDay != 0 ? byDay : a.compareTo(b);
    });
  for (final mostDays in const [0, 1]) {
    for (final i in order) {
      final session = sessions[i];
      if (matched[i] != null ||
          session.isSkipped ||
          session.isUnlinked ||
          session.activity != null) {
        continue;
      }
      int? best;
      var bestDays = 0;
      var bestGap = 0.0;
      for (final (index, run) in runs.indexed) {
        final days = daysBetween(run.day, session.day).abs();
        if (taken.contains(index) || days > mostDays) continue;
        final gap = (run.kilometers - session.kilometers).abs();
        // The first one if two are as close.
        if (best == null ||
            days < bestDays ||
            days == bestDays && gap < bestGap) {
          (best, bestDays, bestGap) = (index, days, gap);
        }
      }
      if (best == null) continue;
      taken.add(best);
      matched[i] = best;
    }
  }
  return matched;
}

/// Seconds per km of the fastest [count] splits; null without any.
double? bestSplits(List<Split> splits, int count) {
  final paces = [
    for (final split in splits)
      if (split.kilometers >= _wholeKilometer && split.pace > 0)
        split.pace * 60,
  ]..sort();
  if (paces.isEmpty) return null;
  final fastest = paces.take(count.clamp(1, paces.length));
  return fastest.reduce((a, b) => a + b) / fastest.length;
}

/// The km of the work of a session, at [pace] seconds per km if it is timed.
double workKilometers(Structure structure, double? pace) {
  final each = switch (structure) {
    (metres: final metres?, reps: _, seconds: _, rest: _) => metres / 1000,
    (seconds: final seconds?, reps: _, metres: _, rest: _) =>
      seconds / (pace ?? 330),
    _ => 0.0,
  };
  return structure.reps * each;
}

/// The number of kilometres the work of a session spans, for [bestSplits].
int workSplits(Planned session) {
  final structure = session.structure;
  if (structure == null) return 1;
  final pace = switch (session.pace) {
    (:final fast, :final slow) => (fast + slow) / 2,
    null => null,
  };
  return max(1, workKilometers(structure, pace).floor());
}

/// How [run] did against [session]. [workPace] is the pace of the fastest splits, for tempo and
/// interval runs; [zoneTwo] the upper bound of heart rate zone 2.
SessionCheck check(
  Planned session,
  MatchedRun? run, {
  required DateTime today,
  double? workPace,
  int? zoneTwo,
}) {
  if (run == null) {
    return (
      verdict: session.isSkipped
          ? Verdict.skipped
          : session.day.isBefore(today)
          ? Verdict.missed
          : Verdict.planned,
      ratio: null,
      workPace: null,
      isAboveZoneTwo: false,
      isTooFast: false,
      isTooLong: false,
      isTooSlow: false,
    );
  }
  final kind = session.kind;
  final ratio = session.kilometers > 0
      ? run.kilometers / session.kilometers
      : null;
  final isAboveZoneTwo = switch ((zoneTwo, run.bpm)) {
    (final bound?, final bpm?) => bpm > bound,
    _ => false,
  };
  final isEasy = kind.isEasy;
  final isTooFast =
      isEasy &&
      switch ((session.pace, run.pace)) {
        (final range?, final pace?) => pace < range.fast - _easyMargin,
        _ => false,
      };
  final isTooLong =
      isEasy && kind != SessionKind.long && ratio != null && ratio > _tooLong;
  final isTooSlow =
      kind.hasWork &&
      switch ((session.pace, workPace)) {
        (final range?, final pace?) => pace > range.slow + _workMargin,
        _ => false,
      };
  return (
    verdict: kind == SessionKind.race
        ? ratio == null || ratio >= _raceDone
              ? Verdict.done
              : Verdict.partial
        : ratio != null && ratio < _partial
        ? Verdict.partial
        : isEasy
        ? isTooFast || isTooLong || isAboveZoneTwo
              ? Verdict.tooHard
              : Verdict.done
        : isTooSlow
        ? Verdict.tooEasy
        : Verdict.done,
    ratio: ratio,
    workPace: workPace,
    isAboveZoneTwo: isAboveZoneTwo,
    isTooFast: isTooFast,
    isTooLong: isTooLong,
    isTooSlow: isTooSlow,
  );
}
