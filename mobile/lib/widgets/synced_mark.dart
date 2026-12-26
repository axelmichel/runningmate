import 'package:flutter/material.dart';

import '../theme/colors.dart';
import 'line_icon.dart';

/// The tick of what is connected or transferred; VoiceOver says [label].
class SyncedMark extends StatelessWidget {
  const SyncedMark(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Semantics(
      label: label,
      child: Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.primary,
          shape: BoxShape.circle,
        ),
        child: LineIcon(
          LineIcons.check,
          size: 15,
          color: colors.onPrimary,
          stroke: 3,
        ),
      ),
    );
  }
}
