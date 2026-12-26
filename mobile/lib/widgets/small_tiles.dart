import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'app_card.dart';

/// Values side by side, each below its label; with a line below it for what belongs to it.
class SmallTiles extends StatelessWidget {
  const SmallTiles(this.tiles, {super.key});

  /// The unit is smaller behind the value.
  final List<({String label, String value, String? unit, String? note})> tiles;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget fitting(String value, TextStyle style, [String? unit]) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          text: value,
          children: [
            if (unit != null)
              TextSpan(
                text: ' $unit',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
          ],
        ),
        style: style,
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.betweenRows,
        children: [
          for (final (:label, :value, :unit, :note) in tiles)
            Expanded(
              child: MergeSemantics(
                child: AppCard(
                  radius: AppRadius.row,
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      fitting(label, text.bodySmall!.copyWith(height: 18 / 13)),
                      fitting(
                        value,
                        text.titleMedium!.copyWith(
                          fontSize: 18,
                          height: 23 / 18,
                        ),
                        unit,
                      ),
                      if (note != null)
                        fitting(
                          note,
                          text.bodySmall!.copyWith(
                            fontSize: 12,
                            height: 16 / 12,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
