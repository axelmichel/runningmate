import 'package:flutter/material.dart';

import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/training.dart';
import '../widgets/training_mark.dart';
import 'period_card.dart';
import 'training_parts.dart';

/// Of the bar of the longest day.
const _highestBar = 100.0;

/// Of the shortest bar with a distance, as in the drafts.
const _shortestBar = 16.0;

/// Of the line that stands for a day without distance.
const noDistanceBar = 4.0;

/// The height of the bar of a day, relative to the [longest] day of its week.
double barHeight(int distanceMeters, int longest) => distanceMeters <= 0
    ? noDistanceBar
    : (_shortestBar + distanceMeters / longest * (_highestBar - _shortestBar))
          .roundToDouble();

/// The distances of a week as bars, with its totals. Days with activities or
/// training can be picked.
class WeekChart extends StatelessWidget {
  const WeekChart({
    super.key,
    required this.week,
    required this.activities,
    required this.today,
    required this.selected,
    required this.onDayTapped,
    required this.onPrevious,
    required this.onNext,
    this.newActivities = const {},
    this.sessions = const [],
  });

  final Period week;

  /// Those of [week]; null while they are not known.
  final PeriodActivities? activities;

  final DateTime today;

  /// The picked day, if any.
  final DateTime? selected;
  final ValueChanged<DateTime> onDayTapped;
  final VoidCallback onPrevious;

  /// Null if there is no week to turn to.
  final VoidCallback? onNext;

  /// The ids of the activities that are new; VoiceOver says which days have one.
  final Set<String> newActivities;

  /// The training on its days.
  final List<SessionStatus> sessions;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final days = [for (final day in week.days) (day, activities?.on(day))];
    var longest = 0;
    for (final (_, found) in days) {
      final distance = found?.distanceMeters ?? 0;
      if (distance > longest) longest = distance;
    }
    return PeriodCard(
      title: texts.weekRange(week.start, week.lastDay, today),
      previousLabel: texts.previousWeek,
      nextLabel: texts.nextWeek,
      onPrevious: onPrevious,
      onNext: onNext,
      activities: activities,
      legend: sessions.isEmpty ? null : const TrainingLegend(),
      // Seven days do not get any wider, so their text grows only a little.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: LayoutBuilder(
          builder: (context, box) => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            // Less on a narrow iPhone, for days wide enough to tap.
            spacing: ((box.maxWidth - 7 * AppSpacing.tapTarget) / 6).clamp(
              0,
              4,
            ),
            children: [
              for (final (day, found) in days)
                Expanded(child: _day(context, day, found, longest)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _day(
    BuildContext context,
    DateTime day,
    PeriodActivities? found,
    int longest,
  ) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final count = found?.activities.length;
    final distance = found?.distanceMeters ?? 0;
    final active = count != null && count > 0;
    final isToday = day == dayOf(today);
    final isSelected = day == selected;
    final sessions = [
      for (final session in this.sessions)
        if (session.day == day) session,
    ];
    final onTap = active || sessions.isNotEmpty ? () => onDayTapped(day) : null;
    final mark = DayMark.of(sessions);
    final isRinged = mark.hasPlanned && !isToday && !isSelected;
    final badge = mark.badge(isRinged: isRinged);
    final small = theme.textTheme.bodySmall!.copyWith(fontSize: 12);
    final valueStyle = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 13,
      height: 16 / 13,
      fontWeight: FontWeight.w600,
    );
    return Semantics(
      container: true,
      button: onTap != null,
      selected: isSelected,
      label: texts.calendarDay(
        day,
        count,
        isToday: isToday,
        distanceMeters: distance,
        hasNew: (found?.newCount(newActivities) ?? 0) > 0,
        sessions: sessions,
      ),
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Opacity(
          opacity: selected != null && !isSelected ? 0.45 : 1,
          child: Column(
            spacing: 6,
            children: [
              SizedBox(
                // The highest bar with its value above it.
                height:
                    _highestBar +
                    5 +
                    // A line of text takes whole pixels.
                    MediaQuery.textScalerOf(context).scale(16).ceilToDouble(),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  spacing: 5,
                  children: [
                    if (distance > 0)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          texts.totalDistance(distance),
                          style: valueStyle,
                        ),
                      ),
                    Container(
                      key: ValueKey(('bar', day)),
                      width: 30,
                      height: barHeight(distance, longest),
                      decoration: BoxDecoration(
                        color: active ? colors.primary : colors.border,
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ],
                ),
              ),
              Text(texts.weekday(day), style: small),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: isToday || isSelected
                          ? Border.all(color: colors.primary, width: 2)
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
                          fontWeight: isToday
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ),
                  if (badge != null)
                    Positioned(
                      right: -7,
                      bottom: -7,
                      child: TrainingBadge(badge),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
