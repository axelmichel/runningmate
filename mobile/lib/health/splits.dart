/// The splits of an activity and what of it counts for later ones, calculated as in
/// `app/src-tauri/src/importer` of the desktop app (`segments.rs`, `track.rs`, `metrics.rs`;
/// `docs/metrics/activity-data.md`).
library;

import 'dart:convert';
import 'dart:math';

import 'model.dart';
import 'track.dart';
import 'trackpoints.dart';
import 'values.dart';

/// [sport] among those the desktop app has: it counts every other one as a walk.
SportFamily familyOnMac(String sport) => switch (sportFamily(sport)) {
  SportFamily.other => SportFamily.walking,
  final family => family,
};

/// Watts estimated for a rider or runner of some weight: [perKg] of body weight, and [fixed].
typedef Power = ({double perKg, double fixed});

class Split {
  const Split({
    required this.bpm,
    required this.pace,
    required this.speed,
    required this.power,
    required this.seconds,
    required this.kilometers,
  });

  /// The average heart rate as a whole number, 0 without any.
  final int bpm;

  /// Minutes per kilometre over the whole time of the split, 0 without distance or time.
  final double pace;

  /// The average speed in m/s; null if it is not known at any point.
  final double? speed;
  final Power power;

  /// From its start to its end.
  final int seconds;

  /// Along the ground; only the last split of an activity is shorter than the others.
  final double kilometers;

  /// The average power of someone of [weight] kg, in whole watts.
  int watts(double weight) => roundEven(power.perKg * weight + power.fixed);
}

/// What an activity adds to the analysis of later ones.
class Summary {
  const Summary({
    this.splits = const [],
    this.kilometers = 0,
    this.movingSeconds = 0,
    this.climbed = 0,
    this.bpm = 0,
  });

  factory Summary.fromJson(String json) {
    final [
      num kilometers,
      num moving,
      List<dynamic> splits,
      num climbed,
      int bpm,
    ] = jsonDecode(json) as List<dynamic>;
    return Summary(
      kilometers: kilometers.toDouble(),
      movingSeconds: moving.toDouble(),
      climbed: climbed.toDouble(),
      bpm: bpm,
      splits: [
        for (final split in splits)
          if (split case [
            final int bpm,
            final num pace,
            final num? speed,
            final num perKg,
            final num fixed,
            final int seconds,
            final num kilometers,
          ])
            Split(
              bpm: bpm,
              pace: pace.toDouble(),
              speed: speed?.toDouble(),
              power: (perKg: perKg.toDouble(), fixed: fixed.toDouble()),
              seconds: seconds,
              kilometers: kilometers.toDouble(),
            ),
      ],
    );
  }

  /// None without a [trackOf] the activity.
  final List<Split> splits;

  /// Along the route, with two decimals.
  final double kilometers;

  /// Without pauses.
  final double movingSeconds;

  /// Metres, 0 if there is no altitude.
  final double climbed;

  /// The average heart rate as a whole number, 0 without any.
  final int bpm;

  String toJson() => jsonEncode([
    kilometers,
    movingSeconds,
    [
      for (final split in splits)
        [
          split.bpm,
          split.pace,
          split.speed,
          split.power.perKg,
          split.power.fixed,
          split.seconds,
          split.kilometers,
        ],
    ],
    climbed,
    bpm,
  ]);
}

/// The points of [activity] the desktop app calculates with: those with a position and an
/// altitude. Null if there are not two; the desktop app does not take such an activity, or lets it
/// wait for a route.
List<Trackpoint>? trackOf(Workout activity) {
  final points = [
    for (final point in trackpointsOf(activity))
      if (point.position?.altitude != null) point,
  ];
  return points.length < 2 ? null : points;
}

/// [activity] needs its route and heart rate.
Summary summaryOf(Workout activity) {
  final points = trackOf(activity);
  if (points == null) {
    return Summary(
      bpm: roundEven(
        mean([for (final beat in activity.heartRate) beat.bpm]) ?? 0,
      ),
    );
  }
  final family = familyOnMac(activity.sport);
  final track = Track([for (final point in points) point.position!], family);
  final pauses = track.seconds.nonNulls
      .where((seconds) => seconds > pauseSeconds)
      .fold(0.0, (sum, seconds) => sum + seconds);
  final elapsed = points.last.time.difference(points.first.time).inSeconds;
  return Summary(
    splits: _split(points, track, family),
    kilometers: roundEven(_projectedMeters(points, track) / 10) / 100,
    movingSeconds: elapsed - pauses.roundToDouble(),
    climbed: elevationGain(activity.route) ?? 0,
    bpm: roundEven(mean([for (final point in points) ?point.bpm]) ?? 0),
  );
}

/// Halves go to the even neighbour.
int roundEven(double value) {
  final below = value.floor();
  final rest = value - below;
  return rest < 0.5 || rest == 0.5 && below.isEven ? below : below + 1;
}

/// A split ends after this many metres.
double _splitMeters(SportFamily family) =>
    family == SportFamily.cycling ? 5000 : 1000;

List<Split> _split(List<Trackpoint> points, Track track, SportFamily family) {
  final length = _splitMeters(family) / 1000;
  final splits = <Split>[];
  // The end of a split is the start of the next one, but only its time: the point itself is not
  // in it.
  var start = points.first.time;
  var first = 0;
  var kilometers = 0.0;
  void finish(int last) {
    final end = points[last].time;
    final minutes = end.difference(start).inMicroseconds / 6e7;
    final beats = [for (var i = first; i <= last; i++) ?points[i].bpm];
    final powers = [
      for (var i = first; i <= last; i++) _powerAt(points, track, family, i),
    ];
    splits.add(
      Split(
        bpm: roundEven(mean(beats) ?? 0),
        pace: minutes != 0 && kilometers != 0 ? minutes / kilometers : 0,
        speed: mean([for (var i = first; i <= last; i++) ?track.speed[i]]),
        power: (
          perKg: mean([for (final power in powers) power.perKg])!,
          fixed: mean([for (final power in powers) power.fixed])!,
        ),
        // The desktop app stores the times in whole seconds.
        seconds: _unixSeconds(end) - _unixSeconds(start),
        kilometers: kilometers,
      ),
    );
    start = end;
    first = last + 1;
    kilometers = 0;
  }

  for (var i = 0; i < points.length; i++) {
    kilometers += track.steps[i] / 1000;
    if (kilometers >= length) finish(i);
  }
  if (kilometers > 0) finish(points.length - 1);
  return splits;
}

int _unixSeconds(DateTime time) => (time.millisecondsSinceEpoch / 1000).floor();

/// The watts at a point, from speed and climb: for a ride from rolling resistance and drag, on foot
/// a quarter of what the ACSM equations say is burned above rest.
Power _powerAt(
  List<Trackpoint> points,
  Track track,
  SportFamily family,
  int i,
) {
  final speed = track.speed[i];
  if (speed == null) return (perKg: 0, fixed: 0);
  if (family == SportFamily.cycling) {
    const bike = 8.0;
    const rolling = 0.004 * 9.81;
    const drag = 0.5 * 1.225 * 0.27;
    return (
      perKg: rolling * speed,
      fixed: rolling * bike * speed + drag * speed * speed * speed,
    );
  }
  final rise = max(
    0,
    points[i].position!.altitude! - points[i - 1].position!.altitude!,
  );
  final (level, climbing) = family == SportFamily.running
      ? (0.2, 0.9)
      : (0.1, 1.8);
  const joulesPerMl = 0.005 * 4184;
  const efficiency = 0.25;
  return (
    perKg:
        (level * speed + climbing * rise / track.times[i]!) *
        joulesPerMl *
        efficiency,
    fixed: 0,
  );
}

/// The length of the route on the map in UTM the desktop app measures distances on: up to 0.1 %
/// more or less than on the ground.
double _projectedMeters(List<Trackpoint> points, Track track) {
  final longitude = mean([
    for (final point in points) point.position!.longitude,
  ])!;
  final zone = ((longitude + 180) ~/ 6 + 1).clamp(1, 60);
  final center = zone * 6 - 183;
  var meters = 0.0;
  for (var i = 1; i < points.length; i++) {
    final (a, b) = (points[i - 1].position!, points[i].position!);
    meters +=
        track.steps[i] *
        _utmScale(
          (a.latitude + b.latitude) / 2,
          (a.longitude + b.longitude) / 2 - center,
        );
  }
  return meters;
}

/// How much longer something is in UTM than on the ground, [fromCenter] degrees of longitude from
/// the middle of the zone.
double _utmScale(double latitude, double fromCenter) {
  const radians = pi / 180;
  const secondEccentricity = 0.00673949674228;
  final cosine = cos(latitude * radians);
  final tangent = pow(tan(latitude * radians), 2);
  final c = secondEccentricity * cosine * cosine;
  final a = pow(fromCenter * radians * cosine, 2);
  return 0.9996 *
      (1 +
          (1 + c) * a / 2 +
          (5 - 4 * tangent + 42 * c + 13 * c * c - 28 * secondEccentricity) *
              a *
              a /
              24);
}
