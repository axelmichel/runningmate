/// What the companion app knows from Apple Health. Free of plugin types, so that it can be shown
/// and, later, sent to the desktop app.
library;

import 'period.dart';

/// One read of Apple Health: the activities of a week or a month and the daily values, both newest first.
class HealthSnapshot {
  const HealthSnapshot({
    required this.activities,
    required this.days,
    required this.readAt,
  });

  /// Without route and heart rate.
  final PeriodActivities activities;

  /// When it was read.
  final DateTime readAt;

  /// One entry per calendar day, also for days without any value.
  final List<DailyValues> days;
}

class Workout {
  const Workout({
    required this.id,
    required this.sport,
    required this.start,
    required this.end,
    required this.duration,
    required this.sourceId,
    required this.sourceName,
    this.distanceMeters,
    this.energyKcal,
    this.route = const [],
    this.heartRate = const [],
    this.heartRateSource,
  });

  /// The identifier Apple Health gives the workout.
  final String id;

  /// Lower-case name of the workout type, e.g. `running`.
  final String sport;
  final DateTime start;
  final DateTime end;

  /// Without pauses, so it can be shorter than the time between [start] and [end].
  final Duration duration;

  /// Bundle identifier and name of the app or device that wrote the workout.
  final String sourceId;
  final String sourceName;
  final int? distanceMeters;
  final int? energyKcal;

  /// Oldest first; empty without a route, and until it is read to show the workout.
  final List<RoutePoint> route;

  /// Oldest first; empty without heart rate, and until it is read like [route].
  final List<HeartRatePoint> heartRate;

  /// Who measured [heartRate], if it was not the workout's own source.
  final String? heartRateSource;

  bool get hasRoute => route.isNotEmpty;
  bool get hasHeartRate => heartRate.isNotEmpty;
}

class RoutePoint {
  const RoutePoint({
    required this.time,
    required this.latitude,
    required this.longitude,
    this.altitude,
  });

  final DateTime time;
  final double latitude;
  final double longitude;
  final double? altitude;
}

class HeartRatePoint {
  const HeartRatePoint(this.time, this.bpm);

  final DateTime time;
  final double bpm;
}

/// The values of one calendar day; null where Apple Health has none.
class DailyValues {
  const DailyValues({
    required this.day,
    this.restingHeartRate,
    this.hrvMs,
    this.sleep,
    this.weightKg,
    this.vo2max,
    this.steps,
  });

  /// Local midnight.
  final DateTime day;
  final double? restingHeartRate;

  /// Mean heart rate variability (SDNN) in milliseconds.
  final double? hrvMs;

  /// Time asleep in the night before this day and in naps on it, as recorded by one source.
  final Duration? sleep;
  final double? weightKg;
  final double? vo2max;
  final int? steps;

  bool get isEmpty =>
      restingHeartRate == null &&
      hrvMs == null &&
      sleep == null &&
      weightKg == null &&
      vo2max == null &&
      steps == null;
}

/// The kinds of entries the app reads.
enum HealthKind {
  workouts,
  routes,
  restingHeartRate,
  hrv,
  sleep,
  weight,
  vo2max,
  steps,
  heartRate,
}
