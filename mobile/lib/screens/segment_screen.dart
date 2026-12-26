import 'dart:math';

import 'package:flutter/material.dart';

import '../health/course.dart';
import '../health/values.dart';
import '../mac/mac_controller.dart';
import '../map/map_controller.dart';
import '../profile/profile_controller.dart';
import '../providers/provider_controller.dart';
import '../segments/segment.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/small_tiles.dart';
import 'activity_screen.dart';
import 'course_card.dart';
import 'map_preview.dart';
import 'segment_parts.dart';
import 'settings_parts.dart';

/// A segment: its course, its profile and all passes over it. Nothing can be changed.
class SegmentScreen extends StatelessWidget {
  const SegmentScreen(
    this.id, {
    super.key,
    required this.mac,
    required this.providers,
    required this.profile,
    required this.map,
  });

  final int id;
  final MacController mac;

  // For the activities it leads to.
  final ProviderController providers;
  final ProfileController profile;
  final MapController map;

  static Future<void> open(
    BuildContext context,
    Segment segment, {
    required MacController mac,
    required ProviderController providers,
    required ProfileController profile,
    required MapController map,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SegmentScreen(
        segment.id,
        mac: mac,
        providers: providers,
        profile: profile,
        map: map,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([mac, mac.health]),
    builder: (context, _) {
      final texts = Texts.of(context);
      final segment = mac.segments.find(id);
      if (segment == null) {
        return SettingsPage(
          title: texts.routes,
          children: [AppCard(child: Text(texts.segmentGone))],
        );
      }
      final now = mac.health.now();
      return SettingsPage(
        title: segment.title,
        subtitle: [
          texts.sport(segment.sport),
          if (segment.oldest case final oldest?)
            texts.triesSince(segment.efforts.length, oldest.start, now),
        ].join(' · '),
        children: [
          AppCard(
            padding: EdgeInsets.zero,
            child: MapPreview.ofSegment(segment, map: map, height: 190),
          ),
          SmallTiles([
            (
              label: texts.segmentLength,
              value: texts.inKilometers(segment.meters.round()),
              unit: 'km',
              note: null,
            ),
            (
              label: texts.grade,
              value: texts.gradeValue(segment.grade),
              unit: '%',
              note: null,
            ),
            (
              label: texts.climb,
              value: texts.number(segment.climbed),
              unit: 'm',
              note: null,
            ),
          ]),
          _Profile(segment),
          if (segment.efforts.isEmpty)
            AppCard(child: Text(texts.noTries))
          else ...[
            _Progress(segment, now: now),
            _Ranking(
              segment,
              now: now,
              onOpen: (effort) => switch (mac.segments.activityOf(effort)) {
                final activity? => () => ActivityScreen.open(
                  context,
                  activity,
                  mac: mac,
                  providers: providers,
                  profile: profile,
                  map: map,
                ),
                null => null,
              },
            ),
          ],
        ],
      );
    },
  );
}

/// The title of a card, with what there is to say about it at the right.
class _Header extends StatelessWidget {
  const _Header(this.title, [this.detail]);

  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [
        Semantics(header: true, child: Text(title, style: text.titleSmall)),
        if (detail case final detail?) Text(detail, style: text.bodySmall),
      ],
    );
  }
}

/// How high it is along the way.
class _Profile extends StatelessWidget {
  const _Profile(this.segment);

  final Segment segment;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final colors = Theme.of(context).extension<AppColors>()!;
    final (lowest, highest) = (segment.lowest, segment.highest);
    final added =
        max(0, leastSpan(CourseCurve.elevation) - (highest - lowest)) / 2;
    final length = segment.metersAt.last;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _Header(texts.elevationProfile, texts.profileRange(segment)),
          SizedBox(
            height: 70,
            child: CustomPaint(
              painter: CoursePainter(
                lines: [
                  (
                    points: [
                      for (final (i, point) in segment.points.indexed)
                        (
                          at: length == 0 ? 0 : segment.metersAt[i] / length,
                          value: point.altitude,
                        ),
                    ],
                    color: colors.primary,
                  ),
                ],
                lowest: lowest - added,
                highest: highest + added,
                lowestAtTop: false,
                filled: true,
                ticks: const [],
                grid: colors.border,
                cursor: colors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The times of all passes, by day.
class _Progress extends StatelessWidget {
  const _Progress(this.segment, {required this.now});

  final Segment segment;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final passes = [...segment.efforts]
      ..sort((a, b) => a.start.compareTo(b.start));
    final labels = texts.progressLabels(passes.first.start, passes.last.start);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _Header(
            texts.progress,
            '${texts.bestTime} ${texts.clock(segment.best!.time)}',
          ),
          Semantics(
            container: true,
            image: true,
            label: texts.progressSpoken(passes, now),
            child: SizedBox(
              height: 96,
              child: CustomPaint(painter: ProgressPainter(passes, colors)),
            ),
          ),
          // Below the start, the middle and the end of the chart.
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: labels.length == 1
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.spaceBetween,
              spacing: 8,
              children: [
                for (final label in labels)
                  Flexible(
                    child: Text(
                      label,
                      style: theme.textTheme.bodySmall!.copyWith(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The times from left to right, the faster the higher. The first three places have the colours of
/// their trophies.
class ProgressPainter extends CustomPainter {
  const ProgressPainter(this.passes, this.colors);

  /// Oldest first, at least one.
  final List<Effort> passes;
  final AppColors colors;

  /// The least the chart spans, as a share of the best time, so that small changes look small.
  static const _leastSpan = 0.05;

  /// Where the passes are in a box of [size].
  List<Offset> placesIn(Size size) {
    const side = 14.0;
    const top = 12.0;
    const bottom = 20.0;
    final times = passes.map((pass) => pass.seconds);
    final best = times.reduce(min);
    final span = max(times.reduce(max) - best, max(best * _leastSpan, 1));
    final from = passes.first.start;
    final length = passes.last.start.difference(from).inSeconds;
    return [
      for (final pass in passes)
        Offset(
          length == 0
              ? size.width / 2
              : side +
                    pass.start.difference(from).inSeconds /
                        length *
                        (size.width - 2 * side),
          top + (pass.seconds - best) / span * (size.height - top - bottom),
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final places = placesIn(size);
    final best = places.map((place) => place.dy).reduce(min);
    final dashes = Paint()..color = colors.textMuted;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, best),
        Offset(min(x + 3, size.width), best),
        dashes,
      );
    }
    canvas.drawPath(
      Path()..addPolygon(places, false),
      Paint()
        ..color = colors.off
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    // The trophies in front.
    final order = [for (var i = 0; i < passes.length; i++) i]
      ..sort((a, b) => passes[b].rank - passes[a].rank);
    for (final i in order) {
      final trophy = trophyColor(passes[i].rank, colors);
      final radius = trophy == null ? 4.5 : 6.0;
      canvas
        ..drawCircle(places[i], radius + 1, Paint()..color = colors.card)
        ..drawCircle(
          places[i],
          radius - 1,
          Paint()..color = trophy ?? colors.primary,
        );
    }
  }

  /// The list is made anew with every build, which only happens when something changed.
  @override
  bool shouldRepaint(ProgressPainter old) => true;
}

/// All passes, the fastest first.
class _Ranking extends StatelessWidget {
  const _Ranking(this.segment, {required this.now, required this.onOpen});

  final Segment segment;
  final DateTime now;

  /// Opens the activity of a pass; null if it is not on this iPhone.
  final VoidCallback? Function(Effort effort) onOpen;

  @override
  Widget build(BuildContext context) {
    final latest = segment.latest;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(0, 14, 0, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: _Header(Texts.of(context).ranking),
          ),
          for (final (index, effort) in segment.efforts.indexed)
            _RankingRow(
              segment,
              effort,
              now: now,
              isFirst: index == 0,
              // One alone is the last anyway.
              isLatest: segment.efforts.length > 1 && effort == latest,
              onTap: onOpen(effort),
            ),
        ],
      ),
    );
  }
}

class _RankingRow extends StatelessWidget {
  const _RankingRow(
    this.segment,
    this.effort, {
    required this.now,
    required this.isFirst,
    required this.isLatest,
    required this.onTap,
  });

  final Segment segment;
  final Effort effort;
  final DateTime now;

  /// The first one has no line above it.
  final bool isFirst;
  final bool isLatest;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final scaler = MediaQuery.textScalerOf(context);
    final day = texts.dayTitle(effort.start, now);
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              border: isFirst
                  ? null
                  : Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              spacing: 8,
              children: [
                SizedBox(
                  width: 24,
                  child: effort.earnsTrophy
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Trophy(effort.rank, size: 20),
                        )
                      : Semantics(
                          label: texts.placeSpoken(effort.rank),
                          child: ExcludeSemantics(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${effort.rank}',
                                style: text.bodySmall!.copyWith(fontSize: 14),
                              ),
                            ),
                          ),
                        ),
                ),
                // With large text the time moves below the day.
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isLatest ? '$day · ${texts.latest}' : day,
                            style: text.bodyMedium!.copyWith(
                              fontSize: 14,
                              fontWeight: isLatest ? FontWeight.w600 : null,
                            ),
                          ),
                          if (onTap == null)
                            Text(texts.notOnIphone, style: text.bodySmall),
                        ],
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          children: [
                            SizedBox(
                              width: scaler.scale(62),
                              child: Text(
                                texts.clock(effort.time),
                                textAlign: TextAlign.end,
                                style: text.titleSmall!.copyWith(fontSize: 15),
                              ),
                            ),
                            SizedBox(
                              width: scaler.scale(80),
                              child: Text(
                                _pace(texts),
                                textAlign: TextAlign.end,
                                style: text.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _pace(Texts texts) => sportFamily(segment.sport) == SportFamily.cycling
      ? '${texts.number(effort.speedOn(segment.meters), decimals: 1)} km/h'
      : '${texts.clock(effort.paceOn(segment.meters))} /km';
}
