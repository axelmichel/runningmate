/// How the goals are shown: with the activities, below the daily values and on their own screen.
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

(LineIcons, Color) _look(Goal goal, AppColors colors) => switch (goal.sport) {
  _ when goal.metric == GoalMetric.steps => (
    LineIcons.footprints,
    colors.primary,
  ),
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

  final PeriodKind kind;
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
  const GoalCard(this.progress, {super.key, this.action});

  final GoalProgress progress;

  /// The label of the button and what it does; null for a goal that can only be changed on the Mac.
  final (String label, VoidCallback onPressed)? action;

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
            child: _Facts(
              action: action,
              facts: goal.repeats
                  ? [
                      fact(
                        texts.periodsReached,
                        texts.reachedOf(progress.achieved, progress.windows),
                      ),
                      fact(texts.inARow, texts.streak(goal, progress.streak)),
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

/// The facts of a goal beside its button, or above it with large text.
class _Facts extends StatelessWidget {
  const _Facts({required this.facts, required this.action});

  final List<Widget> facts;
  final (String label, VoidCallback onPressed)? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final button = switch (action) {
      (final label, final onPressed) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 13),
          side: BorderSide(color: colors.border),
          textStyle: theme.textTheme.bodyMedium!.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
        child: Text(label),
      ),
      null => null,
    };
    final isLarge = MediaQuery.textScalerOf(context).scale(10) > 12;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [...facts, if (!isLarge) ?button],
    );
    return isLarge && button != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [row, button],
          )
        : row;
  }
}

/// The goals that were reached, in one card; nothing without any. It leads to all goals.
class ReachedGoals extends StatelessWidget {
  const ReachedGoals(this.rows, {super.key, required this.onTap});

  /// The goals of a day, week or month that are reached in the [period] on the screen.
  ReachedGoals.inPeriod(
    PeriodKind kind,
    Period period,
    List<GoalProgress> goals, {
    Key? key,
    required void Function(BuildContext context) onTap,
  }) : this(
         [
           for (final progress in goals)
             if (progress.windowIn(period, kind) case GoalWindow(
               :final value,
               reachedAt: final day?,
             ))
               (
                 goal: progress.goal,
                 detail: (texts) =>
                     texts.reachedOn(kind == PeriodKind.day ? null : day),
                 value: value,
               ),
         ],
         key: key,
         onTap: onTap,
       );

  /// The goals the activity of [sport] reached.
  ReachedGoals.by(
    String sport,
    List<Goal> goals, {
    Key? key,
    required void Function(BuildContext context) onTap,
  }) : this(
         [
           for (final goal in goals)
             (
               goal: goal,
               detail: (texts) => texts.reachedWith(sport),
               value: null,
             ),
         ],
         key: key,
         onTap: onTap,
       );

  /// With what is said below the name, and what was done at the right.
  final List<({Goal goal, String Function(Texts texts) detail, double? value})>
  rows;
  final void Function(BuildContext context) onTap;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final name = text.titleSmall!.copyWith(fontSize: 15, height: 20 / 15);
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      onTap: () => onTap(context),
      child: Column(
        children: [
          for (final (index, (:goal, :detail, :value)) in rows.indexed)
            MergeSemantics(
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  border: index == 0
                      ? null
                      : Border(top: BorderSide(color: colors.border)),
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    LineIcon(LineIcons.star, size: 20, color: colors.primary),
                    Expanded(
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(texts.goalName(goal), style: name),
                              Text(
                                detail(texts),
                                style: text.bodySmall!.copyWith(
                                  height: 18 / 13,
                                ),
                              ),
                            ],
                          ),
                          if (value != null)
                            Text(
                              texts.goalValue(goal.metric, value),
                              style: name,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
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
    final (icon, color) = _look(goal, colors);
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
    final (_, color) = _look(goal, Theme.of(context).extension<AppColors>()!);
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
