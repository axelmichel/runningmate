/// The curves of an activity over one shared axis. What an activity has decides here, and only
/// here, which curves there are; screens and texts follow it.
library;

import 'dart:math';

import 'model.dart';
import 'track.dart';
import 'values.dart';

/// A curve has at most this many points.
const mostPoints = 300;

/// A shorter route in metres has no axis: indoors a few positions a few metres apart are only noise.
const shortestRoute = 100.0;

/// The curves in the order they are shown and named. [pace] and [gap] are in minutes per
/// kilometre, [speed] in km/h.
enum CourseCurve { elevation, heartRate, pace, gap, speed }

/// A point of a curve: where on the axis, from 0 to 1, and its value; null where the line breaks
/// because nothing plausible was recorded.
typedef CoursePoint = ({double at, double? value});

class Course {
  const Course._({
    required this.meters,
    required this.curves,
    required this.ranges,
    required this._times,
  });

  /// The curves of [activity], which needs its route and heart rate; null if there is none to show.
  /// Without a route of [shortestRoute], or with nothing to show along it, there is only the heart
  /// rate, over the time.
  static Course? of(Workout activity) {
    final track = Track(activity.route, sportFamily(activity.sport));
    final meters = track.distance.lastOrNull ?? 0;
    if (meters >= shortestRoute) {
      final course = _overDistance(activity, track, meters);
      if (course.curves.isNotEmpty) return course;
    }
    final course = _overTime(activity);
    return course.curves.isEmpty ? null : course;
  }

  static Course _overDistance(Workout activity, Track track, double meters) {
    final route = activity.route;
    final axis = [for (final distance in track.distance) distance / meters];
    final times = [
      for (var i = 0; i < route.length; i++)
        (at: axis[i], value: _secondsInto(activity, route[i].time)),
    ];
    final paced = switch (sportFamily(activity.sport)) {
      SportFamily.running || SportFamily.walking => true,
      SportFamily.cycling || SportFamily.other => false,
    };
    final altitudes = [for (final point in route) point.altitude];
    // What was measured before or after the route has no place on it.
    final beats = [
      for (final point in activity.heartRate)
        if (!point.time.isBefore(route.first.time) &&
            !point.time.isAfter(route.last.time))
          point,
    ];
    return Course._build(
      meters: meters,
      times: times,
      curves: {
        // One altitude alone says nothing, as for the elevation gain.
        if (altitudes.nonNulls.length > 1)
          CourseCurve.elevation: _reduced(axis, altitudes),
        CourseCurve.heartRate: _reduced(
          _axisAt(route, axis, beats),
          _bpm(beats),
        ),
        if (paced)
          CourseCurve.pace: _reduced(axis, track.pace, sameAs: track.gap),
        CourseCurve.gap: _reduced(axis, track.gap),
        if (!paced)
          CourseCurve.speed: _reduced(axis, [
            for (final pace in track.pace) pace == null ? null : 60 / pace,
          ]),
      },
      altitudes: altitudes,
      beats: beats,
    );
  }

  static Course _overTime(Workout activity) {
    final seconds = max(1.0, _secondsInto(activity, activity.end));
    return Course._build(
      meters: null,
      times: [(at: 0, value: 0), (at: 1, value: seconds)],
      curves: {
        CourseCurve.heartRate: _reduced([
          for (final point in activity.heartRate)
            min(1, _secondsInto(activity, point.time) / seconds),
        ], _bpm(activity.heartRate)),
      },
      altitudes: const [],
      beats: activity.heartRate,
    );
  }

  /// Leaves out the curves without any value. [altitudes] and [beats] are what elevation and heart
  /// rate were reduced from.
  factory Course._build({
    required double? meters,
    required List<CoursePoint> times,
    required Map<CourseCurve, List<CoursePoint>> curves,
    required List<double?> altitudes,
    required List<HeartRatePoint> beats,
  }) {
    final shown = {
      for (final MapEntry(:key, :value) in curves.entries)
        if (value.any((point) => point.value != null)) key: value,
    };
    return Course._(
      meters: meters,
      times: times,
      curves: shown,
      ranges: {
        for (final MapEntry(:key, :value) in shown.entries)
          key: switch (key) {
            // As recorded, as on the screen of the activity.
            CourseCurve.elevation => _range([...altitudes.nonNulls]),
            CourseCurve.heartRate => _range(_bpm(beats)),
            _ => _range([for (final point in value) ?point.value]),
          },
      },
    );
  }

  /// The length of the axis along the route; null if the axis is the time.
  final double? meters;

  /// Only curves with at least one value, each from left to right.
  final Map<CourseCurve, List<CoursePoint>> curves;

  /// The lowest and highest value of each of the [curves].
  final Map<CourseCurve, ({double lowest, double highest})> ranges;

  /// The seconds since the start along the axis.
  final List<CoursePoint> _times;

  /// Where the line of [curve] is at [position] on the axis; null where it breaks, before it
  /// begins, after it ends and without it.
  double? valueAt(CourseCurve curve, double position) {
    final points = curves[curve];
    if (points == null) return null;
    // The first and last heart rate are rarely measured in the second of the start and the end.
    const tolerance = 0.01;
    if (position < points.first.at - tolerance ||
        position > points.last.at + tolerance) {
      return null;
    }
    return _along(points, position);
  }

  /// The time since the start at [position] on the axis, with pauses.
  Duration timeAt(double position) =>
      Duration(seconds: _along(_times, position)!.round());
}

/// Seconds from the start of [activity], not before it: a recording can begin earlier.
double _secondsInto(Workout activity, DateTime time) =>
    max(0, time.difference(activity.start).inMicroseconds / 1e6);

List<double> _bpm(List<HeartRatePoint> beats) => [
  for (final point in beats) point.bpm,
];

/// Where on the [axis] of the [route] each of [beats] was measured, all of them during it.
List<double> _axisAt(
  List<RoutePoint> route,
  List<double> axis,
  List<HeartRatePoint> beats,
) {
  final result = <double>[];
  var next = 0;
  for (final point in beats) {
    while (route[next].time.isBefore(point.time)) {
      next++;
    }
    if (next == 0) {
      result.add(0);
      continue;
    }
    final before = route[next - 1].time;
    final step = route[next].time.difference(before).inMicroseconds;
    final share = point.time.difference(before).inMicroseconds / step;
    result.add(axis[next - 1] + (axis[next] - axis[next - 1]) * share);
  }
  return result;
}

/// At most [mostPoints] points from [values], which can be missing, at their places on the axis:
/// each the mean of its neighbours, null if all of them are missing. Values at the same place, as
/// when standing still, are one.
///
/// A mean only takes the neighbours that also have a value in [sameAs], if there are any. So pace
/// and GAP are those of the same points, and equal on the flat.
List<CoursePoint> _reduced(
  List<double> axis,
  List<double?> values, {
  List<double?>? sameAs,
}) {
  final places = <List<int>>[];
  for (var i = 0; i < axis.length; i++) {
    if (i == 0 || axis[i] != axis[i - 1]) places.add([]);
    places.last.add(i);
  }
  final count = min(places.length, mostPoints);
  final points = <CoursePoint>[];
  for (var k = 0; k < count; k++) {
    final group = places
        .sublist(k * places.length ~/ count, (k + 1) * places.length ~/ count)
        .expand((place) => place)
        .toList();
    final value =
        mean([
          for (final i in group)
            if (sameAs?[i] != null) ?values[i],
        ]) ??
        mean([for (final i in group) ?values[i]]);
    points.add((
      at: switch (k) {
        // The ends of the curve stay where they are.
        0 => axis.first,
        _ when k == count - 1 => axis.last,
        _ => mean([for (final i in group) axis[i]])!,
      },
      value: value,
    ));
  }
  return points;
}

/// The value of the line through [points] at [position]. Next to a break and outside of the points
/// it is that of the nearest one.
double? _along(List<CoursePoint> points, double position) {
  var low = 0;
  var high = points.length - 1;
  if (position <= points[low].at) return points[low].value;
  if (position >= points[high].at) return points[high].value;
  while (high - low > 1) {
    final middle = (low + high) ~/ 2;
    if (points[middle].at < position) {
      low = middle;
    } else {
      high = middle;
    }
  }
  final (from, to) = (points[low], points[high]);
  final share = (position - from.at) / (to.at - from.at);
  return switch ((from.value, to.value)) {
    (final before?, final after?) => before + (after - before) * share,
    (final before, final after) => share < 0.5 ? before : after,
  };
}

({double lowest, double highest}) _range(List<double> values) =>
    (lowest: values.reduce(min), highest: values.reduce(max));
