/// Distance, pace and grade-adjusted pace at every point of a route, as in
/// `app/src-tauri/src/importer/track.rs` of the desktop app (`docs/metrics/activity-data.md`).
library;

import 'dart:math';

import 'grade.dart';
import 'model.dart';
import 'values.dart';

/// The paces kept in minutes per kilometre, and the shortest step in metres that has one. For
/// sports without limits of their own, whatever is plausible for any of the others.
({double fastest, double slowest, double shortestStep}) paceLimits(
  SportFamily family,
) => switch (family) {
  SportFamily.running => (fastest: 3, slowest: 12, shortestStep: 0.5),
  SportFamily.cycling => (fastest: 0.5, slowest: 6, shortestStep: 5),
  SportFamily.walking => (fastest: 8, slowest: 25, shortestStep: 0.2),
  SportFamily.other => (fastest: 0.5, slowest: 25, shortestStep: 0.2),
};

/// Nothing recorded for longer than this is a pause.
const pauseSeconds = 10;

/// Every list has one entry per point of the route.
class Track {
  Track._({
    required this.seconds,
    required this.times,
    required this.steps,
    required this.distance,
    required this.speed,
    required this.pace,
    required this.costFactors,
    required this.gap,
  });

  factory Track(List<RoutePoint> route, SportFamily family) {
    final count = route.length;
    // Seconds since the point before; none for the first.
    final seconds = <double?>[
      for (var i = 0; i < count; i++)
        i == 0
            ? null
            : route[i].time.difference(route[i - 1].time).inMicroseconds / 1e6,
    ];
    final steps = [
      for (var i = 0; i < count; i++)
        i == 0 ? 0.0 : metersBetween(route[i - 1], route[i]),
    ];
    var total = 0.0;
    final distance = [for (final step in steps) total += step];

    // Exactly one second, as in the desktop app. Only the times are smoothed, so other gaps of about
    // a second give nearly the same pace, but for the four points after the one that ends a pause.
    final everySecond = seconds.where((time) => time == 1).length > count * 0.8;
    final times = everySecond ? _smoothed(seconds) : seconds;
    // Standing still takes the distance from the neighbours instead of an endless pace.
    final moved = _filled([for (final step in steps) step == 0 ? null : step]);
    final limits = paceLimits(family);
    double? paceAt(int i) {
      final (meters, time) = (moved[i], times[i]);
      if (meters == null || time == null || meters <= limits.shortestStep) {
        return null;
      }
      final pace = time / meters * 1000 / 60;
      return pace >= limits.fastest && pace <= limits.slowest ? pace : null;
    }

    final pace = [for (var i = 0; i < count; i++) paceAt(i)];
    final factors = _costFactors(route, distance, family);
    return Track._(
      seconds: seconds,
      times: times,
      steps: steps,
      distance: distance,
      speed: [
        for (var i = 0; i < count; i++)
          switch ((moved[i], times[i])) {
            (final meters?, final time?) when time > 0 => meters / time,
            _ => null,
          },
      ],
      pace: pace,
      costFactors: factors,
      gap: [
        for (var i = 0; i < count; i++)
          switch ((pace[i], factors[i])) {
            (final pace?, final factor?)
                when (seconds[i] ?? 0) <= pauseSeconds =>
              pace / factor,
            _ => null,
          },
      ],
    );
  }

  /// Seconds since the point before, null for the first; [times] are those speed and pace are
  /// calculated with, smoothed for a recording with a point every second.
  final List<double?> seconds;
  final List<double?> times;

  /// Metres since the point before.
  final List<double> steps;

  /// Metres since the first point.
  final List<double> distance;

  /// Metres per second, however plausible; null for the first point.
  final List<double?> speed;

  /// Minutes per kilometre; null where it is not plausible for the sport.
  final List<double?> pace;

  /// How much more the gradient costs than the flat; null like [gap], but for pauses and pace.
  final List<double?> costFactors;

  /// The grade-adjusted [pace]; null without a pace, after a pause, without altitude and for
  /// anything but runs and walks.
  final List<double?> gap;
}

/// The cost of the gradient, fitted through the points that have an altitude. One altitude alone
/// has no gradient.
List<double?> _costFactors(
  List<RoutePoint> route,
  List<double> distance,
  SportFamily family,
) {
  final result = List<double?>.filled(route.length, null);
  final known = [
    for (final (i, point) in route.indexed)
      if (point.altitude != null) i,
  ];
  if (known.length < 2) return result;
  final fitted = gradients(
    [for (final i in known) distance[i]],
    [for (final i in known) route[i].altitude!],
  );
  for (final (k, i) in known.indexed) {
    result[i] = costFactor(family, fitted[k]);
  }
  return result;
}

/// Metres between two points on the WGS84 ellipsoid. Between the points of a recording, which are
/// close to each other, it is as good as flat.
double metersBetween(RoutePoint a, RoutePoint b) {
  const equator = 6378137.0;
  const flattening = 1 / 298.257223563;
  const eccentricity = flattening * (2 - flattening);
  const radians = pi / 180;
  final latitude = (a.latitude + b.latitude) / 2 * radians;
  final curved = 1 - eccentricity * pow(sin(latitude), 2);
  final eastRadius = equator / sqrt(curved);
  final northRadius = eastRadius * (1 - eccentricity) / curved;
  // The short way round, also across the date line.
  final east = (b.longitude - a.longitude + 540) % 360 - 180;
  final x = east * radians * eastRadius * cos(latitude);
  final y = (b.latitude - a.latitude) * radians * northRadius;
  return sqrt(x * x + y * y);
}

/// Each value as the mean of itself and up to four before it.
List<double?> _smoothed(List<double?> values) => [
  for (var i = 0; i < values.length; i++)
    mean([for (final value in values.sublist(max(0, i - 4), i + 1)) ?value]),
];

/// Fills the gaps between two values evenly and those at the end with the last value.
List<double?> _filled(List<double?> values) {
  final result = [...values];
  int? last;
  for (var i = 0; i < values.length; i++) {
    final value = values[i];
    if (value == null) {
      if (last != null) result[i] = values[last];
      continue;
    }
    if (last != null) {
      final before = values[last]!;
      for (var j = last + 1; j < i; j++) {
        result[j] = before + (value - before) * (j - last) / (i - last);
      }
    }
    last = i;
  }
  return result;
}
