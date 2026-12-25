import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../texts.dart';
import '../widgets/app_card.dart';
import 'goal_cards.dart';
import 'settings_parts.dart';

/// All goals of the paired Mac.
class GoalsScreen extends StatelessWidget {
  const GoalsScreen(this.mac, {super.key});

  final MacController mac;

  static Future<void> open(BuildContext context, MacController mac) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => GoalsScreen(mac)));

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return ListenableBuilder(
      listenable: mac,
      builder: (context, _) {
        final goals = mac.goals.progress(mac.health.now());
        return SettingsPage(
          title: texts.goals,
          subtitle: goals.isEmpty ? null : texts.goalsFromMac,
          children: [
            // Deleted there, or disconnected, while this is shown.
            if (goals.isEmpty) AppCard(child: Text(texts.noGoals)),
            for (final progress in goals) GoalCard(progress),
          ],
        );
      },
    );
  }
}
