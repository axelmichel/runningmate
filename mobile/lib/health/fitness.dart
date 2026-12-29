/// Fitness, fatigue, form and VO2max, calculated as in `app/src-tauri/src/analysis` of the desktop
/// app (`fitness.rs`, `cardio.rs`; `docs/metrics/fitness.md`).
library;

import 'dart:math';

import 'daily.dart';
import 'period.dart';
import 'splits.dart';
import 'training_effect.dart';
import 'values.dart';

/// How far the trend, the VO2max and the comparison of the effect score go back.
const historyDays = 90;

/// The load of an activity, weighted by its sport; null without a split with heart rate and pace.
double? loadOf(SportFamily family, List<Split> splits) {
  final counted = [
    for (final split in splits)
      if (split.bpm > 0 && split.pace > 0) split,
  ];
  if (counted.isEmpty) return null;
  final load = mean([
    for (final split in counted)
      if (split.speed case final speed?) split.bpm * split.pace / (speed + 1),
  ]);
  final weight = switch (family) {
    SportFamily.running => 1.0,
    SportFamily.cycling => 0.8,
    SportFamily.walking || SportFamily.other => 0.5,
  };
  return (load ?? 0) * weight;
}

/// The day of [time] in UTC, as the desktop app groups the training.
DateTime trainingDay(DateTime time) {
  final utc = time.toUtc();
  return DateTime.utc(utc.year, utc.month, utc.day);
}

class FitnessDay {
  const FitnessDay(this.day, this.fitness, this.fatigue);

  /// A [trainingDay].
  final DateTime day;
  final double fitness;
  final double fatigue;

  double get form => fitness - fatigue;
}

/// The curve over all days with training, from the first on; a day without does not move it.
List<FitnessDay> fitnessCurve(Iterable<({DateTime day, double load})> loads) {
  final days = <DateTime, double>{};
  for (final (:day, :load) in loads) {
    days.update(day, (sum) => sum + load, ifAbsent: () => load);
  }
  if (days.isEmpty) return const [];
  final sorted = days.keys.toList()..sort();
  var fitness = days[sorted.first]!;
  var fatigue = fitness;
  return [
    for (final day in sorted)
      FitnessDay(
        day,
        fitness += (days[day]! - fitness) / 42,
        fatigue += (days[day]! - fatigue) / 7,
      ),
  ];
}

/// What form as a share of fitness says, in the zones of Joe Friel.
enum FormZone {
  highRisk(-30),
  optimal(-10),
  grey(5),
  fresh(20),
  transition(double.infinity);

  const FormZone(this.end);

  /// In percent; a value there belongs to the next zone.
  final double end;

  /// Null without fitness.
  static FormZone? of(FitnessDay day) => day.fitness <= 0
      ? null
      : values.firstWhere((zone) => day.form / day.fitness * 100 < zone.end);
}

/// A shorter run says little about endurance.
const _shortestRun = 3.0;

/// Where a VO2max comes from (ADR-0020). The desktop app also knows that of Garmin, the mean of both
/// and the one entered in its profile.
enum Vo2maxSource {
  appleHealth,

  /// Estimated from the heart rate of the runs.
  heartRate,
}

typedef Vo2max = ({double value, Vo2maxSource source});

/// The VO2max in effect on [day]: the [measured] one, the latest of Apple Health up to then, if it is
/// at most [historyDays] old, else what the heart rate of [runs] tells. They are those of the
/// [historyDays] before. The desktop app has the same in `analysis/cardio.rs`, and
/// `tests/fixtures/cardio/vo2max.expected.json` there is checked by both.
Vo2max? currentVo2max(
  Iterable<Summary> runs,
  HeartRateBasis basis, {
  required DateTime day,
  Measured? measured,
}) {
  if (measured != null &&
      measured.value > 0 &&
      !measured.day.isBefore(daysAfter(day, -historyDays))) {
    return (value: measured.value, source: Vo2maxSource.appleHealth);
  }
  final estimated = _median([
    for (final run in runs)
      if (run.kilometers >= _shortestRun) ?_vo2maxOfRun(run.splits, basis),
  ]);
  return estimated == null
      ? null
      : (value: estimated, source: Vo2maxSource.heartRate);
}

/// The VO2max one run tells, from its whole kilometres after the first, the warm-up: the oxygen the
/// speed takes on the flat (ACSM, 3.5 + 0.2 · m/min), over the share of the heart rate reserve. Only
/// from half of the reserve to 95 % of it the heart rate says how much oxygen is used.
double? _vo2maxOfRun(List<Split> splits, HeartRateBasis basis) => _median([
  for (final split in splits.skip(1))
    if (split case Split(:final bpm, :final speed?, kilometers: >= 1)
        when bpm > 0 && speed > 0)
      if (basis.intensity(bpm.toDouble()) case final intensity
          when intensity >= 0.5 && intensity <= 0.95)
        (3.5 + 0.2 * speed * 60) / intensity,
]);

/// The mean of the two in the middle for an even number of values; null without any.
double? _median(List<double> values) {
  if (values.isEmpty) return null;
  final sorted = [...values]..sort();
  final middle = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[middle]
      : (sorted[middle - 1] + sorted[middle]) / 2;
}

/// Fewer runs give no VDOT.
const _fewestRuns = 3;

/// The VDOT, the number the paces of a training plan go by: the VO2max it takes to cover [meters] in
/// [seconds] at full effort; null if that is not plausible.
double? vdot(double meters, double seconds) {
  if (meters <= 0 || seconds <= 0) return null;
  final minutes = seconds / 60;
  final speed = meters / minutes;
  final cost = -4.60 + 0.182258 * speed + 0.000104 * speed * speed;
  final share =
      0.8 +
      0.1894393 * exp(-0.012778 * minutes) +
      0.2989558 * exp(-0.1932605 * minutes);
  final value = cost / share;
  return value >= 15 && value <= 85 ? value : null;
}

/// The 90th percentile of the VDOT of single runs; null if there are too few.
double? estimatedVdot(List<double> values) {
  if (values.length < _fewestRuns) return null;
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * 0.9).round()];
}

/// The VDOT [runs] tell.
double? vdotOf(Iterable<Summary> runs) => estimatedVdot([
  for (final run in runs)
    if (run.kilometers >= _shortestRun)
      ?vdot(run.kilometers * 1000, run.movingSeconds),
]);
