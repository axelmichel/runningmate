import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../training/matching.dart';
import '../training/training.dart';
import '../widgets/app_card.dart';
import '../widgets/training_mark.dart';
import 'training_parts.dart';

/// The training of an activity, or of a day without one. A run as planned takes one line; for another
/// one planned and run values stand side by side, with what made the difference.
class TrainingCard extends StatelessWidget {
  /// At least one of the [sessions].
  const TrainingCard(
    this.sessions, {
    super.key,
    required this.zoneTwo,
    required this.onOpen,
  });

  final List<SessionStatus> sessions;

  /// The upper bound of heart rate zone 2, if the zones are known.
  final int? zoneTwo;

  /// Called with the session to change.
  final ValueChanged<SessionStatus> onOpen;

  @override
  Widget build(BuildContext context) {
    if (sessions case [final status] when status.verdict?.differs ?? false) {
      return _Comparison(status, zoneTwo, onOpen: () => onOpen(status));
    }
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              Texts.of(context).training,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final (index, status) in sessions.indexed)
            SessionRow(
              status,
              isFirst: index == 0,
              onOpen: () => onOpen(status),
            ),
        ],
      ),
    );
  }
}

class _Comparison extends StatelessWidget {
  const _Comparison(this.status, this.zoneTwo, {required this.onOpen});

  /// With a run and a rating.
  final SessionStatus status;
  final int? zoneTwo;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final session = status.session;
    final check = status.check!;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          // With large text the rating moves below the title.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Semantics(
                    header: true,
                    child: Text(texts.training, style: text.titleMedium),
                  ),
                  Text(
                    texts.sessionInWeek(session),
                    style: text.bodySmall!.copyWith(height: 18 / 13),
                  ),
                ],
              ),
              VerdictLabel(check.verdict),
            ],
          ),
          RunComparison(status, zoneTwo),
          Text(
            texts.whyDifferent(session, check),
            style: text.bodyMedium!.copyWith(fontSize: 14, height: 20 / 14),
          ),
          Semantics(
            button: true,
            child: InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 4),
                child: Text(
                  texts.openSession,
                  style: text.titleSmall!.copyWith(
                    fontSize: 14,
                    color: colors.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How a run was, with its sign.
class VerdictLabel extends StatelessWidget {
  const VerdictLabel(this.verdict, {super.key});

  final Verdict verdict;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        ExcludeSemantics(child: TrainingMark(verdict, size: 20)),
        Flexible(
          child: Text(
            Texts.of(context).verdict(verdict),
            style: Theme.of(context).textTheme.titleSmall!.copyWith(
              fontSize: 14,
              color: TrainingMark.colorOf(verdict, colors),
            ),
          ),
        ),
      ],
    );
  }
}

/// The values of a run beside those that were planned.
class RunComparison extends StatelessWidget {
  const RunComparison(this.status, this.zoneTwo, {super.key});

  /// With a run and a rating.
  final SessionStatus status;

  /// The upper bound of heart rate zone 2, if the zones are known.
  final int? zoneTwo;

  /// The values of the run beside those that were planned. Only what is rated has a sign.
  List<(String name, String planned, String run, Verdict? sign)> _rows(
    Texts texts,
  ) {
    final SessionStatus(:session, :run!, :check!) = status;
    final hasWork = session.kind.hasWork;
    final pace = hasWork ? check.workPace : run.pace;
    return [
      (
        texts.distance,
        '${texts.plannedKilometers(session.kilometers)} km',
        '${texts.number(run.kilometers, decimals: 2)} km',
        check.verdict == Verdict.partial
            ? Verdict.partial
            : check.isTooLong
            ? Verdict.tooHard
            : Verdict.done,
      ),
      if ((session.pace, pace) case (final planned?, final pace?))
        (
          hasWork ? texts.fastestPace : texts.pace,
          texts.paceRangeWithUnit(planned),
          texts.paceWithUnit(pace),
          session.kind == SessionKind.race
              ? null
              : check.isTooFast
              ? Verdict.tooHard
              : check.isTooSlow
              ? Verdict.tooEasy
              : Verdict.done,
        ),
      if ((zoneTwo, run.bpm) case (final bound?, final bpm?)
          when session.kind.isEasy)
        (
          texts.pulse,
          texts.upToZoneTwo(bound),
          texts.number(bpm),
          check.isAboveZoneTwo ? Verdict.tooHard : Verdict.done,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final muted = text.bodySmall!.copyWith(height: 18 / 13);
    final value = text.bodyMedium!.copyWith(fontSize: 15);
    TableRow row(
      List<Widget> cells, {
      required double height,
      bool hasLine = true,
    }) => TableRow(
      decoration: hasLine
          ? BoxDecoration(
              border: Border(top: BorderSide(color: colors.border)),
            )
          : null,
      children: [
        for (final (index, cell) in cells.indexed)
          Container(
            constraints: BoxConstraints(minHeight: height),
            padding: EdgeInsets.only(left: index == 0 ? 0 : 8),
            alignment: index < 2
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            child: cell,
          ),
      ],
    );
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        1: FlexColumnWidth(),
        2: IntrinsicColumnWidth(),
        3: FixedColumnWidth(28),
      },
      children: [
        row(height: 26, hasLine: false, [
          const SizedBox(width: 76),
          Text(texts.planned, style: muted),
          Text(texts.wasRun, style: muted),
          const SizedBox(),
        ]),
        for (final (name, planned, run, sign) in _rows(texts))
          row(height: 44, [
            Text(name, style: muted.copyWith(fontSize: 14)),
            Text(planned, style: value),
            Text(run, style: value.copyWith(fontWeight: FontWeight.w600)),
            if (sign == null)
              const SizedBox()
            else
              TrainingMark(
                sign,
                size: 18,
                label: sign == Verdict.done ? texts.fits : texts.differs,
              ),
          ]),
      ],
    );
  }
}
