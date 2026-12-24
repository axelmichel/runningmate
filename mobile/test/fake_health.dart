import 'dart:async';

import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  /// Steps by the start of the asked range.
  Map<DateTime, int> stepsFrom = {};

  /// Batches per kind for the inventory.
  Map<HealthKind, List<List<HealthEntry>>> entries = {};

  /// Thrown by [requestAccess].
  Exception? accessError;

  /// Thrown when the entries of this kind are counted.
  (HealthKind, Object)? entriesError;

  /// While set, counting the entries of a kind that starts then waits for it.
  Completer<void>? entriesGate;

  /// Called before the workouts are read.
  void Function()? onRead;

  /// While set, [requestAccess] waits for it.
  Completer<void>? gate;

  /// Thrown after the entries of this kind were read.
  (HealthKind, Object)? lateEntriesError;

  /// How long reading a batch of entries takes.
  Duration batchTime = Duration.zero;

  /// How many batches of entries were read.
  int batchesRead = 0;

  int accessRequests = 0;
  final workoutRanges = <(DateTime, DateTime)>[];
  final stepRanges = <(DateTime, DateTime)>[];

  static bool _in(DateTime time, DateTime from, DateTime to) =>
      !time.isBefore(from) && time.isBefore(to);

  @override
  Future<void> requestAccess() async {
    accessRequests++;
    await gate?.future;
    if (accessError case final error?) throw error;
  }

  @override
  Future<List<Workout>> workouts(DateTime from, DateTime to) async {
    onRead?.call();
    workoutRanges.add((from, to));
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

  /// Thrown when routes are read.
  Exception? routesError;

  @override
  Future<List<HealthRoute>> routes(DateTime from, DateTime to) async {
    routeReads++;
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
    if (kind == HealthKind.heartRate) heartRateReads++;
    return [
      for (final sample in allSamples[kind] ?? const <HealthSample>[])
        if (_in(sample.start, from, to)) sample,
    ];
  }

  @override
  Future<List<HealthEntry>> asleep(DateTime from, DateTime to) async => [
    for (final period in sleep)
      if (_in(period.start, from, to)) period,
  ];

  @override
  Future<int> steps(DateTime from, DateTime to) async {
    stepRanges.add((from, to));
    return stepsFrom[from] ?? 0;
  }

  @override
  Stream<List<HealthEntry>> allEntries(HealthKind kind) async* {
    if (entriesError case (final failing, final error) when failing == kind) {
      throw error;
    }
    final found = entries[kind] ?? const [];
    await entriesGate?.future;
    for (final batch in found) {
      await Future<void>.delayed(batchTime);
      batchesRead++;
      yield batch;
    }
    if (lateEntriesError case (final failing, final error)
        when failing == kind) {
      throw error;
    }
  }
}

/// Stores what an earlier opening of the app would have seen: every activity of [health] but
/// those in [added], and one that is gone meanwhile.
void openedBefore(FakeHealth health, {required Set<String> added}) =>
    SharedPreferences.setMockInitialValues({
      'allActivitiesSeen': true,
      'knownActivities': [
        'gone',
        for (final activity in health.allWorkouts)
          if (!added.contains(activity.id)) activity.id,
      ],
    });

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

HealthRoute route(
  DateTime start,
  Duration length, {
  String sourceId = watch,
  double latitude = 0,
}) => HealthRoute(
  start: start,
  end: start.add(length),
  sourceId: sourceId,
  sourceName: sourceId,
  points: [
    RoutePoint(time: start, latitude: latitude, longitude: 0),
    RoutePoint(time: start.add(length), latitude: latitude, longitude: 0.001),
  ],
);
