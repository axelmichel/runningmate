import 'dart:async';

import 'package:flutter/material.dart';

import '../health/health_controller.dart';
import '../health/latest_read.dart';
import '../health/model.dart';
import '../map/map_controller.dart';
import 'map_preview.dart';
import 'messages.dart';

/// The route of an activity on the map below its values; nothing while it is read and if it has
/// none.
class RoutePreview extends StatefulWidget {
  const RoutePreview(
    this.activity, {
    super.key,
    required this.health,
    required this.map,
    required this.reads,
  });

  final Workout activity;
  final HealthController health;
  final MapController map;

  /// [HealthController.reads]: after another one the route is looked for again.
  final int reads;

  @override
  State<RoutePreview> createState() => _RoutePreviewState();
}

class _RoutePreviewState extends State<RoutePreview>
    with AutomaticKeepAliveClientMixin {
  final _route = LatestRead<List<RoutePoint>>();

  /// Scrolled away and back it is still there, without another read.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    unawaited(_readRoute());
  }

  @override
  void didUpdateWidget(RoutePreview old) {
    super.didUpdateWidget(old);
    if (old.reads != widget.reads) unawaited(_readRoute());
  }

  Future<void> _readRoute() async {
    await _route.run(() => widget.health.route(widget.activity));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final route = _route.value;
    final error = _route.error;
    if (route != null && route.isNotEmpty) {
      return MapPreview(
        widget.activity.id,
        route,
        map: widget.map,
        height: 140,
      );
    }
    // A route read before stays, also when reading it again fails.
    if (route == null && error != null) return ReadError(error);
    return const SizedBox.shrink();
  }
}
