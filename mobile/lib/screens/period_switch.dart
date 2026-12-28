import 'package:flutter/material.dart';

import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/segmented_switch.dart';

/// Switches between day, week and month. While another one than the current one is shown, a button
/// beside it leads back to that.
class PeriodSwitch extends StatelessWidget {
  const PeriodSwitch({
    super.key,
    required this.selected,
    required this.onChanged,
    required this.onBack,
  });

  final PeriodKind selected;
  final ValueChanged<PeriodKind> onChanged;

  /// Leads to today, this week or this month; null while that is shown.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final colors = Theme.of(context).extension<AppColors>()!;
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: SegmentedSwitch(
            segments: [
              (PeriodKind.day, texts.dayPeriod),
              (PeriodKind.week, texts.weekPeriod),
              (PeriodKind.month, texts.monthPeriod),
            ],
            selected: selected,
            onChanged: onChanged,
          ),
        ),
        if (onBack != null)
          // The switch keeps room for its three names.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: OutlinedButton(
              onPressed: onBack,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.square(AppSpacing.tapTarget),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: colors.primary,
                backgroundColor: colors.card,
                side: BorderSide(color: colors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
              child: Text(texts.currentPeriod(selected)),
            ),
          ),
      ],
    );
  }
}
