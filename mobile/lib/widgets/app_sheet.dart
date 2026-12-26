import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';
import 'line_icon.dart';

/// A sheet of the design from the bottom. [barrierLabel] says what a tap beside it does.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String barrierLabel,
  required WidgetBuilder builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Theme.of(context).extension<AppColors>()!.background,
  barrierColor: Colors.black.withValues(alpha: 0.45),
  barrierLabel: barrierLabel,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
  ),
  builder: builder,
);

/// Closes a sheet, at the right of its header.
class SheetCloseButton extends StatelessWidget {
  const SheetCloseButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(AppSpacing.tapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
      ),
      icon: LineIcon(LineIcons.close, size: 20, color: colors.text),
    );
  }
}
