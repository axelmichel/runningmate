/// Builds a running plan from fixed rules, after the usual plans (Daniels, Pfitzinger, Higdon):
/// phases from base to taper, a weekly volume that grows by at most 10 % with an easier week every
/// fourth week, a long run, and one or two hard sessions a week that never follow each other. The
/// desktop app builds the same in `app/src-tauri/src/training/generator.rs`: a change here belongs
/// there, too.
library;

import 'dart:math';

import '../health/period.dart';
import 'baseline.dart';
import 'matching.dart';
import 'paces.dart';
import 'plan.dart';

/// A plan starts with at least this many km a week.
const _leastWeek = 10.0;

/// How the volume grows from week to week.
const planGrowth = 1.10;

/// Of an easier week, as a share of the week before.
const _easier = 0.75;

/// How many km longer the long run may get from one week to the next.
const longStep = 2.0;

/// The shortest easy run in km.
const _leastEasy = 3.0;

/// The km to warm up and cool down around the work of a hard session.
const _leastAround = 2.0;
const _mostAround = 3.5;

/// The share of the km of a week that the work of one hard session may take.
const _workShare = 0.2;

/// How much more VO2max a target time may ask for before it is ambitious.
const _ambitious = 5.0;

/// The longest plan.
const mostWeeks = 52;

/// The shortest and the longest race in km.
const leastRace = 1.0;
const mostRace = 100.0;

/// What a [PlanInput] lacks for a plan.
enum PlanGap { distance, targetTime, weeks, days, longDay }

/// What the user wants to train for, and when.
class PlanInput {
  const PlanInput({
    required this.target,
    this.kilometers,
    this.targetSeconds,
    required this.start,
    required this.weeks,
    required this.days,
    required this.longDay,
  });

  final TrainingTarget target;

  /// Of the race; null without one.
  final double? kilometers;

  /// Aimed for in the race.
  final int? targetSeconds;

  /// The first day, local midnight.
  final DateTime start;
  final int weeks;

  /// The weekdays to train on, from 0 for Monday on.
  final List<int> days;

  /// The weekday of the long run and the race.
  final int longDay;

  Set<PlanGap> get gaps {
    final km = kilometers;
    final isRace = target == TrainingTarget.race;
    return {
      if (isRace
          ? km == null || !(km >= leastRace && km <= mostRace)
          : km != null)
        PlanGap.distance,
      if (targetSeconds case final seconds? when !isRace || seconds <= 0)
        PlanGap.targetTime,
      if (weeks < 1 || weeks > mostWeeks) PlanGap.weeks,
      if (days.isEmpty || days.any((day) => day < 0 || day > 6)) PlanGap.days,
      if (!days.contains(longDay)) PlanGap.longDay,
    };
  }
}

/// A session as it is planned.
typedef SessionDraft = ({
  DateTime day,

  /// Of the plan, from 0 on.
  int week,
  Phase phase,
  SessionKind kind,

  /// With warming up and cooling down.
  double kilometers,

  /// Of the run, or of the work of a tempo or interval session.
  PaceRange? pace,
  Structure? structure,
});

/// What may make a plan less good. None of it keeps it from being made.
sealed class PlanWarning {
  const PlanWarning();
}

/// Fewer than the [weeks] that are usual for the distance.
class TooShort extends PlanWarning {
  const TooShort(this.weeks);

  final int weeks;
}

/// The last weeks had far less than the [kilometers] a week the distance needs.
class LowVolume extends PlanWarning {
  const LowVolume(this.kilometers);

  final double kilometers;
}

/// Nothing says how fast the user can run.
class NoPaces extends PlanWarning {
  const NoPaces();
}

/// The target time needs a [vo2max] well above that of the user.
class Ambitious extends PlanWarning {
  const Ambitious(this.vo2max);

  final double vo2max;
}

class PlanPreview {
  const PlanPreview({
    required this.sessions,
    required this.warnings,
    required this.end,
    required this.vo2max,
    required this.racePace,
  });

  /// By day.
  final List<SessionDraft> sessions;

  /// In the order in which they are shown.
  final List<PlanWarning> warnings;

  /// The day of the race, or the last one of the plan.
  final DateTime end;

  /// What the paces of the training come from; null if there are none.
  final double? vo2max;

  /// Seconds per km aimed for in the race.
  final double? racePace;
}

/// Where a plan that is adapted goes on: in this [week], with this volume.
typedef Resume = ({int week, double kilometers, double longest});

/// What depends on the distance of the race.
typedef DistanceRules = ({
  double peak,
  double mostLong,
  int leastWeeks,

  /// The km a week it usually builds on.
  double needed,
  int taperWeeks,

  /// The share of a week for the long run, with four or more days of training.
  double longShare,

  /// Whether it is trained for at marathon pace rather than with intervals.
  bool isEndurance,
});

DistanceRules rulesOf(TrainingTarget target, double kilometers) {
  DistanceRules rule(
    double peak,
    double mostLong,
    int leastWeeks,
    double needed,
    int taperWeeks,
    double longShare, {
    bool isEndurance = false,
  }) => (
    peak: peak,
    mostLong: mostLong,
    leastWeeks: leastWeeks,
    needed: needed,
    taperWeeks: taperWeeks,
    longShare: longShare,
    isEndurance: isEndurance,
  );
  return switch (target) {
    TrainingTarget.shape => rule(double.infinity, 16, 0, 0, 0, 0.30),
    TrainingTarget.fitness => rule(double.infinity, 18, 0, 0, 0, 0.30),
    TrainingTarget.race when kilometers <= 6 => rule(35, 14, 4, 10, 1, 0.30),
    TrainingTarget.race when kilometers <= 12 => rule(45, 17, 6, 15, 1, 0.30),
    TrainingTarget.race when kilometers <= 25 => rule(
      55,
      21,
      8,
      20,
      2,
      0.35,
      isEndurance: true,
    ),
    TrainingTarget.race => rule(70, 32, 12, 30, 2, 0.42, isEndurance: true),
  };
}

/// The phase of every week.
List<Phase> phasesOf(TrainingTarget target, int weeks, DistanceRules rules) {
  if (target != TrainingTarget.race) {
    return [
      for (var week = 1; week <= weeks; week++)
        week % 4 == 0 ? Phase.recovery : Phase.build,
    ];
  }
  final taper = max(1, min(rules.taperWeeks, weeks - 1));
  final rest = weeks - taper;
  final peak = (rest * 0.2).round();
  final build = (rest * 0.4).round();
  return [
    ...List.filled(rest - peak - build, Phase.base),
    ...List.filled(build, Phase.build),
    ...List.filled(peak, Phase.peak),
    ...List.filled(taper, Phase.taper),
  ];
}

/// The km a week a plan starts with.
double startOf(Baseline baseline) =>
    [baseline.weekly, baseline.weeklyLong * 0.8, _leastWeek].reduce(max);

/// The planned km of every week; null for those before [resume].
List<double?> volumesOf(
  List<Phase> phases,
  TrainingTarget target, {
  required double start,
  required double peak,
  Resume? resume,
}) {
  final first = resume?.week ?? 0;
  final taperFrom = switch (phases.indexOf(Phase.taper)) {
    -1 => phases.length,
    final index => index,
  };
  final taperWeeks = phases.length - taperFrom;
  var level = resume?.kilometers ?? start;
  double volume(int week) {
    switch (phases[week]) {
      case Phase.taper:
        // Two weeks go down to 75 % and then to 55 %, one to 60 %.
        final isLast = week == phases.length - 1;
        return level *
            (taperWeeks == 1
                ? 0.6
                : isLast
                ? 0.55
                : _easier);
      case Phase.recovery:
        return level * _easier;
      case _
          when target == TrainingTarget.race &&
              (week + 1) % 4 == 0 &&
              week + 1 < taperFrom:
        return level * _easier;
      case _:
        if (week > first) level = min(level * planGrowth, max(peak, level));
        return level;
    }
  }

  return [
    for (var week = 0; week < phases.length; week++)
      week < first ? null : volume(week),
  ];
}

/// The shortest distance between two weekdays, also over the weekend.
int _apart(int a, int b) {
  final days = (a - b).abs();
  return min(days, 7 - days);
}

/// Up to [count] weekdays for hard sessions, none of them next to the long run or to each other.
List<int> _hardDays(List<int> days, int longDay, int count) {
  final chosen = <int>[];
  while (chosen.length < count) {
    // The one farthest from the long run and the other hard days, the earliest of equal ones.
    int? best;
    var bestGap = 1;
    for (final day in days) {
      final gap = [
        longDay,
        ...chosen,
      ].map((other) => _apart(day, other)).reduce(min);
      if (gap > bestGap) (best, bestGap) = (day, gap);
    }
    if (best == null) break;
    chosen.add(best);
  }
  return chosen..sort();
}

/// How many hard sessions a week of [phase] has.
int _hardCount(TrainingTarget target, Phase phase, int days) {
  final most = switch (days) {
    0 || 1 => 0,
    2 || 3 => 1,
    _ => 2,
  };
  return switch ((target, phase)) {
    (_, Phase.recovery) => 0,
    (TrainingTarget.shape, _) || (_, Phase.base || Phase.taper) => min(most, 1),
    _ => most,
  };
}

typedef _Hard = (SessionKind kind, Structure structure, PaceRange? pace);

/// A tempo or interval session. [progress] goes from 0 to 1 within a phase.
_Hard _hardSession(
  TrainingTarget target,
  Phase phase,
  int slot,
  double progress, {
  required bool isEndurance,
  required Paces? paces,
  required PaceRange? racePace,
}) {
  int from(double first, double last) =>
      (first + (last - first) * progress).round();
  _Hard timed(int reps, int minutes, {int rest = 120}) => (
    SessionKind.tempo,
    (reps: reps, metres: null, seconds: minutes * 60, rest: rest),
    paces?.threshold,
  );
  Structure metres(int reps, int metres, int rest) =>
      (reps: reps, metres: metres, seconds: null, rest: rest);
  return switch ((target, phase, slot)) {
    (TrainingTarget.shape, _, _) => timed(from(3, 5), 4),
    (TrainingTarget.fitness, _, 0) => (
      SessionKind.intervals,
      metres(from(5, 8), 800, 120),
      paces?.interval,
    ),
    (TrainingTarget.fitness, _, _) => timed(from(2, 3), 10),
    (_, Phase.base, _) => timed(from(2, 3), from(8, 10)),
    (_, Phase.build, 0) => timed(from(3, 4), 10),
    (_, Phase.build, _) when isEndurance => (
      SessionKind.tempo,
      metres(from(2, 3), 3000, 120),
      paces?.marathon,
    ),
    (_, Phase.build, _) => (
      SessionKind.intervals,
      metres(from(5, 6), 1000, 180),
      paces?.interval,
    ),
    (_, Phase.peak, 0) when isEndurance => (
      SessionKind.tempo,
      metres(from(2, 3), 4000, 120),
      racePace ?? paces?.marathon,
    ),
    (_, Phase.peak, 0) => (
      SessionKind.intervals,
      metres(from(4, 5), 1600, 180),
      racePace ?? paces?.interval,
    ),
    (_, Phase.peak, _) => timed(1, 20, rest: 0),
    _ when isEndurance => (
      SessionKind.intervals,
      metres(3, 2000, 180),
      racePace ?? paces?.threshold,
    ),
    _ => (
      SessionKind.intervals,
      metres(4, 1000, 180),
      racePace ?? paces?.interval,
    ),
  };
}

/// [structure] with fewer or shorter repetitions, so that its work stays within [most] km.
Structure fitted(Structure structure, double? pace, double most) {
  final work = workKilometers(structure, pace);
  if (work <= most) return structure;
  final (:reps, :metres, :seconds, :rest) = structure;
  final fewer = (
    reps: max(1, (reps * most / work).floor()),
    metres: metres,
    seconds: seconds,
    rest: rest,
  );
  final left = workKilometers(fewer, pace);
  if (seconds == null || left <= most) return fewer;
  // A single one can still be shorter, 5 minutes at the least.
  return (
    reps: fewer.reps,
    metres: metres,
    seconds: max(5, (seconds * (most / left) / 60).floor()) * 60,
    rest: rest,
  );
}

double _roundHalf(double kilometers) => (kilometers * 2).round() / 2;

SessionDraft _longer(SessionDraft session, double by) => (
  day: session.day,
  week: session.week,
  phase: session.phase,
  kind: session.kind,
  kilometers: session.kilometers + by,
  pace: session.pace,
  structure: session.structure,
);

/// Makes the long run half a km longer than any other session of the week if a small week leaves it
/// shorter: warming up and cooling down do not shrink with the week. The easy runs get shorter for it.
void _makeLongTheLongest(List<SessionDraft> sessions) {
  final long = sessions.indexWhere(
    (session) => session.kind == SessionKind.long,
  );
  final others = [
    for (final (index, session) in sessions.indexed)
      if (index != long) session.kilometers,
  ].fold(0.0, max);
  final missing = others + 0.5 - sessions[long].kilometers;
  if (missing <= 0) return;
  sessions[long] = _longer(sessions[long], missing);
  var left = missing;
  for (final (index, session) in sessions.indexed.toList()) {
    if (session.kind != SessionKind.easy &&
        session.kind != SessionKind.recovery) {
      continue;
    }
    final less = (session.kilometers - _leastEasy).clamp(0.0, left);
    sessions[index] = _longer(session, -less);
    left -= less;
  }
}

/// The plan for [input], which must have no [PlanInput.gaps], from [baseline] on; from the week of
/// [resume] on if it is given.
PlanPreview generate(Baseline baseline, PlanInput input, {Resume? resume}) {
  if (input.gaps case final gaps when gaps.isNotEmpty) {
    throw ArgumentError.value(gaps, 'input', 'is no plan yet');
  }
  final PlanInput(:target, :kilometers, :targetSeconds, :start, :longDay) =
      input;
  final isRace = target == TrainingTarget.race;
  final race = kilometers ?? 0;
  final rules = rulesOf(target, race);

  final wanted = wantedVo2max(kilometers, targetSeconds);
  final vo2max = trainingVo2max(baseline.vo2max, wanted);
  final warnings = [
    if (input.weeks < rules.leastWeeks) TooShort(rules.leastWeeks),
    if (baseline.weekly < rules.needed * 0.5) LowVolume(rules.needed),
    if (vo2max == null) const NoPaces(),
    if ((baseline.vo2max, wanted) case (final has?, final wants?)
        when wants > has + _ambitious)
      Ambitious(wants),
  ];
  final paces = vo2max == null ? null : pacesOf(vo2max);
  final racePace = isRace ? racePaceOf(race, targetSeconds, vo2max) : null;
  final raceRange = racePace == null ? null : paceAround(racePace, raceSpread);
  final easy = paces?.easy;
  final recovery = easy == null
      ? null
      : (fast: easy.slow - 10, slow: easy.slow + 20);

  final startWith = startOf(baseline);
  final phases = phasesOf(target, input.weeks, rules);
  final volumes = volumesOf(
    phases,
    target,
    start: startWith,
    peak: min(
      rules.peak,
      startWith * (target == TrainingTarget.shape ? 1.3 : 1.5),
    ),
    resume: resume,
  );
  final days = {...input.days}.toList()..sort();

  final sessions = <SessionDraft>[];
  var longest = max(resume?.longest ?? baseline.longest, 5.0);
  for (final (week, phase) in phases.indexed) {
    final volume = volumes[week];
    if (volume == null) continue;
    final dates = [
      for (var day = 0; day < 7; day++)
        if (daysAfter(start, 7 * week + day) case final date
            when days.contains(date.weekday - 1))
          date,
    ];
    DateTime on(int weekday) =>
        dates.firstWhere((date) => date.weekday - 1 == weekday);
    final same = phases.where((other) => other == phase).length;
    final before = phases.take(week).where((other) => other == phase).length;
    final progress = same > 1 ? before / (same - 1) : 0.5;
    SessionDraft draft(
      DateTime day,
      SessionKind kind,
      double kilometers,
      PaceRange? pace, [
      Structure? structure,
    ]) => (
      day: day,
      week: week,
      phase: phase,
      kind: kind,
      kilometers: kilometers,
      pace: pace,
      structure: structure,
    );
    double rounded(double kilometers) => max(1, _roundHalf(kilometers));

    // The week of the race: easy runs before it, nothing after it.
    if (isRace && week == input.weeks - 1) {
      final raceDay = on(longDay);
      final before = [
        for (final date in dates)
          if (date.isBefore(raceDay)) date,
      ];
      final each = ((volume - race) / max(1, before.length)).clamp(
        _leastEasy,
        6.0,
      );
      // At most three, the closest ones, but not on the day before.
      final picked = before.reversed
          .where(
            (date) => daysBetween(raceDay, date) >= 2 || before.length == 1,
          )
          .take(3)
          .toList();
      sessions.addAll([
        for (final date in picked.reversed)
          draft(date, SessionKind.recovery, rounded(each), recovery),
        draft(raceDay, SessionKind.race, race, raceRange),
      ]);
      continue;
    }

    final hard = _hardDays(
      days,
      longDay,
      _hardCount(target, phase, days.length),
    );
    // There is always one, also with a single day: that has no hard session.
    final share = rules.longShare + (days.length <= 3 ? 0.05 : 0);
    final long = max(
      _leastEasy,
      [volume * share, rules.mostLong, longest + longStep].reduce(min),
    );
    longest = max(longest, long);

    final ofWeek = <SessionDraft>[];
    var planned = long;
    for (final (slot, weekday) in hard.indexed) {
      final (kind, whole, pace) = _hardSession(
        target,
        phase,
        slot,
        progress,
        isEndurance: rules.isEndurance,
        paces: paces,
        racePace: raceRange,
      );
      final middle = pace == null ? null : (pace.fast + pace.slow) / 2;
      // They stay a small part of the week and shorter than the long run.
      final around = (volume * 0.25).clamp(_leastAround, _mostAround);
      final structure = fitted(
        whole,
        middle,
        max(1, min(volume * _workShare, long - around)),
      );
      final km = around + workKilometers(structure, middle);
      planned += km;
      ofWeek.add(draft(on(weekday), kind, rounded(km), pace, structure));
    }
    final easyDays = [
      for (final date in dates)
        if (date.weekday - 1 != longDay && !hard.contains(date.weekday - 1))
          date,
    ];
    // Fewer easy runs if the rest of the week is too little for all of them. The one right after the
    // long run goes last.
    final left = volume - planned;
    while (easyDays.isNotEmpty && left / easyDays.length < _leastEasy) {
      easyDays.removeAt(
        max(
          0,
          easyDays.indexWhere((date) => _apart(date.weekday - 1, longDay) != 1),
        ),
      );
    }
    for (final date in easyDays) {
      final each = left / easyDays.length;
      final isAfterLong = date.weekday - 1 == (longDay + 1) % 7;
      ofWeek.add(
        isAfterLong
            ? draft(
                date,
                SessionKind.recovery,
                rounded(max(_leastEasy, each * 0.8)),
                recovery,
              )
            : draft(
                date,
                SessionKind.easy,
                rounded(max(_leastEasy, each)),
                easy,
              ),
      );
    }
    ofWeek.add(draft(on(longDay), SessionKind.long, rounded(long), easy));
    _makeLongTheLongest(ofWeek);
    longest = ofWeek
        .where((session) => session.kind == SessionKind.long)
        .fold(longest, (longest, run) => max(longest, run.kilometers));
    sessions.addAll(ofWeek..sort((a, b) => a.day.compareTo(b.day)));
  }

  return PlanPreview(
    sessions: sessions,
    warnings: warnings,
    end: isRace ? sessions.last.day : daysAfter(start, 7 * input.weeks - 1),
    vo2max: vo2max,
    racePace: racePace,
  );
}
