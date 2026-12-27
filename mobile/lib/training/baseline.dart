/// Where a plan starts from: the runs of the last six months. The desktop app works out the same in
/// `app/src-tauri/src/training/baseline.rs`: a change here belongs there, too.
library;

import 'dart:math';

import '../health/fitness.dart';
import '../health/splits.dart';
import '../health/summary_reader.dart';
import '../health/values.dart';

const _recentWeeks = 8;
const _allWeeks = 26;

/// Weeks of runs a plan that is adapted takes its volume from.
const _lastWeeks = 3;

/// The distances in km the fastest stretch of a run is taken over. The desktop app also has 1 km, which
/// is too short for a VO2max.
const _stretches = [5.0, 10.0, 21.0, 42.0];

/// Minutes per km nobody runs faster.
const _fastestPace = 3.0;

/// The first moment of the time that counts at [now]; it does not count itself.
DateTime baselineFrom(DateTime now) =>
    now.subtract(const Duration(days: 7 * _allWeeks));

/// The km the desktop app has of an activity: along the route, else those of the activity.
double kilometersOnMac(PastActivity past) => past.summary.splits.isNotEmpty
    ? past.summary.kilometers
    : (past.activity.distanceMeters ?? 0) / 1000;

class Baseline {
  const Baseline({
    this.weekly = 0,
    this.weeklyLong = 0,
    this.weeklyNow = 0,
    this.runsPerWeek = 0,
    this.longest = 0,
    this.runs = 0,
    this.vo2max,
    this.isMeasured = false,
  });

  /// Counts the runs among [past] up to [now]. [measured] is the VO2max for someone whose runs do not
  /// tell it.
  factory Baseline.of(
    Iterable<PastActivity> past, {
    required DateTime now,
    double? measured,
  }) {
    final from = baselineFrom(now);
    final recentFrom = now.subtract(const Duration(days: 7 * _recentWeeks));
    final runs = [
      for (final one in past)
        if (familyOnMac(one.activity.sport) == SportFamily.running &&
            one.activity.start.isAfter(from) &&
            !one.activity.start.isAfter(now))
          one,
    ];
    final all = [for (final run in runs) kilometersOnMac(run)];
    final recent = [
      for (final (index, run) in runs.indexed)
        if (run.activity.start.isAfter(recentFrom)) all[index],
    ];
    final lastFrom = now.subtract(const Duration(days: 7 * _lastWeeks));
    double sum(List<double> values) => values.fold(0, (sum, km) => sum + km);
    final longestRecent = recent.fold(0.0, max);
    // Whole runs are rarely run at full effort, so what they say is too low for someone who mostly runs
    // easily; the fastest stretch of a run is closer to a race.
    final estimated = [
      ?vo2maxOf([for (final run in runs) run.summary]),
      for (final run in runs)
        for (final length in _stretches)
          if (bestPace(run.summary.splits, length) case final pace?
              when pace >= _fastestPace)
            ?vdot(length * 1000, pace * 60 * length),
    ].fold<double?>(null, (best, value) => max(best ?? value, value));
    return Baseline(
      weekly: sum(recent) / _recentWeeks,
      weeklyLong: sum(all) / _allWeeks,
      weeklyNow:
          sum([
            for (final (index, run) in runs.indexed)
              if (!run.activity.start.isBefore(lastFrom)) all[index],
          ]) /
          _lastWeeks,
      runsPerWeek: recent.length / _recentWeeks,
      longest: longestRecent > 0 ? longestRecent : all.fold(0.0, max),
      runs: runs.length,
      vo2max: estimated ?? measured,
      isMeasured: estimated == null && measured != null,
    );
  }

  /// What was stored with a plan by [toJson]. What is missing counts as nothing, as in the desktop app.
  factory Baseline.fromJson(Object? json) {
    final values = json is Map ? json : const <String, Object?>{};
    double number(String name) => switch (values[name]) {
      final num value => value.toDouble(),
      _ => 0,
    };
    return Baseline(
      weekly: number('weeklyKm'),
      weeklyLong: number('weeklyKmLong'),
      runsPerWeek: number('runsPerWeek'),
      longest: number('longestKm'),
      runs: number('runs').round(),
      vo2max: switch (values['vdot']) {
        final num value => value.toDouble(),
        _ => null,
      },
      isMeasured: values['vdotFromProfile'] == true,
    );
  }

  /// Km a week over the last 8 weeks, and over the last 26.
  final double weekly;
  final double weeklyLong;

  /// Km a week over the last 3 weeks. Only for a plan that is adapted, so it is not stored.
  final double weeklyNow;

  /// Over the last 8 weeks.
  final double runsPerWeek;

  /// The km of the longest run of the last 8 weeks, or of the 26 if there was none.
  final double longest;

  /// In the last 26 weeks.
  final int runs;

  /// From the runs: the higher one of what whole runs and their fastest stretches say. Else what was
  /// measured; null without both.
  final double? vo2max;

  /// Whether [vo2max] is not from the runs.
  final bool isMeasured;

  /// As the desktop app stores it with a plan. It adds fitness and form, which no plan depends on and
  /// nothing shows; here they would need the routes of all activities there ever were.
  Map<String, Object?> toJson() => {
    'weeklyKm': weekly,
    'weeklyKmLong': weeklyLong,
    'runsPerWeek': runsPerWeek,
    'longestKm': longest,
    'runs': runs,
    'vdot': vo2max,
    'vdotFromProfile': isMeasured,
    'fitness': null,
    'form': null,
  };
}

/// Minutes per km of the fastest splits in a row that cover [kilometers]; null if none do. As
/// `best_segments` in `app/src-tauri/src/importer/segments.rs`.
double? bestPace(List<Split> splits, double kilometers) {
  double? best;
  for (var first = 0; first < splits.length; first++) {
    var (covered, minutes) = (0.0, 0.0);
    for (final split in splits.skip(first)) {
      // One without time cannot be part of it.
      if (split.pace <= 0) break;
      covered += split.kilometers;
      minutes += split.pace * split.kilometers;
      if (covered < kilometers) continue;
      best = min(best ?? double.infinity, minutes / covered);
      break;
    }
  }
  return best;
}
