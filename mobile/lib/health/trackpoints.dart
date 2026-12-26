import 'model.dart';

/// A moment of a recording: with a position, a heart rate or both.
typedef Trackpoint = ({DateTime time, RoutePoint? position, double? bpm});

/// Each point of a route gets the nearest heart rate up to this far from it: the desktop app counts
/// heart rate only at a point of the route.
const _heartRateReach = Duration(seconds: 15);

/// [activity], which needs its route and heart rate, as the points the Mac gets of it, or has if it
/// is from there. The numbers of the desktop app come from these points.
///
/// A route that began before the activity or went on after it is cut to it. Heart rate without a
/// point of the route near it has a point of its own.
List<Trackpoint> trackpointsOf(Workout activity) {
  // What came from the Mac is as it is there.
  final own = activity.inHealth;
  final reach = own ? _heartRateReach : Duration.zero;
  final route = [
    for (final point in activity.route)
      if (!own ||
          !point.time.isBefore(activity.start) &&
              !point.time.isAfter(activity.end))
        point,
  ];
  final beats = activity.heartRate;
  final routeTimes = [for (final point in route) point.time];
  final beatTimes = [for (final beat in beats) beat.time];
  final beatsAlong = _nearest(routeTimes, beatTimes, reach);
  final pointsNear = _nearest(beatTimes, routeTimes, reach);
  return [
    for (final (index, point) in route.indexed)
      (
        time: point.time,
        position: point,
        bpm: switch (beatsAlong[index]) {
          final beat? => beats[beat].bpm,
          null => null,
        },
      ),
    for (final (index, beat) in beats.indexed)
      if (pointsNear[index] == null)
        (time: beat.time, position: null, bpm: beat.bpm),
  ]..sort((a, b) => a.time.compareTo(b.time));
}

/// The heart rate of [activity] at each second from its start to its end, as it would be along a
/// route: for one that has none.
List<double?> heartRateBySecond(Workout activity) {
  final beats = activity.heartRate;
  final seconds = activity.end.difference(activity.start).inSeconds;
  final nearest = _nearest(
    [
      for (var i = 0; i <= seconds; i++)
        activity.start.add(Duration(seconds: i)),
    ],
    [for (final beat in beats) beat.time],
    _heartRateReach,
  );
  return [for (final index in nearest) index == null ? null : beats[index].bpm];
}

/// For each of [times] the index of the nearest of [others], null if that is out of [reach]. Both
/// are sorted.
List<int?> _nearest(
  List<DateTime> times,
  List<DateTime> others,
  Duration reach,
) {
  var next = 0;
  Duration away(DateTime time, int index) =>
      others[index].difference(time).abs();
  return [
    for (final time in times)
      if (others.isEmpty)
        null
      else
        () {
          while (next + 1 < others.length &&
              away(time, next + 1) <= away(time, next)) {
            next++;
          }
          return away(time, next) <= reach ? next : null;
        }(),
  ];
}
