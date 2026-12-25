import 'package:flutter/material.dart';

import '../theme/colors.dart';
import 'app_card.dart';
import 'line_icon.dart';

/// Says beside a heart what is missing and why it matters, and how to change that.
class HintCard extends StatelessWidget {
  const HintCard({
    super.key,
    required this.title,
    required this.text,
    this.action,
  });

  final String title;
  final String text;

  /// The label of a button and what it does.
  final (String label, VoidCallback onPressed)? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: LineIcon(LineIcons.heart, size: 19, color: colors.text),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall!.copyWith(
                        height: 21 / 16,
                      ),
                    ),
                    Text(
                      text,
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontSize: 14,
                        height: 20 / 14,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (action case (final label, final onPressed))
            FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 48),
                textStyle: theme.textTheme.labelLarge!.copyWith(fontSize: 15),
              ),
              child: Text(label, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}
