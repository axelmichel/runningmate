import 'package:flutter/material.dart';

import '../theme/colors.dart';
import 'app_card.dart';
import 'name_and_detail.dart';

/// Picks one of a few values below each other in a card.
class RadioRows<T> extends StatelessWidget {
  const RadioRows({
    super.key,
    required this.rows,
    required this.selected,
    required this.onChanged,
    this.minHeight = 56,
  });

  /// The values with their name and what they mean, if that is not clear.
  final List<(T, String, String?)> rows;
  final T selected;
  final ValueChanged<T> onChanged;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (final (index, (value, name, detail)) in rows.indexed)
            MergeSemantics(
              child: Semantics(
                checked: value == selected,
                inMutuallyExclusiveGroup: true,
                child: InkWell(
                  onTap: () => onChanged(value),
                  child: Container(
                    constraints: BoxConstraints(minHeight: minHeight),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: index == 0
                          ? null
                          : Border(top: BorderSide(color: colors.border)),
                    ),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(child: NameAndDetail(name, detail)),
                        Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: value == selected
                                ? Border.all(color: colors.primary, width: 7)
                                : Border.all(color: colors.off, width: 2),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
