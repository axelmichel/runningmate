import 'dart:math';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../texts.dart';

/// The heart rate of a workout from its start to its end.
class HeartRateChart extends StatelessWidget {
  const HeartRateChart(this.workout, {super.key});

  final Workout workout;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final beats = [for (final point in workout.heartRate) point.bpm];
    final lowest = beats.reduce(min);
    final highest = beats.reduce(max);
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(texts.bpm(highest), style: style),
        SizedBox(
          height: 180,
          child: CustomPaint(
            painter: HeartRatePainter(
              points: heartRateCurve(workout),
              line: Theme.of(context).colorScheme.primary,
              grid: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        Text(texts.bpm(lowest), style: style),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(texts.clock(Duration.zero), style: style),
            Text(
              texts.clock(workout.end.difference(workout.start)),
              style: style,
            ),
          ],
        ),
      ],
    );
  }
}

/// The points of the curve in a box of size 1: x from start to end of the workout, y from the
/// highest heart rate (0) to the lowest (1). An even heart rate runs through the middle.
List<Offset> heartRateCurve(Workout workout) {
  final beats = [for (final point in workout.heartRate) point.bpm];
  final lowest = beats.reduce(min);
  final range = beats.reduce(max) - lowest;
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
