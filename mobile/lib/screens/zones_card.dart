import 'dart:math';

import 'package:flutter/material.dart';

import '../health/recording.dart';
import '../profile/zones.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';

/// The time of an activity in each heart rate zone.
class ZonesCard extends StatelessWidget {
  const ZonesCard(
    this.recording,
    this.bounds, {
    super.key,
    required this.average,
  });

  final Recording recording;
  final ZoneBounds bounds;

  /// The average heart rate of the activity.
  final double average;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final seconds = secondsInZones(recording.steps, bounds);
    final total = seconds.reduce((a, b) => a + b);
    final longest = seconds.reduce(max);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          CardTitle(texts.heartRateZones, texts.averageBpm(average)),
          if (total == 0)
            Text(texts.noZoneTimes, style: theme.textTheme.bodySmall)
          else
            Column(
              spacing: 4,
              children: [
                for (final (index, range)
                    in bounds.ranges.indexed.toList().reversed)
                  _Zone(
                    index: index,
                    range: range,
                    seconds: seconds[index],
                    share: seconds[index] / total,
                    length: seconds[index] / longest,
                    style: theme.textTheme.bodyMedium!.copyWith(fontSize: 14),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The title of a card with something small beside it.
class CardTitle extends StatelessWidget {
  const CardTitle(this.title, this.detail, {super.key});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Semantics(header: true, child: Text(title, style: text.titleMedium)),
        Text(detail, style: text.bodySmall),
      ],
    );
  }
}

class _Zone extends StatelessWidget {
  const _Zone({
    required this.index,
    required this.range,
    required this.seconds,
    required this.share,
    required this.length,
    required this.style,
  });

  final int index;
  final ({int from, int to}) range;
  final double seconds;

  /// Of the time with a heart rate, and of the longest bar.
  final double share;
  final double length;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final colors = Theme.of(context).extension<AppColors>()!;
    final scaler = MediaQuery.textScalerOf(context);
    final strong = style.copyWith(fontWeight: FontWeight.w600, height: 16 / 14);
    // Grow with the text, but leave room for the bar.
    double wide(double width) => min(scaler.scale(width), width * 1.5);
    Widget fitted(String text, TextStyle style, Alignment alignment) =>
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignment,
          child: Text(text, style: style),
        );
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 34),
        child: Row(
          spacing: 10,
          children: [
            SizedBox(
              width: wide(58),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  fitted(texts.zone(index + 1), strong, Alignment.centerLeft),
                  fitted(
                    texts.zoneRange(range.from, range.to),
                    strong.copyWith(
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w400,
                      color: colors.textMuted,
                    ),
                    Alignment.centerLeft,
                  ),
                ],
              ),
            ),
            Expanded(
              child: Bar(
                length,
                height: 12,
                color: colors.routeGradient[index],
                rounded: true,
              ),
            ),
            SizedBox(
              width: wide(46),
              child: fitted(
                texts.clock(Duration(seconds: seconds.round())),
                style,
                Alignment.centerRight,
              ),
            ),
            SizedBox(
              width: wide(42),
              child: fitted(
                '${texts.number(share * 100)} %',
                strong,
                Alignment.centerRight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bar filled from the left up to [share].
class Bar extends StatelessWidget {
  const Bar(
    this.share, {
    super.key,
    required this.height,
    required this.color,
    this.rounded = false,
  });

  final double share;
  final double height;
  final Color color;

  /// Whether the filled part has round ends of its own.
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final round = BorderRadius.circular(height / 2);
    return ClipRRect(
      borderRadius: round,
      child: Container(
        height: height,
        color: Theme.of(context).extension<AppColors>()!.surface,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: share,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: rounded ? round : null,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
