/// The heart rate zones, as `resolve_zones` in `db/users.rs` of the desktop app has them.
library;

import 'dart:math';

import '../health/heart_range.dart';
import '../health/training_effect.dart';

/// How the zones are set.
enum ZoneMethod {
  /// Shares of the maximum heart rate.
  percentMax,

  /// Shares of the range between the resting heart rate of Apple Health and the maximum, on top of
  /// the resting one.
  karvonen,

  /// Own upper bounds.
  custom,
}

/// Where zone 1 starts and the upper bounds of zones 1 to 5, in bpm.
class ZoneBounds {
  const ZoneBounds(this.floor, this.upper);

  final int floor;
  final List<int> upper;

  /// From and to of each zone.
  List<({int from, int to})> get ranges => [
    for (final (index, bound) in upper.indexed)
      (from: index == 0 ? floor : upper[index - 1] + 1, to: bound),
  ];
}

/// The index of the zone of [bpm]: the first whose upper bound it does not exceed, else the last.
int zoneOf(double bpm, ZoneBounds bounds) {
  final index = bounds.upper.indexWhere((bound) => bpm <= bound);
  return index < 0 ? bounds.upper.length - 1 : index;
}

/// A longer time without a heart rate counts in no zone.
const _longestStep = 30;

/// The seconds in each zone, as `analysis/zones.rs` of the desktop app counts them: each heart rate
/// for the time since the one before it.
List<double> secondsInZones(Iterable<Sample> steps, ZoneBounds bounds) {
  final result = List.filled(bounds.upper.length, 0.0);
  for (final (:bpm, :seconds) in steps) {
    if (bpm != null && bpm > 0 && seconds > 0 && seconds <= _longestStep) {
      result[zoneOf(bpm, bounds)] += seconds;
    }
  }
  return result;
}

const _percents = [60, 70, 80, 90, 100];

/// Where zone 1 starts after Karvonen.
const _floorPercent = 50;

int _at(int percent, int base, int max) => base + (max - base) * percent ~/ 100;

/// The shares of the range from [base] up to [max], rounded down.
List<int> _sharesOf(int base, int max) => [
  for (final percent in _percents) _at(percent, base, max),
];

/// The heart rate [bpm]; null if it is missing. The desktop app stores 0 for a missing one.
int? knownHeartRate(int? bpm) => bpm != null && bpm > 0 ? bpm : null;

/// The zones of [method]; null for own bounds without any. Except after Karvonen zone 1 starts at the
/// minimum of the [range], at the latest where it ends.
ZoneBounds? resolveZones(
  ZoneMethod method, {
  required HeartRange range,
  required Resting resting,
  List<int>? custom,
}) {
  ZoneBounds fromMinimum(List<int> upper) =>
      ZoneBounds(min(range.min, upper.first), upper);
  return switch (method) {
    ZoneMethod.custom => custom == null ? null : fromMinimum(custom),
    ZoneMethod.percentMax => fromMinimum(_sharesOf(0, range.max)),
    ZoneMethod.karvonen => ZoneBounds(
      _at(_floorPercent, resting.bpm, range.max),
      _sharesOf(resting.bpm, range.max),
    ),
  };
}

/// Own bounds to begin with, from the maximum of the [range].
List<int> suggestedBounds(HeartRange range) => _sharesOf(0, range.max);

/// The lowest and the highest own bound.
const lowestBound = 40;
const highestBound = 240;

/// Whether own bounds lie within their limits, each above the one before.
bool validBounds(List<int> upper) =>
    upper.length == _percents.length &&
    upper.first >= lowestBound &&
    upper.last <= highestBound &&
    [for (var i = 1; i < upper.length; i++) upper[i] > upper[i - 1]]
        .every((above) => above);

/// The age in whole years on [today]. Born on February 29, one gets older on March 1 in other
/// years.
int ageOn(DateTime birthday, DateTime today) {
  final years = today.year - birthday.year;
  final reached =
      today.month > birthday.month ||
      today.month == birthday.month && today.day >= birthday.day;
  return reached ? years : years - 1;
}
