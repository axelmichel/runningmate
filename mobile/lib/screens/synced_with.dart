import 'package:flutter/material.dart';

import '../health/model.dart';
import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/synced_mark.dart';
import '../widgets/without_function.dart';
import 'pairing_screen.dart';

/// Where the activity is: its source, and what the exchange with the Mac made of it. The other rows
/// cannot connect yet, and say nothing about the activity.
class SyncedWith extends StatelessWidget {
  const SyncedWith(
    this.activity, {
    super.key,
    required this.mac,
    required this.now,
  });

  final Workout activity;
  final MacController mac;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final source = activity.origin.source;
    final (icon, detail) = switch (source) {
      Origin.health => (
        LineIcons.heart,
        // Not known if it is only there on another iPhone.
        activity.sourceName.isEmpty ? null : texts.from(activity.sourceName),
      ),
      'garmin' => (LineIcons.watch, null),
      'strava' => (LineIcons.mountain, null),
      _ => (LineIcons.folder, null),
    };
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
              icon: icon,
              name: texts.sourceName(source),
              detail: detail,
              trailing: const _SourceLabel(),
            ),
          ),
          ListenableBuilder(
            listenable: mac,
            builder: (context, _) => _onMac(context, texts),
          ),
          for (final (icon, other) in [
            (LineIcons.watch, 'garmin'),
            (LineIcons.mountain, 'strava'),
          ])
            if (other != source)
              WithoutFunction(
                child: _Row(
                  icon: icon,
                  name: texts.sourceName(other),
                  trailing: const _Connect(),
                ),
              ),
        ],
      ),
    );
  }

  Widget _onMac(BuildContext context, Texts texts) {
    final name = texts.runningMateOnMac;
    if (mac.isPaired) {
      final state = texts.onMac(activity.mac, now());
      return MergeSemantics(
        child: _Row(
          icon: LineIcons.laptop,
          name: name,
          detail: state,
          trailing: activity.mac?.state == MacState.there
              ? const SyncedMark('')
              : const SizedBox.shrink(),
        ),
      );
    }
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: () => PairingScreen.open(context, mac),
          child: _Row(
            icon: LineIcons.laptop,
            name: name,
            trailing: const _Connect(),
          ),
        ),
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
