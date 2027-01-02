import 'package:flutter/material.dart';

import '../segments/segment.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import 'segment_parts.dart';

/// The passes over segments in an activity, with the numbers they have on the map.
class SegmentsCard extends StatelessWidget {
  const SegmentsCard(this.passes, {super.key, required this.onOpen});

  /// At least one.
  final List<Passed> passes;
  final ValueChanged<Segment> onOpen;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.fromLTRB(0, 14, 0, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Semantics(
            header: true,
            child: Text(
              Texts.of(context).segments,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        for (final (index, pass) in passes.indexed)
          _Row(pass, isFirst: index == 0, onTap: () => onOpen(pass.segment)),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.pass, {required this.isFirst, required this.onTap});

  final Passed pass;

  /// The first one has no line above it.
  final bool isFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final (:number, :segment, :effort) = pass;
    final strong = text.titleSmall!.copyWith(fontSize: 15, height: 20 / 15);
    final muted = text.bodySmall!.copyWith(height: 18 / 13);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: isFirst
                  ? null
                  : Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              spacing: 12,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  padding: const EdgeInsets.all(3),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.segment,
                    shape: BoxShape.circle,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$number',
                      style: text.labelMedium!.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: colors.onSegment,
                      ),
                    ),
                  ),
                ),
                // With large text the time moves below the name.
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(segment.title, style: strong),
                          Text(texts.lengthAndGrade(segment), style: muted),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(texts.clock(effort.time), style: strong),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 5,
                            children: [
                              if (effort.earnsTrophy)
                                // The place is read behind it.
                                ExcludeSemantics(
                                  child: Trophy(effort.rank, size: 15),
                                ),
                              Flexible(
                                child: Text(
                                  texts.placeOf(
                                    effort.rank,
                                    segment.efforts.length,
                                  ),
                                  style: muted,
                                ),
                              ),
                            ],
                          ),
                        ],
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
}
