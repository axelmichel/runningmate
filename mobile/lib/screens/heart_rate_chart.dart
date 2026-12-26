import 'dart:math';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../health/values.dart';
import '../texts.dart';
import '../theme/colors.dart';

/// The heart rate of a workout from its start to its end, with its maximum and, if it was not the
/// workout's own source, who measured it. Needs at least one value.
class HeartRateChart extends StatelessWidget {
  const HeartRateChart(this.workout, {super.key});

  final Workout workout;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final small = theme.textTheme.bodySmall!;
    final range = heartRateRange(workout.heartRate)!;
    final length = workout.end.difference(workout.start);
    final source = workout.heartRateSource;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(texts.heartRate, style: theme.textTheme.titleMedium),
            ),
            Text(texts.maximum(range.highest), style: small),
          ],
        ),
        Semantics(
          container: true,
          image: true,
          label: texts.heartRateCurve(length, range.lowest, range.highest),
          child: SizedBox(
            height: 84,
            child: CustomPaint(
              painter: HeartRatePainter(
                points: heartRateCurve(workout),
                line: colors.heartRate,
                grid: colors.border,
              ),
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final time in [Duration.zero, length])
              Text(texts.clock(time), style: small.copyWith(fontSize: 12)),
          ],
        ),
        if (source != null) Text(texts.heartRateFrom(source), style: small),
      ],
    );
  }
}

/// The points of the curve in a box of size 1: x from start to end of the workout, y from the
/// highest heart rate (0) to the lowest (1). An even heart rate runs through the middle.
List<Offset> heartRateCurve(Workout workout) {
  final (:lowest, average: _, :highest) = heartRateRange(workout.heartRate)!;
  final range = highest - lowest;
  final length = max(1, workout.end.difference(workout.start).inMilliseconds);
  return [
    for (final point in workout.heartRate)
      Offset(
        (point.time.difference(workout.start).inMilliseconds / length).clamp(
          0,
          1,
        ),
        range == 0 ? 0.5 : 1 - (point.bpm - lowest) / range,
      ),
  ];
}

class HeartRatePainter extends CustomPainter {
  const HeartRatePainter({
    required this.points,
    required this.line,
    required this.grid,
  });

  final List<Offset> points;
  final Color line;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = grid;
    for (final y in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    final scaled = [
      for (final point in points) point.scale(size.width, size.height),
    ];
    final linePaint = Paint()
      ..color = line
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(Path()..addPolygon(scaled, false), linePaint);
    // A single measurement has no line.
    if (scaled.length == 1) {
      canvas.drawCircle(scaled.single, 3, Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(HeartRatePainter old) =>
      old.points != points || old.line != line || old.grid != grid;
}
