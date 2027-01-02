import 'package:flutter/material.dart';

import '../theme/colors.dart';
import 'app_card.dart';

/// A label above its value and unit. The large one is for the main values of an activity, such as
/// distance and duration; one of them can be highlighted in the main colour.
class ValueTile extends StatelessWidget {
  const ValueTile({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.large = false,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final String? unit;
  final bool large;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final color = highlighted ? colors.onPrimary : colors.text;
    final valueStyle = theme.textTheme.titleLarge!.copyWith(
      color: color,
      fontSize: large ? 32 : 21,
      letterSpacing: large ? -0.64 : -0.42,
    );
    final unit = this.unit;
    // The card reads label and value as one.
    return AppCard(
      fill: highlighted ? colors.primary : null,
      child: ConstrainedBox(
        // With the padding the tile is 104 or 78 high, as in the drafts.
        constraints: BoxConstraints(minHeight: large ? 76 : 50),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall!.copyWith(
                color: highlighted ? colors.onPrimary : colors.textMuted,
              ),
            ),
            // A value is never broken or cut off; in a narrow tile it gets smaller.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text.rich(
                TextSpan(
                  text: value,
                  children: [
                    if (unit != null)
                      TextSpan(
                        text: ' $unit',
                        style: TextStyle(
                          fontSize: large ? 16 : 13,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0,
                        ),
                      ),
                  ],
                ),
                style: valueStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
