import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/without_function.dart';
import 'settings_parts.dart';

/// Instead of a list with nothing in it: says what belongs there, and leads to where it comes from.
class EmptyCard extends StatelessWidget {
  const EmptyCard(
    this.icon, {
    super.key,
    required this.title,
    required this.hint,
    this.button,
  });

  final LineIcons icon;
  final String title;
  final String hint;

  /// Without something to do its function is still to come: it looks as designed.
  final (String label, VoidCallback? onPressed)? button;

  @override
  Widget build(BuildContext context) {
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
            child: LineIcon(icon, size: 27, color: colors.primary),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              header: true,
              child: Text(
                title,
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
              hint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall!.copyWith(
                fontSize: 14,
                height: 20 / 14,
              ),
            ),
          ),
          if (button case (final label, final onPressed))
            SizedBox(
              width: double.infinity,
              child: onPressed == null
                  ? WithoutFunction(
                      child: FilledButton(
                        onPressed: null,
                        style: largeButton.copyWith(
                          backgroundColor: WidgetStatePropertyAll(
                            colors.primary,
                          ),
                          foregroundColor: WidgetStatePropertyAll(
                            colors.onPrimary,
                          ),
                        ),
                        child: Text(label, textAlign: TextAlign.center),
                      ),
                    )
                  : FilledButton(
                      onPressed: onPressed,
                      style: largeButton,
                      child: Text(label, textAlign: TextAlign.center),
                    ),
            ),
        ],
      ),
    );
  }
}
