/// How the goals of the Mac are shown, below the daily values and on their own screen.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../goals/goals.dart';
import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';

(LineIcons, Color) _look(GoalSport sport, AppColors colors) => switch (sport) {
  GoalSport.all => (LineIcons.activity, colors.primary),
  GoalSport.running => (LineIcons.running, colors.running),
  GoalSport.cycling => (LineIcons.bike, colors.cycling),
  GoalSport.walking => (LineIcons.walking, colors.walking),
};

/// The goals of one [kind] of period, as they stand or ended in the [period] on the screen.
class PeriodGoals extends StatelessWidget {
  const PeriodGoals({
    super.key,
    required this.kind,
    required this.period,
    required this.goals,
    required this.onShowAll,
  });

  final GoalPeriod kind;
  final Period period;

  /// All of them.
  final List<GoalProgress> goals;
  final void Function(BuildContext context) onShowAll;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final shown = [
      for (final progress in goals)
        if (progress.windowIn(period, kind) case final window?)
          (progress, window),
    ];
    Widget card(Widget child) => AppCard(radius: AppRadius.row, child: child);
    final cards = [
      if (shown.isEmpty)
        card(Text(texts.noGoalIn(kind), style: text.bodySmall)),
      for (final (progress, window) in shown) card(_Standing(progress, window)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // As high as the button is to tap, which is enough space above the cards.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Semantics(
              header: true,
              child: Text(texts.goals, style: text.titleMedium),
            ),
            TextButton(
              onPressed: () => onShowAll(context),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: text.labelLarge!.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              child: Text(texts.showAll),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.betweenRows,
          children: cards,
        ),
      ],
    );
  }
}

/// A goal with its current period, the earlier ones and how often it was reached.
class GoalCard extends StatelessWidget {
  const GoalCard(this.progress, {super.key});

  final GoalProgress progress;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final GoalProgress(:goal, :history, :current) = progress;
    Widget fact(String name, String value) => Expanded(
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: text.bodySmall!.copyWith(height: 18 / 13)),
            Text(value, style: text.titleSmall!.copyWith(height: 21 / 16)),
          ],
        ),
      ),
    );
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _Standing(progress, current),
          if (history.isNotEmpty) _History(goal, history),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: goal.repeats
                  ? [
                      fact(
                        texts.periodsReached,
                        texts.reachedOf(progress.achieved, progress.windows),
                      ),
                      fact(
                        texts.inARow,
                        texts.streak(goal.period, progress.streak),
                      ),
                    ]
                  : [
                      fact(texts.status, texts.goalStatus(progress.status)),
                      fact(
                        texts.goalPeriod,
                        texts.goalDates(goal, current, progress.now),
                      ),
                    ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The name of a goal and what was done in one period of it.
class _Standing extends StatelessWidget {
  const _Standing(this.progress, this.window);

  final GoalProgress progress;
  final GoalWindow window;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final goal = progress.goal;
    final (icon, color) = _look(goal.sport, colors);
    final small = text.bodySmall!.copyWith(height: 18 / 13);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 8,
            children: [
              LineIcon(icon, size: 20, color: color),
              Expanded(
                child: Text(
                  texts.goalName(goal),
                  style: text.titleSmall!.copyWith(
                    fontSize: 15,
                    height: 20 / 15,
                  ),
                ),
              ),
              if (window.reached)
                Semantics(
                  label: texts.goalReached,
                  child: LineIcon(
                    LineIcons.star,
                    size: 18,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
          Container(
            height: 8,
            alignment: Alignment.centerLeft,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(4),
            ),
            child: FractionallySizedBox(
              key: const ValueKey('share'),
              widthFactor: window.share,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text.rich(
                TextSpan(
                  text: texts.goalValue(goal.metric, window.value),
                  style: small.copyWith(
                    color: colors.text,
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    TextSpan(
                      text: ' / ${texts.goalTarget(goal)}',
                      style: small,
                    ),
                  ],
                ),
              ),
              Text(texts.goalState(progress, window), style: small),
            ],
          ),
        ],
      ),
    );
  }
}

/// A bar for each earlier period, the oldest at the left: full where the target was reached.
class _History extends StatelessWidget {
  const _History(this.goal, this.windows);

  final Goal goal;
  final List<GoalWindow> windows;

  static const _height = 44.0;

  /// Of a period without anything.
  static const _lowest = 4.0;

  @override
  Widget build(BuildContext context) {
    final (_, color) = _look(
      goal.sport,
      Theme.of(context).extension<AppColors>()!,
    );
    return Semantics(
      container: true,
      image: true,
      label: Texts.of(context).goalHistory(goal, windows),
      child: SizedBox(
        height: _height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 4,
          children: [
            for (final window in windows)
              Expanded(
                child: Container(
                  key: ValueKey(window.start),
                  height: max(_lowest, _height * window.share),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: window.reached ? 1 : 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
