/// How a route on the map is coloured, and where its kilometres are.
library;

import 'dart:math';

import 'package:flutter/painting.dart';

import '../health/course.dart';
import '../health/model.dart';
import '../health/track.dart';

/// Into how many colours a scale is divided, on the route and below it.
const colorSteps = 12;

/// What the route can be coloured by, in the order of the switch: pace or speed, heart rate and
/// elevation, each only if there are values of it along the route.
List<CourseCurve> routeValues(Course? course) => [
  if (course != null && course.meters != null)
    for (final curve in const [
      CourseCurve.pace,
      CourseCurve.speed,
      CourseCurve.heartRate,
      CourseCurve.elevation,
    ])
      if (course.curves.containsKey(curve)) curve,
];

/// The colours of a route by [curve], from the 5th to the 95th percentile, so that single wrong
/// positions do not take up the scale. What lies beyond has the colour of its end.
class RouteScale {
  factory RouteScale(Course course, CourseCurve curve) {
    final sorted = [for (final point in course.curves[curve]!) ?point.value]
      ..sort();
    double at(double share) => sorted[((sorted.length - 1) * share).round()];
    final (low, high) = (at(0.05), at(0.95));
    // A pace is slower the more it is.
    final isPace = curve == CourseCurve.pace;
    return RouteScale._(
      course,
      curve,
      isPace ? high : low,
      isPace ? low : high,
    );
  }

  const RouteScale._(this._course, this.curve, this.low, this.high);

  final Course _course;
  final CourseCurve curve;

  /// The values at the first and the last colour; for a pace [low] is the slower one.
  final double low;
  final double high;

  /// Which colour the route has at [position], from 0 to 1 along it; null where there is no
  /// plausible value.
  int? stepAt(double position) {
    final value = _course.valueAt(curve, position);
    if (value == null) return null;
    // All the same: neither low nor high.
    final share = low == high ? 0.5 : (value - low) / (high - low);
    return (share.clamp(0, 1) * (colorSteps - 1)).round();
  }
}

/// The color of [step] on a [gradient] from low to high.
Color stepColor(List<Color> gradient, int step) {
  final place = step / (colorSteps - 1) * (gradient.length - 1);
  final before = min(place.floor(), gradient.length - 2);
  return Color.lerp(gradient[before], gradient[before + 1], place - before)!;
}

/// Points of the same colour in a row; [step] is null without a value.
typedef Stretch = ({List<Offset> points, int? step});

/// The route in [parts] on the map, with the metres along it.
class PlacedRoute {
  factory PlacedRoute(List<List<RoutePoint>> parts, List<List<Offset>> lines) {
    var total = 0.0;
    RoutePoint? last;
    return PlacedRoute._(lines, [
      for (final part in parts)
        [
          for (final point in part)
            () {
              if (last case final before?) {
                total += metersBetween(before, point);
              }
              last = point;
              return total;
            }(),
        ],
    ]);
  }

  const PlacedRoute._(this.lines, this._meters);

  final List<List<Offset>> lines;
  final List<List<double>> _meters;

  double get length => _meters.last.last;

  /// The lines cut where the colour changes; each begins where the one before ended.
  List<Stretch> stretches(RouteScale scale) {
    final result = <Stretch>[];
    for (final (part, points) in lines.indexed) {
      final meters = _meters[part];
      for (var i = 1; i < points.length; i++) {
        final step = scale.stepAt((meters[i - 1] + meters[i]) / 2 / length);
        if (i > 1 && result.last.step == step) {
          result.last.points.add(points[i]);
        } else {
          result.add((points: [points[i - 1], points[i]], step: step));
        }
      }
      // It has no way that could be fast or slow.
      if (points.length == 1) result.add((points: points, step: null));
    }
    return result;
  }

  /// The line from [from] to [to], both in metres along the route, in its parts; empty if the route
  /// does not get there.
  List<List<Offset>> between(double from, double to) {
    final result = <List<Offset>>[];
    for (final (part, points) in lines.indexed) {
      final meters = _meters[part];
      Offset at(int i, double place) => Offset.lerp(
        points[i - 1],
        points[i],
        (place - meters[i - 1]) / (meters[i] - meters[i - 1]),
      )!;
      final inside = <Offset>[];
      for (var i = 0; i < points.length; i++) {
        final (before, here) = (i == 0 ? null : meters[i - 1], meters[i]);
        if (before != null && before < from && here > from) {
          inside.add(at(i, from));
        }
        if (here >= from && here <= to) inside.add(points[i]);
        if (before != null && before < to && here > to) inside.add(at(i, to));
      }
      if (inside.length > 1) result.add(inside);
    }
    return result;
  }

  /// The most marks on a route.
  static const _mostMarks = 5;

  /// Where the full kilometres are: all of them on a short route, on a longer one every second,
  /// fifth, tenth and so on. One within a gap of the recording is where it goes on.
  List<({int kilometer, Offset at})> get marks {
    final kilometers = length / 1000;
    var step = 1;
    for (final next in [2, 5, 10, 20, 50, 100, 200, 500, 1000, 2000, 5000]) {
      if (kilometers ~/ step <= _mostMarks) break;
      step = next;
    }
    final result = <({int kilometer, Offset at})>[];
    var next = step;
    for (final (part, points) in lines.indexed) {
      final meters = _meters[part];
      for (var i = 0; i < points.length; i++) {
        while (meters[i] >= next * 1000) {
          final share = i == 0
              ? 1.0
              : (next * 1000 - meters[i - 1]) / (meters[i] - meters[i - 1]);
          result.add((
            kilometer: next,
            at: i == 0
                ? points[i]
                : Offset.lerp(points[i - 1], points[i], share)!,
          ));
          next += step;
        }
      }
    }
    return result;
  }
}
