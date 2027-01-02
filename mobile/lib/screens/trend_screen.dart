import 'dart:math';

import 'package:flutter/material.dart';

import '../health/daily.dart';
import '../health/health_controller.dart';
import '../health/model.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_card.dart';
import '../widgets/legend.dart';
import '../widgets/segmented_switch.dart';
import '../widgets/small_tiles.dart';
import 'first_read_card.dart';
import 'kind_chips.dart';
import 'measure_text.dart';

/// How one kind of daily value changed over the last months.
class TrendScreen extends StatefulWidget {
  const TrendScreen({super.key, required this.health, required this.kind});

  final HealthController health;

  /// The one to begin with.
  final HealthKind kind;

  @override
  State<TrendScreen> createState() => _TrendScreenState();
}

class _TrendScreenState extends State<TrendScreen> {
  static const _kinds = [
    HealthKind.restingHeartRate,
    HealthKind.hrv,
    HealthKind.sleep,
    HealthKind.steps,
    HealthKind.weight,
    HealthKind.vo2max,
  ];

  late HealthKind _kind = widget.kind;
  TrendSpan _span = TrendSpan.quarter;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    Widget inPage(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: child,
    );
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: colors.background,
        titleSpacing: AppSpacing.page,
        title: Row(
          spacing: 12,
          children: [
            const AppBackButton(),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  texts.trends,
                  style: theme.textTheme.titleLarge!.copyWith(
                    fontSize: 20,
                    height: 1.25,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: ListenableBuilder(
        listenable: widget.health,
        builder: (context, _) {
          final health = widget.health;
          final trend = Trend(health.history, _kind, _span, health.now());
          final firstRead = health.firstReadOfValues;
          final values = trend.measured;
          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            children: [
              KindChips(
                kinds: _kinds,
                selected: _kind,
                onChanged: (kind) => setState(() => _kind = kind),
              ),
              const SizedBox(height: AppSpacing.betweenCards),
              inPage(
                SegmentedSwitch(
                  segments: [
                    for (final span in TrendSpan.values)
                      (span, texts.span(span)),
                  ],
                  selected: _span,
                  onChanged: (span) => setState(() => _span = span),
                ),
              ),
              const SizedBox(height: AppSpacing.betweenCards),
              // Until then the trend lacks its beginning.
              if (firstRead != null && firstRead.from.isAfter(trend.days.first))
                Padding(
                  padding: const EdgeInsets.only(
                    bottom: AppSpacing.betweenCards,
                  ),
                  child: inPage(
                    FirstReadCard(
                      texts.firstReadOfValues(firstRead.from),
                      firstRead.share,
                    ),
                  ),
                ),
              if (values.isEmpty)
                inPage(
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 40,
                    ),
                    child: Text(
                      texts.noValuesHere,
                      style: theme.textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else ...[
                inPage(
                  TrendCard(
                    // Another trend begins at its end again.
                    key: ValueKey((_kind, _span)),
                    trend,
                    kilometers: health.kilometersOf(trend.days),
                  ),
                ),
                const SizedBox(height: AppSpacing.betweenCards),
                inPage(
                  SmallTiles([
                    for (final (label, value) in [
                      (texts.average, averageOf(values)!),
                      (texts.lowest, lowestOf(values)!.value),
                      (texts.highest, highestOf(values)!.value),
                    ])
                      (
                        label: label,
                        value: texts.measure(_kind, value),
                        unit: null,
                        note: null,
                      ),
                  ]),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// The curve of a [Trend] above the kilometres per week. A finger moves one line through both and
/// shows the value there.
class TrendCard extends StatefulWidget {
  const TrendCard(this.trend, {super.key, required this.kilometers});

  /// With at least one value.
  final Trend trend;

  /// Null if they are not known.
  final List<({int from, int to, double kilometers})>? kilometers;

  @override
  State<TrendCard> createState() => _TrendCardState();
}

class _TrendCardState extends State<TrendCard> {
  /// How many days before the last one the line is.
  int _back = 0;

  int get _last => widget.trend.days.length - 1;
  int get _index => _last - _back;

  /// How far VoiceOver moves the line with one swipe.
  int get _step => max(1, _last ~/ 20);

  void _moveTo(int index) =>
      setState(() => _back = _last - index.clamp(0, _last));

  String _spoken(Texts texts, int index) {
    final trend = widget.trend;
    final at = index.clamp(0, _last);
    final value = trend.line[at];
    return [
      texts.daysUpTo(
        Trend.averagedDays(trend.kind),
        trend.days[at],
        trend.days.last,
      ),
      if (value != null) texts.measureWithUnit(trend.kind, value),
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final trend = widget.trend;
    final kind = trend.kind;
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final averaged = Trend.averagedDays(kind);
    final muted = theme.textTheme.bodySmall!.copyWith(height: 18 / 13);
    final small = muted.copyWith(fontSize: 12, height: 16 / 12);
    final change = trend.change;
    final usual = trend.usual;
    // Nobody who only rides or swims needs a row of empty weeks.
    final kilometers =
        widget.kilometers?.any((week) => week.kilometers > 0) ?? false
        ? widget.kilometers!
        : null;
    final place = _index / _last;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 10,
            children: [
              // VoiceOver reads it with the axis.
              ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      texts.daysUpTo(
                        averaged,
                        trend.days[_index],
                        trend.days.last,
                      ),
                      style: muted,
                    ),
                    MeasureText(
                      kind,
                      trend.line[_index],
                      unitSize: 15,
                      style: theme.textTheme.headlineMedium!.copyWith(
                        fontSize: 30,
                        height: 36 / 30,
                        letterSpacing: -0.6,
                      ),
                    ),
                  ],
                ),
              ),
              if (change != null)
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(texts.changeLabel, style: muted),
                      Text(
                        texts.change(kind, change),
                        style: theme.textTheme.titleSmall!.copyWith(
                          height: 21 / 16,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) {
              void touch(Offset at) =>
                  _moveTo((at.dx / box.maxWidth * _last).round());
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                // VoiceOver moves the line with the axis.
                excludeFromSemantics: true,
                onTapUp: (tap) => touch(tap.localPosition),
                // Not the vertical ones, which scroll.
                onHorizontalDragUpdate: (drag) => touch(drag.localPosition),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [
                    Semantics(
                      container: true,
                      image: true,
                      label: texts.trendSummary(
                        kind,
                        lowestOf(trend.measured)!.value,
                        highestOf(trend.measured)!.value,
                      ),
                      child: SizedBox(
                        height: 170,
                        child: CustomPaint(
                          painter: TrendPainter(trend, _index, colors),
                        ),
                      ),
                    ),
                    if (kilometers != null) ...[
                      Text.rich(
                        TextSpan(
                          text: '${texts.onFoot} ',
                          children: [
                            TextSpan(
                              text: texts.kilometersPerWeek,
                              style: muted,
                            ),
                          ],
                        ),
                        style: muted.copyWith(
                          color: colors.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(
                        height: 46,
                        child: CustomPaint(
                          painter: WeeksPainter(
                            kilometers,
                            days: trend.days.length,
                            place: place,
                            colors: colors,
                          ),
                        ),
                      ),
                    ],
                    Semantics(
                      container: true,
                      slider: true,
                      label: texts.dayOfTrend,
                      value: _spoken(texts, _index),
                      increasedValue: _spoken(texts, _index + _step),
                      decreasedValue: _spoken(texts, _index - _step),
                      onIncrease: () => _moveTo(_index + _step),
                      onDecrease: () => _moveTo(_index - _step),
                      child: ExcludeSemantics(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            for (final day in [
                              trend.days.first,
                              trend.days[_last ~/ 2],
                              trend.days.last,
                            ])
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    texts.dayAndMonth(day),
                                    style: small,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          Legend([
            LegendEntry(texts.averageOver(averaged), colors.primary),
            LegendEntry(texts.singleDays, colors.singleDays),
            if (usual != null) LegendEntry(texts.usualRange, colors.usualRange),
          ]),
        ],
      ),
    );
  }
}

void _cursor(Canvas canvas, Size size, double x, AppColors colors) =>
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = colors.text
        ..strokeWidth = 1.5,
    );

class TrendPainter extends CustomPainter {
  const TrendPainter(this.trend, this.index, this.colors);

  final Trend trend;

  /// The day the cursor is on.
  final int index;
  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    // The line can begin with days before the first one shown.
    final values = [
      for (final (day: _, :value) in trend.measured) value,
      ...trend.line.nonNulls,
    ];
    final lowest = values.reduce(min);
    final highest = values.reduce(max);
    final beside = highest > lowest ? (highest - lowest) * 0.06 : 1.0;
    double x(int index) => index * size.width / (trend.days.length - 1);
    double y(double value) =>
        size.height -
        1 -
        (value - lowest + beside) /
            (highest - lowest + 2 * beside) *
            (size.height - 2);

    if (trend.usual case (:final low, :final high)) {
      canvas.drawRect(
        Rect.fromLTRB(0, y(high) - 0.5, size.width, y(low) + 0.5),
        Paint()..color = colors.usualRange.withValues(alpha: 0.6),
      );
    }
    for (final height in [1.0, size.height / 2, size.height - 1]) {
      canvas.drawLine(
        Offset(0, height),
        Offset(size.width, height),
        Paint()..color = colors.border,
      );
    }
    final single = {for (final (:day, :value) in trend.measured) day: value};
    final radius = trend.days.length > 100 ? 1.25 : 2.0;
    for (final (index, day) in trend.days.indexed) {
      if (single[day] case final value?) {
        canvas.drawCircle(
          Offset(x(index), y(value)),
          radius,
          Paint()..color = colors.singleDays,
        );
      }
    }
    // Where nothing was measured for so long the line breaks.
    final path = Path();
    var isDrawing = false;
    for (final (index, value) in trend.line.indexed) {
      if (value == null) {
        isDrawing = false;
      } else if (isDrawing) {
        path.lineTo(x(index), y(value));
      } else {
        path
          ..moveTo(x(index), y(value))
          ..relativeLineTo(0.01, 0);
        isDrawing = true;
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = colors.primary
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 2.5,
    );
    _cursor(canvas, size, x(index), colors);
    if (trend.line[index] case final value?) {
      final center = Offset(x(index), y(value));
      canvas
        ..drawCircle(center, 7.5, Paint()..color = colors.card)
        ..drawCircle(center, 4.5, Paint()..color = colors.primary);
    }
  }

  @override
  bool shouldRepaint(TrendPainter old) => true;
}

/// A bar per week, on the same days as the [TrendPainter] above.
class WeeksPainter extends CustomPainter {
  const WeeksPainter(
    this.weeks, {
    required this.days,
    required this.place,
    required this.colors,
  });

  final List<({int from, int to, double kilometers})> weeks;
  final int days;

  /// Of the cursor, from 0 to 1.
  final double place;
  final AppColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final most = weeks.map((week) => week.kilometers).reduce(max);
    final gap = days > 200 ? 0.5 : 1.0;
    final bottom = size.height - 1;
    for (final (:from, :to, :kilometers) in weeks) {
      canvas.drawRect(
        Rect.fromLTRB(
          from / days * size.width + gap,
          bottom - kilometers / most * (bottom - 2),
          to / days * size.width - gap,
          bottom,
        ),
        Paint()..color = colors.running,
      );
    }
    canvas.drawLine(
      Offset(0, bottom + 0.5),
      Offset(size.width, bottom + 0.5),
      Paint()..color = colors.border,
    );
    _cursor(canvas, size, place * size.width, colors);
  }

  @override
  bool shouldRepaint(WeeksPainter old) => true;
}
