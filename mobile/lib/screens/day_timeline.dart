import 'dart:math';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/sport_icon.dart';

/// The hour of [time] on the clock of [day]; 24 after that day.
double _hourOn(DateTime day, DateTime time) =>
    dayOf(time) == day ? time.hour + time.minute / 60 + time.second / 3600 : 24;

/// Where an activity lies on the clock of the day it starts on. One that ends on a later day ends
/// at midnight.
({double from, double to}) hoursOf(Workout activity) {
  final day = dayOf(activity.start);
  final from = _hourOn(day, activity.start);
  // When the clocks are turned back, an activity can end earlier on the clock than it began.
  return (from: from, to: max(from, _hourOn(day, activity.end)));
}

/// The full hours the timeline of a day runs from and to: 6 to 22, wider when one of the
/// [activities] lies before or after.
({int from, int to}) dayScale(Iterable<Workout> activities) {
  var from = 6;
  var to = 22;
  for (final activity in activities) {
    final hours = hoursOf(activity);
    from = min(from, hours.from.floor());
    to = max(to, hours.to.ceil());
  }
  return (from: from, to: to);
}

/// The hours named below the timeline: its ends, and between them about every quarter of it.
List<int> scaleHours(({int from, int to}) scale) {
  final step = ((scale.to - scale.from) / 4).ceil();
  return [
    for (var hour = scale.from; hour < scale.to - step / 2; hour += step) hour,
    scale.to,
  ];
}

/// The totals of a day, and when on it its activities were.
class DayTimeline extends StatelessWidget {
  const DayTimeline(this.activities, {required this.today, super.key});

  /// Those of one day, at least one.
  final PeriodActivities activities;

  final DateTime today;

  static const _height = 26.0;

  /// Of the mark of a very short activity.
  static const _narrowest = 6.0;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final oldestFirst = activities.activities.reversed.toList();
    final scale = dayScale(oldestFirst);
    final length = scale.to - scale.from;
    final hours = scaleHours(scale);
    final value = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    final unit = theme.textTheme.bodySmall!.copyWith(fontSize: 14);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          // With large text the totals move below the day.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Semantics(
                header: true,
                child: Text(
                  texts.dayTitle(activities.period.start, today),
                  style: theme.textTheme.titleSmall,
                ),
              ),
              Text.rich(
                TextSpan(
                  style: unit,
                  children: [
                    TextSpan(
                      text: texts.totalDistance(activities.distanceMeters),
                      style: value,
                    ),
                    const TextSpan(text: ' km · '),
                    TextSpan(
                      text: texts.totalTime(activities.duration),
                      style: value,
                    ),
                    TextSpan(text: ' ${texts.hoursUnit}'),
                  ],
                ),
              ),
            ],
          ),
          Semantics(
            container: true,
            image: true,
            label: texts.timeline(scale.from, scale.to, oldestFirst),
            child: Container(
              height: _height,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(9),
              ),
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  children: [
                    for (final activity in oldestFirst)
                      _mark(colors, activity, scale.from, length, box.maxWidth),
                  ],
                ),
              ),
            ),
          ),
          // The label of the timeline already says from when to when it runs.
          ExcludeSemantics(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Builder(
                builder: (context) => SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(16),
                  child: Stack(
                    children: [
                      for (final hour in hours)
                        // Each stands where its hour is; the ends stay inside the card.
                        Align(
                          alignment: Alignment(
                            (hour - scale.from) / length * 2 - 1,
                            0,
                          ),
                          child: Text(
                            texts.hourOfDay(
                              hour,
                              atEnd: hour == scale.from || hour == scale.to,
                            ),
                            style: theme.textTheme.bodySmall!.copyWith(
                              fontSize: 12,
                              height: 16 / 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mark(
    AppColors colors,
    Workout activity,
    int first,
    int length,
    double width,
  ) {
    final hours = hoursOf(activity);
    final wide = max(_narrowest, (hours.to - hours.from) / length * width);
    return Positioned(
      key: ValueKey(('mark', activity.id)),
      top: 0,
      bottom: 0,
      left: min((hours.from - first) / length * width, width - wide),
      width: wide,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: SportIcon.colorOf(activity.sport, colors),
          borderRadius: BorderRadius.circular(7),
        ),
      ),
    );
  }
}
