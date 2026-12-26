import 'dart:async';

import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';

/// The title of a tab, as a heading.
class TabTitle extends StatelessWidget {
  const TabTitle(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // As high as with a button beside it.
    constraints: const BoxConstraints(minHeight: AppSpacing.tapTarget),
    child: Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Semantics(
          container: true,
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.headlineMedium),
        ),
      ),
    ),
  );
}

/// The title of a tab, how long ago its content was read, and a button beside them.
class TabHeader extends StatefulWidget {
  const TabHeader({
    super.key,
    required this.title,
    required this.readAt,
    required this.readAgo,
    required this.now,
    required this.action,
  });

  final String title;

  /// Null before the first successful read.
  final DateTime? readAt;

  /// Says how long ago that was, seen now.
  final String Function(DateTime readAt, DateTime now) readAgo;
  final DateTime Function() now;
  final Widget action;

  @override
  State<TabHeader> createState() => _TabHeaderState();
}

class _TabHeaderState extends State<TabHeader> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    // Keeps "… ago" true while the screen stays open.
    _clock = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final readAt = widget.readAt;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Semantics(
                  container: true,
                  header: true,
                  child: Text(
                    widget.title,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
              ),
              if (readAt != null)
                Text(
                  widget.readAgo(readAt, widget.now()),
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        IconButtonTheme(
          data: IconButtonThemeData(
            style: IconButton.styleFrom(
              fixedSize: const Size.square(AppSpacing.tapTarget),
              foregroundColor: colors.primary,
              backgroundColor: colors.card,
              side: BorderSide(color: colors.border),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
            ),
          ),
          child: widget.action,
        ),
      ],
    );
  }
}
