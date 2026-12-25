import 'dart:async';

import 'package:flutter/material.dart';

import '../health/health_controller.dart';
import '../mac/mac_controller.dart';
import '../profile/profile_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/running_mate_mark.dart';
import '../widgets/synced_mark.dart';
import '../widgets/without_function.dart';
import 'match_screen.dart';
import 'pairing_screen.dart';
import 'settings_screen.dart';

/// The connections: the Mac, and the sources of activities. Everything but the Mac and Apple Health
/// comes later.
class ConnectionsCards extends StatefulWidget {
  const ConnectionsCards({
    super.key,
    required this.health,
    required this.mac,
    required this.profile,
  });

  final HealthController health;
  final MacController mac;
  final ProfileController profile;

  @override
  State<ConnectionsCards> createState() => _ConnectionsCardsState();
}

class _ConnectionsCardsState extends State<ConnectionsCards> {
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
    final readAt = widget.health.readAt;
    Widget section(String title) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        header: true,
        child: Text(title, style: theme.textTheme.titleMedium),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.betweenCards,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Semantics(
                  header: true,
                  child: Text(
                    texts.connections,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: texts.settings,
              onPressed: () => SettingsScreen.open(
                context,
                profile: widget.profile,
                mac: widget.mac,
              ),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(AppSpacing.tapTarget),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: colors.card,
                side: BorderSide(color: colors.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
              icon: LineIcon(
                LineIcons.settings,
                size: 20,
                color: colors.primary,
              ),
            ),
          ],
        ),
        _MacCard(mac: widget.mac, now: widget.health.now()),
        section(texts.connected),
        MergeSemantics(
          child: _Connection(
            icon: LineIcons.heart,
            name: 'Apple Health',
            detail: texts.importedAt(readAt, widget.health.now()),
            // Before anything was read it is not known whether that is allowed.
            trailing: readAt == null
                ? const SizedBox.shrink()
                : SyncedMark(texts.connected),
          ),
        ),
        section(texts.add),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.betweenRows,
          children: [
            for (final (icon, name, detail, action) in [
              (
                LineIcons.watch,
                'Garmin Connect',
                texts.importAndExport,
                texts.connect,
              ),
              (
                LineIcons.mountain,
                'Strava',
                texts.importAndExport,
                texts.connect,
              ),
              (
                LineIcons.folder,
                texts.files,
                texts.importFromFolder,
                texts.choose,
              ),
            ])
              WithoutFunction(
                child: _Connection(
                  icon: icon,
                  name: name,
                  detail: detail,
                  trailing: _Action(action),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// The iPhone, the Mac and what is between them.
class _MacCard extends StatelessWidget {
  const _MacCard({required this.mac, required this.now});

  final MacController mac;
  final DateTime now;

  /// Asks first, and says if it did not work.
  Future<void> _disconnect(BuildContext context) async {
    final texts = Texts.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.card,
        title: Text(texts.disconnectTitle),
        content: Text(texts.disconnectHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(texts.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(texts.disconnect),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await mac.disconnect();
    } on Exception {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(texts.disconnectFailed)));
    }
  }

  /// What is known of the last exchange, and what to do or when it was.
  (String, String) _state(Texts texts) {
    final syncedAt = mac.syncedAt;
    final lastSync = texts.lastSync(syncedAt, now);
    if (!mac.isPaired) {
      return mac.outcome is DisconnectedByMac
          ? (texts.disconnectedByMac, texts.pairAgain)
          : (texts.notPaired, texts.whyPair);
    }
    if (mac.isSyncing) return (texts.syncing, texts.syncingBoth);
    return switch (mac.outcome) {
      SyncDone() || null when mac.comparison != null => (
        texts.whatApplies,
        texts.howManyDiffer(mac.comparison!.differences.length),
      ),
      SyncDone() when mac.details == DetailsMatch.failed => (
        texts.notAllSynced,
        lastSync,
      ),
      SyncDone(exchanged: (failed: 0, sent: _, received: _, deleted: _))
          when syncedAt != null =>
        (texts.allSynced, texts.syncedInWifi(syncedAt, now)),
      SyncDone() => (texts.notAllSynced, lastSync),
      MacNotReached() => (texts.macNotReached, lastSync),
      HealthNotRead() => (texts.healthNotRead, lastSync),
      SyncFailed() => (texts.syncFailed, lastSync),
      DisconnectedByMac() || null => (texts.macPaired, lastSync),
    };
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final (title, detail) = _state(texts);
    final filled = FilledButton.styleFrom(
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: theme.textTheme.labelLarge!.copyWith(fontSize: 15),
      disabledBackgroundColor: colors.primary,
      disabledForegroundColor: colors.onPrimary,
    );
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          const Row(
            children: [
              _Device(LineIcons.phone, 'iPhone'),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: RunningMateMark(width: 148),
                ),
              ),
              _Device(LineIcons.laptop, 'Mac'),
            ],
          ),
          Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              spacing: 2,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  detail,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (mac.comparison != null)
            OutlinedButton(
              onPressed: () =>
                  MatchScreen.open(context, mac, from: texts.connections),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                side: BorderSide(color: colors.border),
                textStyle: theme.textTheme.labelLarge!.copyWith(fontSize: 15),
              ),
              child: Text(texts.chooseDetails, textAlign: TextAlign.center),
            ),
          if (mac.isPaired)
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: mac.isSyncing ? null : mac.readAndSync,
                    style: filled,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        mac.isSyncing ? texts.syncing : texts.syncNow,
                      ),
                    ),
                  ),
                ),
                OutlinedButton(
                  onPressed: () => _disconnect(context),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    foregroundColor: colors.text,
                    side: BorderSide(color: colors.border),
                    textStyle: theme.textTheme.bodyMedium!.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  child: Text(texts.disconnect),
                ),
              ],
            )
          else
            FilledButton(
              onPressed: () => PairingScreen.open(context, mac),
              style: filled,
              child: Text(texts.pair),
            ),
        ],
      ),
    );
  }
}

class _Device extends StatelessWidget {
  const _Device(this.icon, this.name);

  final LineIcons icon;
  final String name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return SizedBox(
      width: 76,
      child: Column(
        spacing: 8,
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.background,
              border: Border.all(color: colors.border),
              borderRadius: BorderRadius.circular(17),
            ),
            child: LineIcon(icon, size: 26, color: colors.text, stroke: 1.75),
          ),
          Text(
            name,
            style: theme.textTheme.bodyMedium!.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// A source of activities.
class _Connection extends StatelessWidget {
  const _Connection({
    required this.icon,
    required this.name,
    required this.detail,
    required this.trailing,
  });

  final LineIcons icon;
  final String name;
  final String detail;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        spacing: 12,
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(13),
            ),
            child: LineIcon(icon, size: 22, color: colors.text),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(name, style: theme.textTheme.titleSmall),
                Text(detail, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

/// The button of the drafts for what cannot be connected yet.
class _Action extends StatelessWidget {
  const _Action(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Container(
      constraints: const BoxConstraints(
        minHeight: AppSpacing.tapTarget,
        // Large text leaves some room for the name.
        maxWidth: 124,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: theme.textTheme.labelLarge!.copyWith(
              fontSize: 14,
              color: colors.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}
