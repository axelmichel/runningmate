import 'dart:math';

import 'package:flutter/material.dart';

/// The box of a day in the month, filled from below up to [fill]; also the examples that explain
/// it.
class DayFill extends StatelessWidget {
  const DayFill({
    super.key,
    required this.fill,
    required this.color,
    this.background,
  });

  static const size = Size(34, 38);

  /// From 0 to 1; null without a value.
  final double? fill;

  /// Of the filled part.
  final Color color;

  /// Of the rest; nothing for a day that is not there yet.
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final fill = this.fill;
    return Container(
      width: size.width,
      height: size.height,
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.bottomCenter,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(9),
      ),
      // In proportion, as the explanation says; a very small value is still seen.
      child: fill == null
          ? null
          : Container(
              width: size.width,
              height: max(1, fill * size.height),
              color: color,
            ),
    );
  }
}
