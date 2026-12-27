import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../map/map_controller.dart';
import '../profile/profile_controller.dart';
import '../providers/provider_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/training.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import 'goals_screen.dart';
import 'routes_screen.dart';
import 'settings_screen.dart';
import 'tab_header.dart';
import 'training_screen.dart';

/// The fourth tab: leads to what has no tab of its own, and says how each stands.
class MoreView extends StatelessWidget {
  const MoreView({
    super.key,
    required this.mac,
    required this.providers,
    required this.profile,
    required this.map,
  });

  final MacController mac;
  final ProviderController providers;
  final ProfileController profile;
  final MapController map;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final goals = mac.goals.progress(mac.health.now());
    final entries = [
      (
        LineIcons.flag,
        texts.goals,
        texts.goalsState(
          goals.length,
          reached: goals.where((goal) => goal.reachedNow).length,
        ),
        () => GoalsScreen.open(context, mac),
      ),
      (
        LineIcons.calendarCheck,
        texts.training,
        texts.trainingState(firstPlan(mac.training.plans(mac.health.now()))),
        () => TrainingScreen.open(context, mac),
      ),
      (
        LineIcons.route,
        texts.routes,
        texts.segmentsState(
          mac.segments.all.length,
          trophies: mac.segments.newTrophies,
        ),
        () => RoutesScreen.open(
          context,
          mac: mac,
          providers: providers,
          profile: profile,
          map: map,
        ),
      ),
      (
        LineIcons.settings,
        texts.settings,
        texts.settingsState,
        () =>
            SettingsScreen.open(context, profile: profile, mac: mac, map: map),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.betweenCards,
      children: [
        TabTitle(texts.more),
        AppCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (index, (icon, name, state, open)) in entries.indexed)
                _Entry(icon, name, state, isFirst: index == 0, onTap: open),
            ],
          ),
        ),
      ],
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry(
    this.icon,
    this.name,
    this.state, {
    required this.isFirst,
    required this.onTap,
  });

  final LineIcons icon;
  final String name;
  final String state;

  /// The first one has no line above it.
  final bool isFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 14, 0),
            child: Container(
              constraints: const BoxConstraints(minHeight: 76),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: isFirst
                    ? null
                    : Border(top: BorderSide(color: colors.border)),
              ),
              child: Row(
                spacing: 14,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: LineIcon(icon, size: 22, color: colors.primary),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 1,
                      children: [
                        Text(name, style: text.titleSmall),
                        Text(
                          state,
                          style: text.bodySmall!.copyWith(height: 18 / 13),
                        ),
                      ],
                    ),
                  ),
                  LineIcon(
                    LineIcons.chevronRight,
                    size: 20,
                    color: colors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
