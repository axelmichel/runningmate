import 'package:flutter/material.dart';

import '../widgets/app_card.dart';
import '../widgets/progress_line.dart';

/// How far a first read of everything is.
class FirstReadCard extends StatelessWidget {
  const FirstReadCard(this.text, this.share, {super.key});

  final String text;

  /// From 0 to 1.
  final double share;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(text, style: theme.textTheme.bodySmall),
          ProgressLine(share),
        ],
      ),
    );
  }
}
