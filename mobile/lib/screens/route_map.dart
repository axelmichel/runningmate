import 'package:flutter/material.dart';

import '../health/model.dart';
import '../health/values.dart';
import '../map/map_controller.dart';
import '../map/map_painting.dart';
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
    final camera = previewCamera(
      parts.expand((part) => part),
      size,
      coveredBelow,
    );
    paintRoute(canvas, routeLines(parts, camera), line: line, start: start);
  }

  @override
  bool shouldRepaint(RoutePainter old) =>
      old.parts != parts ||
      old.coveredBelow != coveredBelow ||
      old.ground != ground ||
      old.line != line ||
      old.start != start;
}
