import 'dart:math';

import 'package:flutter/material.dart';

import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';

/// The diameter of the circle of an active day: from 29 without distance to 38 from 32 km on, as
/// in the drafts.
double dayDiameter(int distanceMeters) =>
    (29 + min(1, distanceMeters / 32000) * 9).roundToDouble();

/// The calendar of a month with its totals. Days with activities can be picked.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.activities,
    required this.today,
    required this.selected,
    required this.onDayTapped,
    required this.onPrevious,
    required this.onNext,
    this.newActivities = const {},
  });

  final Period month;

  /// Those of [month]; null while they are not known, then there are no totals either.
  final PeriodActivities? activities;

  final DateTime today;

  /// The picked day, if any.
  final DateTime? selected;
  final ValueChanged<DateTime> onDayTapped;
  final VoidCallback onPrevious;

  /// Null if there is no month to turn to.
  final VoidCallback? onNext;

  /// The ids of the activities that are new; their days get a dot.
  final Set<String> newActivities;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    final activities = this.activities;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
      child: Column(
        children: [
          Row(
            children: [
              _turn(
                context,
                LineIcons.chevronLeft,
                texts.previousMonth,
                onPrevious,
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    texts.month(month.start),
                    style: theme.titleSmall,
                  ),
                ),
              ),
              _turn(context, LineIcons.chevronRight, texts.nextMonth, onNext),
            ],
          ),
          const SizedBox(height: 4),
          // As the calendar of iOS does, the grid grows only a little with the text size.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Column(
              children: [
                // Every day says its weekday itself.
                ExcludeSemantics(
                  child: Row(
                    children: [
                      for (final day in month.weeks.first)
                        Expanded(
                          child: Text(
                            texts.weekday(day),
                            textAlign: TextAlign.center,
                            style: theme.bodySmall!.copyWith(fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                for (final week in month.weeks)
                  Row(
                    children: [
                      for (final day in week) Expanded(child: _day(day)),
                    ],
                  ),
              ],
            ),
          ),
          if (activities != null) _Totals(activities),
        ],
      ),
    );
  }

  /// A button to another month, faded while there is none.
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

  Widget _day(DateTime day) {
    final activities = this.activities;
    // Days of the months next to it show no activities: the totals do not count them.
    if (!month.contains(day)) return ExcludeSemantics(child: _Day.outside(day));
    final found = activities == null
        ? null
        : PeriodActivities(Period.day(day), activities.activities);
    final count = found?.activities.length;
    return _Day(
      day,
      count: count,
      distanceMeters: found?.distanceMeters ?? 0,
      hasNew:
          found?.activities.any(
            (activity) => newActivities.contains(activity.id),
          ) ??
          false,
      isToday: day == dayOf(today),
      isFuture: day.isAfter(today),
      isSelected: day == selected,
      isDimmed: selected != null && day != selected,
      onTap: count == null || count == 0 ? null : () => onDayTapped(day),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day(
    this.day, {
    required this.count,
    required this.distanceMeters,
    required this.hasNew,
    required this.isToday,
    required this.isFuture,
    required this.isSelected,
    required this.isDimmed,
    required this.onTap,
  }) : isOutside = false;

  const _Day.outside(this.day)
    : count = null,
      distanceMeters = 0,
      hasNew = false,
      isToday = false,
      isFuture = false,
      isSelected = false,
      isDimmed = false,
      onTap = null,
      isOutside = true;

  final DateTime day;

  /// How many activities it has; null if that is not known.
  final int? count;
  final int distanceMeters;
  final bool hasNew;
  final bool isToday;
  final bool isFuture;
  final bool isSelected;

  /// Another day is picked.
  final bool isDimmed;
  final bool isOutside;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final count = this.count;
    final active = count != null && count > 0;
    final size = active ? dayDiameter(distanceMeters) : 32.0;
    final color = active
        ? colors.onPrimary
        : isOutside
        ? colors.textMuted.withValues(alpha: 0.5)
        : isFuture
        ? colors.textMuted
        : colors.text;
    return Semantics(
      container: true,
      button: onTap != null,
      selected: isSelected,
      label: texts.calendarDay(day, count, isToday: isToday, hasNew: hasNew),
      onTap: onTap,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        child: SizedBox(
          height: AppSpacing.tapTarget,
          child: Stack(
            children: [
              Center(
                child: Opacity(
                  opacity: active && isDimmed ? 0.45 : 1,
                  child: Container(
                    width: size,
                    height: size,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: active ? colors.primary : null,
                      // A ring with a gap, around today and the picked day.
                      boxShadow: isToday || isSelected
                          ? [
                              BoxShadow(color: colors.primary, spreadRadius: 4),
                              BoxShadow(color: colors.card, spreadRadius: 2),
                            ]
                          : null,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${day.day}',
                        style: theme.textTheme.bodyMedium!.copyWith(
                          fontSize: 14,
                          fontWeight: active
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: color,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (hasNew)
                Positioned(
                  top: 2,
                  right: 5,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.newDot,
                      border: Border.all(color: colors.card, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Distance, time and active days of the month; with large text they wrap.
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
          total(
            texts.number(activities.distanceMeters / 1000, decimals: 1),
            'km',
          ),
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
