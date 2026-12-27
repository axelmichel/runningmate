import 'dart:math';

import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../training/matching.dart';
import 'line_icon.dart';

/// How a training session stands: a dashed ring while it is planned, then a sign of its own for each
/// rating, not only a colour. Empty, but as large, while it cannot be rated.
class TrainingMark extends StatelessWidget {
  const TrainingMark(
    this.verdict, {
    super.key,
    this.size = 24,
    this.ring,
    this.label,
  });

  /// In a calendar.
  const TrainingMark.small(
    Verdict? verdict, {
    Key? key,
    Color? ring,
    String? label,
  }) : this(verdict, key: key, size: 14, ring: ring, label: label);

  final Verdict? verdict;
  final double size;

  /// The colour of the ring, on another ground than a card.
  final Color? ring;

  /// For VoiceOver; the name of the [verdict] without it.
  final String? label;

  static LineIcons? _signOf(Verdict verdict) => switch (verdict) {
    Verdict.planned => null,
    Verdict.done => LineIcons.check,
    Verdict.partial => LineIcons.minus,
    Verdict.tooHard => LineIcons.arrowUp,
    Verdict.tooEasy => LineIcons.arrowDown,
    Verdict.missed => LineIcons.close,
    Verdict.skipped => LineIcons.skip,
  };

  static Color colorOf(Verdict verdict, AppColors colors) => switch (verdict) {
    Verdict.planned => colors.primary,
    Verdict.done => colors.asPlanned,
    Verdict.partial => colors.partly,
    Verdict.tooHard => colors.harder,
    Verdict.tooEasy => colors.easier,
    Verdict.missed || Verdict.skipped => colors.missed,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final verdict = this.verdict;
    final sign = verdict == null ? null : _signOf(verdict);
    return Semantics(
      label: label ?? Texts.of(context).verdict(verdict),
      child: SizedBox.square(
        dimension: size,
        child: verdict == null
            ? null
            : sign == null
            ? CustomPaint(
                painter: DashedRing(
                  ring ?? colors.primary,
                  width: size < 20 ? 1.5 : 2,
                ),
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: colorOf(verdict, colors),
                ),
                child: Center(
                  child: LineIcon(
                    sign,
                    size: size * 0.63,
                    stroke: 4,
                    color: colors.onVerdict,
                  ),
                ),
              ),
      ),
    );
  }
}

/// A dashed circle as large as its box.
class DashedRing extends CustomPainter {
  const DashedRing(this.color, {this.width = 1.5});

  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = (size.shortestSide - width) / 2;
    // Dashes of about twice their width, with as wide gaps, that end where they began.
    final dashes = max(6, (2 * pi * radius / (4 * width)).round());
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final circle = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius,
    );
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(circle, 2 * pi * i / dashes, pi / dashes, false, paint);
    }
  }

  @override
  bool shouldRepaint(DashedRing old) =>
      old.color != color || old.width != width;
}

/// A small [TrainingMark] at the edge of a day in a calendar, set off from it.
class TrainingBadge extends StatelessWidget {
  const TrainingBadge(this.verdict, {super.key});

  final Verdict verdict;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Theme.of(context).extension<AppColors>()!.card,
    ),
    child: TrainingMark.small(verdict),
  );
}

/// A [DashedRing] around a box, such as the number of a day.
class DashedRingDecoration extends Decoration {
  const DashedRingDecoration(this.color);

  final Color color;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _DashedRingBox(DashedRing(color));
}

class _DashedRingBox extends BoxPainter {
  _DashedRingBox(this.ring);

  final DashedRing ring;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    ring.paint(canvas, configuration.size!);
    canvas.restore();
  }
}
