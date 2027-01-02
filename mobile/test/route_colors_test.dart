import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/course.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/values.dart';
import 'package:runningmate_companion/map/map_controller.dart';
import 'package:runningmate_companion/map/map_painting.dart';
import 'package:runningmate_companion/map/route_colors.dart';
import 'package:runningmate_companion/theme/colors.dart';

import 'fake_health.dart';

void main() {
  final start = DateTime(2030, 5, 20, 8);
  // Metres to degrees at the equator.
  const degree = 110574.0;

  /// To the north, with a point every ten seconds: [meters] from each to the next.
  Workout along(
    List<double> meters, {
    String sport = 'running',
    double? Function(int index)? altitude,
    double Function(int index)? bpm,
    int gapAfter = -1,
  }) {
    var north = 0.0;
    DateTime at(int i) => start.add(
      Duration(seconds: 10 * i + (i > gapAfter && gapAfter >= 0 ? 3600 : 0)),
    );
    return workout('a', start, sport: sport).withDetails(
      [
        for (var i = 0; i <= meters.length; i++)
          RoutePoint(
            time: at(i),
            latitude: (north += i == 0 ? 0 : meters[i - 1]) / degree,
            longitude: 0,
            altitude: altitude?.call(i),
          ),
      ],
      [
        if (bpm != null)
          for (var i = 0; i <= meters.length; i++)
            HeartRatePoint(at(i), bpm(i)),
      ],
    );
  }

  PlacedRoute placed(Workout activity) {
    final parts = routeParts(activity.route);
    return PlacedRoute(
      parts,
      routeLines(
        parts,
        previewCamera(activity.route, const Size(400, 1036), 0),
      ),
    );
  }

  RouteScale scale(Workout activity, CourseCurve curve) =>
      RouteScale(Course.of(activity)!, curve);

  group('what a route can be coloured by', () {
    List<CourseCurve> valuesOf(Workout activity) =>
        routeValues(Course.of(activity));
    final even = List.filled(50, 30.0);

    test('is what there is along it', () {
      expect(valuesOf(along(even, altitude: (i) => i * 1.0, bpm: (_) => 120)), [
        CourseCurve.pace,
        CourseCurve.heartRate,
        CourseCurve.elevation,
      ]);
      expect(valuesOf(along(even)), [CourseCurve.pace]);
      expect(valuesOf(along(even, sport: 'biking', bpm: (_) => 120)), [
        CourseCurve.speed,
        CourseCurve.heartRate,
      ]);
      // No plausible pace, but heart rate.
      expect(valuesOf(along(List.filled(50, 200.0), bpm: (_) => 120)), [
        CourseCurve.heartRate,
      ]);
    });

    test('is nothing for a very short route and without curves', () {
      expect(valuesOf(along([10, 10], bpm: (_) => 120)), isEmpty);
      expect(routeValues(null), isEmpty);
    });
  });

  group('the scale', () {
    final hundred = List.filled(100, 30.0);

    test('goes from the 5th to the 95th percentile', () {
      final elevation = scale(
        along(hundred, altitude: (i) => i == 50 ? 5000 : i * 1.0),
        CourseCurve.elevation,
      );
      // 101 values: 0 to 99 and one that is wrong.
      expect((elevation.low, elevation.high), (5, 96));
      // It has the colour of the end, as all beyond.
      expect(elevation.stepAt(0.5), colorSteps - 1);
      expect(elevation.stepAt(1), colorSteps - 1);
      expect(elevation.stepAt(0), 0);
      expect(elevation.stepAt(0.05), 0);
      expect(elevation.stepAt(0.3), 3);
    });

    test('is dark for slow and light for fast', () {
      final activity = along([
        for (var i = 0; i < 100; i++) i < 50 ? 20.0 : 40.0,
      ]);
      final pace = scale(activity, CourseCurve.pace);
      expect(pace.low, closeTo(1000 / 20 / 6, 0.05));
      expect(pace.high, closeTo(1000 / 40 / 6, 0.05));
      expect((pace.stepAt(0.1), pace.stepAt(0.9)), (0, colorSteps - 1));
      final speed = scale(
        along([
          for (var i = 0; i < 100; i++) i < 50 ? 50.0 : 100.0,
        ], sport: 'biking'),
        CourseCurve.speed,
      );
      expect(speed.low, lessThan(speed.high));
      expect((speed.stepAt(0.1), speed.stepAt(0.9)), (0, colorSteps - 1));
    });

    test('has the middle colour if all is the same', () {
      final beats = scale(
        along(hundred, bpm: (_) => 120),
        CourseCurve.heartRate,
      );
      expect((beats.low, beats.high), (120, 120));
      for (final position in [0.0, 0.4, 1.0]) {
        expect(beats.stepAt(position), 6);
      }
    });

    test('has no colour where nothing plausible was recorded', () {
      final pace = scale(
        // Too slow for a run in the middle.
        along([for (var i = 0; i < 90; i++) i ~/ 30 == 1 ? 1.0 : 30.0]),
        CourseCurve.pace,
      );
      expect(pace.stepAt(0.2), isNotNull);
      expect(pace.stepAt(0.5), isNull);
    });

    test('begins and ends with the colours of the design', () {
      final gradient = AppColors.light.routeGradient;
      Color color(int step) => stepColor(gradient, step);
      expect(color(0), gradient.first);
      expect(color(colorSteps - 1).toARGB32(), gradient.last.toARGB32());
      expect({for (var i = 0; i < colorSteps; i++) color(i)}, hasLength(12));
    });
  });

  group('the route', () {
    test('is cut where the colour changes, and has no line across a gap', () {
      final activity = along(
        List.filled(60, 30),
        bpm: (i) => i < 40 ? 100 : 160,
        gapAfter: 20,
      );
      final route = placed(activity);
      final stretches = route.stretches(scale(activity, CourseCurve.heartRate));
      expect(
        [for (final stretch in stretches) stretch.step],
        [
          0,
          0,
          // From one value to the other.
          6,
          11,
        ],
      );
      expect(
        [for (final stretch in stretches) stretch.points.length],
        [21, 19, 2, 21],
      );
      expect(stretches[2].points.last, stretches[3].points.first);
      expect(stretches[0].points.last, isNot(stretches[1].points.first));
    });

    test('has marks at full kilometres, at most five', () {
      for (final (kilometers, marks) in [
        (0.95, <int>[]),
        (1.05, [1]),
        (5.5, [1, 2, 3, 4, 5]),
        (6.05, [2, 4, 6]),
        (8.42, [2, 4, 6, 8]),
        (21.1, [5, 10, 15, 20]),
        (42.2, [10, 20, 30, 40]),
        (180.0, [50, 100, 150]),
      ]) {
        final route = placed(
          along(List.filled(100, kilometers * 10), sport: 'biking'),
        );
        expect(
          [for (final mark in route.marks) mark.kilometer],
          marks,
          reason: '$kilometers',
        );
      }
    });

    test('has its marks where they are, also between two points', () {
      // From the bottom to the top of 1000 pixels: one for two metres.
      final route = placed(along([1500, 500]));
      final [one, two] = route.marks;
      expect(one.at.dy, closeTo(518, 1));
      expect(two.at.dy, closeTo(18, 1));
      // Within a gap it is where the recording goes on.
      final gap = placed(
        along([
          ...List.filled(9, 100.0),
          300,
          ...List.filled(5, 100.0),
        ], gapAfter: 9),
      );
      expect(gap.marks.single.at, gap.lines[1].first);
    });
  });
}
