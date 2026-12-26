import 'package:flutter/material.dart';

import '../texts.dart';
import '../widgets/app_card.dart';

/// Instead of the details on a day without activity.
class NoActivity extends StatelessWidget {
  const NoActivity({super.key});

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(
            texts.noActivity,
            style: theme.titleMedium,
            textAlign: TextAlign.center,
          ),
          Text(
            texts.noActivityThatDay,
            style: theme.bodySmall!.copyWith(fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
