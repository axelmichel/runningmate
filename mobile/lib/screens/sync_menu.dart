import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../health/model.dart';
import '../mac/mac_controller.dart';
import '../providers.dart';
import '../providers/provider_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_switch.dart';
import '../widgets/line_icon.dart';
import '../widgets/progress_line.dart';
import 'sync_state.dart';

/// The button beside the title, with a flyout of the syncs: each can be started on its own, and all
/// can be kept in sync.
class SyncMenu extends StatelessWidget {
  const SyncMenu({
    super.key,
    required this.mac,
    required this.providers,
    required this.ofValues,
    required this.started,
  });

  final MacController mac;
  final ProviderController providers;

  /// Whether it stands beside the daily values, which the message then speaks of.
  final bool ofValues;

  /// How many syncs that were started in a flyout are not over; the button spins meanwhile.
  final ValueNotifier<int> started;

  Future<T> _spinning<T>(Future<T> Function() sync) async {
    started.value++;
    try {
      return await sync();
    } finally {
      started.value--;
    }
  }

  /// Reads Apple Health again, exchanges what is new with the paired Mac and says how it went.
  Future<void> _syncDevice(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final texts = Texts.of(context);
    final paired = mac.isPaired;
    final health = mac.health;
    final outcome = await _spinning(mac.readAndSync);
    // It goes on when the iPhone is unlocked.
    if (health.isWaiting) return;
    final updated = ofValues
        ? texts.valuesUpdated
        : switch (health.activities) {
            final found? => texts.updated(found.activities.length),
            null => null,
          };
    _say(
      messenger,
      outcome != null
          ? texts.syncOutcome(outcome)
          : paired
          ? null
          : health.error == null
          ? updated
          : texts.readFailed,
    );
  }

  Future<void> _syncProvider(
    BuildContext context,
    ActivityProvider provider,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final texts = Texts.of(context);
    final result = await _spinning(() => providers.sync(provider));
    _say(messenger, switch (result) {
      (:final problem?, isDone: _) => texts.providerFailed(
        provider.name,
        problem,
      ),
      (problem: null, isDone: true) => texts.providerSynced(provider.name),
      _ => null,
    });
  }

  static void _say(ScaffoldMessengerState messenger, String? message) {
    if (message == null || !messenger.mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final colors = Theme.of(context).extension<AppColors>()!;
    final width = min(
      320.0,
      MediaQuery.sizeOf(context).width - 2 * AppSpacing.page,
    );
    return MenuAnchor(
      consumeOutsideTap: true,
      // Ends where the button does.
      alignmentOffset: Offset(AppSpacing.tapTarget - width, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(colors.card),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 4),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: colors.border),
          ),
        ),
      ),
      menuChildren: [
        SizedBox(
          width: width,
          // Built anew with the screen around the button, which follows what the rows show.
          child: Builder(builder: _rows),
        ),
      ],
      builder: (context, menu, _) => IconButton(
        tooltip: texts.sync,
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: ValueListenableBuilder(
          valueListenable: started,
          builder: (context, running, _) => running > 0
              ? SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.primary,
                  ),
                )
              : LineIcon(LineIcons.refresh, size: 20, color: colors.primary),
        ),
      ),
    );
  }

  Widget _rows(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final health = mac.health;
    final now = health.now();
    final running = isDeviceSyncing(mac);
    final _SyncRow device;
    if (mac.isPaired) {
      final progress = mac.progress;
      device = _SyncRow(
        icon: LineIcons.laptop,
        name: 'Mac',
        detail: running
            ? progress == null
                  ? texts.syncing
                  : texts.syncProgress(progress)
            : macProblem(texts, mac) ?? texts.lastSync(mac.syncedAt, now),
        isRunning: running,
        share: progress == null || progress.total == 0
            ? null
            : progress.done / progress.total,
        onTap: running ? null : () => unawaited(_syncDevice(context)),
      );
    } else {
      final appleHealth = providerOf(Origin.health)!;
      final firstRead = health.firstRead;
      device = _SyncRow(
        icon: appleHealth.icon,
        name: appleHealth.name,
        detail: running
            ? firstRead == null
                  ? texts.syncing
                  : texts.firstRead(firstRead.from)
            : healthAccessProblem(texts, health.access) ??
                  (health.error != null
                      ? texts.readFailed
                      : texts.lastSync(health.readAt, now)),
        isRunning: running,
        share: firstRead?.share,
        onTap: running ? null : () => unawaited(_syncDevice(context)),
      );
    }
    final rows = [
      device,
      for (final provider in providers.providers)
        if (provider.signsIn && providers.isConnected(provider))
          _SyncRow(
            icon: provider.icon,
            name: provider.name,
            detail: providerDetail(texts, providers, provider, now),
            isRunning: providers.stateOf(provider).isSyncing,
            onTap: providers.canSync(provider)
                ? () => unawaited(_syncProvider(context, provider))
                : null,
          ),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows) ...[
          row,
          Divider(height: 1, color: colors.border),
        ],
        MergeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Text(
                    texts.keepAllInSync,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                AppSwitch(
                  value: providers.keepsAllInSync,
                  onChanged: (keeps) =>
                      unawaited(keepAllInSync(context, providers, mac, keeps)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// One sync of the flyout, styled as the rows of the connections.
class _SyncRow extends StatelessWidget {
  const _SyncRow({
    required this.icon,
    required this.name,
    required this.detail,
    required this.isRunning,
    required this.onTap,
    this.share,
  });

  final LineIcons icon;
  final String name;
  final String detail;
  final bool isRunning;

  /// How far it is, if it runs and that can be said.
  final double? share;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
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
                      if (isRunning && share != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: ProgressLine(share),
                        ),
                    ],
                  ),
                ),
                LineIcon(
                  LineIcons.refresh,
                  size: 20,
                  color: onTap == null ? colors.off : colors.primary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
