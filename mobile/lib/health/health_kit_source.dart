import 'package:flutter/services.dart';
import 'package:health/health.dart';

import 'health_source.dart';
import 'model.dart';
import 'period.dart';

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

  @override
  Future<void> requestAccess() =>
      _requestAccess(_types.values.expand((types) => types).toList());

  @override
  Future<void> requestAccessToCharacteristics() =>
      _requestAccess(const [HealthDataType.BIRTH_DATE, HealthDataType.GENDER]);

  Future<void> _requestAccess(List<HealthDataType> types) async {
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
      if (failure.code == HealthErrorCode.deviceLocked.platformCode) {
        throw const HealthLocked();
      }
      reason = failure.message ?? failure.code;
    } on Object {
      // Without a reason, the request failed all the same.
    }
    throw HealthRequestFailed(reason);
  }

  @override
  Future<Characteristics> characteristics() async {
    final now = DateTime.now();
    // The range means nothing here. The plugin gives 0 for what is not set or may not be read.
    Future<num> read(HealthDataType type) async => switch (await _read(
      [type],
      now.subtract(const Duration(days: 1)),
      now,
    )) {
      [final point, ...] => (point.value as NumericHealthValue).numericValue,
      _ => 0,
    };
    final seconds = await read(HealthDataType.BIRTH_DATE);
    return (
      birthday: seconds == 0
          ? null
          : dayOf(
              DateTime.fromMillisecondsSinceEpoch((seconds * 1000).round()),
            ),
      // The numbers of HKBiologicalSex.
      sex: switch (await read(HealthDataType.GENDER)) {
        1 => Sex.female,
        2 => Sex.male,
        3 => Sex.other,
        _ => null,
      },
    );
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

  // Not getTotalStepsInInterval: that leaves out entries that began before the range, so a day
  // would lack steps around midnight that Apple Health counts.
  @override
  Future<int> steps(DateTime from, DateTime to) async {
    if (!to.isAfter(from)) return 0;
    final seconds = (to.difference(from).inMilliseconds / 1000).ceil();
    return (await _stepsEach(seconds, from, to)).single;
  }

  @override
  Future<List<int>> stepsPerHour(DateTime from, DateTime to) async =>
      to.isAfter(from) ? _stepsEach(Duration.secondsPerHour, from, to) : [];

  /// The steps of each interval of so many [seconds] that begins in the range.
  Future<List<int>> _stepsEach(int seconds, DateTime from, DateTime to) async {
    final length = seconds * 1000;
    final steps = List.filled(
      (to.difference(from).inMilliseconds / length).ceil(),
      0,
    );
    final found = await _guard(
      () => _health.getHealthIntervalDataFromTypes(
        startDate: from,
        endDate: to,
        types: const [HealthDataType.STEPS],
        interval: seconds,
      ),
    );
    for (final point in found) {
      final index = (point.dateFrom.difference(from).inMilliseconds / length)
          .round();
      // HealthKit also names the interval that begins where the range ends.
      if (index < 0 || index >= steps.length) continue;
      steps[index] = (point.value as NumericHealthValue).numericValue.round();
    }
    return steps;
  }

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
      switch (error.errorCode) {
        case HealthErrorCode.permissionDenied:
          throw const HealthAccessDenied();
        case HealthErrorCode.deviceLocked:
          throw const HealthLocked();
        default:
          rethrow;
      }
    }
  }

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
