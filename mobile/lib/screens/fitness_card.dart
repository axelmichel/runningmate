import 'dart:math';

import 'package:flutter/material.dart';

import '../health/fitness.dart';
import '../health/period.dart';
import '../profile/training.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import 'zones_card.dart';

/// Fitness, fatigue and form over the [historyDays] up to an activity.
class FitnessCard extends StatelessWidget {
  const FitnessCard(
    this.training,
    this.trend, {
    super.key,
    required this.today,
  });

  final Training training;

  /// That of [training], with at least one day.
  final List<FitnessDay> trend;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final last = trend.last;
    final start = training.activity.start;
    final end = trainingDay(start);
    final first = DateTime.utc(end.year, end.month, end.day - historyDays);
    double place(DateTime day) => day.difference(first).inDays / historyDays;
    final fatigue = colors.routeGradient.last;
    final sentence = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 20 / 14,
    );
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          CardTitle(
            texts.fitnessTrend,
            texts.trendDays(historyDays, dayOf(start), today),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              for (final (name, value, color, dashed) in [
                (
                  texts.fitness,
                  texts.number(last.fitness),
                  colors.primary,
                  false,
                ),
                (texts.fatigue, texts.number(last.fatigue), fatigue, true),
                (texts.form, texts.signed(last.form), colors.form, false),
              ])
                Expanded(
                  child: _Value(name, value, color: color, dashed: dashed),
                ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (final (label, height, painter) in [
                (
                  texts.fitnessChart(historyDays),
                  100.0,
                  FitnessPainter(
                    [
                      for (final day in trend)
                        (
                          at: place(day.day),
                          fitness: day.fitness,
                          fatigue: day.fatigue,
                        ),
                    ],
                    fitness: colors.primary,
                    fatigue: fatigue,
                    grid: colors.border,
                  ),
                ),
                (
                  texts.formChart(historyDays),
                  52.0,
                  FormPainter(
                    [
                      for (final day in trend)
                        (at: place(day.day), form: day.form),
                    ],
                    color: colors.form,
                    grid: colors.border,
                  ),
                ),
              ])
                Semantics(
                  container: true,
                  image: true,
                  label: label,
                  child: SizedBox(
                    height: height,
                    child: CustomPaint(painter: painter),
                  ),
                ),
              ExcludeSemantics(
                child: _Months([
                  for (var i = 1; i <= 3; i++)
                    if (DateTime.utc(first.year, first.month + i)
                        case final month when !month.isAfter(end))
                      (at: place(month), name: texts.shortMonth(month)),
                ]),
              ),
            ],
          ),
          if (FormZone.of(last) case final zone?) ...[
            Divider(height: 1, color: colors.border),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    child: Text(
                      texts.formZone(zone),
                      style: sentence.copyWith(
                        fontSize: 13,
                        height: 2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Text(texts.aboutFormZone(zone), style: sentence),
              ],
            ),
          ],
          if (!training.counts)
            Text(
              texts.notInTrend,
              style: theme.textTheme.bodySmall!.copyWith(height: 18 / 13),
            ),
        ],
      ),
    );
  }
}

/// A number of the last day, with the line it has in the chart.
class _Value extends StatelessWidget {
  const _Value(
    this.name,
    this.value, {
    required this.color,
    required this.dashed,
  });

  final String name;
  final String value;
  final Color color;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget fitted(Widget child) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: child,
    );
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          fitted(
            Row(
              spacing: 6,
              children: [
                CustomPaint(
                  size: const Size(16, 4),
                  painter: _Swatch(color, dashed: dashed),
                ),
                Text(name, style: text.bodySmall!.copyWith(height: 18 / 13)),
              ],
            ),
          ),
          fitted(
            Text(
              value,
              style: text.titleMedium!.copyWith(fontSize: 20, height: 25 / 20),
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends CustomPainter {
  const _Swatch(this.color, {required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final middle = size.height / 2;
    for (final (from, to)
        in dashed ? [(2.0, 5.0), (11.0, 14.0)] : [(2.0, 14.0)]) {
      canvas.drawLine(Offset(from, middle), Offset(to, middle), paint);
    }
  }

  @override
  bool shouldRepaint(_Swatch old) => old.color != color || old.dashed != dashed;
}

/// The names of months below the charts, where they begin.
class _Months extends StatelessWidget {
  const _Months(this.months);

  final List<({double at, String name})> months;

  /// About as wide as the longest name.
  static const _name = 26.0;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return SizedBox(
      height: scaler.scale(16),
      child: LayoutBuilder(
        builder: (context, box) => Stack(
          clipBehavior: Clip.none,
          children: [
            for (final (:at, :name) in months)
              Positioned(
                // The last one can begin where the chart ends.
                left: min(
                  at * box.maxWidth,
                  max(0, box.maxWidth - scaler.scale(_name)),
                ),
                child: Text(
                  name,
                  style: Theme.of(context).textTheme.bodySmall!
                      .copyWith(fontSize: 12, height: 16 / 12),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Fitness in front of the dashed fatigue, on one scale.
class FitnessPainter extends CustomPainter {
  const FitnessPainter(
    this.days, {
    required this.fitness,
    required this.fatigue,
    required this.grid,
  });

  /// Where each day is, from 0 to 1, with its values.
  final List<({double at, double fitness, double fatigue})> days;
  final Color fitness;
  final Color fatigue;
  final Color grid;

  static const _margin = 4.0;

  /// The least it spans, so that small changes look small.
  static const _leastSpan = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    for (final height in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(
        Offset(0, height),
        Offset(size.width, height),
        Paint()..color = grid,
      );
    }
    final values = [
      for (final day in days) ...[day.fitness, day.fatigue],
    ];
    final lowest = values.reduce(min);
    final highest = values.reduce(max);
    final added = max(0, _leastSpan - (highest - lowest)) / 2;
    Offset point(double at, double value) => Offset(
      at * size.width,
      _margin +
          (highest + added - value) /
              (highest - lowest + 2 * added) *
              (size.height - 2 * _margin),
    );
    void line(List<Offset> points, Color color, double width, bool dashed) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      // A single day has no line.
      if (points.length == 1) {
        canvas.drawCircle(points.single, 2, Paint()..color = color);
        return;
      }
      final path = Path()..addPolygon(points, false);
      if (!dashed) {
        canvas.drawPath(path, paint);
        return;
      }
      for (final metric in path.computeMetrics()) {
        for (var at = 0.0; at < metric.length; at += 8) {
          canvas.drawPath(metric.extractPath(at, at + 4), paint);
        }
      }
    }

    line(
      [for (final day in days) point(day.at, day.fatigue)],
      fatigue,
      2,
      true,
    );
    line(
      [for (final day in days) point(day.at, day.fitness)],
      fitness,
      2.5,
      false,
    );
  }

  /// Made anew with every build, which only happens when something changed.
  @override
  bool shouldRepaint(FitnessPainter old) => true;
}

/// The form of each day as a bar up or down from zero.
class FormPainter extends CustomPainter {
  const FormPainter(this.days, {required this.color, required this.grid});

  final List<({double at, double form})> days;
  final Color color;
  final Color grid;

  static const _margin = 2.0;

  /// As for the chart above.
  static const _leastSpan = 5.0;

  @override
  void paint(Canvas canvas, Size size) {
    final forms = [for (final day in days) day.form];
    final lowest = min(0.0, forms.reduce(min));
    final highest = max(0.0, forms.reduce(max));
    final added = max(0, _leastSpan - (highest - lowest)) / 2;
    double height(double form) =>
        _margin +
        (highest + added - form) /
            (highest - lowest + 2 * added) *
            (size.height - 2 * _margin);
    final zero = height(0);
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()..color = grid,
    );
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.5;
    for (final (:at, :form) in days) {
      final x = at * size.width;
      canvas.drawLine(Offset(x, zero), Offset(x, height(form)), paint);
    }
  }

  @override
  bool shouldRepaint(FormPainter old) => true;
}
