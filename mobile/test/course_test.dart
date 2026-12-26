import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/course.dart';
import 'package:runningmate_companion/health/model.dart';

final start = DateTime(2030, 5, 20, 8);

/// A step of 15 m every 5 s: 5:33 min/km.
const north = 0.000135;

List<RoutePoint> routeOf(
  int points, {
  double? Function(int i)? altitude,
  double step = north,
  int seconds = 5,
}) => [
  for (var i = 0; i < points; i++)
    RoutePoint(
      time: start.add(Duration(seconds: i * seconds)),
      latitude: i * step,
      longitude: 0,
      altitude: altitude?.call(i),
    ),
];

Workout activity({
  String sport = 'running',
  List<RoutePoint> route = const [],
  Map<int, double> beats = const {},
  Duration length = const Duration(minutes: 10),
}) => Workout(
  id: 'a',
  sport: sport,
  start: start,
  end: start.add(length),
  duration: length,
  sourceId: 'x',
  sourceName: 'X',
  route: route,
  heartRate: [
    for (final MapEntry(:key, :value) in beats.entries)
      HeartRatePoint(start.add(Duration(seconds: key)), value),
  ],
);

void main() {
  double hill(int i) => 100 + 10 * sin(i / 10);
  const beats = {0: 100.0, 300: 160.0, 600: 130.0};
  const all = [CourseCurve.elevation, CourseCurve.heartRate];

  group('what is shown when', () {
    for (final (name, of, hasKilometers, curves)
        in <(String, Workout, bool, List<CourseCurve>?)>[
          ('nothing', activity(), false, null),
          (
            'a run with everything',
            activity(
              route: routeOf(121, altitude: hill),
              beats: beats,
            ),
            true,
            [...all, CourseCurve.pace, CourseCurve.gap],
          ),
          (
            'a walk',
            activity(
              sport: 'walking',
              route: routeOf(121, altitude: hill, seconds: 10),
              beats: beats,
            ),
            true,
            [...all, CourseCurve.pace, CourseCurve.gap],
          ),
          (
            'a ride has a speed and no GAP',
            activity(
              sport: 'biking',
              route: routeOf(121, altitude: hill),
              beats: beats,
            ),
            true,
            [...all, CourseCurve.speed],
          ),
          (
            'another sport is like a ride',
            activity(
              sport: 'yoga',
              route: routeOf(121, altitude: hill),
            ),
            true,
            [CourseCurve.elevation, CourseCurve.speed],
          ),
          (
            'a hike is like a walk',
            activity(
              sport: 'hiking',
              route: routeOf(121, altitude: hill, seconds: 10),
            ),
            true,
            [CourseCurve.elevation, CourseCurve.pace, CourseCurve.gap],
          ),
          (
            'a route of a few metres and heart rate',
            activity(
              route: routeOf(2, step: 0.00003, altitude: hill, seconds: 60),
              beats: beats,
            ),
            false,
            [CourseCurve.heartRate],
          ),
          (
            'a route just too short',
            activity(
              route: routeOf(8, step: 0.000128, altitude: hill),
              beats: beats,
            ),
            false,
            [CourseCurve.heartRate],
          ),
          (
            'a route just long enough',
            activity(route: routeOf(8, step: 0.00013, altitude: hill)),
            true,
            [CourseCurve.elevation, CourseCurve.pace, CourseCurve.gap],
          ),
          (
            'a route of a few metres',
            activity(route: routeOf(2, step: 0.00003, altitude: hill)),
            false,
            null,
          ),
          (
            'heart rate only after the route',
            activity(
              route: routeOf(61, altitude: hill),
              beats: {400: 120, 500: 130},
            ),
            true,
            [CourseCurve.elevation, CourseCurve.pace, CourseCurve.gap],
          ),
          (
            'heart rate only after a route with nothing to show',
            activity(route: routeOf(121, seconds: 1), beats: {400: 120}),
            false,
            [CourseCurve.heartRate],
          ),
          (
            'no altitude',
            activity(route: routeOf(121), beats: beats),
            true,
            [CourseCurve.heartRate, CourseCurve.pace],
          ),
          (
            'a point only every 14 s, which counts as a pause',
            activity(
              route: routeOf(61, altitude: hill, step: 0.0004, seconds: 14),
            ),
            true,
            [CourseCurve.elevation, CourseCurve.pace],
          ),
          (
            'a single altitude',
            activity(route: routeOf(121, altitude: (i) => i == 5 ? 80 : null)),
            true,
            [CourseCurve.pace],
          ),
          (
            'no heart rate',
            activity(route: routeOf(121, altitude: hill)),
            true,
            [CourseCurve.elevation, CourseCurve.pace, CourseCurve.gap],
          ),
          (
            'no route',
            activity(sport: 'running_treadmill', beats: beats),
            false,
            [CourseCurve.heartRate],
          ),
          (
            'a single point and heart rate',
            activity(
              route: routeOf(1, altitude: hill),
              beats: beats,
            ),
            false,
            [CourseCurve.heartRate],
          ),
          (
            'a single point',
            activity(route: routeOf(1, altitude: hill)),
            false,
            null,
          ),
          (
            'a route that stays in one place',
            activity(route: routeOf(50, step: 0, altitude: hill)),
            false,
            null,
          ),
          (
            'no plausible pace',
            activity(route: routeOf(121, altitude: hill, seconds: 1)),
            true,
            [CourseCurve.elevation],
          ),
          (
            'no plausible pace and nothing else',
            activity(route: routeOf(121, seconds: 1)),
            true,
            null,
          ),
        ]) {
      test(name, () {
        final course = Course.of(of);
        expect(course?.curves.keys, curves);
        if (course != null) expect(course.meters != null, hasKilometers);
      });
    }
  });

  test('on a flat route the GAP is the pace', () {
    final flat = Course.of(
      activity(
        route: [
          for (final (i, point) in routeOf(1000, altitude: (_) => 40).indexed)
            RoutePoint(
              time: point.time,
              latitude: point.latitude + north / 3 * sin(i / 7),
              longitude: 0,
              altitude: point.altitude,
            ),
        ],
      ),
    )!;
    expect(flat.curves[CourseCurve.gap], flat.curves[CourseCurve.pace]);
    expect(flat.ranges[CourseCurve.pace]!.lowest, lessThan(5.5));
  });

  test('also where a neighbour has a pace but no GAP', () {
    // Every tenth step of the first half takes 12 s, a pause; the second half lacks altitudes.
    var seconds = 0;
    final course = Course.of(
      activity(
        route: [
          for (var i = 0; i < 3000; i++)
            RoutePoint(
              time: start.add(
                Duration(seconds: seconds += i < 1500 && i % 10 == 5 ? 12 : 5),
              ),
              latitude: i * north,
              longitude: 0,
              altitude: i < 1500 || i % 10 == 5 ? 40 : null,
            ),
        ],
      ),
    )!;
    final pace = course.curves[CourseCurve.pace]!;
    expect(pace, hasLength(300));
    expect(course.curves[CourseCurve.gap], pace);
  });

  test('a hike has the limits of a walk', () {
    Course? hike(int seconds) => Course.of(
      activity(
        sport: 'hiking',
        route: routeOf(121, seconds: seconds),
      ),
    );
    // 5:33 and 11:07 min/km.
    expect(hike(5), isNull);
    expect(hike(10)!.curves.keys, [CourseCurve.pace]);
  });

  test('a long recording is reduced and keeps its ends and ranges', () {
    double altitude(int i) => i == 5000 ? 900 : 100;
    final course = Course.of(
      activity(
        route: routeOf(10000, altitude: altitude, seconds: 5),
        length: const Duration(seconds: 50000),
        beats: {for (var i = 0; i < 10000; i++) i * 5: i == 77 ? 190 : 140},
      ),
    )!;
    for (final MapEntry(:key, :value) in course.curves.entries) {
      expect(value, hasLength(300), reason: '$key');
      expect(value.first.at, 0);
      expect(value.last.at, closeTo(1, 1e-9));
    }
    expect(course.ranges[CourseCurve.elevation], (lowest: 100, highest: 900));
    expect(course.ranges[CourseCurve.heartRate], (lowest: 140, highest: 190));
  });

  test('a short recording keeps every point', () {
    final course = Course.of(activity(route: routeOf(300, altitude: hill)))!;
    expect(course.curves[CourseCurve.elevation], hasLength(300));
    expect(course.valueAt(CourseCurve.elevation, 0), 100);
  });

  test('the heart rate lies where the route was at its time', () {
    // The first half takes 100 s, the second 300 s.
    final course = Course.of(
      activity(
        route: [
          for (final (seconds, place) in [(0, 0), (100, 1), (400, 2)])
            RoutePoint(
              time: start.add(Duration(seconds: seconds)),
              latitude: place * 0.001,
              longitude: 0,
              altitude: 5,
            ),
        ],
        beats: {
          0: 100,
          50: 110,
          100: 120,
          250: 130,
          400: 140,
          500: 160,
          550: 90,
        },
      ),
    )!;
    final curve = course.curves[CourseCurve.heartRate]!;
    expect(
      [for (final point in curve) point.at],
      [
        for (final at in [0, 0.25, 0.5, 0.75, 1]) closeTo(at, 1e-9),
      ],
    );
    // What was measured after the route is left out, also of the range.
    expect([for (final point in curve) point.value], [100, 110, 120, 130, 140]);
    expect(course.ranges[CourseCurve.heartRate], (lowest: 100, highest: 140));
    expect(course.timeAt(0.25), const Duration(seconds: 50));
    expect(course.timeAt(0.75), const Duration(seconds: 250));
    expect(course.valueAt(CourseCurve.heartRate, 0.625), closeTo(125, 1e-6));
  });

  test('a route that begins before the activity starts at zero', () {
    final early = Workout(
      id: 'a',
      sport: 'running',
      start: start.add(const Duration(seconds: 100)),
      end: start.add(const Duration(seconds: 600)),
      duration: const Duration(seconds: 500),
      sourceId: 'x',
      sourceName: 'X',
      route: routeOf(121),
    );
    final course = Course.of(early)!;
    expect(course.timeAt(0), Duration.zero);
    expect(course.timeAt(1), const Duration(seconds: 500));
  });

  test('the heart rate before the route is left out', () {
    final route = routeOf(121);
    final course = Course.of(
      activity(
        route: route.sublist(20),
        beats: {0: 60, 99: 70, 100: 100, 600: 130},
      ),
    )!;
    expect(
      [for (final point in course.curves[CourseCurve.heartRate]!) point.value],
      [100, 130],
    );
    expect(course.ranges[CourseCurve.heartRate], (lowest: 100, highest: 130));
  });

  test('without a route the axis is the time', () {
    final course = Course.of(activity(beats: {0: 100, 300: 160, 480: 130}))!;
    expect(course.timeAt(0.5), const Duration(minutes: 5));
    expect(course.valueAt(CourseCurve.heartRate, 0.5), 160);
    // Nothing was measured any more.
    expect(course.valueAt(CourseCurve.heartRate, 0.9), isNull);
    expect(course.valueAt(CourseCurve.pace, 0.5), isNull);
  });

  test('a heart rate measured after the end counts at the end', () {
    final course = Course.of(activity(beats: {0: 100, 700: 160}))!;
    expect(course.curves[CourseCurve.heartRate]!.last.at, 1);
  });

  test('a line breaks where the pace is not plausible', () {
    final route = routeOf(121);
    // A jump of the position there and back.
    route[60] = RoutePoint(
      time: route[60].time,
      latitude: route[60].latitude + 0.01,
      longitude: 0,
    );
    final course = Course.of(activity(route: route))!;
    final pace = course.curves[CourseCurve.pace]!;
    expect(
      [
        for (final (i, point) in pace.indexed)
          if (point.value == null) i,
      ],
      [0, 60, 61],
    );
    expect(course.valueAt(CourseCurve.pace, pace[60].at), isNull);
    expect(course.valueAt(CourseCurve.pace, pace[59].at), closeTo(5.6, 0.1));
  });
}
