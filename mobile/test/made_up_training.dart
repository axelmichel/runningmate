import 'dart:math';

import 'package:runningmate_companion/health/model.dart';

import 'fake_health.dart';

/// Made-up activities with route and heart rate, on which the numbers of the desktop app were
/// calculated with its own code, see `desktop_parity_test.dart`.
final madeUpTraining = [
  // Before the last 90 days: only the curve knows it.
  _activity('long ago', DateTime.utc(2029, 11, 20, 9), minutes: 40, bpm: 150),
  _activity('hilly', DateTime.utc(2030, 3, 2, 7), minutes: 35, hills: 25),
  _activity(
    'ride',
    DateTime.utc(2030, 3, 6, 16),
    sport: 'biking',
    minutes: 70,
    speed: 7.2,
    bpm: 132,
  ),
  _activity(
    'hike',
    DateTime.utc(2030, 3, 9, 8),
    sport: 'hiking',
    minutes: 90,
    speed: 1.3,
    bpm: 108,
    hills: 60,
  ),
  _activity(
    'paused',
    DateTime.utc(2030, 3, 12, 17),
    minutes: 45,
    bpm: 155,
    pause: const Duration(minutes: 6),
  ),
  _activity('no heart rate', DateTime.utc(2030, 3, 14, 7), minutes: 30, bpm: 0),
  // The same day as the next one.
  _activity('skating', DateTime.utc(2030, 3, 17, 6), sport: 'skating'),
  _activity(
    'intervals',
    DateTime.utc(2030, 3, 17, 18),
    minutes: 50,
    speed: 3.1,
    bpm: 160,
    swing: 24,
  ),
  // Points too far apart for the training effect, and for the zones.
  _activity('sparse', DateTime.utc(2030, 3, 20, 7), minutes: 40, step: 20),
  _activity('very sparse', DateTime.utc(2030, 3, 21, 7), minutes: 40, step: 40),
  _activity(
    'second ride',
    DateTime.utc(2030, 3, 24, 16),
    sport: 'biking',
    minutes: 45,
    speed: 7.5,
    bpm: 118,
    hills: 30,
  ),
  _activity('easy', DateTime.utc(2030, 3, 26, 7), speed: 2.9, bpm: 121),
];

/// Heart rate every 5 seconds and a point every [step] seconds, in a wide curve.
Workout _activity(
  String id,
  DateTime start, {
  String sport = 'running',
  int minutes = 30,
  double speed = 2.8,
  double bpm = 145,
  double swing = 8,
  double hills = 4,
  int step = 1,
  Duration pause = Duration.zero,
}) {
  final seconds = minutes * 60;
  DateTime at(int second) => start
      .add(Duration(seconds: second))
      .add(second > seconds ~/ 2 ? pause : Duration.zero);
  double wave(int second, int period) => sin(2 * pi * second / period);
  final route = <RoutePoint>[];
  var (north, east) = (0.0, 0.0);
  for (var second = 0; second <= seconds; second += step) {
    final direction = 2 * pi * second / seconds;
    final meters = step * speed * (1 + 0.12 * wave(second, 420));
    north += meters * cos(direction);
    east += meters * sin(direction);
    route.add(
      RoutePoint(
        time: at(second),
        latitude: 48 + north / 111195,
        longitude: 8.2 + east / 111195 / cos(48 * pi / 180),
        altitude: 200 + hills * wave(second, 900),
      ),
    );
  }
  return workout(
    id,
    start,
    sport: sport,
    length: at(seconds).difference(start),
    duration: Duration(minutes: minutes),
  ).withDetails(route, [
    if (bpm > 0)
      for (var second = 2; second < seconds; second += 5)
        HeartRatePoint(
          at(second),
          (bpm + swing * wave(second, 480) - 45 * exp(-second / 90))
              .roundToDouble(),
        ),
  ]);
}
