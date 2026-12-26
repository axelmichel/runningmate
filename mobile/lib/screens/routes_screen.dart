import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../map/map_controller.dart';
import '../profile/profile_controller.dart';
import '../providers/provider_controller.dart';
import '../segments/segment.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/choice_chips.dart';
import '../widgets/line_icon.dart';
import 'empty_card.dart';
import 'pairing_screen.dart';
import 'segment_parts.dart';
import 'segment_screen.dart';
import 'settings_parts.dart';

/// The segments of the Mac, by sport. They are marked, named and deleted there.
class RoutesScreen extends StatefulWidget {
  const RoutesScreen({
    super.key,
    required this.mac,
    required this.providers,
    required this.profile,
    required this.map,
  });

  /// Has the segments, also after it was disconnected.
  final MacController mac;
  final ProviderController providers;
  final ProfileController profile;
  final MapController map;

  static Future<void> open(
    BuildContext context, {
    required MacController mac,
    required ProviderController providers,
    required ProfileController profile,
    required MapController map,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RoutesScreen(
        mac: mac,
        providers: providers,
        profile: profile,
        map: map,
      ),
    ),
  );

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  /// Null for all.
  String? _sport;

  static const _sports = ['running', 'biking', 'walking', 'other'];

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final mac = widget.mac;
    return ListenableBuilder(
      listenable: Listenable.merge([mac, mac.health]),
      builder: (context, _) {
        final segments = mac.segments.all;
        void pair() => PairingScreen.open(context, mac, from: texts.routes);
        if (segments.isEmpty) {
          return SettingsPage(
            title: texts.routes,
            children: [
              EmptyCard(
                LineIcons.route,
                title: texts.noSegments,
                hint: mac.isPaired
                    ? texts.noSegmentsOnMac
                    : texts.noSegmentsWithoutMac,
                button: mac.isPaired ? null : (texts.pairMac, pair),
              ),
            ],
          );
        }
        final sports = [
          for (final sport in _sports)
            if (segments.any((segment) => segment.sport == sport)) sport,
        ];
        // The last one of the chosen sport can have been deleted.
        final chosen = sports.length > 1 && sports.contains(_sport)
            ? _sport
            : null;
        final isOfMac = mac.segments.isOfMac;
        return SettingsPage(
          title: texts.routes,
          subtitle: isOfMac
              ? texts.segmentsOfMac(segments.length)
              : texts.segmentsAsOf(
                  segments.length,
                  mac.segments.at!,
                  mac.health.now(),
                ),
          children: [
            if (sports.length > 1)
              ChoiceChips<String?>(
                choices: [
                  (null, texts.allSports),
                  for (final sport in sports) (sport, texts.sport(sport)),
                ],
                selected: chosen,
                onChanged: (sport) => setState(() => _sport = sport),
              ),
            for (final sport in sports)
              if (chosen == null || chosen == sport)
                Section(
                  texts.sport(sport),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.betweenRows,
                    children: [
                      for (final segment in segments)
                        if (segment.sport == sport)
                          _SegmentCard(
                            segment,
                            onTap: () => SegmentScreen.open(
                              context,
                              segment,
                              mac: mac,
                              providers: widget.providers,
                              profile: widget.profile,
                              map: widget.map,
                            ),
                          ),
                    ],
                  ),
                ),
            Text(
              isOfMac
                  ? texts.aboutSegments
                  : mac.isPaired
                  ? texts.segmentsOfEarlierMac
                  : texts.segmentsStay,
              style: Theme.of(context).textTheme.bodySmall!
                  .copyWith(height: 19 / 13),
            ),
            if (!mac.isPaired)
              FilledButton(
                onPressed: pair,
                style: largeButton,
                child: Text(texts.pairMac, textAlign: TextAlign.center),
              ),
          ],
        );
      },
    );
  }
}

/// A segment with its best and its last time.
class _SegmentCard extends StatelessWidget {
  const _SegmentCard(this.segment, {required this.onTap});

  final Segment segment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final muted = text.bodySmall!.copyWith(height: 18 / 13);
    Widget time(String label, Effort effort) => Text.rich(
      TextSpan(
        text: '$label ',
        children: [
          TextSpan(
            text: texts.clock(effort.time),
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w600),
          ),
        ],
      ),
      style: muted,
    );
    return MergeSemantics(
      child: AppCard(
        radius: AppRadius.row,
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        onTap: onTap,
        child: Row(
          spacing: 12,
          children: [
            SegmentShape(segment),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    segment.title,
                    style: text.titleSmall!.copyWith(height: 21 / 16),
                  ),
                  Text(
                    '${texts.lengthAndGrade(segment)} · '
                    '${texts.tries(segment.efforts.length)}',
                    style: muted,
                  ),
                  if ((segment.best, segment.latest) case (
                    final best?,
                    final latest?,
                  ))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: LayoutBuilder(
                        builder: (context, box) => Wrap(
                          spacing: 8,
                          children: [
                            // The last times are below each other.
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                minWidth: box.maxWidth * 0.4,
                              ),
                              child: time(texts.bestTime, best),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 6,
                              children: [
                                Flexible(child: time(texts.latest, latest)),
                                if (latest.earnsTrophy)
                                  Trophy(latest.rank, size: 16),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
