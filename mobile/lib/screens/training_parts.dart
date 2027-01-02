/// The sessions of training plans as the calendars, the days and the plan show them.
library;

import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/matching.dart';
import '../training/training.dart';
import '../widgets/app_card.dart';
import '../widgets/training_mark.dart';

/// What a calendar shows of the [sessions] of a day.
class DayMark {
  const DayMark._(this.hasPlanned, this.verdict);

  /// Several sessions have one sign: the first that did not go as planned, else the first.
  factory DayMark.of(List<SessionStatus> sessions) {
    final rated = [
      for (final session in sessions)
        if (session.verdict case final verdict? when !session.isPlanned)
          verdict,
    ];
    return DayMark._(
      sessions.any((session) => session.isPlanned),
      rated.where((verdict) => verdict != Verdict.done).firstOrNull ??
          rated.firstOrNull,
    );
  }

  /// Whether a session is still ahead.
  final bool hasPlanned;

  /// How one that is over went.
  final Verdict? verdict;

  /// The sign beside the number of the day, or the ring if [isRinged] does not say it.
  Verdict? badge({required bool isRinged}) =>
      verdict ?? (hasPlanned && !isRinged ? Verdict.planned : null);
}

/// What ring and sign mean, below a calendar.
class TrainingLegend extends StatelessWidget {
  const TrainingLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    Widget entry(Verdict verdict, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        ExcludeSemantics(child: TrainingMark.small(verdict)),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall!
                .copyWith(fontSize: 12, height: 16 / 12),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 16,
        runSpacing: 4,
        children: [
          entry(Verdict.planned, texts.trainingPlanned),
          entry(Verdict.done, texts.trainingRated),
        ],
      ),
    );
  }
}

/// A session with its sign, what it asks for and what was run.
class SessionRow extends StatelessWidget {
  const SessionRow(
    this.status, {
    super.key,
    required this.isFirst,
    required this.onOpen,
    this.isBrief = false,
  });

  final SessionStatus status;

  /// The first one has no line above it.
  final bool isFirst;

  final VoidCallback onOpen;

  /// Only day and distance, of a plan that has not begun.
  final bool isBrief;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final session = status.session;
    final strong = text.titleSmall!.copyWith(fontSize: 15, height: 20 / 15);
    final muted = text.bodySmall!.copyWith(height: 18 / 13);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onOpen,
          child: Container(
            constraints: BoxConstraints(minHeight: isBrief ? 60 : 64),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: isFirst
                  ? null
                  : Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              spacing: 12,
              children: [
                TrainingMark(status.verdict),
                // With large text the values move below the name.
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(texts.sessionKind(session.kind), style: strong),
                          Text(
                            [
                              texts.shortDay(session.day),
                              if (!isBrief)
                                ?texts.sessionTask(session, status.plan),
                            ].join(' · '),
                            style: muted,
                          ),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${texts.plannedKilometers(session.kilometers)} km',
                            style: strong,
                          ),
                          if (!isBrief)
                            ExcludeSemantics(
                              // The sign says it already.
                              excluding: status.run == null,
                              child: Text(
                                texts.sessionResult(status),
                                style: muted,
                              ),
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

/// The sessions of a day or a week, with a link to their plan; nothing without any.
class TrainingSection extends StatelessWidget {
  const TrainingSection(
    this.sessions, {
    super.key,
    required this.onShowPlan,
    required this.onOpen,
  });

  final List<SessionStatus> sessions;

  /// Called with the first session.
  final ValueChanged<SessionStatus> onShowPlan;

  /// Called with the session to change.
  final ValueChanged<SessionStatus> onOpen;

  @override
  Widget build(BuildContext context) {
    if (sessions.isEmpty) return const SizedBox.shrink();
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // With large text the link moves below the title.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(texts.training, style: text.titleMedium),
            ),
            TextButton(
              onPressed: () => onShowPlan(sessions.first),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: colors.primary,
                textStyle: text.bodyMedium!.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: Text(texts.showPlan),
            ),
          ],
        ),
        AppCard(
          radius: AppRadius.row,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(
            children: [
              for (final (index, status) in sessions.indexed)
                SessionRow(
                  status,
                  isFirst: index == 0,
                  onOpen: () => onOpen(status),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
