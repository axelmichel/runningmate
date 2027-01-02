import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_sheet.dart';
import 'settings_parts.dart';

/// Asks before something is deleted.
abstract final class DeleteSheet {
  /// Whether the user is sure. [keep] is the other answer, if it is not to cancel.
  static Future<bool> isSure(
    BuildContext context, {
    required String title,
    required String hint,
    String? keep,
  }) => QuestionSheet.ask(
    context,
    title: title,
    hint: hint,
    yes: Texts.of(context).delete,
    no: keep ?? Texts.of(context).cancel,
    deletes: true,
  );
}

/// The question [title], in [hint] what goes with it, and the answers [yes] and [no].
class QuestionSheet extends StatelessWidget {
  const QuestionSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.yes,
    required this.no,
    this.deletes = false,
  });

  final String title;
  final String hint;
  final String yes;
  final String no;

  /// Whether something is gone after [yes].
  final bool deletes;

  /// Whether the answer is [yes]; closing the sheet is [no].
  static Future<bool> ask(
    BuildContext context, {
    required String title,
    required String hint,
    required String yes,
    required String no,
    bool deletes = false,
  }) async =>
      await showAppSheet<bool>(
        context,
        barrierLabel: no,
        builder: (_) => QuestionSheet(
          title: title,
          hint: hint,
          yes: yes,
          no: no,
          deletes: deletes,
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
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
            style: deletes
                ? largeButton.copyWith(
                    backgroundColor: WidgetStatePropertyAll(colors.newLabel),
                    foregroundColor: WidgetStatePropertyAll(colors.onNewLabel),
                  )
                : largeButton,
            child: Text(yes),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: largeButton.copyWith(
              backgroundColor: WidgetStatePropertyAll(colors.card),
              foregroundColor: WidgetStatePropertyAll(colors.text),
              side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
            ),
            child: Text(no),
          ),
        ],
      ),
    );
  }
}
