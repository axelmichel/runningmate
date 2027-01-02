import 'package:flutter/material.dart';

import '../health/model.dart';
import '../texts.dart';

/// A value with its smaller unit, in one piece: it gets smaller instead of being broken.
class MeasureText extends StatelessWidget {
  const MeasureText(
    this.kind,
    this.value, {
    super.key,
    required this.style,
    this.unitSize = 13,
  });

  final HealthKind kind;

  /// Shown as a dash if there is none.
  final double? value;
  final TextStyle style;
  final double unitSize;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final value = this.value;
    final unit = value == null ? '' : texts.measureUnit(kind);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          text: value == null ? '–' : texts.measure(kind, value),
          children: [
            if (unit.isNotEmpty)
              TextSpan(
                text: ' $unit',
                style: TextStyle(
                  fontSize: unitSize,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                ),
              ),
          ],
        ),
        style: style,
      ),
    );
  }
}
