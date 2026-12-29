import 'package:flutter/material.dart';

import '../health/fitness.dart';
import '../health/training_effect.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import 'zones_card.dart';

/// The training effect of an activity with the time to recover, its effect score, which can be
/// corrected, and what had to be assumed.
class EffectCard extends StatelessWidget {
  const EffectCard(
    this.effect, {
    super.key,
    required this.calculatedScore,
    required this.correctedScore,
    required this.onCorrect,
    required this.vo2max,
    required this.fromSplits,
  });

  /// Null without heart rate.
  final TrainingEffect? effect;

  /// Null if there is none for the activity.
  final int? calculatedScore;

  /// The one of the user, which wins; null if they gave none.
  final int? correctedScore;
  final VoidCallback onCorrect;
  final Vo2max? vo2max;
  final bool fromSplits;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final muted = theme.textTheme.bodySmall!.copyWith(height: 18 / 13);
    final line = Divider(height: 1, color: colors.border);
    Widget value(String name, String value) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 1,
        children: [
          Text(name, style: muted),
          Text(
            value,
            style: theme.textTheme.titleMedium!.copyWith(height: 22 / 17),
          ),
        ],
      ),
    );
    final effect = this.effect;
    final score = correctedScore ?? calculatedScore;
    final notes = effect == null
        ? const <String>[]
        : texts.effectNotes(effect.basis, vo2max, fromSplits: fromSplits);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Semantics(
            header: true,
            child: Text(
              effect == null ? texts.effectScore : texts.trainingEffect,
              style: theme.textTheme.titleMedium,
            ),
          ),
          if (effect != null) ...[
            _Pair(
              _Effect(texts.aerobic, effect.aerobic),
              _Effect(texts.anaerobic, effect.anaerobic),
            ),
            line,
            _Pair(
              value(texts.recoveryTime, texts.recovery(effect.recovery)),
              value(texts.peakEpoc, '${texts.number(effect.peakEpoc)} ml/kg'),
            ),
            line,
          ],
          if (score != null) _Score(score, isEdited: correctedScore != null),
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: score == null
                    ? Text(
                        texts.noEffectScore(hasHeartRate: effect != null),
                        style: muted,
                      )
                    : Text(
                        texts.aboutScore(score),
                        style: theme.textTheme.bodyMedium!.copyWith(
                          fontSize: 14,
                          height: 20 / 14,
                        ),
                      ),
              ),
              IconButton(
                tooltip: texts.correctEffectScore,
                onPressed: onCorrect,
                style: IconButton.styleFrom(
                  fixedSize: const Size.square(AppSpacing.tapTarget),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: LineIcon(
                  LineIcons.pencil,
                  size: 20,
                  color: colors.textMuted,
                ),
              ),
            ],
          ),
          if (notes.isNotEmpty) ...[
            line,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [for (final note in notes) Text(note, style: muted)],
            ),
          ],
        ],
      ),
    );
  }
}

/// Side by side, each as wide as the other.
class _Pair extends StatelessWidget {
  const _Pair(this.left, this.right);

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 20,
    children: [
      Expanded(child: left),
      Expanded(child: right),
    ],
  );
}

/// An effect from 0 to 5 with its wording and five steps, filled up to it.
class _Effect extends StatelessWidget {
  const _Effect(this.name, this.effect);

  final String name;
  final double effect;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final value = texts.number(effect, decimals: 1);
    final level = texts.effectLevelName(effectLevel(effect));
    return Semantics(
      container: true,
      label: texts.effectSpoken(name, value, level),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(
              name,
              style: theme.textTheme.bodySmall!.copyWith(height: 18 / 13),
            ),
            Text(
              value,
              style: theme.textTheme.headlineMedium!.copyWith(
                fontSize: 30,
                height: 34 / 30,
                letterSpacing: -0.6,
              ),
            ),
            Text(
              level,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 14,
                height: 18 / 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                spacing: 3,
                children: [
                  for (var step = 0; step < 5; step++)
                    Expanded(
                      child: Bar(
                        (effect - step).clamp(0, 1).toDouble(),
                        height: 8,
                        color: colors.primary,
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

/// Twelve rising bars, filled up to the score, with a mark on one of the user.
class _Score extends StatelessWidget {
  const _Score(this.score, {required this.isEdited});

  static const _highest = 12;

  final int score;
  final bool isEdited;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Semantics(
      container: true,
      label: texts.scoreSpoken(score, _highest, isEdited: isEdited),
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 16,
          children: [
            SizedBox(
              width: 142,
              height: 64,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 3,
                children: [
                  for (var step = 0; step < _highest; step++)
                    Expanded(
                      child: Container(
                        height: 64 * (0.25 + 0.75 * step / (_highest - 1)),
                        decoration: BoxDecoration(
                          color: step < score ? colors.primary : colors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        texts.effectScore,
                        style: theme.textTheme.bodySmall!.copyWith(
                          height: 18 / 13,
                        ),
                      ),
                      if (isEdited)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Text(
                            texts.editedMark,
                            style: theme.textTheme.bodySmall!.copyWith(
                              fontSize: 11,
                              height: 18 / 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  Text.rich(
                    TextSpan(
                      text: '$score',
                      children: [
                        TextSpan(
                          text: ' / $_highest',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                    style: theme.textTheme.headlineMedium!.copyWith(
                      fontSize: 30,
                      height: 34 / 30,
                      letterSpacing: -0.6,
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
