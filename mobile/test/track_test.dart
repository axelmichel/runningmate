import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/grade.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/track.dart';
import 'package:runningmate_companion/health/values.dart';

const running = SportFamily.running;
const walking = SportFamily.walking;
const cycling = SportFamily.cycling;

final start = DateTime.utc(2030, 5, 20, 8);

const step = 1000 / 60;

/// The track of `importer/grade.rs`: 3 km north in steps of 1000/60 m every 6 s (6:00 min/km);
/// [pauseAt] comes 600 s after the point before.
Track trackOver(
  SportFamily family,
  double? Function(int i) altitude, {
  int? pauseAt,
}) => Track([
  for (var i = 0; i <= 180; i++)
    RoutePoint(
      time: start.add(
        Duration(seconds: i * 6 + (pauseAt != null && i >= pauseAt ? 600 : 0)),
      ),
      latitude: 48 + i * step / 111195,
      longitude: -3.8,
      altitude: altitude(i),
    ),
], family);

/// [trackOver] a steady [grade], with [noise] metres added and taken off in turn.
Track track(
  SportFamily family,
  double grade, {
  double noise = 0,
  int? pauseAt,
}) => trackOver(
  family,
  (i) => 200 + grade * i * step + (i.isEven ? noise : -noise),
  pauseAt: pauseAt,
);

/// GAP over pace, from the energy of the points [from] to [to]: `docs/metrics/pace.md`.
double ratio(Track track, {int from = 0, int to = 180}) {
  var distance = 0.0;
  var flat = 0.0;
  for (var i = from; i <= to; i++) {
    if (track.gap[i] == null) continue;
    distance += track.steps[i];
    flat += track.steps[i] * track.costFactors[i]!;
  }
  return distance / flat;
}

void main() {
  group('as in the tests of the desktop app:', () {
    test('costs match Minetti', () {
      double run(double gradient) => energyCost(running, gradient)!;
      expect(run(0), closeTo(3.6, 1e-12));
      expect(run(0.1), closeTo(5.968214, 1e-6));
      expect(run(-0.18), lessThan(run(-0.1)));
      expect(run(-0.18), lessThan(run(-0.3)));
      expect(run(-0.45), greaterThan(run(0)));
      expect(energyCost(walking, 0), closeTo(2.5, 1e-12));
      expect(run(0.8), run(maxGradient));
      expect(energyCost(cycling, 0.1), isNull);
    });

    test('the slope is fitted through noise', () {
      final distance = [for (var i = 0; i < 200; i++) i * 5.0];
      final found = gradients(distance, [
        for (final (i, d) in distance.indexed) 0.05 * d + (i.isEven ? 2 : -2),
      ]);
      for (final gradient in found.sublist(10, 190)) {
        expect(gradient, closeTo(0.05, 0.01));
      }
    });

    test('gradients are limited and short tracks flat', () {
      expect(gradients([0, 50, 100], [0, 50, 100]), everyElement(maxGradient));
      expect(gradients([0, 5], [0, 3]), [0, 0]);
      expect(
        gradients([0, 30, 30, 30, 60], [0, 3, 3, 3, 6]),
        everyElement(closeTo(0.1, 1e-9)),
      );
    });

    test('on the flat the GAP is the pace', () {
      final flat = track(running, 0);
      expect(flat.gap.nonNulls, hasLength(180));
      expect(flat.gap, flat.pace);
      expect(ratio(flat), closeTo(1, 1e-12));
    });

    test('uphill the GAP is faster than the pace', () {
      final up = track(running, 0.05);
      expect(ratio(up), closeTo(1 / costFactor(running, 0.05)!, 1e-3));
      expect(ratio(up), lessThan(0.85));
      expect(
        costFactor(walking, 0.05),
        greaterThan(costFactor(running, 0.05)!),
      );
    });

    test('downhill it is slower until it gets steep', () {
      expect(ratio(track(running, -0.1)), greaterThan(1.5));
      expect(ratio(track(running, -0.4)), lessThan(1));
    });

    test('noise of the elevation is smoothed out', () {
      expect(ratio(track(running, 0, noise: 3)), closeTo(1, 0.02));
    });

    test('the step over a pause has no GAP', () {
      final paused = track(running, 0.05, pauseAt: 90);
      expect(paused.gap[90], isNull);
      expect(paused.gap[89], isNotNull);
      expect(paused.gap[91], isNotNull);
    });

    test('a kilometre uphill has the GAP of its slope', () {
      final factor = costFactor(running, 0.05)!;
      expect(
        ratio(track(running, 0.05), from: 61, to: 120) * factor,
        closeTo(1, 1e-3),
      );
    });

    test('a hilly loop is faster adjusted', () {
      final loop = trackOver(
        running,
        (i) => 200 + 0.05 * step * (90 - (i - 90).abs()),
      );
      expect(ratio(loop), lessThan(0.99));
    });

    test('rides have none', () {
      final ride = track(cycling, 0.05);
      expect(ride.gap.nonNulls, isEmpty);
    });
  });

  group('the desktop app calculates the same', () {
    // Printed by `Track::new` in `importer/track.rs` for the same points.
    for (final (family, seconds, scale, meters, expected) in [
      (
        running,
        6,
        1.0,
        917.750897,
        [
          (1, 16.945747, 5.901197, 3.787857),
          (2, 15.419734, 6.485209, 4.174551),
          (20, 16.789246, 5.956206, 7.855070),
          (39, 16.598847, 6.024527, 7.162439),
          (40, 14.865056, null, null),
          (41, 13.569025, 7.369741, 7.940065),
          (60, 13.498695, 7.408139, 4.737241),
        ],
      ),
      // Every second: smoothed over five points, also over the pause.
      (
        running,
        1,
        0.18,
        165.197359,
        [
          (1, 3.050235, 5.464071, 4.465282),
          (7, 3.084396, 5.403555, 5.044815),
          (39, 2.987835, 5.578186, 6.238004),
          (40, 2.675759, null, null),
          (41, 2.442480, null, null),
          (60, 2.429847, 6.859155, 4.931097),
        ],
      ),
      (
        walking,
        6,
        0.5,
        458.879170,
        [
          (1, 8.472875, 11.802393, 6.775726),
          (20, 8.394659, 11.912360, 18.011023),
          (60, 6.749487, 14.815971, 8.315514),
        ],
      ),
      (
        cycling,
        6,
        2.0,
        1835.472018,
        [(1, 33.891486, 2.950599, null), (60, 26.996273, 3.704222, null)],
      ),
    ]) {
      test('for $family every $seconds s', () {
        final track = Track([
          for (var i = 0; i <= 60; i++)
            RoutePoint(
              time: start.add(
                Duration(seconds: i * seconds + (i >= 40 ? 30 : 0)),
              ),
              latitude: 48 + scale * i * 1.2e-4 + scale * 2e-5 * sin(i),
              longitude: -3.8 + scale * i * 1.0e-4,
              altitude: 50 + scale * 12 * sin(i / 9),
            ),
        ], family);
        expect(track.distance.last, closeTo(meters, 1e-3));
        Matcher near(double? value) =>
            value == null ? isNull : closeTo(value, 1e-4);
        for (final (i, metersAt, pace, gap) in expected) {
          expect(track.steps[i], near(metersAt), reason: '$i');
          expect(track.pace[i], near(pace), reason: '$i');
          expect(track.gap[i], near(gap), reason: '$i');
        }
      });
    }
  });

  test(
    'times that are not whole seconds change the pace only after a pause',
    () {
      // A point every second with a pause before the 50th, `late` milliseconds off.
      Track recorded(int Function(int i) late) => Track([
        for (var i = 0; i < 100; i++)
          RoutePoint(
            time: start.add(
              Duration(seconds: i + (i >= 50 ? 30 : 0), milliseconds: late(i)),
            ),
            latitude: i * 2.7e-5 + 3e-6 * sin(i),
            longitude: 0,
            altitude: 20 + i / 10,
          ),
      ], running);
      final whole = recorded((_) => 0);
      final uneven = recorded((i) => i % 2);
      for (var i = 1; i < 100; i++) {
        if (i >= 50 && i < 55) {
          // The smoothed gaps spread the pause over five points. Only gaps of exactly one second
          // are smoothed, as in the desktop app; otherwise just the point after the pause has none.
          expect(whole.pace[i], isNull, reason: '$i');
          expect(uneven.pace[i], i == 50 ? isNull : isNotNull, reason: '$i');
          continue;
        }
        // The smoothing takes the mean of the times, not of the distances.
        expect(uneven.pace[i], closeTo(whole.pace[i]!, 0.01), reason: '$i');
        expect(uneven.gap[i], closeTo(whole.gap[i]!, 0.01), reason: '$i');
      }
    },
  );

  test('only plausible paces are kept', () {
    double? pace(SportFamily family, double minutes, {double meters = 100}) {
      // The second point is `meters` north of the first.
      final from = RoutePoint(time: start, latitude: 0, longitude: 0);
      const north = 0.001;
      final perDegree =
          metersBetween(
            from,
            RoutePoint(time: start, latitude: north, longitude: 0),
          ) /
          north;
      return Track([
        from,
        RoutePoint(
          time: start.add(
            Duration(microseconds: (minutes * 6e7 * meters / 1000).round()),
          ),
          latitude: meters / perDegree,
          longitude: 0,
        ),
      ], family).pace.last;
    }

    for (final (family, fastest, slowest, shortest) in [
      (running, 3.0, 12.0, 0.5),
      (cycling, 0.5, 6.0, 5.0),
      (walking, 8.0, 25.0, 0.2),
      (SportFamily.other, 0.5, 25.0, 0.2),
    ]) {
      expect(pace(family, fastest - 0.01), isNull, reason: '$family');
      expect(pace(family, fastest + 0.01), closeTo(fastest + 0.01, 1e-3));
      expect(pace(family, slowest - 0.01), closeTo(slowest - 0.01, 1e-3));
      expect(pace(family, slowest + 0.01), isNull, reason: '$family');
      expect(pace(family, slowest - 1, meters: shortest * 0.98), isNull);
      expect(pace(family, slowest - 1, meters: shortest * 1.02), isNotNull);
    }
  });

  test('a plausible pace over a pause has no GAP either', () {
    RoutePoint at(int seconds, double north) => RoutePoint(
      time: start.add(Duration(seconds: seconds)),
      latitude: north,
      longitude: 0,
      altitude: 20,
    );
    // The same pace all the way; ten seconds are no pause yet.
    for (final (gap, isPause) in [(10, false), (11, true)]) {
      final track = Track([
        at(0, 0),
        at(5, 0.000135),
        at(5 + gap, 0.000135 / 5 * (5 + gap)),
      ], running);
      expect(track.pace.last, closeTo(5.6, 0.1));
      expect(track.gap.last, isPause ? isNull : track.pace.last);
    }
  });

  test('standing still takes the pace of the neighbours', () {
    final stopped = Track([
      for (final (i, north) in [0, 1, 2, 2, 3, 4].indexed)
        RoutePoint(
          time: start.add(Duration(seconds: 6 * i)),
          latitude: north * 0.00015,
          longitude: 0,
        ),
    ], running);
    expect(stopped.steps[3], 0);
    expect(stopped.pace[3], closeTo(stopped.pace[2]!, 1e-6));
  });

  test('points without altitude have no GAP, and one altitude is none', () {
    final some = trackOver(running, (i) => i == 90 ? null : 200);
    expect(some.gap[90], isNull);
    expect(some.pace[90], isNotNull);
    expect(some.gap[91], some.pace[91]);
    expect(
      trackOver(running, (i) => i == 90 ? 200 : null).gap.nonNulls,
      isEmpty,
    );
  });

  test('the date line is no detour', () {
    RoutePoint at(double longitude) =>
        RoutePoint(time: start, latitude: 0, longitude: longitude);
    expect(metersBetween(at(179.9995), at(-179.9995)), closeTo(111.3, 0.1));
  });
}
