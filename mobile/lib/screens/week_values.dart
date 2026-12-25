import 'dart:math';

import 'package:flutter/material.dart';

import '../health/daily.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/legend.dart';
import 'measure_text.dart';
import 'period_card.dart';

/// Of the highest bar; the others are relative to it.
const _highestBar = 120.0;

/// Of a day without steps.
const _noSteps = 4.0;

/// The height of the bar for [steps], when [top] steps are the highest one.
double stepsBar(num steps, num top) =>
    top <= 0 ? 6 : 6 + steps / top * (_highestBar - 6);

/// The steps of each day of a week, split into everyday and training, with the usual ones.
class WeekSteps extends StatelessWidget {
  const WeekSteps({
    super.key,
    required this.week,
    required this.history,
    required this.training,
    required this.today,
    required this.onPrevious,
    required this.onNext,
  });

  final Period week;

  /// Null while the values of [week] are not read.
  final DailyHistory? history;

  /// The steps during activities per day; none for a day they are not known of.
  final Map<DateTime, int> training;
  final DateTime today;
  final VoidCallback onPrevious;

  /// Null if there is no week to turn to.
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final history = this.history;
    final steps = {for (final day in week.days) day: ?history?.stepsOn(day)};
    final usual = history?.usualSteps(week.start);
    final top = [0, ?usual, ...steps.values].reduce(max);
    final average = history?.average(HealthKind.steps, week);
    return PeriodCard(
      title: texts.weekRange(week.start, week.lastDay, today),
      previousLabel: texts.previousWeek,
      nextLabel: texts.nextWeek,
      onPrevious: onPrevious,
      onNext: onNext,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Seven days do not get any wider, so their text grows only a little.
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Builder(
              builder: (context) {
                final label = MediaQuery.textScalerOf(context).scale(16);
                final height = _highestBar + 6 + label;
                return Stack(
                  children: [
                    if (usual != null)
                      Positioned(
                        key: const ValueKey('usual'),
                        left: 0,
                        right: 0,
                        top: height - stepsBar(usual, top) - 0.75,
                        height: 1.5,
                        child: CustomPaint(
                          painter: DashedLine(colors.textMuted),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        for (final day in week.days)
                          Expanded(
                            child: _day(context, day, steps[day], top, height),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
          if (steps.isNotEmpty) ...[
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Legend([
                LegendEntry(texts.everyday, colors.primary),
                LegendEntry(texts.training, colors.running),
                if (usual != null)
                  LegendEntry(
                    texts.usualAbout(texts.rounded(usual, to: 100)),
                    colors.textMuted,
                    dashed: true,
                  ),
              ]),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(6, 12, 6, 0),
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.border)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  // Not on a Monday that is not over.
                  if (average != null)
                    _total(theme, texts.number(average), texts.stepsOnAverage),
                  _total(
                    theme,
                    texts.number(
                      steps.values.fold<int>(0, (sum, steps) => sum + steps),
                    ),
                    texts.inTotal,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _total(ThemeData theme, String value, String name) => Text.rich(
    TextSpan(
      text: value,
      style: theme.textTheme.titleSmall!.copyWith(fontSize: 15),
      children: [TextSpan(text: ' $name', style: theme.textTheme.bodySmall)],
    ),
  );

  Widget _day(
    BuildContext context,
    DateTime day,
    int? total,
    num top,
    double height,
  ) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final isToday = day == today;
    final training = this.training[day];
    final split = total == null ? null : DaySteps(total, training ?? 0);
    final small = theme.textTheme.bodySmall!.copyWith(
      fontSize: 12,
      height: 16 / 12,
    );
    return Semantics(
      container: true,
      label: texts.dayWithValue(
        day,
        split == null
            ? null
            : texts.stepsSpoken(split, isSplit: training != null),
        isToday: isToday,
      ),
      excludeSemantics: true,
      child: Column(
        spacing: 6,
        children: [
          SizedBox(
            height: height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              spacing: 5,
              children: [
                if (total != null)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      // Interrupts the line of the usual steps.
                      color: colors.card,
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Text(
                        texts.thousands(total),
                        style: small.copyWith(
                          color: colors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                Container(
                  key: ValueKey(('steps', day)),
                  width: 30,
                  height: total == null ? _noSteps : stepsBar(total, top),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    // Not called everyday before it is known.
                    color: total == null
                        ? colors.border
                        : training == null
                        ? colors.usualSteps
                        : colors.primary,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.topCenter,
                  child: split == null
                      ? null
                      : FractionallySizedBox(
                          heightFactor: split.training / split.total,
                          child: Container(color: colors.running),
                        ),
                ),
              ],
            ),
          ),
          Text(texts.weekday(day), style: small),
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: isToday
                  ? Border.all(color: colors.primary, width: 2)
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${day.day}',
                style: theme.textTheme.bodyMedium!.copyWith(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The average of each measured value in a week, its days, and the difference to the week before.
/// A kind without a value in the week is left out.
class WeekMeasures extends StatelessWidget {
  const WeekMeasures({
    super.key,
    required this.week,
    required this.history,
    required this.onKind,
  });

  final Period week;
  final DailyHistory history;
  final ValueChanged<HealthKind> onKind;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final before = Period.week(daysAfter(week.start, -1));
    final rows = [
      for (final kind in measuredKinds)
        if (history.average(kind, week) case final average?) (kind, average),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.betweenRows,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(texts.measures, style: text.titleMedium),
            ),
            Text(texts.againstLastWeek, style: text.bodySmall),
          ],
        ),
        for (final (kind, average) in rows)
          AppCard(
            key: ValueKey(kind),
            radius: AppRadius.row,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            onTap: () => onKind(kind),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 1,
                    children: [
                      Text(
                        texts.kindName(kind),
                        style: text.bodySmall!.copyWith(height: 18 / 13),
                      ),
                      MeasureText(
                        kind,
                        average,
                        style: text.titleMedium!.copyWith(
                          fontSize: 18,
                          height: 23 / 18,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 126,
                  height: 40,
                  child: CustomPaint(
                    painter: WeekLinePainter(
                      colors: colors,
                      values: [
                        for (final day in week.days) history.on(kind, day),
                      ],
                      usual: history.usual(kind, week.start),
                    ),
                  ),
                ),
                SizedBox(
                  width: 62,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      switch (history.change(kind, week, before)) {
                        final change? => texts.change(kind, change),
                        null => '',
                      },
                      style: text.bodyMedium!.copyWith(
                        fontSize: 14,
                        height: 19 / 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The values of the days of a week over the usual range.
class WeekLinePainter extends CustomPainter {
  const WeekLinePainter({
    required this.colors,
    required this.values,
    required this.usual,
  });

  final AppColors colors;

  /// Null on days without one; at least one day has one.
  final List<double?> values;
  final ValueRange? usual;

  @override
  void paint(Canvas canvas, Size size) {
    final known = [...values.nonNulls, ?usual?.low, ?usual?.high];
    final lowest = known.reduce(min);
    final highest = known.reduce(max);
    final beside = highest > lowest ? (highest - lowest) * 0.2 : 1.0;
    double y(double value) =>
        size.height *
        (1 - (value - lowest + beside) / (highest - lowest + 2 * beside));
    if (usual case (:final low, :final high)) {
      canvas.drawRect(
        // Also seen if it is one single value.
        Rect.fromLTRB(0, y(high) - 0.5, size.width, y(low) + 0.5),
        Paint()..color = colors.usualRange.withValues(alpha: 0.65),
      );
    }
    final points = [
      for (final (index, value) in values.indexed)
        if (value != null)
          Offset(4 + index * (size.width - 8) / (values.length - 1), y(value)),
    ];
    canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = colors.primary
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2,
    );
    for (final point in points) {
      canvas.drawCircle(point, 3, Paint()..color = colors.primary);
    }
  }

  @override
  bool shouldRepaint(WeekLinePainter old) => true;
}
