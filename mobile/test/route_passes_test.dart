import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/map/route_colors.dart';
import 'package:runningmate_companion/map/route_passes.dart';
import 'package:runningmate_companion/segments/segment.dart';

import 'fake_mac.dart';

/// Where the passes over segments are on the map.
void main() {
  // Metres to degrees at the equator.
  const degree = 111195.0;
  const map = Rect.fromLTWH(0, 0, 400, 400);

  /// Each point is so many metres to the east and south on the ground, and so many pixels on the
  /// screen.
  PlacedRoute route(List<List<Offset>> parts) => PlacedRoute([
    for (final part in parts)
      [
        for (final point in part)
          RoutePoint(
            time: DateTime(2030),
            latitude: -point.dy / degree,
            longitude: point.dx / degree,
          ),
      ],
  ], parts);

  Passed pass(int number, double from, double to) {
    final segment = SegmentOnMac(number, 'Hill', [
      (
        activity: 'a',
        start: DateTime(2030),
        seconds: 300,
        startKm: from / 1000,
        endKm: to / 1000,
      ),
    ]);
    final handedOver = segment.handedOver(segment.efforts);
    return (
      number: number,
      segment: handedOver,
      effort: handedOver.efforts.single,
    );
  }

  Matcher near(Offset place) => isA<Offset>().having(
    (offset) => (offset - place).distance,
    'distance to $place',
    lessThan(0.5),
  );

  group('a stretch of the route', () {
    final placed = route([
      [const Offset(0, 100), const Offset(100, 100), const Offset(200, 100)],
      [const Offset(300, 100), const Offset(400, 100)],
    ]);

    test('begins and ends between two points', () {
      expect(placed.between(50, 150), [
        [
          near(const Offset(50, 100)),
          near(const Offset(100, 100)),
          near(const Offset(150, 100)),
        ],
      ]);
      expect(placed.between(20, 80), [
        [near(const Offset(20, 100)), near(const Offset(80, 100))],
      ]);
    });

    test('leaves out a gap of the recording', () {
      expect(placed.between(150, 350), [
        [near(const Offset(150, 100)), near(const Offset(200, 100))],
        [near(const Offset(300, 100)), near(const Offset(350, 100))],
      ]);
    });

    test('is empty where the route does not get', () {
      expect(placed.between(500, 600), isEmpty);
      expect(
        placed.between(350, 600).single.last,
        near(const Offset(400, 100)),
      );
    });
  });

  group('a number', () {
    final straight = route([
      [const Offset(20, 200), const Offset(380, 200)],
    ]);

    test('is beside the start of its segment', () {
      final placed = placePasses(straight, [pass(1, 100, 200)], within: map);
      expect(placed.single.number, 1);
      expect(placed.single.markAt(), near(const Offset(120, 180)));
      // As far away on a larger map.
      expect(
        placed.single.markAt(zoom: 2, offset: const Offset(-10, -20)),
        near(const Offset(230, 360)),
      );
    });

    test('stays on the map, and off what is there', () {
      final atEdge = placePasses(straight, [
        pass(1, 100, 200),
      ], within: const Rect.fromLTWH(0, 180, 400, 200)).single;
      expect(atEdge.markAt(), near(const Offset(120, 220)));
      final besideEachOther = placePasses(straight, [
        pass(1, 100, 200),
        pass(2, 110, 250),
      ], within: map);
      expect(
        (besideEachOther[0].markAt()! - besideEachOther[1].markAt()!).distance,
        greaterThan(22),
      );
    });

    test('is there once for passes that begin at the same place', () {
      final laps = placePasses(
        route([
          [const Offset(20, 200), const Offset(380, 200)],
          [const Offset(20, 200), const Offset(380, 200)],
        ]),
        [pass(1, 100, 200), pass(1, 820, 920)],
        within: map,
      );
      expect([for (final pass in laps) pass.markAt() != null], [true, false]);
      final apart = placePasses(straight, [
        pass(1, 100, 150),
        pass(1, 250, 300),
      ], within: map);
      expect([for (final pass in apart) pass.markAt() != null], [true, true]);
    });

    test('is not there if the route does not get to the segment', () {
      expect(placePasses(straight, [pass(1, 900, 990)], within: map), isEmpty);
    });
  });
}
