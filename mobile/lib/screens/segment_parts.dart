/// What the screens of the segments and the activity have in common.
library;

import 'package:flutter/material.dart';

import '../health/values.dart';
import '../map/map_camera.dart';
import '../map/map_painting.dart';
import '../segments/segment.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/line_icon.dart';

/// Of the trophy for the place; null without one.
Color? trophyColor(int place, AppColors colors) => switch (place) {
  1 => colors.gold,
  2 => colors.silver,
  3 => colors.bronze,
  _ => null,
};

/// The trophy of a place, nothing for one without. VoiceOver reads the place.
class Trophy extends StatelessWidget {
  const Trophy(this.place, {super.key, required this.size});

  final int place;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = trophyColor(place, Theme.of(context).extension<AppColors>()!);
    if (color == null) return const SizedBox.shrink();
    return Semantics(
      label: Texts.of(context).placeSpoken(place),
      child: LineIcon(LineIcons.trophy, size: size, color: color),
    );
  }
}

/// The course of a segment, small and without a map.
class SegmentShape extends StatelessWidget {
  const SegmentShape(this.segment, {super.key});

  final Segment segment;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: CustomPaint(
          size: const Size.square(64),
          painter: _ShapePainter(segment, colors),
        ),
      ),
    );
  }
}

class _ShapePainter extends CustomPainter {
  const _ShapePainter(this.segment, this.colors);

  final Segment segment;
  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.mapGround);
    final camera = MapCamera.fit(
      segment.points,
      size,
      padding: const EdgeInsets.all(10),
    );
    paintRoute(
      canvas,
      routeLines([segment.points], camera),
      line: switch (sportFamily(segment.sport)) {
        SportFamily.cycling => colors.cycling,
        SportFamily.walking => colors.walking,
        SportFamily.running || SportFamily.other => colors.primary,
      },
      start: colors.card,
      casing: colors.mapRoad,
      width: 3,
    );
  }

  @override
  bool shouldRepaint(_ShapePainter old) =>
      !identical(old.segment, segment) || old.colors != colors;
}
