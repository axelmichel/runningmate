import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_sheet.dart';
import 'settings_parts.dart';

/// Asks before something is deleted: the question [title], and in [hint] what goes with it.
class DeleteSheet extends StatelessWidget {
  const DeleteSheet({super.key, required this.title, required this.hint});

  final String title;
  final String hint;

  /// Whether the user is sure.
  static Future<bool> isSure(
    BuildContext context, {
    required String title,
    required String hint,
  }) async =>
      await showAppSheet<bool>(
        context,
        barrierLabel: Texts.of(context).cancel,
        builder: (_) => DeleteSheet(title: title, hint: hint),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        22,
        AppSpacing.page,
        MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.betweenRows,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleMedium!.copyWith(
                fontSize: 20,
                height: 1.3,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              hint,
              style: theme.textTheme.bodySmall!.copyWith(
                fontSize: 14,
                height: 20 / 14,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: largeButton.copyWith(
              backgroundColor: WidgetStatePropertyAll(colors.newLabel),
              foregroundColor: WidgetStatePropertyAll(colors.onNewLabel),
            ),
            child: Text(texts.delete),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: largeButton.copyWith(
              backgroundColor: WidgetStatePropertyAll(colors.card),
              foregroundColor: WidgetStatePropertyAll(colors.text),
              side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
            ),
            child: Text(texts.cancel),
          ),
        ],
      ),
    );
  }
}
