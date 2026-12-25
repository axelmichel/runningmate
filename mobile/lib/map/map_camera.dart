import 'dart:math';

import 'package:flutter/painting.dart';

import '../health/model.dart';

/// A square of the map: [x] to the east and [y] to the south, of 2^[zoom] each.
typedef TileId = ({int zoom, int x, int y});

/// Tiles are not made any finer; they are drawn larger instead.
const finestTiles = 14;

/// Tiles are drawn at least this large, and less than twice as large.
const _smallestTile = 160.0;

/// Which part of the world is on the screen, in the projection of the tiles (Web Mercator): the
/// world is a square with sides from 0 to 1, north up.
class MapCamera {
  const MapCamera._(this._left, this._top, this.scale);

  /// The points as large as fit into [size] without [padding], but not larger than single houses.
  factory MapCamera.fit(
    Iterable<RoutePoint> points,
    Size size, {
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final first = _east(points.first.longitude);
    var (left, right) = (first, first);
    var (top, bottom) = (double.infinity, double.negativeInfinity);
    for (final point in points) {
      final x = _near(_east(point.longitude), first);
      final y = _south(point.latitude);
      left = min(left, x);
      right = max(right, x);
      top = min(top, y);
      bottom = max(bottom, y);
    }
    final free = padding.deflateSize(size);
    final scale = [
      largest,
      if (right > left) max(1, free.width) / (right - left),
      if (bottom > top) max(1, free.height) / (bottom - top),
    ].reduce(min).toDouble();
    final middle = padding.topLeft + free.center(Offset.zero);
    return MapCamera._(
      (left + right) / 2 - middle.dx / scale,
      (top + bottom) / 2 - middle.dy / scale,
      scale,
    );
  }

  /// The place in the upper left corner.
  final double _left;
  final double _top;

  /// How wide the whole world would be.
  final double scale;

  /// The largest [scale]: about half a metre per pixel.
  static final largest = 256 * pow(2, 18).toDouble();

  static double _east(double longitude) => longitude / 360 + 0.5;

  static double _south(double latitude) {
    // The square world ends there.
    final sine = sin(latitude.clamp(-85.05, 85.05) * pi / 180);
    return 0.5 - log((1 + sine) / (1 - sine)) / (4 * pi);
  }

  /// [x] or the same place once around the world, whichever is closer to [other].
  static double _near(double x, double other) => x + (other - x).round();

  /// Where a place is on the screen.
  Offset at(RoutePoint point) => Offset(
    (_near(_east(point.longitude), _left) - _left) * scale,
    (_south(point.latitude) - _top) * scale,
  );

  /// Metres per pixel at the height of [y].
  double metersPerPixel(double y) {
    final south = (_top + y / scale).clamp(0.0, 1.0);
    // The projection stretches by this much.
    final t = exp(pi * (1 - 2 * south));
    return 40075016.686 * (2 / (t + 1 / t)) / scale;
  }

  MapCamera moved(Offset by) =>
      MapCamera._(_left - by.dx / scale, _top - by.dy / scale, scale);

  /// [to] is the new [scale]; what is at [fixed] stays there.
  MapCamera zoomed(double to, Offset fixed) => MapCamera._(
    _left + fixed.dx / scale - fixed.dx / to,
    _top + fixed.dy / scale - fixed.dy / to,
    to,
  );

  /// How to get from what [other] sees to this one: first [zoom], then [offset].
  ({double zoom, Offset offset}) from(MapCamera other) => (
    zoom: scale / other.scale,
    offset: Offset((other._left - _left) * scale, (other._top - _top) * scale),
  );

  /// The tiles in a box of [size], and where they are.
  List<({TileId id, Rect at})> tilesIn(Size size) {
    final zoom = (log(scale / _smallestTile) / ln2).floor().clamp(
      0,
      finestTiles,
    );
    final count = 1 << zoom;
    int column(double x) => ((_left + x / scale) * count).floor();
    int row(double y) => ((_top + y / scale) * count).floor();
    return [
      for (var y = max(0, row(0)); y <= min(count - 1, row(size.height)); y++)
        for (var x = column(0); x <= column(size.width); x++)
          (
            id: (zoom: zoom, x: x % count, y: y),
            at: Rect.fromLTWH(
              (x / count - _left) * scale,
              (y / count - _top) * scale,
              scale / count,
              scale / count,
            ),
          ),
    ];
  }
}

/// Where the tile that has [id] in it is, [levels] coarser, if [id] is at [at].
({TileId id, Rect at}) coarser(TileId id, Rect at, int levels) {
  final parts = 1 << levels;
  final side = at.width * parts;
  return (
    id: (zoom: id.zoom - levels, x: id.x ~/ parts, y: id.y ~/ parts),
    at: Rect.fromLTWH(
      at.left - id.x % parts * at.width,
      at.top - id.y % parts * at.height,
      side,
      side,
    ),
  );
}
