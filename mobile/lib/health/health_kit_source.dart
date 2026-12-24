import 'package:flutter/services.dart';
import 'package:health/health.dart';

import 'health_source.dart';
import 'model.dart';

/// [HealthSource] on top of HealthKit; the only file that uses the plugin.
class HealthKitSource implements HealthSource {
  HealthKitSource([Health? health]) : _health = health ?? Health();

  final Health _health;

  static const _asleepTypes = [
    HealthDataType.SLEEP_ASLEEP,
    HealthDataType.SLEEP_LIGHT,
    HealthDataType.SLEEP_DEEP,
    HealthDataType.SLEEP_REM,
  ];

  static const _types = {
    HealthKind.workouts: [HealthDataType.WORKOUT],
    HealthKind.routes: [HealthDataType.WORKOUT_ROUTE],
    HealthKind.restingHeartRate: [HealthDataType.RESTING_HEART_RATE],
    HealthKind.hrv: [HealthDataType.HEART_RATE_VARIABILITY_SDNN],
    // One HealthKit type; the plugin splits it by stage.
    HealthKind.sleep: [
      ..._asleepTypes,
      HealthDataType.SLEEP_AWAKE,
      HealthDataType.SLEEP_IN_BED,
    ],
    HealthKind.weight: [HealthDataType.WEIGHT],
    HealthKind.vo2max: [HealthDataType.VO2_MAX],
    HealthKind.steps: [HealthDataType.STEPS],
    HealthKind.heartRate: [HealthDataType.HEART_RATE],
  };

  static final _beginning = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  Future<void> requestAccess() async {
    final types = _types.values.expand((types) => types).toList();
    final permissions = List.filled(types.length, HealthDataAccess.READ);
    final completed = await _health.requestAuthorization(
      types,
      permissions: permissions,
    );
    if (completed) return;
    // The plugin drops HealthKit's reason for a failed request; asking for the request status with
    // the same types fails for the same reason and passes it on.
    String? reason;
    try {
      await _health.getRequestStatusForAuthorization(
        types,
        permissions: permissions,
      );
    } on PlatformException catch (failure) {
      reason = failure.message ?? failure.code;
    } on Object {
      // Without a reason, the request failed all the same.
    }
    throw HealthRequestFailed(reason);
  }

  @override
  Future<List<Workout>> workouts(DateTime from, DateTime to) async => [
    for (final point in await _read([HealthDataType.WORKOUT], from, to))
      _workout(point),
  ];

  @override
  Future<List<HealthRoute>> routes(DateTime from, DateTime to) async => [
    for (final point in await _read([HealthDataType.WORKOUT_ROUTE], from, to))
      HealthRoute(
        start: point.dateFrom,
        end: point.dateTo,
        sourceId: point.sourceId,
        sourceName: point.sourceName,
        points: [
          for (final location
              in (point.value as WorkoutRouteHealthValue).locations)
            RoutePoint(
              time: location.timestamp,
              latitude: location.latitude,
              longitude: location.longitude,
              altitude: location.altitude,
            ),
        ],
      ),
  ];

  @override
  Future<List<HealthSample>> samples(
    HealthKind kind,
    DateTime from,
    DateTime to,
  ) async => [
    for (final point in await _read(_types[kind]!, from, to))
      HealthSample(
        start: point.dateFrom,
        end: point.dateTo,
        sourceId: point.sourceId,
        sourceName: point.sourceName,
        value: (point.value as NumericHealthValue).numericValue.toDouble(),
      ),
  ];

  @override
  Future<List<HealthEntry>> asleep(DateTime from, DateTime to) async => [
    for (final point in await _read(_asleepTypes, from, to)) _entry(point),
  ];

  @override
  Future<int> steps(DateTime from, DateTime to) =>
      _guard(() => _health.getTotalStepsInInterval(from, to));

  @override
  Stream<List<HealthEntry>> allEntries(HealthKind kind) => _health
      .getHealthDataPages(
        types: _types[kind]!,
        startTime: _beginning,
        endTime: DateTime.now(),
      )
      .map((page) => [for (final point in page.points) _entry(point)])
      .handleError(
        (Object _) => throw const HealthAccessDenied(),
        test: _isDenied,
      );

  Future<List<HealthDataPoint>> _read(
    List<HealthDataType> types,
    DateTime from,
    DateTime to,
  ) => _guard(
    () => _health.getHealthDataFromTypes(
      types: types,
      startTime: from,
      endTime: to,
    ),
  );

  static Future<T> _guard<T>(Future<T> Function() read) async {
    try {
      return await read();
    } on HealthException catch (error) {
      if (_isDenied(error)) throw const HealthAccessDenied();
      rethrow;
    }
  }

  static bool _isDenied(Object? error) =>
      error is HealthException &&
      error.errorCode == HealthErrorCode.permissionDenied;

  static HealthEntry _entry(HealthDataPoint point) => HealthEntry(
    start: point.dateFrom,
    end: point.dateTo,
    sourceId: point.sourceId,
    sourceName: point.sourceName,
  );

  static Workout _workout(HealthDataPoint point) {
    final value = point.value as WorkoutHealthValue;
    final seconds = value.duration;
    return Workout(
      id: point.uuid,
      sport: _sport(value),
      start: point.dateFrom,
      end: point.dateTo,
      duration: seconds == null
          ? point.dateTo.difference(point.dateFrom)
          : Duration(milliseconds: (seconds * 1000).round()),
      sourceId: point.sourceId,
      sourceName: point.sourceName,
      distanceMeters: _positive(value.totalDistance),
      energyKcal: _positive(value.totalEnergyBurned),
    );
  }

  /// The plugin names indoor runs itself, but not indoor rides and walks.
  static String _sport(WorkoutHealthValue value) =>
      switch (value.workoutActivityType) {
        HealthWorkoutActivityType.BIKING when value.indoorWorkout == true =>
          HealthWorkoutActivityType.BIKING_STATIONARY,
        HealthWorkoutActivityType.WALKING when value.indoorWorkout == true =>
          HealthWorkoutActivityType.WALKING_TREADMILL,
        final type => type,
      }.name.toLowerCase();

  /// Many apps write 0 for "not measured".
  static int? _positive(int? value) =>
      value == null || value <= 0 ? null : value;
}
