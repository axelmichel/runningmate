import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../health/model.dart';
import '../health/values.dart';
import '../map/map_controller.dart';
import '../map/map_painting.dart';
import '../map/route_colors.dart';
import '../map/route_passes.dart';
import '../segments/segment.dart';
import '../theme/colors.dart';
import 'map_credits.dart';
import 'route_map.dart';

/// The route of an activity on the map as a finished picture; without a map, and until the picture
/// is there, only the shape of the route.
class MapPreview extends StatefulWidget {
  const MapPreview(
    this.activity,
    this.route, {
    super.key,
    required this.map,
    this.height = 176,
    this.button,
    this.passes = const [],
  }) : isSegment = false;

  /// The course of a [segment], with a dot where it ends.
  MapPreview.ofSegment(
    Segment segment, {
    super.key,
    required this.map,
    required this.height,
  }) : activity = null,
       route = segment.points,
       button = null,
       passes = const [],
       isSegment = true;

  /// The id of the activity. Another one needs another key. Null for a segment, whose picture is not
  /// stored.
  final String? activity;

  /// At least one point.
  final List<RoutePoint> route;
  final MapController map;
  final double height;

  /// In the lower right corner; the route stays above it. Only with one, or as large as that of a
  /// segment, can the picture be taken for a map: then the button of the credits is in the lower left corner.
  final PreferredSizeWidget? button;

  /// The passes over segments in the activity, marked on the route.
  final List<Passed> passes;
  final bool isSegment;

  @override
  State<MapPreview> createState() => _MapPreviewState();
}

class _MapPreviewState extends State<MapPreview> {
  /// From the edges of the picture.
  static const _inset = 10.0;

  PreviewLook? _look;
  Uint8List? _picture;

  /// Only the newest picture asked for is shown.
  int _asked = 0;

  double get _coveredBelow => switch (widget.button) {
    final button? => button.preferredSize.height + _inset,
    null => 0,
  };

  @override
  void initState() {
    super.initState();
    widget.map.addListener(_draw);
  }

  @override
  void didUpdateWidget(MapPreview old) {
    super.didUpdateWidget(old);
    // Apple Health was read again. What was missing of the map can be there now, too.
    if (!identical(old.route, widget.route)) _draw();
  }

  @override
  void dispose() {
    widget.map.removeListener(_draw);
    super.dispose();
  }

  Future<void> _draw() async {
    final look = _look;
    if (look == null) return;
    final number = ++_asked;
    final picture = await widget.map.preview(
      widget.activity,
      widget.route,
      look,
    );
    if (mounted && number == _asked) setState(() => _picture = picture);
  }

  /// At the lower left, or at the right if the segment is there.
  Alignment _creditsAt(Size size) {
    final camera = previewCamera(widget.route, size, 0);
    final corner = Rect.fromLTRB(0, size.height - 50, 50, size.height);
    return widget.route.any((point) => corner.contains(camera.at(point)))
        ? Alignment.bottomRight
        : Alignment.bottomLeft;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final look = PreviewLook(
          size: Size(box.maxWidth, widget.height),
          pixelRatio: pixelRatio,
          coveredBelow: _coveredBelow,
          isDark: isDark,
        );
        if (look != _look) {
          _look = look;
          _picture = null;
          unawaited(_draw());
        }
        final button = widget.button;
        return Stack(
          children: [
            RouteMap(
              widget.route,
              height: widget.height,
              coveredBelow: _coveredBelow,
            ),
            if (_picture case final picture?)
              Positioned.fill(
                child: Image.memory(
                  picture,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                  // The shape below it says what it shows.
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            if (widget.passes.isNotEmpty || widget.isSegment)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _MarksPainter(
                      route: widget.route,
                      coveredBelow: _coveredBelow,
                      passes: widget.passes,
                      isSegment: widget.isSegment,
                      colors: Theme.of(context).extension<AppColors>()!,
                      number: Theme.of(context).textTheme.labelMedium!,
                    ),
                  ),
                ),
              ),
            if (widget.isSegment && _picture != null)
              Positioned.fill(
                child: Align(
                  alignment: _creditsAt(look.size),
                  child: const MapCreditsButton(),
                ),
              ),
            if (button != null)
              Positioned(
                left: _inset,
                right: _inset,
                bottom: _inset,
                child: Row(
                  children: [
                    if (_picture != null) const MapCreditsButton(),
                    const Spacer(),
                    button,
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// What is not in the picture, as it changes on its own: the passes over segments, or where a segment
/// ends.
class _MarksPainter extends CustomPainter {
  const _MarksPainter({
    required this.route,
    required this.coveredBelow,
    required this.passes,
    required this.isSegment,
    required this.colors,
    required this.number,
  });

  final List<RoutePoint> route;
  final double coveredBelow;
  final List<Passed> passes;
  final bool isSegment;
  final AppColors colors;
  final TextStyle number;

  @override
  void paint(Canvas canvas, Size size) {
    final parts = routeParts(route);
    final lines = routeLines(parts, previewCamera(route, size, coveredBelow));
    if (isSegment) {
      canvas
        ..drawCircle(lines.last.last, 7, Paint()..color = colors.card)
        ..drawCircle(lines.last.last, 5, Paint()..color = colors.primary);
      return;
    }
    final placed = placePasses(
      PlacedRoute(parts, lines),
      passes,
      within: Offset.zero & Size(size.width, size.height - coveredBelow),
    );
    final stroke = Paint()
      ..color = colors.segment
      ..strokeWidth = routeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final pass in placed) {
      paintLines(canvas, pass.lines, stroke);
    }
    paintStart(
      canvas,
      lines.first.first,
      line: colors.primary,
      fill: colors.card,
    );
    for (final pass in placed) {
      pass.paintNumber(canvas, colors, number);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) =>
      !identical(old.route, route) ||
      old.coveredBelow != coveredBelow ||
      !listEquals(old.passes, passes) ||
      old.colors != colors;
}
