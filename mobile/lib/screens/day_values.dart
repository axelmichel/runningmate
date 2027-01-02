import 'dart:math';

import 'package:flutter/material.dart';

import '../health/daily.dart';
import '../health/model.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import 'measure_text.dart';

/// The measured values of a day, each as a point in its usual range. Without a value that day it is
/// the last one before, with its date; a kind without any is left out.
class DayMeasures extends StatelessWidget {
  const DayMeasures({
    super.key,
    required this.day,
    required this.history,
    required this.today,
    required this.onKind,
  });

  final DateTime day;
  final DailyHistory history;
  final DateTime today;
  final ValueChanged<HealthKind> onKind;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final rows = [
      for (final kind in measuredKinds)
        if (history.latest(kind, day) case final latest?)
          (kind, latest, history.usual(kind, day)),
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
              child: Text(texts.measures, style: theme.textTheme.titleMedium),
            ),
            if (rows.any((row) => row.$3 != null))
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Container(
                    width: 18,
                    height: 8,
                    decoration: BoxDecoration(
                      color: colors.usualRange,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      texts.yourUsualRange,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
          ],
        ),
        for (final (kind, latest, usual) in rows)
          _row(context, kind, latest, usual),
      ],
    );
  }

  Widget _row(
    BuildContext context,
    HealthKind kind,
    Measured latest,
    ValueRange? usual,
  ) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final note = latest.day != day
        ? texts.lastMeasured(latest.day, today)
        : usual == null
        ? null
        : texts.position(positionIn(usual, latest.value));
    return AppCard(
      key: ValueKey(kind),
      radius: AppRadius.row,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      onTap: () => onKind(kind),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: texts.kindName(kind),
                    children: [
                      if (note != null)
                        TextSpan(
                          text: ' $note',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                  style: theme.textTheme.titleSmall!.copyWith(
                    fontSize: 15,
                    height: 20 / 15,
                  ),
                ),
              ),
              MeasureText(
                kind,
                latest.value,
                style: theme.textTheme.titleMedium!.copyWith(
                  fontSize: 18,
                  height: 22 / 18,
                ),
              ),
            ],
          ),
          if (usual != null) RangeBar(usual, latest.value),
        ],
      ),
    );
  }
}

/// Where a usual range and a value lie on a bar, from 0 to 1. The bar reaches a little further than
/// the range, and as far as the value.
({double low, double high, double value}) placesOnBar(
  ValueRange usual,
  double value,
) {
  final width = usual.high - usual.low;
  final beside = width > 0 ? width * 0.75 : 1.0;
  final from = min(usual.low - beside, value);
  final to = max(usual.high + beside, value);
  double place(double value) => (value - from) / (to - from);
  return (
    low: place(usual.low),
    high: place(usual.high),
    value: place(value).clamp(0.03, 0.97),
  );
}

/// The note next to it says the same in words.
class RangeBar extends StatelessWidget {
  const RangeBar(this.usual, this.value, {super.key});

  final ValueRange usual;
  final double value;

  static const _height = 8.0;
  static const _point = 16.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final places = placesOnBar(usual, value);
    Widget bar(Color color) => DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(_height / 2),
      ),
    );
    return SizedBox(
      height: _height,
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          // The same value every day still has a range to see.
          final wide = max(_height, (places.high - places.low) * width);
          final middle = (places.low + places.high) / 2 * width;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(child: bar(colors.surface)),
              Positioned(
                left: middle - wide / 2,
                width: wide,
                top: 0,
                bottom: 0,
                child: bar(colors.usualRange),
              ),
              Positioned(
                left: places.value * width - _point / 2,
                top: (_height - _point) / 2,
                child: Container(
                  width: _point,
                  height: _point,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.primary,
                    border: Border.all(color: colors.card, width: 3),
                    boxShadow: [
                      BoxShadow(color: colors.border, spreadRadius: 1),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
