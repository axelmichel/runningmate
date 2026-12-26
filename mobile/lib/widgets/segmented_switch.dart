import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';

/// Picks one of a few values side by side, such as day, week and month.
class SegmentedSwitch<T> extends StatelessWidget {
  const SegmentedSwitch({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.columns,
    this.quiet = false,
    this.unavailable = const {},
  });

  /// The values with their labels, from left to right.
  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  /// How many stand side by side, for a number of segments that is not fixed; null for all.
  final int? columns;

  /// Marks the selected segment without the main colour.
  final bool quiet;

  /// Values that cannot be picked yet. They look like the others; VoiceOver says they are dimmed.
  final Set<T> unavailable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final perRow = columns ?? segments.length;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.segmentedOuter),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          for (var i = 0; i < segments.length; i += perRow)
            Row(
              spacing: 4,
              children: [
                for (var j = i; j < i + perRow; j++)
                  Expanded(
                    child: j < segments.length
                        ? _segment(context, segments[j])
                        : const SizedBox(),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, (T, String) segment) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final (value, label) = segment;
    return Semantics(
      button: true,
      enabled: !unavailable.contains(value),
      selected: value == selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: value == selected
            ? (quiet ? colors.selectedOnSurface : colors.primary)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.segmentedInner),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: unavailable.contains(value) ? null : () => onChanged(value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSpacing.tapTarget),
            // As high as the label needs, not as high as there is room.
            child: Center(
              heightFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      fontSize: quiet ? 14 : 15,
                      fontWeight: value == selected && !quiet
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: value == selected
                          ? (quiet ? colors.text : colors.onPrimary)
                          : colors.textMutedOnSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
