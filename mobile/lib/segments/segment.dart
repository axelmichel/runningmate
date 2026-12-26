import '../health/model.dart';

/// Places that earn a trophy, as on the Mac (`TROPHY_RANKS` in `segment-math.ts`).
const trophyPlaces = 3;

/// A stretch marked on the Mac, with every pass over it. The iPhone only shows what the Mac found.
class Segment {
  const Segment._(
    this.id,
    this.value,
    this.efforts, {
    required this.title,
    required this.sport,
    required this.meters,
    required this.climbed,
    required this.grade,
    required this.steepest,
    required this.lowest,
    required this.highest,
    required this.points,
    required this.metersAt,
  });

  /// From [value] as the Mac hands it over (ADR-0015), without its efforts. Throws if something is
  /// missing or has another type.
  factory Segment(int id, Map<String, dynamic> value, List<Effort> efforts) {
    double number(String name) => (value[name] as num).toDouble();
    final points = [
      for (final point in value['points'] as List)
        [for (final number in point as List) (number as num).toDouble()],
    ];
    return Segment._(
      id,
      value,
      efforts,
      title: value['title'] as String,
      sport: switch (value['view']) {
        'Running' => 'running',
        'Cycling' => 'biking',
        'Walking' => 'walking',
        _ => 'other',
      },
      meters: number('distance'),
      climbed: number('elevationGain'),
      grade: number('avgGrade'),
      steepest: number('maxGrade'),
      lowest: number('minElevation'),
      highest: number('maxElevation'),
      points: [
        for (final (index, point) in points.indexed)
          RoutePoint(
            // It has no times. One a second is a recording without a gap.
            time: DateTime.fromMillisecondsSinceEpoch(index * 1000),
            latitude: point[0],
            longitude: point[1],
            altitude: point[2],
          ),
      ],
      metersAt: [for (final point in points) point[3]],
    );
  }

  /// The one it has on the Mac.
  final int id;

  /// As it is stored.
  final Map<String, dynamic> value;

  /// Fastest first, in the order of the Mac.
  final List<Effort> efforts;
  final String title;

  /// Named as in [Workout.sport].
  final String sport;

  /// Its length.
  final double meters;

  /// The metres climbed on it.
  final double climbed;

  /// The average and the steepest climb, in percent.
  final double grade;
  final double steepest;

  /// Metres above the sea.
  final double lowest;
  final double highest;

  /// Its course, and how far from its start each point is.
  final List<RoutePoint> points;
  final List<double> metersAt;

  Effort? get best => efforts.firstOrNull;

  /// The last pass; of several at the same time the fastest.
  Effort? get latest => efforts.isEmpty
      ? null
      : efforts.reduce((a, b) => b.start.isAfter(a.start) ? b : a);

  /// The first pass of all.
  Effort? get oldest => efforts.isEmpty
      ? null
      : efforts.reduce((a, b) => b.start.isBefore(a.start) ? b : a);
}

/// A pass over a segment in an activity.
class Effort {
  const Effort({
    required this.activity,
    required this.start,
    required this.seconds,
    required this.bpm,
    required this.startKm,
    required this.endKm,
    required this.rank,
  });

  /// The [Workout.id], also if the iPhone does not have the activity; null if it never can.
  final String? activity;
  final DateTime start;

  /// How long it took, as exactly as the Mac says it.
  final double seconds;

  /// The average heart rate.
  final double? bpm;

  /// Where in the activity it was.
  final double startKm;
  final double endKm;

  /// 1 for the fastest; equal times share a place.
  final int rank;

  bool get earnsTrophy => rank <= trophyPlaces;

  /// Rounded as in the desktop app.
  Duration get time => Duration(seconds: seconds.round());

  /// Per kilometre of a segment of so many [meters], calculated as in the desktop app.
  Duration paceOn(double meters) =>
      Duration(seconds: (seconds / 60 / (meters / 1000) * 60).round());

  /// The same in km/h.
  double speedOn(double meters) => meters / 1000 / (seconds / 3600);
}

/// A pass over a [segment] in an activity. Two over the same one have the same [number], with
/// which it is marked on the map.
typedef Passed = ({int number, Segment segment, Effort effort});

/// The passes over [segments] in [activity], in the order in which they were done.
List<Passed> passesOf(List<Segment> segments, String activity) {
  final found = [
    for (final segment in segments)
      for (final effort in segment.efforts)
        if (effort.activity == activity) (segment, effort),
  ];
  // Those that begin together keep the order of the segments.
  final order = [for (var i = 0; i < found.length; i++) i]
    ..sort((a, b) {
      final byStart = found[a].$2.startKm.compareTo(found[b].$2.startKm);
      return byStart == 0 ? a - b : byStart;
    });
  final numbers = <int, int>{};
  return [
    for (final (segment, effort) in [for (final i in order) found[i]])
      (
        number: numbers.putIfAbsent(segment.id, () => numbers.length + 1),
        segment: segment,
        effort: effort,
      ),
  ];
}
