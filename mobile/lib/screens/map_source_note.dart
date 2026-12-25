import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';

/// Says on the map who made it.
class MapSourceNote extends StatelessWidget {
  const MapSourceNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        // Smaller where there is no room, never cut off.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            Texts.mapSource,
            style: theme.textTheme.bodySmall!.copyWith(
              fontSize: 9,
              height: 13 / 9,
              color: colors.textMutedOnSurface,
            ),
          ),
        ),
      ),
    );
  }
}
