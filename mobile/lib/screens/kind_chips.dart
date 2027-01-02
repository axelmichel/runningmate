import 'package:flutter/material.dart';

import '../health/model.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';

/// Picks one kind of daily value; the row scrolls sideways, up to the edges of the screen.
class KindChips extends StatefulWidget {
  const KindChips({
    super.key,
    required this.kinds,
    required this.selected,
    required this.onChanged,
  });

  final List<HealthKind> kinds;
  final HealthKind selected;
  final ValueChanged<HealthKind> onChanged;

  @override
  State<KindChips> createState() => _KindChipsState();
}

class _KindChipsState extends State<KindChips> {
  final _selected = GlobalKey();

  /// The selected one can lie outside of the screen at first.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selected.currentContext;
      if (chip != null) {
        Scrollable.of(chip).position.ensureVisible(
          chip.findRenderObject()!,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final texts = Texts.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      child: Row(
        spacing: 8,
        children: [
          for (final kind in widget.kinds)
            Semantics(
              key: kind == widget.selected ? _selected : null,
              button: true,
              selected: kind == widget.selected,
              inMutuallyExclusiveGroup: true,
              child: Material(
                color: kind == widget.selected ? colors.primary : colors.card,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                  side: BorderSide(
                    color: kind == widget.selected
                        ? colors.primary
                        : colors.border,
                  ),
                ),
                child: InkWell(
                  onTap: () => widget.onChanged(kind),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSpacing.tapTarget,
                      minWidth: AppSpacing.tapTarget,
                    ),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 15),
                        child: Text(
                          texts.kindName(kind),
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: kind == widget.selected
                                ? colors.onPrimary
                                : colors.text,
                          ),
                        ),
                      ),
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
