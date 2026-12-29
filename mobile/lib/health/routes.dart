import 'health_source.dart';
import 'model.dart';
import 'track.dart';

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

/// Metres along [points].
double routeLength(List<RoutePoint> points) {
  var length = 0.0;
  for (var i = 1; i < points.length; i++) {
    length += metersBetween(points[i - 1], points[i]);
  }
  return length;
}

/// The recordings of the way of one workout in [routes]. Apple Health can have several of the same
/// time, for example of two devices: put together they would jump to and fro. Of those only the one
/// closest to the measured [distance] stays, without a distance the longest one. Parts that follow each
/// other, as after a pause, all stay, oldest first.
List<HealthRoute> withoutCopies(List<HealthRoute> routes, int? distance) {
  if (routes.length < 2) return routes;
  final off = {
    for (final route in routes)
      route: distance == null
          ? -routeLength(route.points)
          : (routeLength(route.points) - distance).abs(),
  };
  final kept = <HealthRoute>[];
  final closestFirst = [...routes]..sort((a, b) => off[a]!.compareTo(off[b]!));
  for (final route in closestFirst) {
    if (!kept.any((other) => _atTheSameTime(route, other))) kept.add(route);
  }
  return kept..sort((a, b) => a.start.compareTo(b.start));
}

/// The end of a part and the beginning of the next one can overlap a little.
const _overlap = Duration(seconds: 30);

bool _atTheSameTime(HealthRoute a, HealthRoute b) {
  final start = a.start.isAfter(b.start) ? a.start : b.start;
  final end = a.end.isBefore(b.end) ? a.end : b.end;
  return end.difference(start) > _overlap;
}
