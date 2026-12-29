import 'package:flutter/material.dart';

import '../health/model.dart';
import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_text_field.dart';
import 'settings_parts.dart';

/// Adds, changes and clears the title and the description of an activity. Closing it changes
/// nothing.
class CaptionSheet extends StatefulWidget {
  const CaptionSheet(this.activity, {super.key});

  final Workout activity;

  /// The sheet closes with what was typed: if that cannot be stored, the screen below says so.
  static Future<void> open(
    BuildContext context,
    Workout activity,
    MacController mac,
  ) async {
    final typed = await showAppSheet<Map<CaptionPart, String>>(
      context,
      barrierLabel: Texts.of(context).closeUnchanged,
      builder: (_) => CaptionSheet(activity),
    );
    if (typed != null && context.mounted) {
      await saying(context, mac.describe(activity, typed));
    }
  }

  @override
  State<CaptionSheet> createState() => _CaptionSheetState();
}

class _CaptionSheetState extends State<CaptionSheet> {
  late final _fields = {
    for (final part in [CaptionPart.title, CaptionPart.comment])
      part: TextEditingController(text: widget.activity.caption[part]),
  };

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  /// Only what was edited: the rest can have changed on the Mac meanwhile.
  void _done() => Navigator.of(context).pop({
    for (final MapEntry(key: part, value: field) in _fields.entries)
      if (field.text != (widget.activity.caption[part] ?? '')) part: field.text,
  });

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        20,
        AppSpacing.page,
        // The keyboard covers the home indicator.
        keyboard > 0
            ? keyboard + 16
            : MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          SheetHeader(
            texts.titleAndDescription,
            closeLabel: texts.closeUnchanged,
            onClose: () => Navigator.of(context).pop(),
          ),
          for (final MapEntry(key: part, value: field) in _fields.entries)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                // The field says it to VoiceOver.
                ExcludeSemantics(
                  child: Text(
                    texts.captionPart(part),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                AppTextField(
                  label: texts.captionPart(part),
                  controller: field,
                  // What it is called without a title.
                  hint: part == CaptionPart.title
                      ? texts.sport(widget.activity.sport)
                      : null,
                  lines: part == CaptionPart.title ? 1 : 4,
                ),
              ],
            ),
          FilledButton(
            onPressed: _done,
            style: largeButton.copyWith(
              backgroundColor: WidgetStatePropertyAll(colors.primary),
              foregroundColor: WidgetStatePropertyAll(colors.onPrimary),
            ),
            child: Text(texts.done),
          ),
        ],
      ),
    );
  }
}
