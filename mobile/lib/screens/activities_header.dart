import 'dart:async';

import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';

/// The title of the activities, how long ago they were read, and a button beside them.
class ActivitiesHeader extends StatefulWidget {
  const ActivitiesHeader({
    super.key,
    required this.readAt,
    required this.now,
    required this.action,
  });

  /// Null before the first successful read.
  final DateTime? readAt;
  final DateTime Function() now;
  final Widget action;

  @override
  State<ActivitiesHeader> createState() => _ActivitiesHeaderState();
}

class _ActivitiesHeaderState extends State<ActivitiesHeader> {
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
    final texts = Texts.of(context);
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
                    texts.workouts,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
              ),
              if (readAt != null)
                Text(
                  texts.readAgo(readAt, widget.now()),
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
