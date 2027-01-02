import 'package:flutter/material.dart';

import '../theme/colors.dart';

/// How far something is; it only moves if that cannot be said.
class ProgressLine extends StatelessWidget {
  const ProgressLine(this.share, {super.key});

  /// From 0 to 1.
  final double? share;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return LinearProgressIndicator(
      value: share,
      minHeight: 6,
      borderRadius: BorderRadius.circular(3),
      color: colors.primary,
      backgroundColor: colors.surface,
    );
  }
}
