import 'package:flutter/material.dart';

import '../health/daily.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/day_fill.dart';
import '../widgets/line_icon.dart';
import '../widgets/small_tiles.dart';
import 'measure_text.dart';
import 'period_card.dart';

/// How far the day with [value] is filled, from 0 to 1, between the [lowest] and [highest] of its
/// month. Steps begin at zero; the others a little below the lowest, or no difference would be seen.
double fillOf(HealthKind kind, double value, double lowest, double highest) {
  final zero = kind == HealthKind.steps
      ? 0.0
      : lowest - (highest - lowest) * 0.35;
  return highest > zero ? (value - zero) / (highest - zero) : 1;
}

/// A month with one kind of value: each day filled by its value, the highest and lowest, and the
/// way to the trend.
class MonthValues extends StatefulWidget {
  const MonthValues({
    super.key,
    required this.month,
    required this.kind,
    required this.history,
    required this.isBeforeKnown,
    required this.today,
    required this.onPrevious,
    required this.onNext,
    required this.onTrend,
    required this.onExplain,
  });

  final Period month;
  final HealthKind kind;

  /// Null while the values of [month] are not read.
  final DailyHistory? history;

  /// Whether the month before [month] is read as a whole, to compare with it.
  final bool isBeforeKnown;
  final DateTime today;
  final VoidCallback onPrevious;

  /// Null if there is no month to turn to.
  final VoidCallback? onNext;
  final VoidCallback onTrend;

  /// Leads to what [kind] means.
  final VoidCallback onExplain;

  /// The month that [month] is compared with.
  static Period before(Period month) =>
      Period.month(daysAfter(month.start, -1));

  @override
  State<MonthValues> createState() => _MonthValuesState();
}

class _MonthValuesState extends State<MonthValues> {
  DateTime? _picked;

  @override
  void didUpdateWidget(MonthValues old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind || !old.month.sameAs(widget.month)) {
      _picked = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final history = widget.history;
    final (kind, month) = (widget.kind, widget.month);
    final values = history?.allIn(kind, month) ?? const [];
    final highest = highestOf(values);
    final lowest = lowestOf(values);
    // A value can be gone after another read.
    final picked = values
        .where((measured) => measured.day == _picked)
        .firstOrNull;
    final lowestOver = history == null
        ? null
        : lowestOf(history.measured(kind, month.start, month.end));
    // Against a part of the month before it would not be its average.
    final change = widget.isBeforeKnown
        ? history?.change(kind, month, MonthValues.before(month))
        : null;
    String date(Measured? measured) =>
        measured == null ? '' : texts.shortDay(measured.day);
    String value(Measured? measured) =>
        measured == null ? '–' : texts.measure(kind, measured.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.betweenCards,
      children: [
        PeriodCard(
          title: texts.monthTitle(month.start),
          previousLabel: texts.previousMonth,
          nextLabel: texts.nextMonth,
          onPrevious: widget.onPrevious,
          onNext: widget.onNext,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // As the calendar of iOS does, the grid grows only a little with the text size.
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Column(
                  spacing: 4,
                  children: [
                    ExcludeSemantics(
                      child: Row(
                        children: [
                          for (final day in month.weeks.first)
                            Expanded(
                              child: Text(
                                texts.weekday(day),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall!.copyWith(
                                  fontSize: 12,
                                  height: 18 / 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    for (final week in month.weeks)
                      Row(
                        children: [
                          for (final day in week)
                            Expanded(
                              child: _day(
                                context,
                                day,
                                month.contains(day)
                                    ? history?.on(kind, day)
                                    : null,
                                lowest?.value,
                                highest?.value,
                                picked?.day,
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              if (values.isNotEmpty)
                Container(
                  margin: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                  padding: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: colors.border)),
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        picked == null
                            ? texts.averageIn(month.start)
                            : texts.shortDay(picked.day),
                        style: theme.textTheme.bodySmall,
                      ),
                      MeasureText(
                        kind,
                        picked == null
                            ? history?.average(kind, month)
                            : picked.value,
                        style: theme.textTheme.titleMedium!,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (values.isNotEmpty)
          SmallTiles([
            (
              label: texts.highest,
              value: value(highest),
              unit: null,
              note: date(highest),
            ),
            (
              label: texts.lowest,
              value: value(lowestOver),
              unit: null,
              note: date(lowestOver),
            ),
            (
              label: texts.changeLabel,
              value: change == null ? '–' : texts.change(kind, change),
              unit: null,
              note: texts.toMonthBefore,
            ),
          ]),
        _link(context, LineIcons.chart, texts.showTrend, widget.onTrend),
        _link(
          context,
          LineIcons.infoCircle,
          texts.whatItMeans,
          widget.onExplain,
        ),
      ],
    );
  }

  /// A row that leads to another screen.
  Widget _link(
    BuildContext context,
    LineIcons icon,
    String label,
    VoidCallback onTap,
  ) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return AppCard(
      radius: AppRadius.row,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        spacing: 12,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.sportTile),
            ),
            child: LineIcon(icon, size: 21, color: colors.primary),
          ),
          Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
          LineIcon(LineIcons.chevronRight, size: 20, color: colors.textMuted),
        ],
      ),
    );
  }

  Widget _day(
    BuildContext context,
    DateTime day,
    double? value,
    double? lowest,
    double? highest,
    DateTime? picked,
  ) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final isHere = widget.month.contains(day);
    final isPast = isHere && !day.isAfter(widget.today);
    final isToday = day == widget.today;
    final isPicked = day == picked;
    final kind = widget.kind;
    final onTap = value == null
        ? null
        : () => setState(() => _picked = isPicked ? null : day);
    final cell = Column(
      spacing: 3,
      children: [
        DayFill(
          key: isHere ? ValueKey(('value', day)) : null,
          fill: value == null ? null : fillOf(kind, value, lowest!, highest!),
          background: isPast ? colors.surface : null,
          color: colors.primary.withValues(
            alpha: picked == null || isPicked ? 1 : 0.4,
          ),
        ),
        Text(
          '${day.day}',
          style: theme.textTheme.bodySmall!.copyWith(
            fontSize: 12,
            height: 16 / 12,
            fontWeight: isToday ? FontWeight.w600 : null,
            color: isPast ? colors.text : colors.textMuted,
          ),
        ),
      ],
    );
    if (!isHere) return ExcludeSemantics(child: cell);
    return Semantics(
      container: true,
      button: onTap != null,
      selected: isPicked,
      label: texts.dayWithValue(
        day,
        value == null
            ? null
            : '${texts.kindName(kind)} ${texts.measureWithUnit(kind, value)}',
        isToday: isToday,
      ),
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          alignment: Alignment.topCenter,
          clipBehavior: Clip.none,
          children: [
            // A ring with a gap around the picked day.
            if (isPicked)
              Positioned(
                top: -4,
                child: Container(
                  width: DayFill.size.width + 8,
                  height: DayFill.size.height + 8,
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.primary, width: 2),
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
              ),
            cell,
          ],
        ),
      ),
    );
  }
}
