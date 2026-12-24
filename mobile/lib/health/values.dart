/// What is calculated from an activity. The elevation gain is that of the desktop app
/// (`docs/metrics/activity-data.md`); pace and speed are not (`docs/metrics/pace.md`): here they are
/// distance over [Workout.duration], which has no pauses.
library;

import 'dart:math';

import 'model.dart';

/// The sports the design tells apart; indoors and outdoors are the same. A hike is a walk, as in
/// the desktop app (`docs/metrics/activity-data.md`).
enum SportFamily { running, walking, cycling, other }

SportFamily sportFamily(String sport) => switch (sport) {
  'running' || 'running_treadmill' => SportFamily.running,
  'walking' || 'walking_treadmill' || 'hiking' => SportFamily.walking,
  'biking' || 'biking_stationary' => SportFamily.cycling,
  _ => SportFamily.other,
};

/// The average time per kilometre of a run or walk, without pauses; null for other sports, and
/// without distance or duration.
Duration? averagePace(Workout activity) =>
    switch ((sportFamily(activity.sport), _kilometersPerHour(activity))) {
      (SportFamily.running || SportFamily.walking, final speed?) => Duration(
        seconds: (Duration.secondsPerHour / speed).round(),
      ),
      _ => null,
    };

/// The average km/h of a ride, without pauses; null like [averagePace].
double? averageSpeed(Workout activity) =>
    sportFamily(activity.sport) == SportFamily.cycling
    ? _kilometersPerHour(activity)
    : null;

double? _kilometersPerHour(Workout activity) {
  final meters = activity.distanceMeters ?? 0;
  final hours = activity.duration.inMilliseconds / Duration.millisecondsPerHour;
  return meters > 0 && hours > 0 ? meters / 1000 / hours : null;
}

/// The sum of all climbs in metres, without smoothing. Points without altitude are left out; null
/// if there are not two with one.
double? elevationGain(List<RoutePoint> route) {
  final altitudes = [for (final point in route) ?point.altitude];
  if (altitudes.length < 2) return null;
  var gain = 0.0;
  for (var i = 1; i < altitudes.length; i++) {
    gain += max(0, altitudes[i] - altitudes[i - 1]);
  }
  return gain;
}

/// Null without any.
double? mean(List<double> values) =>
    values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;

/// Lowest, average and highest heart rate; null without any.
({double lowest, double average, double highest})? heartRateRange(
  List<HeartRatePoint> heartRate,
) {
  if (heartRate.isEmpty) return null;
  final beats = [for (final point in heartRate) point.bpm];
  return (
    lowest: beats.reduce(min),
    average: mean(beats)!,
    highest: beats.reduce(max),
  );
}

/// Nothing recorded for longer than this can be a gap.
const _shortestGap = Duration(seconds: 10);

/// An app that writes a point only now and then makes no gap after each of them: a gap is also
/// this many times longer than its usual step, unlike a pause in the desktop app.
const _usualSteps = 5;

/// The parts of a route without a gap in the recording: between them it is not known where the
/// route went.
List<List<RoutePoint>> routeParts(List<RoutePoint> route) {
  if (route.isEmpty) return const [];
  Duration step(int i) => route[i].time.difference(route[i - 1].time);
  final steps = [for (var i = 1; i < route.length; i++) step(i)]..sort();
  final parts = [
    [route.first],
  ];
  for (var i = 1; i < route.length; i++) {
    final usual = steps[(steps.length - 1) ~/ 2];
    if (step(i) > _shortestGap && step(i) > usual * _usualSteps) parts.add([]);
    parts.last.add(route[i]);
  }
  return parts;
}
