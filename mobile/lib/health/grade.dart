/// What a gradient costs, for the grade-adjusted pace (GAP): `docs/metrics/pace.md`, calculated as
/// in `app/src-tauri/src/importer/grade.rs` of the desktop app.
library;

import 'dart:math';

import 'values.dart';

/// Steeper gradients count as this one (45 %): nobody measured them.
const maxGradient = 0.45;

/// Metres of track the gradient of a point is fitted over, half before and half after it.
const _window = 100.0;

/// A window with less distance than this counts as flat.
const _shortestSpan = 20.0;

/// The polynomials of Minetti et al. (2002), highest power first.
const _running = [155.4, -30.4, -43.3, 46.3, 19.5, 3.6];
const _walking = [280.5, -58.7, -76.8, 51.9, 19.6, 2.5];

/// The energy in J per kg and metre on [gradient], a fraction; null for anything but runs and
/// walks.
double? energyCost(SportFamily family, double gradient) {
  final coefficients = switch (family) {
    SportFamily.running => _running,
    SportFamily.walking => _walking,
    SportFamily.cycling || SportFamily.other => null,
  };
  final i = gradient.clamp(-maxGradient, maxGradient);
  return coefficients?.fold<double>(0, (sum, factor) => sum * i + factor);
}

/// How much more a metre on [gradient] costs than one on the flat. The pace divided by it is the
/// grade-adjusted pace.
double? costFactor(SportFamily family, double gradient) =>
    switch ((energyCost(family, gradient), energyCost(family, 0))) {
      (final cost?, final flat?) => cost / flat,
      _ => null,
    };

/// The gradient at each point: the slope of the straight line that fits the elevation around it
/// best. [distance] is in metres along the track and never decreases.
List<double> gradients(List<double> distance, List<double> elevation) {
  final result = <double>[];
  var low = 0;
  var high = 0;
  for (final center in distance) {
    while (distance[low] < center - _window / 2) {
      low++;
    }
    while (high + 1 < distance.length &&
        distance[high + 1] <= center + _window / 2) {
      high++;
    }
    if (distance[high] - distance[low] < _shortestSpan) {
      result.add(0);
      continue;
    }
    final count = high - low + 1;
    var meanX = 0.0;
    var meanY = 0.0;
    for (var i = low; i <= high; i++) {
      meanX += (distance[i] - center) / count;
      meanY += elevation[i] / count;
    }
    var sxy = 0.0;
    var sxx = 0.0;
    for (var i = low; i <= high; i++) {
      final x = distance[i] - center - meanX;
      sxy += x * (elevation[i] - meanY);
      sxx += x * x;
    }
    result.add(max(-maxGradient, min(maxGradient, sxy / sxx)));
  }
  return result;
}
