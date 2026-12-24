import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/without_function.dart';

/// Where the activity is. Only its source is known; the rows below it cannot connect yet, and say
/// nothing about the activity.
class SyncedWith extends StatelessWidget {
  const SyncedWith(this.sourceName, {super.key});

  final String sourceName;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(texts.syncedWith, style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 6),
          MergeSemantics(
            child: _Row(
              icon: LineIcons.heart,
              name: 'Apple Health',
              detail: texts.from(sourceName),
              trailing: const _SourceLabel(),
            ),
          ),
          for (final (icon, name) in [
            (LineIcons.laptop, texts.runningMateOnMac),
            (LineIcons.watch, 'Garmin Connect'),
            (LineIcons.mountain, 'Strava'),
          ])
            WithoutFunction(
              child: _Row(icon: icon, name: name, trailing: const _Connect()),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.name,
    this.detail,
    required this.trailing,
  });

  final LineIcons icon;
  final String name;
  final String? detail;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Container(
      constraints: const BoxConstraints(minHeight: 61),
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        spacing: 12,
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(11),
            ),
            child: LineIcon(icon, size: 19, color: colors.text),
          ),
          Expanded(
            // What does not fit next to the name goes below it.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 6,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.bodyMedium!.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (detail case final detail?)
                      Text(detail, style: theme.textTheme.bodySmall),
                  ],
                ),
                trailing,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceLabel extends StatelessWidget {
  const _SourceLabel();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        Texts.of(context).source,
        style: theme.textTheme.labelMedium!.copyWith(
          fontWeight: FontWeight.w600,
          color: colors.textMutedOnSurface,
        ),
      ),
    );
  }
}

/// The button of the drafts for what is not connected.
class _Connect extends StatelessWidget {
  const _Connect();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            Texts.of(context).connect,
            style: theme.textTheme.labelLarge!.copyWith(
              fontSize: 14,
              color: colors.primary,
            ),
          ),
        ),
      ),
    );
  }
}
