import 'dart:math';

import 'package:flutter/material.dart';

import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/training.dart';
import '../widgets/training_mark.dart';
import 'period_card.dart';
import 'training_parts.dart';

/// The diameter of the circle of an active day: from 29 without distance to 38 from 32 km on, as
/// in the drafts.
double dayDiameter(int distanceMeters) =>
    (29 + min(1, distanceMeters / 32000) * 9).roundToDouble();

/// The calendar of a month with its totals. Days with activities or training can be
/// picked.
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
    this.sessions = const [],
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

  /// The training on its days.
  final List<SessionStatus> sessions;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    return PeriodCard(
      title: texts.monthTitle(month.start),
      previousLabel: texts.previousMonth,
      nextLabel: texts.nextMonth,
      onPrevious: onPrevious,
      onNext: onNext,
      activities: activities,
      legend: sessions.isEmpty ? null : const TrainingLegend(),
      // As the calendar of iOS does, the grid grows only a little with the text size.
      child: MediaQuery.withClampedTextScaling(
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
                children: [for (final day in week) Expanded(child: _day(day))],
              ),
          ],
        ),
      ),
    );
  }

  Widget _day(DateTime day) {
    final activities = this.activities;
    // Days of the months next to it show no activities: the totals do not count them.
    if (!month.contains(day)) return ExcludeSemantics(child: _Day.outside(day));
    final found = activities?.on(day);
    final count = found?.activities.length;
    final sessions = [
      for (final session in this.sessions)
        if (session.day == day) session,
    ];
    return _Day(
      day,
      count: count,
      distanceMeters: found?.distanceMeters ?? 0,
      hasNew: (found?.newCount(newActivities) ?? 0) > 0,
      isToday: day == dayOf(today),
      isFuture: day.isAfter(today),
      isSelected: day == selected,
      isDimmed: selected != null && day != selected,
      sessions: sessions,
      onTap: (count == null || count == 0) && sessions.isEmpty
          ? null
          : () => onDayTapped(day),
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
    required this.sessions,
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
      sessions = const [],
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
  final List<SessionStatus> sessions;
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
    final mark = DayMark.of(sessions);
    final isRinged = mark.hasPlanned && !active;
    final badge = mark.badge(isRinged: isRinged);
    return Semantics(
      container: true,
      button: onTap != null,
      selected: isSelected,
      label: texts.calendarDay(
        day,
        count,
        isToday: isToday,
        hasNew: hasNew,
        sessions: sessions,
      ),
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
                    foregroundDecoration: isRinged
                        ? DashedRingDecoration(colors.primary)
                        : null,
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
              if (badge != null)
                Positioned(right: 1, bottom: 0, child: TrainingBadge(badge)),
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
