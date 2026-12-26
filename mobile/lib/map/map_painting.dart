/// Draws the map and the route on it, the same for the screen of the map and for the previews.
library;

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import '../health/model.dart';
import '../theme/colors.dart';
import 'map_camera.dart';
import 'map_tile.dart';

/// A tile ready to be drawn.
class DrawnTile {
  DrawnTile(MapTile tile)
    : _paths = {
        for (final shape in MapShape.values)
          if (tile.shapes[shape] case final lines?)
            shape: _pathOf(lines, isArea: shape.isArea),
      };

  final Map<MapShape, Path> _paths;

  static Path _pathOf(List<Float32List> lines, {required bool isArea}) {
    final path = Path();
    for (final line in lines) {
      path.moveTo(line[0], line[1]);
      for (var i = 2; i < line.length; i += 2) {
        path.lineTo(line[i], line[i + 1]);
      }
      if (isArea) path.close();
    }
    return path;
  }
}

/// A tile on the screen. It fills [at]; only what is in [clip] is drawn, which is less for a coarser
/// tile in place of a missing one.
typedef PlacedTile = ({DrawnTile tile, Rect at, Rect clip});

/// How wide a line is on the ground in metres, wider than the real one, and on the screen at least
/// and at most.
const _widths = {
  MapShape.river: (meters: 40.0, least: 2.0, most: 26.0),
  MapShape.stream: (meters: 10.0, least: 1.0, most: 8.0),
  MapShape.path: (meters: 12.0, least: 0.8, most: 5.0),
  MapShape.smallRoad: (meters: 28.0, least: 1.2, most: 9.0),
  MapShape.road: (meters: 38.0, least: 2.0, most: 12.0),
  MapShape.mainRoad: (meters: 48.0, least: 3.0, most: 14.0),
};

Color _colorOf(MapShape shape, AppColors colors) => switch (shape) {
  MapShape.green => colors.mapGreen,
  MapShape.water || MapShape.river || MapShape.stream => colors.mapWater,
  MapShape.path ||
  MapShape.smallRoad ||
  MapShape.road ||
  MapShape.mainRoad => colors.mapRoad,
};

/// The four layers: ground, green areas, water, roads.
void paintMap(
  Canvas canvas,
  Size size,
  MapCamera camera,
  Iterable<PlacedTile> tiles,
  AppColors colors,
) {
  canvas.drawRect(Offset.zero & size, Paint()..color = colors.mapGround);
  final metersPerPixel = camera.metersPerPixel(size.height / 2);
  for (final (:tile, :at, :clip) in tiles) {
    final scale = at.width / MapTile.side;
    canvas
      ..save()
      ..clipRect(clip, doAntiAlias: false)
      ..translate(at.left, at.top)
      ..scale(scale);
    for (final MapEntry(key: shape, value: path) in tile._paths.entries) {
      final paint = Paint()..color = _colorOf(shape, colors);
      if (_widths[shape] case (:final meters, :final least, :final most)) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = (meters / metersPerPixel).clamp(least, most) / scale
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
      }
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }
}

/// The [parts] of a route on the screen.
List<List<Offset>> routeLines(List<List<RoutePoint>> parts, MapCamera camera) =>
    [
      for (final part in parts) [for (final point in part) camera.at(point)],
    ];

/// The route in one colour, as wide as [width], with a circle where it starts; [casing] sets it off
/// from the roads.
void paintRoute(
  Canvas canvas,
  List<List<Offset>> lines, {
  required Color line,
  required Color start,
  Color? casing,
  double width = routeWidth,
}) {
  final stroke = Paint()
    ..color = line
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  if (casing != null) {
    paintLines(
      canvas,
      lines,
      Paint.from(stroke)
        ..color = casing
        ..strokeWidth = 2 * width,
    );
  }
  paintLines(canvas, lines, stroke);
  paintStart(canvas, lines.first.first, line: line, fill: start, width: width);
}

/// How wide the route of a preview is.
const routeWidth = 4.0;

/// The circle where the route of a preview starts.
void paintStart(
  Canvas canvas,
  Offset at, {
  required Color line,
  required Color fill,
  double width = routeWidth,
}) {
  canvas
    ..drawCircle(at, 1.5 * width, Paint()..color = fill)
    ..drawCircle(
      at,
      1.5 * width,
      Paint()
        ..color = line
        ..strokeWidth = width
        ..style = PaintingStyle.stroke,
    );
}

/// The parts of a route; one of a single point is a dot.
void paintLines(Canvas canvas, List<List<Offset>> lines, Paint stroke) {
  for (final points in lines) {
    if (points.length == 1) {
      canvas.drawCircle(
        points.single,
        stroke.strokeWidth / 2,
        Paint()..color = stroke.color,
      );
    } else {
      canvas.drawPath(Path()..addPolygon(points, false), stroke);
    }
  }
}

/// The largest side of a picture in pixels, for a screen of any size.
const _mostPixels = 4096;

/// A box of [size] drawn by [paint] as a PNG.
Future<Uint8List> pictureOf(
  Size size,
  double pixelRatio,
  void Function(Canvas canvas) paint,
) async {
  final recorder = PictureRecorder();
  final ratio = min(pixelRatio, _mostPixels / size.longestSide);
  final canvas = Canvas(recorder)..scale(ratio);
  paint(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (size.width * ratio).round(),
    (size.height * ratio).round(),
  );
  picture.dispose();
  try {
    final data = await image.toByteData(format: ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}
