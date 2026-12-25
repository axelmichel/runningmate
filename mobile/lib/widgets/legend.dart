import 'package:flutter/material.dart';

/// What the colours of a chart mean; with large text they wrap.
class Legend extends StatelessWidget {
  const Legend(this.entries, {super.key});

  final List<LegendEntry> entries;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 14, runSpacing: 6, children: entries);
}

class LegendEntry extends StatelessWidget {
  const LegendEntry(this.label, this.color, {super.key, this.dashed = false});

  final String label;
  final Color color;

  /// A dashed line instead of an area.
  final bool dashed;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      if (dashed)
        SizedBox(
          width: 14,
          height: 1.5,
          child: CustomPaint(painter: DashedLine(color)),
        )
      else
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      Flexible(
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall!
              .copyWith(fontSize: 12, height: 16 / 12),
        ),
      ),
    ],
  );
}

/// A dashed line along the longer side of its box.
class DashedLine extends CustomPainter {
  const DashedLine(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final upright = size.height > size.width;
    final length = upright ? size.height : size.width;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    final middle = (upright ? size.width : size.height) / 2;
    for (var at = 0.0; at < length; at += 6) {
      final end = (at + 3).clamp(0.0, length);
      canvas.drawLine(
        upright ? Offset(middle, at) : Offset(at, middle),
        upright ? Offset(middle, end) : Offset(end, middle),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(DashedLine old) => old.color != color;
}
