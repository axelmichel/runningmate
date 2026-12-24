import 'dart:async';

import 'package:flutter/material.dart';

import '../health/health_reader.dart';
import '../health/health_source.dart';
import '../health/latest_read.dart';
import '../health/model.dart';
import '../health/period.dart';
import 'messages.dart';
import 'route_map.dart';

/// The shape of the route of an activity below its values; nothing while it is read and if it has
/// none.
class RoutePreview extends StatefulWidget {
  const RoutePreview(
    this.activity, {
    super.key,
    required this.source,
    required this.read,
  });

  final Workout activity;
  final HealthSource source;

  /// The read [activity] is from: after another one the route is read again.
  final PeriodActivities read;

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
    if (!identical(old.read, widget.read)) unawaited(_readRoute());
  }

  Future<void> _readRoute() async {
    await _route.run(() => readRoute(widget.source, widget.activity));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final route = _route.value;
    final error = _route.error;
    if (route != null && route.isNotEmpty) {
      return RouteMap(route, height: 140);
    }
    // A route read before stays, also when reading it again fails.
    if (route == null && error != null) return ReadError(error);
    return const SizedBox.shrink();
  }
}
