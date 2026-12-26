import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../health/values.dart';
import '../map/map_camera.dart';
import '../map/map_controller.dart';
import '../map/map_painting.dart';
import '../map/route_colors.dart';
import '../map/route_passes.dart';
import '../segments/segment.dart';
import '../texts.dart';
import '../theme/colors.dart';
import 'map_credits.dart';

/// The map with a route in the colours of [scale]. Two fingers zoom it, one moves it.
class MapView extends StatefulWidget {
  const MapView(
    this.route, {
    super.key,
    required this.map,
    required this.scale,
    required this.covered,
    this.passes = const [],
  });

  /// At least one point.
  final List<RoutePoint> route;
  final MapController map;

  /// Null for a route in one colour.
  final RouteScale? scale;

  /// What lies on the map at its edges; the route begins between it.
  final EdgeInsets covered;

  /// The passes over segments, marked on the route.
  final List<Passed> passes;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  /// Around the route, for its marks and the button of the credits.
  static const _margin = EdgeInsets.fromLTRB(29, 26, 29, 32);

  /// How much of the route stays on the screen when it is moved away.
  static const _stays = 40.0;

  late final _parts = routeParts(widget.route);
  Size? _size;

  /// Where the whole route is seen, and where the map is now.
  late MapCamera _fitting;
  late MapCamera _camera;

  /// The route as [_fitting] sees it.
  late PlacedRoute _placed;
  late List<PlacedPass> _passes;
  late Rect _bounds;

  /// The camera when the fingers were put down.
  late MapCamera _before;
  Offset _from = Offset.zero;

  /// What was found for the tiles on the screen; null for one that is missing.
  final _found = <TileId, ({DrawnTile tile, int coarser})?>{};
  final _asked = <TileId>{};

  /// Looks again for what is missing, as the iPhone can be online again.
  late final Timer _again;

  @override
  void initState() {
    super.initState();
    widget.map.addListener(_lookAgain);
    _again = Timer.periodic(const Duration(seconds: 15), (_) {
      if (widget.map.loads == true) _lookAgain();
    });
  }

  @override
  void didUpdateWidget(MapView old) {
    super.didUpdateWidget(old);
    if (old.covered != widget.covered) _size = null;
  }

  @override
  void dispose() {
    _again.cancel();
    widget.map.removeListener(_lookAgain);
    super.dispose();
  }

  void _fit(Size size) {
    if (size == _size) return;
    _size = size;
    _camera = _fitting = MapCamera.fit(
      widget.route,
      size,
      padding: widget.covered + _margin,
    );
    _placed = PlacedRoute(_parts, routeLines(_parts, _fitting));
    _passes = placePasses(
      _placed,
      widget.passes,
      within: widget.covered.deflateRect(Offset.zero & size),
    );
    final points = _placed.lines.expand((line) => line);
    _bounds = Rect.fromLTRB(
      points.map((point) => point.dx).reduce(min),
      points.map((point) => point.dy).reduce(min),
      points.map((point) => point.dx).reduce(max),
      points.map((point) => point.dy).reduce(max),
    );
    _look();
  }

  void _lookAgain() {
    _asked.removeWhere((id) {
      final known = _found[id];
      return known == null || known.coarser > 0;
    });
    _look();
  }

  void _look() {
    final size = _size;
    if (size == null) return;
    final shown = _camera.tilesIn(size);
    final ids = {for (final tile in shown) tile.id};
    _found.removeWhere((id, _) => !ids.contains(id));
    _asked.retainAll(ids);
    for (final (:id, at: _) in shown) {
      if (!_asked.add(id)) continue;
      unawaited(() async {
        final found = await widget.map.find(id);
        if (!mounted || !_asked.contains(id)) return;
        setState(() => _found[id] = found);
      }());
    }
  }

  void _move(ScaleUpdateDetails fingers) {
    final double scale = (_before.scale * fingers.scale).clamp(
      _fitting.scale / 4,
      max<double>(MapCamera.largest, _fitting.scale),
    );
    final moved = _before
        .zoomed(scale, _from)
        .moved(fingers.localFocalPoint - _from);
    final (:zoom, :offset) = moved.from(_fitting);
    final route = Rect.fromPoints(
      _bounds.topLeft * zoom + offset,
      _bounds.bottomRight * zoom + offset,
    );
    final size = _size!;
    double back(double start, double end, double length) =>
        max(0.0, _stays - end) + min(0.0, length - _stays - start);
    setState(() {
      _camera = moved.moved(
        Offset(
          back(route.left, route.right, size.width),
          back(route.top, route.bottom, size.height),
        ),
      );
      _look();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        _fit(size);
        final tiles = [
          for (final (:id, :at) in _camera.tilesIn(size))
            if (_found[id] case (:final tile, coarser: final levels))
              (tile: tile, at: coarser(id, at, levels).at, clip: at),
        ];
        final scale = widget.scale;
        return Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              container: true,
              image: true,
              label: Texts.of(context).routeShape(
                widget.route.length,
                _parts.length,
                passes: widget.passes,
              ),
              child: GestureDetector(
                excludeFromSemantics: true,
                onScaleStart: (fingers) {
                  _before = _camera;
                  _from = fingers.localFocalPoint;
                },
                onScaleUpdate: _move,
                child: CustomPaint(
                  painter: MapPainter(
                    camera: _camera,
                    fitting: _fitting,
                    tiles: tiles,
                    route: _placed,
                    passes: _passes,
                    stretches: scale == null ? null : _placed.stretches(scale),
                    colors: theme.extension<AppColors>()!,
                    mark: theme.textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            if (tiles.isNotEmpty)
              Positioned(
                left: widget.covered.left,
                bottom: widget.covered.bottom,
                child: const MapCreditsButton(),
              ),
          ],
        );
      },
    );
  }
}

/// The map, the route in its colours, its kilometres and its start, and the segments on it.
class MapPainter extends CustomPainter {
  const MapPainter({
    required this.camera,
    required this.fitting,
    required this.tiles,
    required this.route,
    this.passes = const [],
    required this.stretches,
    required this.colors,
    required this.mark,
  });

  final MapCamera camera;

  /// The one [route] and [stretches] are seen by.
  final MapCamera fitting;
  final List<PlacedTile> tiles;
  final PlacedRoute route;

  /// A shadow below the route, seen as [route], and a number.
  final List<PlacedPass> passes;

  /// Null for a route in one colour.
  final List<Stretch>? stretches;
  final AppColors colors;

  /// Of the kilometres.
  final TextStyle mark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    paintMap(canvas, size, camera, tiles, colors);
    final (:zoom, :offset) = camera.from(fitting);
    canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..scale(zoom);
    Paint stroke(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width / zoom
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color;
    paintLines(canvas, route.lines, stroke(13, colors.mapRoad));
    if (passes.isNotEmpty) {
      final shadow = Path();
      for (final line in passes.expand((pass) => pass.lines)) {
        shadow.addPolygon(line, false);
      }
      // All at once, so that it is not darker where two are on the same way.
      canvas.drawPath(
        shadow,
        stroke(18, colors.primary.withValues(alpha: 0.28)),
      );
    }
    if (stretches case final stretches?) {
      for (final (:points, :step) in stretches) {
        paintLines(
          canvas,
          [points],
          stroke(
            6,
            step == null
                ? colors.paceBehind
                : stepColor(colors.routeGradient, step),
          ),
        );
      }
    } else {
      paintLines(canvas, route.lines, stroke(6, colors.primary));
    }
    canvas.restore();
    for (final (:kilometer, :at) in route.marks) {
      final place = at * zoom + offset;
      canvas
        ..drawCircle(place, 11, Paint()..color = colors.card)
        ..drawCircle(
          place,
          11,
          Paint()
            ..color = colors.border
            ..style = PaintingStyle.stroke,
        );
      final number = TextPainter(
        text: TextSpan(
          text: '$kilometer',
          style: mark.copyWith(
            color: colors.text,
            fontSize: kilometer < 100 ? 12 : 9,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      number
        ..paint(canvas, place - number.size.center(Offset.zero))
        ..dispose();
    }
    final start = route.lines.first.first * zoom + offset;
    canvas
      ..drawCircle(start, 11, Paint()..color = colors.card)
      ..drawCircle(start, 7, Paint()..color = colors.text);
    for (final pass in passes) {
      pass.paintNumber(canvas, colors, mark, zoom: zoom, offset: offset);
    }
  }

  /// Made anew with every build, which only happens when something changed.
  @override
  bool shouldRepaint(MapPainter old) => true;
}
