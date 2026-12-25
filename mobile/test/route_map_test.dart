import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/map/map_controller.dart';
import 'package:runningmate_companion/map/map_painting.dart';

/// The parts of a route in a box, as the shape of the route draws them.
List<List<Offset>> linesIn(List<List<RoutePoint>> parts, Size size) =>
    routeLines(parts, previewCamera(parts.expand((part) => part), size, 0));

void main() {
  RoutePoint at(int seconds, {double latitude = 0, double longitude = 0}) =>
      RoutePoint(
        time: DateTime(2030, 5, 20, 8, 0, seconds),
        latitude: latitude,
        longitude: longitude,
      );

  group('the drawing of a route', () {
    const size = Size(356, 176);

    test('has a single place in the middle', () {
      const middle = Offset(178, 88);
      expect(
        linesIn([
          [at(0, latitude: 40, longitude: 5)],
        ], size),
        [
          [middle],
        ],
      );
      expect(
        linesIn([
          [at(0), at(1)],
        ], size),
        [
          [middle, middle],
        ],
      );
    });

    test('fits into the box with north up and east to the right', () {
      final [line] = linesIn([
        [at(0), at(1, latitude: 0.01), at(2, latitude: 0.01, longitude: 0.01)],
      ], size);
      // As high as the box without its margin, and as wide as high.
      for (final (point, expected) in [
        (line[0], const Offset(108, 158)),
        (line[1], const Offset(108, 18)),
        (line[2], const Offset(248, 18)),
      ]) {
        expect((point - expected).distance, lessThan(0.01));
      }
    });

    test('keeps a route straight to the north or east in the box', () {
      for (final (end, length) in [
        (at(1, latitude: 0.01), 140),
        (at(1, longitude: 0.01), 320),
      ]) {
        final [line] = linesIn([
          [at(0), end],
        ], size);
        expect((line.last - line.first).distance, closeTo(length, 0.01));
      }
    });

    test('narrows degrees of longitude away from the equator', () {
      final [line] = linesIn([
        [
          at(0, latitude: 60),
          at(1, latitude: 60.01),
          at(2, latitude: 60.01, longitude: 0.01),
        ],
      ], size);
      expect((line[2] - line[1]).distance, closeTo(70, 0.1));
    });

    test('stays together across the date line', () {
      final [first, second] = linesIn([
        [at(0, longitude: 179.99)],
        [at(100, longitude: -179.99)],
      ], size);
      expect(first.single.dx, closeTo(18, 0.01));
      expect(second.single.dx, closeTo(338, 0.01));
    });
  });
}
