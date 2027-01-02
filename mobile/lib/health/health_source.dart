import 'model.dart';

/// Reads Apple Health. The app only knows this interface; tests use a fake.
///
/// Apple Health does not tell whether read access was denied: such reads are just empty.
/// Every read can throw [HealthAccessDenied] when Apple Health reports missing access itself, and
/// [HealthLocked].
abstract interface class HealthSource {
  /// Asks for read access to every [HealthKind]. iOS shows its sheet only the first time.
  /// Throws [HealthRequestFailed] when that is not possible.
  Future<void> requestAccess();

  /// Asks for read access to birthday and sex, like [requestAccess]. Only for who wants them read.
  Future<void> requestAccessToCharacteristics();

  /// Birthday, as local midnight, and sex.
  Future<Characteristics> characteristics();

  /// The workouts that start in the range, in any order, without route and heart rate.
  Future<List<Workout>> workouts(DateTime from, DateTime to);

  /// The routes that start in the range.
  Future<List<HealthRoute>> routes(DateTime from, DateTime to);

  /// The heart rate, resting heart rate, HRV, weight or VO2max entries that start in the range.
  Future<List<HealthSample>> samples(
    HealthKind kind,
    DateTime from,
    DateTime to,
  );

  /// The periods asleep that start in the range, in any order; they can overlap.
  Future<List<HealthEntry>> asleep(DateTime from, DateTime to);

  /// Steps in the range as Apple Health shows them: those counted by several devices at once only
  /// once, and of an entry that lies partly in the range that part.
  Future<int> steps(DateTime from, DateTime to);

  /// The [steps] of each hour in the range; the first hour begins at [from].
  Future<List<int>> stepsPerHour(DateTime from, DateTime to);
}

/// Apple Health reports that the app has no access.
class HealthAccessDenied implements Exception {
  const HealthAccessDenied();
}

/// The iPhone is locked, and Apple Health can only be read again once it is not.
class HealthLocked implements Exception {
  const HealthLocked();
}

/// The request for access failed, which says nothing about what the user allowed: for example,
/// the device has no Apple Health.
class HealthRequestFailed implements Exception {
  const HealthRequestFailed([this.reason]);

  /// What HealthKit gave as the reason, if it gave one.
  final String? reason;

  @override
  String toString() => 'HealthRequestFailed: ${reason ?? 'no reason given'}';
}

/// An entry with its period and the app or device that wrote it.
class HealthEntry {
  const HealthEntry({
    required this.start,
    required this.end,
    required this.sourceId,
    required this.sourceName,
  });

  final DateTime start;
  final DateTime end;
  final String sourceId;
  final String sourceName;
}

class HealthSample extends HealthEntry {
  const HealthSample({
    required super.start,
    required super.end,
    required super.sourceId,
    required super.sourceName,
    required this.value,
  });

  final double value;
}

class HealthRoute extends HealthEntry {
  const HealthRoute({
    required super.start,
    required super.end,
    required super.sourceId,
    required super.sourceName,
    required this.points,
  });

  final List<RoutePoint> points;
}
