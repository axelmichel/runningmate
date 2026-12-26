import 'package:flutter/material.dart';

import '../goals/goals.dart';
import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_switch.dart';
import '../widgets/line_icon.dart';
import 'first_read_card.dart';
import 'goal_cards.dart';
import 'goal_form_screen.dart';
import 'settings_parts.dart';

/// All goals, from where they are made and changed.
class GoalsScreen extends StatefulWidget {
  const GoalsScreen(this.mac, {super.key});

  /// Has the goals, also without a paired Mac.
  final MacController mac;

  static Future<void> open(BuildContext context, MacController mac) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => GoalsScreen(mac)));

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  bool _showsArchived = false;

  void _open([Goal? goal]) => GoalFormScreen.open(context, widget.mac, goal);

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final mac = widget.mac;
    return ListenableBuilder(
      listenable: Listenable.merge([mac, mac.health, mac.goals.climbsRead]),
      builder: (context, _) {
        final now = mac.health.now();
        final goals = mac.goals.progress(now);
        final archived = mac.goals.archivedProgress(now);
        final hasClimbs = [
          ...goals,
          if (_showsArchived) ...archived,
        ].any((progress) => progress.goal.metric == GoalMetric.elevation);
        return SettingsPage(
          title: texts.goals,
          subtitle: goals.isNotEmpty && mac.hasSyncedGoals
              ? texts.goalsSynced
              : null,
          action: goals.isEmpty ? null : _NewGoalButton(onPressed: _open),
          children: [
            // Until then a goal for a climb would look as if nothing was done.
            if (mac.goals.climbsRead.value case (:final from, :final share)
                when hasClimbs)
              FirstReadCard(texts.readingTraining(from), share),
            if (goals.isEmpty) _NoGoals(onCreate: _open),
            for (final progress in goals)
              GoalCard(
                progress,
                action: progress.goal.id == null
                    ? null
                    : (texts.edit, () => _open(progress.goal)),
              ),
            if (archived.isNotEmpty)
              AppCard(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                child: MergeSemantics(
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: Text(
                          texts.showArchived,
                          style: Theme.of(context).textTheme.bodyMedium!
                              .copyWith(fontWeight: FontWeight.w500),
                        ),
                      ),
                      AppSwitch(
                        value: _showsArchived,
                        onChanged: (shows) =>
                            setState(() => _showsArchived = shows),
                      ),
                    ],
                  ),
                ),
              ),
            if (_showsArchived)
              for (final progress in archived)
                GoalCard(
                  progress,
                  action: (
                    texts.restore,
                    () => saying(context, mac.goals.restore(progress.goal)),
                  ),
                ),
          ],
        );
      },
    );
  }
}

class _NewGoalButton extends StatelessWidget {
  const _NewGoalButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return IconButton(
      tooltip: Texts.of(context).newGoal,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(AppSpacing.tapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: colors.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
      ),
      icon: LineIcon(LineIcons.plus, size: 20, color: colors.onPrimary),
    );
  }
}

/// Instead of the goals as long as there are none.
class _NoGoals extends StatelessWidget {
  const _NoGoals({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 20),
      child: Column(
        spacing: 8,
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(17),
            ),
            child: LineIcon(LineIcons.flag, size: 27, color: colors.primary),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              header: true,
              child: Text(
                texts.noGoals,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium!.copyWith(
                  fontSize: 18,
                  height: 24 / 18,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              texts.noGoalsHint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall!.copyWith(
                fontSize: 14,
                height: 20 / 14,
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: onCreate,
              style: largeButton,
              child: Text(texts.createGoal, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}
