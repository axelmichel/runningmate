import 'health_source.dart';

/// Assigns each route to the workout it belongs to: the one of the same source it overlaps most.
/// (Apple Health links the two only internally.) Returns the routes per index in [workouts],
/// oldest first; routes without a workout are left out.
Map<int, List<R>> matchRoutes<R extends HealthEntry>(
  List<HealthEntry> workouts,
  List<R> routes,
) {
  final matches = <int, List<R>>{};
  for (final route in routes) {
    int? best;
    var bestOverlap = Duration.zero;
    for (final (index, workout) in workouts.indexed) {
      if (workout.sourceId != route.sourceId) continue;
      final start = route.start.isAfter(workout.start)
          ? route.start
          : workout.start;
      final end = route.end.isBefore(workout.end) ? route.end : workout.end;
      final overlap = end.difference(start);
      if (overlap.isNegative) continue;
      if (best == null || overlap > bestOverlap) {
        best = index;
        bestOverlap = overlap;
      }
    }
    if (best != null) matches.putIfAbsent(best, () => []).add(route);
  }
  for (final found in matches.values) {
    found.sort((a, b) => a.start.compareTo(b.start));
  }
  return matches;
}
