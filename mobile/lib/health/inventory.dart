import 'health_source.dart';
import 'model.dart';
import 'routes.dart';

/// What one app or device wrote to Apple Health.
class SourceInventory {
  const SourceInventory({
    required this.sourceId,
    required this.sourceName,
    required this.counts,
    required this.workoutsWithRoute,
  });

  final String sourceId;
  final String sourceName;

  /// Number of entries; kinds without any are missing.
  final Map<HealthKind, int> counts;

  /// How many of the workouts have a route; null until the routes are counted.
  final int? workoutsWithRoute;
}

/// The counts of the kinds that are done, by source name. [counting] is the kind being counted,
/// null when all are done.
class Inventory {
  const Inventory({required this.sources, required this.counting});

  final List<SourceInventory> sources;
  final HealthKind? counting;
}

/// Counts all entries in Apple Health, one kind after the other. Routes and heart rate can take a
/// while with years of data, so there is an [Inventory] before each kind and one at the end.
Stream<Inventory> readInventory(HealthSource source) async* {
  final tallies = <String, _Tally>{};
  final workouts = <HealthEntry>[];
  final routes = <HealthEntry>[];
  Map<String, int>? withRoute;

  for (final kind in HealthKind.values) {
    final done = _inventory(tallies, withRoute, kind);
    yield done;
    await for (final entries in source.allEntries(kind)) {
      if (kind == HealthKind.workouts) workouts.addAll(entries);
      if (kind == HealthKind.routes) routes.addAll(entries);
      for (final entry in entries) {
        tallies
            .putIfAbsent(entry.sourceId, () => _Tally(entry))
            .add(kind, entry);
      }
      // Only at a yield does the stream notice that it was cancelled and stop reading.
      yield done;
    }
    if (kind == HealthKind.routes) {
      withRoute = {};
      for (final index in matchRoutes(workouts, routes).keys) {
        withRoute.update(
          workouts[index].sourceId,
          (count) => count + 1,
          ifAbsent: () => 1,
        );
      }
    }
  }
  yield _inventory(tallies, withRoute, null);
}

/// The counts of one source while they still grow.
class _Tally {
  _Tally(this.newest);

  /// Has the current name of a source that was renamed.
  HealthEntry newest;
  final counts = <HealthKind, int>{};

  void add(HealthKind kind, HealthEntry entry) {
    if (!entry.end.isBefore(newest.end)) newest = entry;
    counts.update(kind, (count) => count + 1, ifAbsent: () => 1);
  }
}

/// A copy, so that counting on does not change it.
Inventory _inventory(
  Map<String, _Tally> tallies,
  Map<String, int>? withRoute,
  HealthKind? counting,
) => Inventory(
  sources:
      [
        for (final MapEntry(key: id, value: tally) in tallies.entries)
          SourceInventory(
            sourceId: id,
            sourceName: tally.newest.sourceName,
            counts: {...tally.counts},
            workoutsWithRoute: withRoute == null ? null : withRoute[id] ?? 0,
          ),
      ]..sort(
        (a, b) =>
            a.sourceName.toLowerCase().compareTo(b.sourceName.toLowerCase()),
      ),
  counting: counting,
);
