import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../map/map_controller.dart';
import 'map_source_note.dart';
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
  });

  /// The id of the activity. Another one needs another key.
  final String activity;

  /// At least one point.
  final List<RoutePoint> route;
  final MapController map;
  final double height;

  /// In the lower right corner. The route stays above it, and the source of the map beside it.
  final PreferredSizeWidget? button;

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
            Positioned(
              left: _inset,
              right: button == null ? 4 : _inset,
              bottom: button == null ? 2 : _inset,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 6,
                children: [
                  if (_picture != null) const Flexible(child: MapSourceNote()),
                  ?button,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
