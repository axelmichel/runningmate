import 'dart:math';

import 'package:flutter/material.dart';

import '../health/course.dart';
import '../profile/zones.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';

/// The curves of an activity above each other on one axis. A finger moves one line through all of
/// them, with the values there.
class CourseCard extends StatefulWidget {
  const CourseCard(this.course, {super.key, this.zones});

  final Course course;

  /// Colours the heart rate, which has one colour without them.
  final ZoneBounds? zones;

  @override
  State<CourseCard> createState() => _CourseCardState();
}

class _CourseCardState extends State<CourseCard> {
  /// Where the line is on the axis, from 0 to 1.
  double _position = 0.5;

  /// How far VoiceOver moves the line with one swipe.
  static const _step = 0.05;

  void _move(double position) =>
      setState(() => _position = position.clamp(0, 1));

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final muted = theme.textTheme.bodySmall!.copyWith(fontSize: 14);
    final strong = muted.copyWith(
      color: colors.text,
      fontWeight: FontWeight.w600,
    );
    final time = texts.afterTime(course.timeAt(_position));
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Semantics(
                header: true,
                child: Text(texts.course, style: theme.textTheme.titleMedium),
              ),
              // VoiceOver reads it with the axis.
              ExcludeSemantics(
                child: Text.rich(switch (course.meters) {
                  final meters? => TextSpan(
                    text:
                        'km ${texts.coursePlace(meters * _position, meters)} ',
                    style: strong,
                    children: [TextSpan(text: time, style: muted)],
                  ),
                  null => TextSpan(text: time, style: strong),
                }),
              ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) {
              final width = box.maxWidth;
              final ticks = axisTicks(
                course,
                most: width ~/ MediaQuery.textScalerOf(context).scale(60),
              );
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                // VoiceOver moves the line with the axis.
                excludeFromSemantics: true,
                onTapUp: (touch) => _move(touch.localPosition.dx / width),
                // Not the vertical ones, which scroll.
                onHorizontalDragUpdate: (touch) =>
                    _move(touch.localPosition.dx / width),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    for (final curves in _blocks(course))
                      _Block(
                        course: course,
                        curves: curves,
                        zones: widget.zones,
                        position: _position,
                        ticks: ticks,
                      ),
                    Semantics(
                      container: true,
                      slider: true,
                      label: texts.placeOnCourse,
                      value: texts.courseAt(course, _position),
                      increasedValue: texts.courseAt(
                        course,
                        min(1, _position + _step),
                      ),
                      decreasedValue: texts.courseAt(
                        course,
                        max(0, _position - _step),
                      ),
                      onIncrease: () => _move(_position + _step),
                      onDecrease: () => _move(_position - _step),
                      child: ExcludeSemantics(
                        child: _Axis(
                          course: course,
                          ticks: ticks,
                          position: _position,
                          width: width,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Pace and GAP share a chart, the pace behind.
List<List<CourseCurve>> _blocks(Course course) => [
  for (final curves in const [
    [CourseCurve.elevation],
    [CourseCurve.heartRate],
    [CourseCurve.pace, CourseCurve.gap],
    [CourseCurve.speed],
  ])
    if ([
          for (final curve in curves)
            if (course.curves.containsKey(curve)) curve,
        ]
        case final shown when shown.isNotEmpty)
      shown,
];

/// The kilometres, or minutes, marked on the axis after its start: round ones, at most [most].
List<double> axisTicks(Course course, {required int most}) {
  final meters = course.meters;
  final length = meters != null
      ? meters / 1000
      : course.timeAt(1).inSeconds / 60;
  final steps = meters != null
      ? [
          for (final power in [0.01, 0.1, 1.0, 10.0, 100.0, 1000.0])
            for (final step in [1, 2, 5]) step * power,
        ]
      : [
          1.0,
          2.0,
          5.0,
          10.0,
          15.0,
          30.0,
          for (var hours = 60.0; hours < 1e5; hours *= 2) hours,
        ];
  final step = steps.firstWhere(
    (step) => length / step < max(1, most) + 1,
    orElse: () => steps.last,
  );
  return [for (var i = 1; i * step <= length; i++) i * step];
}

/// Where [tick] of [axisTicks] is, from 0 to 1.
double _placeOf(Course course, double tick) => switch (course.meters) {
  final meters? => tick * 1000 / meters,
  null => tick * 60 / course.timeAt(1).inSeconds,
};

/// The least a chart spans from bottom to top, so that small changes look small.
double leastSpan(CourseCurve curve) => switch (curve) {
  CourseCurve.elevation || CourseCurve.heartRate => 20,
  CourseCurve.pace || CourseCurve.gap => 1,
  CourseCurve.speed => 5,
};

/// One chart with its name, range and values.
class _Block extends StatelessWidget {
  const _Block({
    required this.course,
    required this.curves,
    required this.zones,
    required this.position,
    required this.ticks,
  });

  final Course course;

  /// Drawn over each other, the last one in front.
  final List<CourseCurve> curves;
  final ZoneBounds? zones;
  final double position;
  final List<double> ticks;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final small = theme.textTheme.bodySmall!.copyWith(fontSize: 12);
    final legend = theme.textTheme.bodySmall!.copyWith(height: 18 / 13);
    final both = curves.length > 1;
    final first = curves.first;
    final isElevation = first == CourseCurve.elevation;
    final ranges = [for (final curve in curves) course.ranges[curve]!];
    final lowest = ranges.map((range) => range.lowest).reduce(min);
    final highest = ranges.map((range) => range.highest).reduce(max);
    // Half of what is missing goes below the curves, half above.
    final added = max(0, leastSpan(first) - (highest - lowest)) / 2;
    Color colorOf(CourseCurve curve) => switch (curve) {
      CourseCurve.elevation => colors.elevation,
      CourseCurve.heartRate => colors.heartRate,
      CourseCurve.pace when both => colors.paceBehind,
      CourseCurve.pace ||
      CourseCurve.gap ||
      CourseCurve.speed => colors.primary,
    };
    String valueOf(CourseCurve curve) =>
        texts.curveValue(curve, course.valueAt(curve, position));
    return Semantics(
      container: true,
      image: true,
      label: [for (final curve in curves) texts.curveSummary(course, curve)]
          .join('; '),
      // The values at the line are read with the axis.
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 6,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text.rich(
                  TextSpan(
                    text:
                        '${both ? texts.paceAndGap : texts.curveName(first)} ',
                    children: [
                      TextSpan(
                        text: switch (first) {
                          CourseCurve.elevation ||
                          CourseCurve.heartRate => texts.curveRange(
                            first,
                            ranges.first.lowest,
                            ranges.first.highest,
                          ),
                          _ => texts.fasterAtTop,
                        },
                        style: small,
                      ),
                    ],
                  ),
                  style: theme.textTheme.titleSmall!.copyWith(
                    fontSize: 14,
                    height: 19 / 14,
                  ),
                ),
                if (!both)
                  Text.rich(
                    TextSpan(
                      text: valueOf(first),
                      children: [
                        TextSpan(
                          text: ' ${texts.curveUnit(first)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    style: theme.textTheme.titleSmall!.copyWith(
                      fontSize: 15,
                      height: 20 / 15,
                    ),
                  ),
              ],
            ),
            if (both)
              Wrap(
                spacing: 18,
                children: [
                  for (final curve in curves)
                    Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Container(
                              width: 14,
                              height: 3,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: colorOf(curve),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          TextSpan(text: '${texts.curveName(curve)} '),
                          TextSpan(
                            text: valueOf(curve),
                            style: TextStyle(
                              color: colors.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          TextSpan(text: ' ${texts.curveUnit(curve)}'),
                        ],
                      ),
                      style: legend,
                    ),
                ],
              ),
            SizedBox(
              height: isElevation ? 72 : 84,
              child: CustomPaint(
                painter: CoursePainter(
                  lines: [
                    for (final curve in curves)
                      (points: course.curves[curve]!, color: colorOf(curve)),
                  ],
                  bands: [
                    if (zones case final zones?
                        when first == CourseCurve.heartRate)
                      for (final (index, bound) in zones.upper.indexed)
                        (
                          // Up to there, as a heart rate is counted.
                          upTo: index == zones.upper.length - 1
                              ? double.infinity
                              : bound.toDouble(),
                          color: colors.routeGradient[index],
                        ),
                  ],
                  lowest: lowest - added,
                  highest: highest + added,
                  // A pace is faster the less it is.
                  lowestAtTop: first == CourseCurve.pace,
                  filled: isElevation,
                  ticks: [for (final tick in ticks) _placeOf(course, tick)],
                  position: position,
                  grid: colors.border,
                  cursor: colors.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One or two curves with the grid and the line at the position of the finger.
class CoursePainter extends CustomPainter {
  const CoursePainter({
    required this.lines,
    this.bands = const [],
    required this.lowest,
    required this.highest,
    required this.lowestAtTop,
    required this.filled,
    required this.ticks,
    this.position,
    required this.grid,
    required this.cursor,
  });

  /// The last one is in front, and a little wider.
  final List<({List<CoursePoint> points, Color color})> lines;

  /// The colours of the lines by their value, from low to high, instead of their own.
  final List<({double upTo, Color color})> bands;

  /// The values at the edges of the chart, never the same.
  final double lowest;
  final double highest;
  final bool lowestAtTop;

  /// Whether the area below the curve is tinted.
  final bool filled;

  /// Where the grid is, from 0 to 1.
  final List<double> ticks;

  /// Where the finger is; null without a line there.
  final double? position;
  final Color grid;
  final Color cursor;

  /// Between the curves and the edges of the chart.
  static const _margin = 4.0;

  /// How high [value] is in a box of [size].
  double _heightOf(double value, Size size) {
    final height = (value - lowest) / (highest - lowest);
    return _margin +
        (lowestAtTop ? height : 1 - height) * (size.height - 2 * _margin);
  }

  /// The [bands] from top to bottom, with a sharp edge between two of them.
  Shader _banded(Size size) {
    final stops = <double>[];
    final colors = <Color>[];
    var bottom = 1.0;
    for (final (:upTo, :color) in bands) {
      final top = upTo.isFinite
          ? (_heightOf(upTo, size) / size.height).clamp(0.0, bottom)
          : 0.0;
      stops.addAll([bottom, top]);
      colors.addAll([color, color]);
      bottom = top;
    }
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors.reversed.toList(),
      stops: stops.reversed.toList(),
    ).createShader(Offset.zero & size);
  }

  /// The unbroken parts of a curve in a box of [size].
  List<List<Offset>> _parts(List<CoursePoint> points, Size size) {
    final parts = <List<Offset>>[[]];
    for (final (:at, :value) in points) {
      if (value == null) {
        parts.add([]);
        continue;
      }
      parts.last.add(Offset(at * size.width, _heightOf(value, size)));
    }
    return [
      for (final part in parts)
        if (part.isNotEmpty) part,
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = grid;
    for (final tick in ticks) {
      final x = tick * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      gridPaint,
    );
    for (final (i, (:points, :color)) in lines.indexed) {
      final stroke = Paint()
        ..color = color
        ..strokeWidth = filled || i < lines.length - 1 ? 2 : 2.5
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final dot = Paint()..color = color;
      if (bands.isNotEmpty) {
        stroke.shader = dot.shader = _banded(size);
      }
      for (final part in _parts(points, size)) {
        // A single value has no line.
        if (part.length == 1) {
          canvas.drawCircle(part.single, 2, dot);
          continue;
        }
        if (filled) {
          canvas.drawPath(
            Path()..addPolygon([
              Offset(part.first.dx, size.height),
              ...part,
              Offset(part.last.dx, size.height),
            ], true),
            Paint()..color = color.withValues(alpha: 0.16),
          );
        }
        canvas.drawPath(Path()..addPolygon(part, false), stroke);
      }
    }
    final position = this.position;
    if (position == null) return;
    final x = position * size.width;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = cursor
        ..strokeWidth = 1.5,
    );
  }

  /// The lists are made anew with every build, which only happens when something changed.
  @override
  bool shouldRepaint(CoursePainter old) => true;
}

/// The marks below the charts, and the handle of the line.
class _Axis extends StatelessWidget {
  const _Axis({
    required this.course,
    required this.ticks,
    required this.position,
    required this.width,
  });

  final Course course;
  final List<double> ticks;
  final double position;
  final double width;

  static const _handle = 22.0;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final style = theme.textTheme.bodySmall!.copyWith(
      fontSize: 12,
      height: 16 / 12,
    );
    final line = MediaQuery.textScalerOf(context).scale(16);
    // As many decimals as the marks need: 0.05, 0.1 or 2.
    final step = ticks.firstOrNull ?? 1;
    final decimals = step >= 1
        ? 0
        : step >= 0.1
        ? 1
        : 2;
    final unit = course.meters == null ? 'min' : 'km';
    return SizedBox(
      height: line + 14,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text('0 $unit', style: style),
          for (final tick in ticks)
            Positioned(
              left: _placeOf(course, tick) * width,
              top: 0,
              child: FractionalTranslation(
                translation: const Offset(-0.5, 0),
                child: Text(
                  texts.number(tick, decimals: decimals),
                  style: style,
                ),
              ),
            ),
          Positioned(
            left: position * width - _handle / 2,
            top: -13,
            child: Container(
              width: _handle,
              height: _handle,
              padding: const EdgeInsets.all(1),
              decoration: BoxDecoration(
                color: colors.border,
                shape: BoxShape.circle,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.text,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.card, width: 3.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
