import 'dart:math';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../health/values.dart';
import '../texts.dart';
import '../theme/colors.dart';

/// The shape of a route on a calm ground, without a map.
class RouteMap extends StatelessWidget {
  const RouteMap(
    this.route, {
    super.key,
    this.coveredBelow = 0,
    this.height = 176,
  });

  /// At least one point.
  final List<RoutePoint> route;

  /// How much of the height something else covers at the bottom. The route stays above it.
  final double coveredBelow;

  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final parts = routeParts(route);
    return Semantics(
      container: true,
      image: true,
      label: Texts.of(context).routeShape(route.length, parts.length),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: RoutePainter(
            parts: parts,
            coveredBelow: coveredBelow,
            ground: colors.mapGround,
            line: colors.primary,
            start: colors.card,
          ),
        ),
      ),
    );
  }
}

/// The parts of a route in a box of [size]: north up, as large as fits with [margin] around it.
List<List<Offset>> routeLines(
  List<List<RoutePoint>> parts,
  Size size, {
  double margin = 18,
}) {
  final origin = parts.first.first;
  // Degrees of longitude get narrower away from the equator. For the size of a route it does not
  // matter that they do so within it, too.
  final narrowing = cos(origin.latitude * pi / 180);
  Offset flat(RoutePoint point) {
    // The short way round, also across the date line.
    final east = (point.longitude - origin.longitude + 540) % 360 - 180;
    return Offset(east * narrowing, origin.latitude - point.latitude);
  }

  final lines = [
    for (final part in parts) [for (final point in part) flat(point)],
  ];
  final all = lines.expand((line) => line);
  final xs = all.map((point) => point.dx);
  final ys = all.map((point) => point.dy);
  final box = Rect.fromLTRB(
    xs.reduce(min),
    ys.reduce(min),
    xs.reduce(max),
    ys.reduce(max),
  );
  final scale = min(
    box.width > 0 ? (size.width - 2 * margin) / box.width : double.infinity,
    box.height > 0 ? (size.height - 2 * margin) / box.height : double.infinity,
  );
  final middle = size.center(Offset.zero);
  return [
    for (final line in lines)
      [
        for (final point in line)
          // A single place has no extent to scale.
          scale.isFinite ? middle + (point - box.center) * scale : middle,
      ],
  ];
}

class RoutePainter extends CustomPainter {
  const RoutePainter({
    required this.parts,
    required this.coveredBelow,
    required this.ground,
    required this.line,
    required this.start,
  });

  final List<List<RoutePoint>> parts;
  final double coveredBelow;
  final Color ground;
  final Color line;

  /// Fills the circle where the route starts.
  final Color start;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final lines = routeLines(
      parts,
      Size(size.width, size.height - coveredBelow),
    );
    for (final points in lines) {
      if (points.length == 1) {
        canvas.drawCircle(points.single, 2, Paint()..color = line);
      } else {
        canvas.drawPath(Path()..addPolygon(points, false), stroke);
      }
    }
    final first = lines.first.first;
    canvas.drawCircle(first, 6, Paint()..color = start);
    canvas.drawCircle(first, 6, stroke);
  }

  @override
  bool shouldRepaint(RoutePainter old) =>
      old.parts != parts ||
      old.coveredBelow != coveredBelow ||
      old.ground != ground ||
      old.line != line ||
      old.start != start;
}
