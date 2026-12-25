/// Fitness, fatigue, form and VO2max, calculated as in `app/src-tauri/src/analysis` of the desktop
/// app (`fitness.rs`, `cardio.rs`; `docs/metrics/fitness.md`).
library;

import 'dart:math';

import 'splits.dart';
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

/// Fewer runs give no estimate.
const _fewestRuns = 3;

/// The VO2max it takes to cover [meters] in [seconds] at full effort; null if that is not
/// plausible.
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

/// The 90th percentile of the values of single runs; null if there are too few.
double? estimatedVo2max(List<double> values) {
  if (values.length < _fewestRuns) return null;
  final sorted = [...values]..sort();
  return sorted[((sorted.length - 1) * 0.9).round()];
}

/// The VO2max estimated from [runs].
double? vo2maxOf(Iterable<Summary> runs) => estimatedVo2max([
  for (final run in runs)
    if (run.kilometers >= _shortestRun)
      ?vdot(run.kilometers * 1000, run.movingSeconds),
]);
