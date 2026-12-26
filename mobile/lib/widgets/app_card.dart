import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A card of the design, as wide and as far from its neighbours as its parent makes it. Shape and
/// colours are those of the theme.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.fill,
    this.padding = const EdgeInsets.all(14),
    this.radius = AppRadius.card,
  });

  final Widget child;

  /// Makes the whole card a button.
  final VoidCallback? onTap;

  /// Fills the card and its border instead of the colours of the theme.
  final Color? fill;

  final EdgeInsetsGeometry padding;

  /// Of the corners.
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fill = this.fill;
    Widget content = Padding(padding: padding, child: child);
    if (onTap != null) {
      content = Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AppSpacing.tapTarget,
              minHeight: AppSpacing.tapTarget,
            ),
            child: content,
          ),
        ),
      );
    }
    final shape = Theme.of(context).cardTheme.shape! as RoundedRectangleBorder;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: fill,
      shape: shape.copyWith(
        borderRadius: BorderRadius.circular(radius),
        side: fill == null ? null : BorderSide(color: fill),
      ),
      child: content,
    );
  }
}
