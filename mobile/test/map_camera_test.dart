import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/map/map_camera.dart';

void main() {
  RoutePoint at(double latitude, double longitude) => RoutePoint(
    time: DateTime(2030),
    latitude: latitude,
    longitude: longitude,
  );
  const size = Size(390, 600);
  // A square of about two kilometres in the middle of a city.
  final route = [at(52.51, 13.39), at(52.53, 13.42)];

  test('finds the tiles of a place', () {
    final camera = MapCamera.fit(route, size);
    final place = at(52.52, 13.405);
    final tiles = camera.tilesIn(size);
    final (:id, at: rect) = tiles.singleWhere(
      (tile) => tile.at.contains(camera.at(place)),
    );
    // As OpenStreetMap numbers them.
    expect(id, (zoom: 14, x: 8802, y: 5373));
    final inside = (camera.at(place) - rect.topLeft) / rect.width;
    expect(inside.dx, closeTo(0.0764, 0.001));
    expect(inside.dy, closeTo(0.2174, 0.001));
  });

  test('covers the screen with tiles of about the same size', () {
    for (final far in [0.001, 0.02, 0.3, 4.0, 60.0]) {
      final camera = MapCamera.fit([at(-far, -far), at(far, far)], size);
      final tiles = camera.tilesIn(size);
      final all = tiles
          .map((tile) => tile.at)
          .reduce((a, b) => a.expandToInclude(b));
      if (far < 60) {
        expect(all.left, lessThanOrEqualTo(0), reason: '$far');
        expect(all.top, lessThanOrEqualTo(0), reason: '$far');
        expect(all.right, greaterThanOrEqualTo(390), reason: '$far');
        expect(all.bottom, greaterThanOrEqualTo(600), reason: '$far');
      }
      expect(tiles.length, lessThanOrEqualTo(20), reason: '$far');
      if (tiles.first.id.zoom < finestTiles) {
        expect(tiles.first.at.width, inInclusiveRange(160, 320));
      }
    }
  });

  test('has the tiles on both sides of the date line', () {
    final camera = MapCamera.fit([at(0, 179.99), at(0, -179.99)], size);
    final tiles = camera.tilesIn(size);
    final last = (1 << tiles.first.id.zoom) - 1;
    final columns = {for (final tile in tiles) tile.id.x};
    expect(columns, containsAll([0, last]));
    expect(columns.every((x) => x >= 0 && x <= last), isTrue);
  });

  test('shows a single place no larger than its houses', () {
    final camera = MapCamera.fit([at(52.5, 13.4)], size);
    expect(camera.scale, MapCamera.largest);
    expect(
      (camera.at(at(52.5, 13.4)) - const Offset(195, 300)).distance,
      lessThan(0.01),
    );
  });

  test('knows how many metres a pixel is', () {
    final camera = MapCamera.fit(route, size);
    final pixels = (camera.at(at(52.52, 13.39)) - camera.at(at(52.52, 13.40)));
    // A hundredth of a degree there is 678 m.
    expect(camera.metersPerPixel(300) * pixels.distance, closeTo(678, 3));
  });

  test('zooms around the fingers and moves with them', () {
    final camera = MapCamera.fit(route, size);
    final place = camera.at(route.first);
    final zoomed = camera.zoomed(camera.scale * 2, place);
    expect((zoomed.at(route.first) - place).distance, lessThan(0.01));
    expect(
      (zoomed.at(route.last) - place).distance,
      closeTo(2 * (camera.at(route.last) - place).distance, 0.01),
    );
    final moved = zoomed.moved(const Offset(30, -20));
    final (:zoom, :offset) = moved.from(camera);
    for (final point in route) {
      expect(
        (camera.at(point) * zoom + offset - moved.at(point)).distance,
        lessThan(0.01),
      );
    }
  });

  test('puts a coarser tile where its part is', () {
    const id = (zoom: 14, x: 8803, y: 5374);
    const rect = Rect.fromLTWH(100, 200, 160, 160);
    expect(coarser(id, rect, 0), (id: id, at: rect));
    expect(coarser(id, rect, 1), (
      id: (zoom: 13, x: 4401, y: 2687),
      at: const Rect.fromLTWH(-60, 200, 320, 320),
    ));
  });
}
