import 'dart:async';

import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';

const watch = 'com.example.watch';
const phone = 'com.example.phone';
const other = 'com.example.other';

/// Apple Health in memory, with made-up values. Reads only return what starts in the asked range,
/// as the real one does.
class FakeHealth implements HealthSource {
  List<Workout> allWorkouts = [];
  List<HealthRoute> allRoutes = [];
  Map<HealthKind, List<HealthSample>> allSamples = {};
  List<HealthEntry> sleep = [];

  /// Steps by when they were taken.
  Map<DateTime, int> stepsFrom = {};

  /// Thrown when steps are read.
  Exception? stepsError;

  /// While set, reading steps per hour waits for it.
  Completer<void>? hoursGate;

  /// Thrown by [requestAccess].
  Exception? accessError;

  /// Called before the workouts are read.
  void Function()? onRead;

  /// While set, [requestAccess] waits for it.
  Completer<void>? gate;

  /// While set, reading activities from before the first read of each refresh, the one of what is
  /// new, waits for it or throws it.
  Completer<void>? historyGate;
  Exception? historyError;

  /// While set, reading earlier daily values, after the first read of each refresh, waits for it.
  Completer<void>? daysGate;
  bool _history = false;

  int accessRequests = 0;
  final workoutRanges = <(DateTime, DateTime)>[];

  /// What samples and time asleep were read for.
  final sampleRanges = <(HealthKind, DateTime, DateTime)>[];
  final stepRanges = <(DateTime, DateTime)>[];
  final hourRanges = <(DateTime, DateTime)>[];

  /// Birthday and sex, once access to them was asked for.
  Characteristics user = (birthday: null, sex: null);
  int characteristicsRequests = 0;
  int characteristicsReads = 0;

  /// While set, reading them waits for it or throws it.
  Completer<void>? characteristicsGate;
  Exception? characteristicsError;

  @override
  Future<void> requestAccessToCharacteristics() async {
    characteristicsRequests++;
  }

  @override
  Future<Characteristics> characteristics() async {
    characteristicsReads++;
    await characteristicsGate?.future;
    if (characteristicsError case final error?) throw error;
    return characteristicsRequests > 0 ? user : (birthday: null, sex: null);
  }

  static bool _in(DateTime time, DateTime from, DateTime to) =>
      !time.isBefore(from) && time.isBefore(to);

  @override
  Future<void> requestAccess() async {
    accessRequests++;
    _history = false;
    await gate?.future;
    if (accessError case final error?) throw error;
  }

  @override
  Future<List<Workout>> workouts(DateTime from, DateTime to) async {
    onRead?.call();
    workoutRanges.add((from, to));
    if (_history) {
      await historyGate?.future;
      if (historyError case final error?) throw error;
    }
    _history = true;
    return [
      for (final workout in allWorkouts)
        if (_in(workout.start, from, to)) workout,
    ];
  }

  /// How often routes and heart rate were read.
  int routeReads = 0;
  int heartRateReads = 0;

  /// While set, reading routes waits for it.
  Completer<void>? detailsGate;

  /// Called when routes are read.
  Future<void> Function()? onRoutes;

  /// Thrown when routes are read.
  Exception? routesError;

  @override
  Future<List<HealthRoute>> routes(DateTime from, DateTime to) async {
    routeReads++;
    await onRoutes?.call();
    await detailsGate?.future;
    if (routesError case final error?) throw error;
    return [
      for (final route in allRoutes)
        if (_in(route.start, from, to)) route,
    ];
  }

  @override
  Future<List<HealthSample>> samples(
    HealthKind kind,
    DateTime from,
    DateTime to,
  ) async {
    kind == HealthKind.heartRate
        ? heartRateReads++
        : sampleRanges.add((kind, from, to));
    if (_history && kind != HealthKind.heartRate) await daysGate?.future;
    return [
      for (final sample in allSamples[kind] ?? const <HealthSample>[])
        if (_in(sample.start, from, to)) sample,
    ];
  }

  @override
  Future<List<HealthEntry>> asleep(DateTime from, DateTime to) async {
    sampleRanges.add((HealthKind.sleep, from, to));
    return [
      for (final period in sleep)
        if (_in(period.start, from, to)) period,
    ];
  }

  @override
  Future<int> steps(DateTime from, DateTime to) async {
    stepRanges.add((from, to));
    if (stepsError case final error?) throw error;
    return _steps(from, to);
  }

  int _steps(DateTime from, DateTime to) => [
    for (final MapEntry(key: time, value: steps) in stepsFrom.entries)
      if (_in(time, from, to)) steps,
  ].fold(0, (sum, steps) => sum + steps);

  @override
  Future<List<int>> stepsPerHour(DateTime from, DateTime to) async {
    hourRanges.add((from, to));
    await hoursGate?.future;
    if (stepsError case final error?) throw error;
    const hour = Duration(hours: 1);
    return [
      for (var start = from; start.isBefore(to); start = start.add(hour))
        _steps(start, start.add(hour).isAfter(to) ? to : start.add(hour)),
    ];
  }
}

Workout workout(
  String id,
  DateTime start, {
  String sport = 'running',
  Duration length = const Duration(hours: 1),
  Duration? duration,
  String sourceId = watch,
  String sourceName = 'Watch',
  int? distanceMeters,
  int? energyKcal,
}) => Workout(
  id: id,
  sport: sport,
  start: start,
  end: start.add(length),
  duration: duration ?? length,
  sourceId: sourceId,
  sourceName: sourceName,
  distanceMeters: distanceMeters,
  energyKcal: energyKcal,
);

HealthEntry entry(
  DateTime start, {
  Duration length = Duration.zero,
  String sourceId = watch,
  String? sourceName,
}) => HealthEntry(
  start: start,
  end: start.add(length),
  sourceId: sourceId,
  sourceName: sourceName ?? sourceId,
);

HealthSample sample(
  DateTime start,
  double value, {
  String sourceId = watch,
  String sourceName = 'Watch',
}) => HealthSample(
  start: start,
  end: start,
  sourceId: sourceId,
  sourceName: sourceName,
  value: value,
);

final _tenths = [for (var i = 0; i <= 10; i++) i / 10];

HealthRoute route(
  DateTime start,
  Duration length, {
  String sourceId = watch,
  double latitude = 0,
  double? climb,
}) => HealthRoute(
  start: start,
  end: start.add(length),
  sourceId: sourceId,
  sourceName: sourceId,
  points: [
    // Uphill all the way, over [climb] metres.
    for (final share in climb == null ? const [0, 1] : _tenths)
      RoutePoint(
        time: start.add(length * share),
        latitude: latitude,
        longitude: 0.001 * share,
        altitude: climb == null ? null : climb * share,
      ),
  ],
);
