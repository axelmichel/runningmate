import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';

/// A field for words of the user. What it is for stands above it; [label] says it to VoiceOver.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.lines = 1,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;

  /// An example, as long as it is empty.
  final String? hint;

  /// How high it is at least. With more than one it takes several lines and grows with them.
  final int lines;
  final ValueChanged<String>? onChanged;

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.row),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final isLong = lines > 1;
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        minLines: isLong ? lines : null,
        maxLines: isLong ? null : 1,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: isLong
            ? TextInputAction.newline
            : TextInputAction.done,
        // The keyboard for several lines has no key that closes it.
        onTapOutside: isLong
            ? (_) => FocusManager.instance.primaryFocus?.unfocus()
            : null,
        style: theme.textTheme.bodyMedium!.copyWith(color: colors.text),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: theme.textTheme.bodyMedium!.copyWith(
            color: colors.textMuted,
          ),
          filled: true,
          fillColor: colors.card,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 15,
          ),
          enabledBorder: _border(colors.border),
          focusedBorder: _border(colors.primary),
        ),
      ),
    );
  }
}
