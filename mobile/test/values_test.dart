import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/values.dart';

import 'fake_health.dart';

void main() {
  final start = DateTime(2030, 5, 20, 8);

  RoutePoint at(int seconds, {double? altitude}) => RoutePoint(
    time: start.add(Duration(seconds: seconds)),
    latitude: 0,
    longitude: 0,
    altitude: altitude,
  );

  group('pace and speed', () {
    (Duration?, double?) of(
      String sport, {
      int? meters = 10000,
      Duration duration = const Duration(minutes: 50),
    }) {
      // Pauses, which do not count, make the activity longer than its duration.
      final activity = workout(
        'a',
        start,
        sport: sport,
        length: const Duration(hours: 2),
        duration: duration,
        distanceMeters: meters,
      );
      return (averagePace(activity), averageSpeed(activity));
    }

    test(
      'runs, walks and hikes have a pace, rides a speed, others neither',
      () {
        for (final sport in [
          'running',
          'running_treadmill',
          'walking',
          'walking_treadmill',
          'hiking',
        ]) {
          expect(of(sport), (const Duration(minutes: 5), null), reason: sport);
        }
        for (final sport in ['biking', 'biking_stationary']) {
          final (pace, speed) = of(sport);
          expect(pace, isNull);
          expect(speed, closeTo(12, 1e-9), reason: sport);
        }
        for (final sport in ['yoga', 'swimming']) {
          expect(of(sport), (null, null), reason: sport);
        }
      },
    );

    test('a pace is rounded to the second', () {
      // 329.93 seconds per kilometre.
      expect(
        of(
          'running',
          meters: 8420,
          duration: const Duration(minutes: 46, seconds: 18),
        ).$1,
        const Duration(minutes: 5, seconds: 30),
      );
    });

    test('there is none without distance or duration', () {
      for (final sport in ['running', 'biking']) {
        expect(of(sport, meters: null), (null, null));
        expect(of(sport, meters: 0), (null, null));
        expect(of(sport, duration: Duration.zero), (null, null));
      }
    });
  });

  test('the elevation gain adds up every climb', () {
    for (final (altitudes, gain) in <(List<double?>, double?)>[
      ([], null),
      ([100], null),
      ([null, null], null),
      ([100, null], null),
      ([100, 100], 0),
      ([100, 90, 80], 0),
      // Neither smoothed nor reduced by descents.
      ([100, 100.5, 100, 103, 90, 91], 4.5),
      ([100, null, 105], 5),
    ]) {
      final route = [
        for (final (i, altitude) in altitudes.indexed)
          at(i, altitude: altitude),
      ];
      expect(elevationGain(route), gain, reason: '$altitudes');
    }
  });

  test('the heart rate has a range if there is any', () {
    expect(heartRateRange([]), isNull);
    expect(
      heartRateRange([
        for (final bpm in [100.0, 160.0, 130.0]) HeartRatePoint(start, bpm),
      ]),
      (lowest: 100.0, average: 130.0, highest: 160.0),
    );
  });

  test('a route is parted where the recording has a gap', () {
    for (final (seconds, parts) in [
      (<int>[], <int>[]),
      ([0], [1]),
      ([0, 3600], [2]),
      ([0, 1, 2, 3], [4]),
      // Up to ten seconds is no pause.
      ([0, 1, 2, 12, 13], [5]),
      ([0, 1, 2, 13, 14], [3, 2]),
      ([0, 1, 2, 100, 200, 201, 202], [3, 1, 3]),
      // An app that writes a point every half minute.
      ([0, 30, 60, 90, 180, 210], [6]),
      ([0, 30, 60, 90, 400, 430], [4, 2]),
    ]) {
      expect(
        routeParts([for (final second in seconds) at(second)])
            .map((part) => part.length),
        parts,
        reason: '$seconds',
      );
    }
  });
}
