import 'package:flutter/material.dart';

import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';

/// The card of a week or a month: its name between the buttons to the ones next to it, what shows
/// its days, and its totals.
class PeriodCard extends StatelessWidget {
  const PeriodCard({
    super.key,
    required this.title,
    required this.previousLabel,
    required this.nextLabel,
    required this.onPrevious,
    required this.onNext,
    this.activities,
    this.legend,
    required this.child,
  });

  final String title;
  final String previousLabel;
  final String nextLabel;
  final VoidCallback onPrevious;

  /// Null if there is nothing to turn to.
  final VoidCallback? onNext;

  /// Those of the period, for its totals; null without totals, as while they are not known.
  final PeriodActivities? activities;

  /// Between the days and the totals.
  final Widget? legend;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final activities = this.activities;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
      child: Column(
        children: [
          Row(
            children: [
              _turn(context, LineIcons.chevronLeft, previousLabel, onPrevious),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ),
              _turn(context, LineIcons.chevronRight, nextLabel, onNext),
            ],
          ),
          const SizedBox(height: 4),
          child,
          ?legend,
          if (activities != null) _Totals(activities),
        ],
      ),
    );
  }

  /// A button to another period, faded while there is none.
  Widget _turn(
    BuildContext context,
    LineIcons icon,
    String label,
    VoidCallback? onPressed,
  ) {
    final text = Theme.of(context).extension<AppColors>()!.text;
    return IconButton(
      icon: LineIcon(
        icon,
        size: 20,
        color: onPressed == null ? text.withValues(alpha: 0.35) : text,
      ),
      tooltip: label,
      onPressed: onPressed,
    );
  }
}

/// Distance, time and active days of the period; with large text they wrap.
class _Totals extends StatelessWidget {
  const _Totals(this.activities);

  final PeriodActivities activities;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    Widget total(String value, String unit) => Text.rich(
      TextSpan(
        text: value,
        style: theme.textTheme.titleSmall!.copyWith(fontSize: 15),
        children: [TextSpan(text: ' $unit', style: theme.textTheme.bodySmall)],
      ),
    );
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(6, 8, 6, 0),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 4,
        children: [
          total(texts.totalDistance(activities.distanceMeters), 'km'),
          total(texts.totalTime(activities.duration), texts.hoursUnit),
          total(
            texts.number(activities.activeDays),
            texts.activeDays(activities.activeDays),
          ),
        ],
      ),
    );
  }
}
