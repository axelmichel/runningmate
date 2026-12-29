/// Fitness, fatigue, form and VO2max, calculated as in `app/src-tauri/src/analysis` of the desktop
/// app (`fitness.rs`, `cardio.rs`; `docs/metrics/fitness.md`).
library;

import 'dart:math';

import 'daily.dart';
import 'period.dart';
import 'splits.dart';
import 'training_effect.dart';

/// How far the trend, the VO2max and the comparison of the effect score go back.
const historyDays = 90;

/// The day of [time] by the clock of the iPhone, at midnight in UTC: so every day has 24 hours, also
/// when the clocks change.
DateTime trainingDay(DateTime time) {
  final local = time.toLocal();
  return DateTime.utc(local.year, local.month, local.day);
}

/// The load of each [trainingDay]: the sum of the peak EPOCs of its activities, whatever their sport.
/// Those without heart rate have none and add nothing.
Map<DateTime, double> dailyLoads(
  Iterable<({DateTime start, double? peakEpoc})> activities,
) {
  final loads = <DateTime, double>{};
  for (final (:start, :peakEpoc) in activities) {
    if (peakEpoc == null) continue;
    loads.update(
      trainingDay(start),
      (sum) => sum + peakEpoc,
      ifAbsent: () => peakEpoc,
    );
  }
  return loads;
}

class FitnessDay {
  const FitnessDay(this.day, this.fitness, this.fatigue);

  /// A [trainingDay].
  final DateTime day;
  final double fitness;
  final double fatigue;

  double get form => fitness - fatigue;
}

/// The averages of the [dailyLoads] over about 42 (fitness) and 7 (fatigue) days. They start at 0
/// before the first day with a load and move on every day up to [end]; a day without one has load 0.
List<FitnessDay> fitnessCurve(
  Map<DateTime, double> loads, {
  required DateTime end,
}) {
  final days = [
    for (final MapEntry(key: day, value: load) in loads.entries)
      if (load > 0) day,
  ]..sort();
  if (days.isEmpty) return const [];
  const next = Duration(days: 1);
  var (fitness, fatigue) = (0.0, 0.0);
  return [
    for (var day = days.first; !day.isAfter(end); day = day.add(next))
      FitnessDay(
        day,
        fitness += ((loads[day] ?? 0) - fitness) / 42,
        fatigue += ((loads[day] ?? 0) - fatigue) / 7,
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
