import 'dart:math';

import 'package:flutter/material.dart';

import '../health/daily.dart';
import '../health/model.dart';
import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/hour_labels.dart';
import '../widgets/legend.dart';
import '../widgets/sport_icon.dart';
import 'messages.dart';

/// Where [time] is on [day], from 0 to 1. A day with a clock change is an hour shorter or longer.
double placeOn(DateTime day, DateTime time) =>
    time.difference(day).inMilliseconds /
    daysAfter(day, 1).difference(day).inMilliseconds;

/// The steps of a day against what is usual, and when one slept, walked and trained.
class DayCourseCard extends StatelessWidget {
  const DayCourseCard({
    super.key,
    required this.day,
    required this.history,
    required this.activities,
    required this.today,
    required this.course,
    this.error,
  });

  final DateTime day;
  final DailyHistory history;

  /// All that can have a part on [day].
  final List<Workout> activities;
  final DateTime today;

  /// Null until it is read.
  final CourseOfDay? course;

  /// Why it could not be read.
  final Exception? error;

  /// The least steps in an hour that fill the height, so that few steps look like few.
  static const _leastTop = 1000.0;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final course = this.course;
    final total = history.stepsOn(day);
    // Up to when the steps are known, if the day was not over.
    final until = history.isOver(day) ? null : history.readAt;
    final usualHours = course?.usualHours;
    final everyday = course?.everyday;
    final training = course?.trainingSteps;
    final asleep = history.on(HealthKind.sleep, day);
    final sleep = course?.asleep ?? const <TimeRange>[];
    final parts = [
      for (final activity in activities)
        if (partOn(day, activity) case final part?) (activity, part),
    ]..sort((a, b) => a.$2.from.compareTo(b.$2.from));
    final hours = hourStarts(day);
    final usual = [
      if (usualHours != null)
        for (final hour in hours) usualHours[hour.hour],
    ];
    final top = [
      _leastTop,
      ...usual,
      for (final steps in everyday ?? const <int>[]) steps.toDouble(),
    ].reduce(max);
    final muted = theme.textTheme.bodySmall!.copyWith(height: 18 / 13);
    final sports = {
      for (final (activity, _) in parts)
        texts.sport(activity.sport): SportIcon.colorOf(activity.sport, colors),
    };
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          // With large text what is usual moves below.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 10,
            children: [
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(texts.steps, style: muted),
                    Text(
                      total == null ? '–' : texts.number(total),
                      style: theme.textTheme.headlineMedium!.copyWith(
                        fontSize: 32,
                        height: 38 / 32,
                        letterSpacing: -0.64,
                      ),
                    ),
                  ],
                ),
              ),
              if (usualHours != null)
                MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        texts.usualStepsLabel(until, isToday: day == today),
                        style: muted,
                      ),
                      Text(
                        texts.rounded(usualUntil(usualHours, until), to: 50),
                        style: theme.textTheme.titleSmall!.copyWith(
                          height: 21 / 16,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              Semantics(
                container: true,
                image: true,
                label: texts.courseOfDay(
                  total == null
                      ? null
                      : texts.stepsSpoken(
                          DaySteps(total, training ?? 0),
                          isSplit: training != null,
                        ),
                  asleep,
                  parts,
                ),
                child: SizedBox(
                  height: 112,
                  child: CustomPaint(
                    painter: DayCoursePainter(
                      colors: colors,
                      asleep: [
                        for (final (:from, :to) in sleep)
                          (placeOn(day, from), placeOn(day, to)),
                      ],
                      sleepLabel: asleep == null
                          ? null
                          : TextSpan(
                              text: texts.measure(HealthKind.sleep, asleep),
                              style: theme.textTheme.labelMedium!.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.onSleep,
                              ),
                            ),
                      usual: [for (final steps in usual) steps / top],
                      everyday: [
                        for (final steps in everyday ?? const <int>[])
                          steps / top,
                      ],
                      hours: hours.length,
                      training: [
                        for (final (activity, (:from, :to)) in parts)
                          (
                            placeOn(day, from),
                            placeOn(day, to),
                            SportIcon.colorOf(activity.sport, colors),
                          ),
                      ],
                      now: day == today && until != null
                          ? placeOn(day, until)
                          : null,
                    ),
                  ),
                ),
              ),
              HourLabels([
                for (final hour in const [0, 6, 12, 18])
                  (
                    placeOn(day, DateTime(day.year, day.month, day.day, hour)),
                    texts.hourOfDay(hour, atEnd: hour == 0),
                  ),
                (1, texts.hourOfDay(24, atEnd: false)),
              ]),
            ],
          ),
          Legend([
            if (sleep.isNotEmpty) LegendEntry(texts.sleep, colors.sleep),
            if (everyday != null) LegendEntry(texts.everyday, colors.primary),
            for (final MapEntry(key: sport, value: color) in sports.entries)
              LegendEntry(sport, color),
            if (usualHours != null) LegendEntry(texts.usual, colors.usualSteps),
          ]),
          if (error case final error?) ReadError(error),
        ],
      ),
    );
  }
}

/// All places and heights are shares of the width and of the highest bar.
class DayCoursePainter extends CustomPainter {
  const DayCoursePainter({
    required this.colors,
    required this.asleep,
    required this.sleepLabel,
    required this.usual,
    required this.everyday,
    required this.hours,
    required this.training,
    required this.now,
  });

  final AppColors colors;
  final List<(double, double)> asleep;

  /// The time asleep, written into the longest sleep if it fits.
  final TextSpan? sleepLabel;

  /// Per hour, one after the other; empty if they are not known.
  final List<double> usual;
  final List<double> everyday;

  /// How many the day has.
  final int hours;

  /// Only says when there was training, not how much.
  final List<(double, double, Color)> training;

  /// Only today.
  final double? now;

  static const _blockTop = 6.0;
  static const _highestBar = 96.0;

  /// Of 24 hours; a short activity stays visible.
  static const _narrowest = 0.4;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height - 1;
    final slot = size.width / hours;
    void block(double from, double to, Color color) => canvas.drawRect(
      Rect.fromLTRB(from * size.width, _blockTop, to * size.width, bottom),
      Paint()..color = color,
    );
    void bars(List<double> heights, double width, Color color) {
      final paint = Paint()..color = color;
      for (final (hour, height) in heights.indexed) {
        if (height <= 0) continue;
        canvas.drawRect(
          Rect.fromLTRB(
            (hour + 0.5) * slot - width / 2,
            bottom - height * _highestBar,
            (hour + 0.5) * slot + width / 2,
            bottom,
          ),
          paint,
        );
      }
    }

    for (final (from, to) in asleep) {
      block(from, to, colors.sleep);
    }
    bars(usual, slot * 10 / 13.5, colors.usualSteps);
    bars(everyday, slot * 6 / 13.5, colors.primary);
    for (final (from, to, color) in training) {
      final wide = max(to - from, _narrowest / hours);
      final start = min(from, 1 - wide);
      block(start, start + wide, color);
    }
    canvas.drawLine(
      Offset(0, bottom + 0.5),
      Offset(size.width, bottom + 0.5),
      Paint()..color = colors.border,
    );
    if (now case final now?) {
      canvas.save();
      canvas.translate(now * size.width - 0.75, 0);
      DashedLine(colors.text).paint(canvas, Size(1.5, bottom));
      canvas.restore();
    }
    _label(canvas, size);
  }

  void _label(Canvas canvas, Size size) {
    final label = sleepLabel;
    if (label == null || asleep.isEmpty) return;
    final (from, to) = asleep.reduce(
      (a, b) => b.$2 - b.$1 > a.$2 - a.$1 ? b : a,
    );
    final painter = TextPainter(text: label, textDirection: TextDirection.ltr)
      ..layout();
    if (painter.width + 20 <= (to - from) * size.width) {
      painter.paint(canvas, Offset(from * size.width + 10, 9));
    }
    painter.dispose();
  }

  @override
  bool shouldRepaint(DayCoursePainter old) => true;
}
