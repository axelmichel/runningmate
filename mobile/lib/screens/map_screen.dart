import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../health/course.dart';
import '../health/model.dart';
import '../health/values.dart';
import '../map/map_controller.dart';
import '../map/route_colors.dart';
import '../segments/segment.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/segmented_switch.dart';
import 'course_card.dart';
import 'map_view.dart';
import 'settings_parts.dart';

/// The route of an activity on the map, coloured by pace, heart rate or elevation. The first time it
/// asks whether the map may be loaded.
class MapScreen extends StatefulWidget {
  const MapScreen(
    this.activity,
    this.course, {
    super.key,
    required this.map,
    this.passes = const [],
  });

  /// With its route and heart rate; the route has at least one point.
  final Workout activity;

  /// Its curves; null without any.
  final Course? course;
  final MapController map;

  /// Its passes over segments.
  final List<Passed> passes;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  /// What there is of it decides about the switch and all below it.
  late final List<CourseCurve> _values = routeValues(widget.course);
  late final Map<CourseCurve, RouteScale> _scales = {
    for (final curve in _values) curve: RouteScale(widget.course!, curve),
  };
  late CourseCurve? _shown = _values.firstOrNull;

  /// The round corners of the sheet lie on the map.
  static const _corner = 26.0;

  @override
  void initState() {
    super.initState();
    unawaited(_askOnce());
  }

  /// Nothing is loaded before the user has answered. Without an answer it asks again the next time.
  Future<void> _askOnce() async {
    try {
      await widget.map.open();
    } on Exception {
      // Without what is stored, nothing is loaded.
      return;
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || widget.map.loads != null) return;
    final loads = await showDialog<bool>(
      context: context,
      builder: (context) {
        final texts = Texts.of(context);
        return AlertDialog(
          backgroundColor: Theme.of(context).extension<AppColors>()!.card,
          scrollable: true,
          title: Text(texts.loadMapTitle),
          content: Text(texts.loadMapQuestion),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(texts.loadMapNo),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(texts.loadMapYes),
            ),
          ],
        );
      },
    );
    if (loads == null || !mounted) return;
    await saying(context, widget.map.setLoads(loads));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final safe = MediaQuery.viewPaddingOf(context);
    final header = safe.top + 9;
    return Scaffold(
      backgroundColor: colors.mapGround,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: Theme.of(context).brightness == Brightness.light
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: LayoutBuilder(
          builder: (context, box) => Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          bottom: -_corner,
                          child: MapView(
                            widget.activity.route,
                            map: widget.map,
                            passes: widget.passes,
                            scale: _scales[_shown],
                            covered: EdgeInsets.fromLTRB(
                              safe.left,
                              header + AppSpacing.tapTarget,
                              safe.right,
                              _corner,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    // Large text scrolls instead of covering the map.
                    constraints: BoxConstraints(maxHeight: box.maxHeight * 0.6),
                    child: _sheet(context, colors, safe),
                  ),
                ],
              ),
              Positioned(
                left: safe.left + AppSpacing.page,
                right: safe.right + AppSpacing.page,
                top: header,
                child: Row(
                  spacing: 10,
                  children: [
                    const AppBackButton(),
                    Flexible(child: _Title(widget.activity)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sheet(BuildContext context, AppColors colors, EdgeInsets safe) {
    final texts = Texts.of(context);
    final shown = _shown;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.border),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(_corner),
        ),
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          safe.left + AppSpacing.page,
          18,
          safe.right + AppSpacing.page,
          max(16, safe.bottom),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            if (shown != null) ...[
              SegmentedSwitch(
                segments: [
                  for (final curve in _values) (curve, texts.routeValue(curve)),
                ],
                selected: shown,
                onChanged: (curve) => setState(() => _shown = curve),
              ),
              _Scale(_scales[shown]!),
              _curve(texts, colors, widget.course!, shown),
            ],
            _Values(widget.activity, shown),
          ],
        ),
      ),
    );
  }

  Widget _curve(
    Texts texts,
    AppColors colors,
    Course course,
    CourseCurve curve,
  ) {
    final (:lowest, :highest) = course.ranges[curve]!;
    final added = max(0, leastSpan(curve) - (highest - lowest)) / 2;
    return Semantics(
      image: true,
      label: texts.curveSummary(course, curve),
      child: SizedBox(
        height: 72,
        child: CustomPaint(
          painter: CoursePainter(
            lines: [(points: course.curves[curve]!, color: colors.primary)],
            lowest: lowest - added,
            highest: highest + added,
            lowestAtTop: curve == CourseCurve.pace,
            filled: false,
            ticks: const [],
            grid: colors.border,
            cursor: colors.text,
          ),
        ),
      ),
    );
  }
}

/// What the activity is called and when it began.
class _Title extends StatelessWidget {
  const _Title(this.activity);

  final Workout activity;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Container(
      height: AppSpacing.tapTarget,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text(
                texts.shortTitleOf(activity),
                style: theme.textTheme.titleSmall!.copyWith(fontSize: 15),
              ),
            ),
            Text(
              texts.shortDayAndTime(activity.start),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// The colours of the route and the values at both ends.
class _Scale extends StatelessWidget {
  const _Scale(this.scale);

  final RouteScale scale;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final (low, high) = Texts.of(context)
        .routeScale(scale.curve, scale.low, scale.high);
    final style = theme.textTheme.bodySmall!.copyWith(height: 17 / 13);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 7,
      children: [
        Container(
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            // Each colour as wide as the others, with sharp edges between them.
            gradient: LinearGradient(
              colors: [
                for (var step = 0; step < colorSteps; step++) ...[
                  stepColor(colors.routeGradient, step),
                  stepColor(colors.routeGradient, step),
                ],
              ],
              stops: [
                for (var step = 0; step < colorSteps; step++) ...[
                  step / colorSteps,
                  (step + 1) / colorSteps,
                ],
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          spacing: 8,
          children: [
            Flexible(child: Text(low, style: style)),
            Flexible(
              child: Text(high, style: style, textAlign: TextAlign.end),
            ),
          ],
        ),
      ],
    );
  }
}

/// Distance, duration and the average of what the route is coloured by, or its climb; what is
/// missing is left out.
class _Values extends StatelessWidget {
  const _Values(this.activity, this.curve);

  final Workout activity;
  final CourseCurve? curve;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final last = switch (curve) {
      CourseCurve.pace || CourseCurve.gap => (
        texts.average,
        switch (averagePace(activity)) {
          final pace? => texts.clock(pace),
          null => null,
        },
        '/km',
      ),
      CourseCurve.speed => (
        texts.average,
        switch (averageSpeed(activity)) {
          final speed? => texts.number(speed, decimals: 1),
          null => null,
        },
        'km/h',
      ),
      CourseCurve.heartRate => (
        texts.average,
        switch (heartRateRange(activity.heartRate)) {
          final range? => texts.number(range.average),
          null => null,
        },
        texts.bpmUnit,
      ),
      CourseCurve.elevation => (
        texts.climb,
        switch (elevationGain(activity.route)) {
          final gain? => texts.number(gain),
          null => null,
        },
        'm',
      ),
      null => ('', null, ''),
    };
    final values = [
      if (activity.distanceMeters case final distance?)
        (texts.distance, texts.inKilometers(distance), 'km'),
      (texts.duration, texts.clock(activity.duration), ''),
      if (last case (final label, final value?, final unit))
        (label, value, unit),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.betweenRows,
      children: [
        for (final (label, value, unit) in values)
          Expanded(child: _value(context, label, value, unit)),
        // The columns stay where they are.
        for (var i = values.length; i < 3; i++) const Spacer(),
      ],
    );
  }

  Widget _value(BuildContext context, String label, String value, String unit) {
    final theme = Theme.of(context).textTheme;
    return MergeSemantics(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.topLeft,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Text(label, style: theme.bodySmall),
            Text.rich(
              TextSpan(
                text: value,
                children: [
                  if (unit.isNotEmpty)
                    TextSpan(
                      text: ' $unit',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
              style: theme.titleMedium!.copyWith(fontSize: 20),
            ),
          ],
        ),
      ),
    );
  }
}
