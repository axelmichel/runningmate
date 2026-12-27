import 'dart:math';

import 'package:flutter/material.dart';

import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/training.dart';
import '../widgets/training_mark.dart';
import 'training_parts.dart';

/// The days of a week from Monday to Sunday; swiping pages through the weeks up to that of [today],
/// or to a later one that is shown.
class CalendarStrip extends StatefulWidget {
  const CalendarStrip({
    super.key,
    required this.selected,
    required this.shownWeek,
    required this.today,
    required this.activitiesOn,
    this.sessionsOn,
    required this.onSelected,
    required this.onWeekShown,
  });

  final DateTime selected;

  /// A day of the week to begin with, also when the strip is built again after it was scrolled away.
  final DateTime shownWeek;

  /// Later days can only be picked if there is training on them.
  final DateTime today;

  /// How many activities a day has; null while that is not known.
  final int? Function(DateTime day) activitiesOn;

  /// The training of a day; null where training is not shown.
  final List<SessionStatus> Function(DateTime day)? sessionsOn;
  final ValueChanged<DateTime> onSelected;

  /// Called with the Monday of a week when it was paged to.
  final ValueChanged<DateTime> onWeekShown;

  @override
  State<CalendarStrip> createState() => _CalendarStripState();
}

class _CalendarStripState extends State<CalendarStrip> {
  // The week comes from outside alone. A stored page would be that of the list around the strip,
  // which shares its place in the storage: its scroll offset is not a week.
  late final _pages = PageController(
    initialPage: Period.weekNumber(widget.shownWeek),
    keepPage: false,
  );

  /// Follows a week that was changed from outside, as when the day moves on past midnight.
  @override
  void didUpdateWidget(CalendarStrip old) {
    super.didUpdateWidget(old);
    final week = Period.weekNumber(widget.shownWeek);
    if (week == Period.weekNumber(old.shownWeek)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pages.hasClients && _pages.page?.round() != week) {
        _pages.jumpToPage(week);
      }
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 76,
      // Seven days do not get any wider, so their text grows only a little.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: PageView.builder(
          controller: _pages,
          itemCount:
              max(
                Period.weekNumber(widget.today),
                Period.weekNumber(widget.shownWeek),
              ) +
              1,
          onPageChanged: (page) =>
              widget.onWeekShown(Period.weekNumbered(page).start),
          itemBuilder: (context, page) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: LayoutBuilder(
              builder: (context, box) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                // Less on a narrow iPhone, for days wide enough to tap.
                spacing: ((box.maxWidth - 7 * AppSpacing.tapTarget) / 6).clamp(
                  0,
                  6,
                ),
                children: [
                  for (final day in Period.weekNumbered(page).days)
                    Expanded(child: _day(context, day)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _day(BuildContext context, DateTime day) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final texts = Texts.of(context);
    final selected = day == widget.selected;
    final sessions = widget.sessionsOn?.call(day) ?? const [];
    final mark = DayMark.of(sessions).badge(isRinged: false);
    final enabled = !day.isAfter(widget.today) || sessions.isNotEmpty;
    final activities = enabled ? widget.activitiesOn(day) : null;
    final onTap = enabled ? () => widget.onSelected(day) : null;
    final color = selected
        ? colors.onPrimary
        : enabled
        ? colors.text
        : colors.textMuted;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: selected,
      label: texts.calendarDay(day, activities, sessions: sessions),
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: selected
            ? colors.primary
            : enabled
            ? colors.card
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.row),
          side: BorderSide(color: selected ? colors.primary : colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 3,
            children: [
              Text(
                texts.weekday(day),
                style: theme.textTheme.bodySmall!.copyWith(
                  fontSize: 12,
                  color: color,
                ),
              ),
              Text(
                '${day.day}',
                style: theme.textTheme.titleMedium!.copyWith(color: color),
              ),
              // As high on days without, so that nothing moves.
              SizedBox(
                height: widget.sessionsOn == null ? 6 : 14,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 3,
                  children: [
                    if ((activities ?? 0) > 0)
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: selected ? colors.onPrimary : colors.primary,
                        ),
                      ),
                    if (mark != null)
                      TrainingMark.small(
                        mark,
                        ring: selected ? colors.onPrimary : null,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
