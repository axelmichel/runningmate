import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';

/// Picks one of a few, all of them in sight; none is picked if [selected] is null.
class ChoiceChips<T> extends StatelessWidget {
  const ChoiceChips({
    super.key,
    required this.choices,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String label)> choices;
  final T? selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (choice, label) in choices)
          Semantics(
            button: true,
            selected: choice == selected,
            inMutuallyExclusiveGroup: true,
            child: Material(
              color: choice == selected ? colors.primary : colors.card,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(13),
                side: BorderSide(
                  color: choice == selected ? colors.primary : colors.border,
                ),
              ),
              child: InkWell(
                onTap: () => onChanged(choice),
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.tapTarget,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      label,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: choice == selected
                            ? colors.onPrimary
                            : colors.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
