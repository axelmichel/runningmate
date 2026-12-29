import 'dart:async';

import 'package:flutter/material.dart';

import '../health/health_controller.dart';
import '../mac/mac_controller.dart';
import '../mac/mac_link.dart' show DailyValuesState;
import '../open_link.dart';
import '../providers.dart';
import '../providers/provider_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import '../widgets/progress_line.dart';
import '../widgets/running_mate_mark.dart';
import '../widgets/synced_mark.dart';
import '../widgets/without_function.dart';
import 'delete_sheet.dart';
import 'match_screen.dart';
import 'pairing_screen.dart';
import 'provider_screen.dart';
import 'settings_parts.dart';
import 'tab_header.dart';

/// The connections: the Mac, and the providers of activities. Files come later.
class ConnectionsCards extends StatefulWidget {
  const ConnectionsCards({
    super.key,
    required this.health,
    required this.mac,
    required this.providers,
  });

  final HealthController health;
  final MacController mac;
  final ProviderController providers;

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
    final all = widget.providers.providers;
    final connected = [
      for (final provider in all)
        // Who needs no sign-in is connected from the start.
        if (!provider.signsIn || widget.providers.isConnected(provider))
          provider,
    ];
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
        TabTitle(texts.connections),
        _MacCard(mac: widget.mac, now: widget.health.now()),
        if (widget.mac.isPaired)
          _DailyValuesCard(widget.mac, now: widget.health.now()),
        if (connected.isNotEmpty) ...[
          section(texts.connected),
          _rows([
            for (final provider in connected)
              provider.signsIn
                  ? _signedIn(texts, provider)
                  : _appleHealth(texts, provider),
          ]),
        ],
        section(texts.add),
        _rows([
          for (final provider in all)
            if (!connected.contains(provider))
              _Connection(
                icon: provider.icon,
                name: provider.name,
                // Why signing in did not work.
                detail: switch (widget.providers.stateOf(provider).problem) {
                  final problem? => texts.providerProblem(problem),
                  null => _directions(texts, provider),
                },
                trailing: _Action(texts.connect),
                onTap: () => _open(provider),
              ),
          WithoutFunction(
            child: _Connection(
              icon: LineIcons.folder,
              name: texts.files,
              detail: texts.importFromFolder,
              trailing: _Action(texts.choose),
            ),
          ),
        ]),
      ],
    );
  }

  Widget _rows(List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.betweenRows,
    children: rows,
  );

  String _directions(Texts texts, ActivityProvider provider) => texts
      .directions(canImport: provider.canImport, canExport: provider.canExport);

  void _open(ActivityProvider provider) => ProviderScreen.open(
    context,
    provider,
    providers: widget.providers,
    now: widget.health.now,
    sync: widget.providers.readAll,
  );

  /// The row of a provider the user signed in to: what is transferred and when it last was, or why it
  /// was not.
  Widget _signedIn(Texts texts, ActivityProvider provider) {
    final state = widget.providers.stateOf(provider);
    final settings = widget.providers.settingsOf(provider);
    final hasSports = settings.sports.isNotEmpty;
    final problem = state.problem;
    final transfers = hasSports && (settings.imports || settings.exports);
    return MergeSemantics(
      child: _Connection(
        icon: provider.icon,
        name: provider.name,
        detail: state.isBusy
            ? texts.syncing
            : problem != null
            ? texts.providerProblem(problem)
            : transfers
            ? texts.importedAt(
                texts.directions(
                  canImport: settings.imports,
                  canExport: settings.exports,
                ),
                state.syncedAt,
                widget.health.now(),
              )
            : texts.nothingTransferred,
        trailing: problem?.asksForSignIn ?? false
            ? _Action(texts.signIn)
            : problem == null
            ? SyncedMark(texts.connected)
            : const SizedBox.shrink(),
        onTap: () => _open(provider),
      ),
    );
  }

  /// The row of Apple Health, the only provider without sign-in: it says how the access is, and
  /// leads to the settings of iOS while that may be missing.
  Widget _appleHealth(Texts texts, ActivityProvider provider) {
    final health = widget.health;
    final access = health.access;
    final problem = switch (access) {
      HealthAccess.denied => texts.noHealthAccess,
      HealthAccess.doubtful => texts.healthAccessMayBeMissing,
      HealthAccess.given || HealthAccess.unknown => null,
    };
    return MergeSemantics(
      child: _Connection(
        icon: provider.icon,
        name: provider.name,
        detail:
            problem ??
            texts.importedAt(
              _directions(texts, provider),
              health.readAt,
              health.now(),
            ),
        note: problem == null ? null : texts.healthAccessPath,
        trailing: problem != null
            ? _Action(texts.settings)
            : access == HealthAccess.given
            ? SyncedMark(texts.connected)
            : const SizedBox.shrink(),
        onTap: problem != null
            ? SystemSettings.of(context)
            : () => _open(provider),
      ),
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
        // Large text does not fit a small iPhone.
        scrollable: true,
        title: Text(texts.disconnectTitle),
        content: Text(
          texts.disconnectHint(hasDailyValues: mac.mayHaveDailyValues),
        ),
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
      SyncDone(isComplete: true) when syncedAt != null => (
        texts.allSynced,
        texts.syncedInWifi(syncedAt, now),
      ),
      SyncDone() => (texts.notAllSynced, lastSync),
      final MacNotReached missed => (texts.whyNotReached(missed), lastSync),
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
    final progress = mac.isSyncing ? mac.progress : null;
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
                if (progress == null)
                  Text(
                    detail,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
          // Not in the live region, which would read out every step.
          if (progress != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text(
                  texts.syncProgress(progress),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                ProgressLine(
                  progress.total == 0 ? null : progress.done / progress.total,
                ),
              ],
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
                ConstrainedBox(
                  // Large text leaves some room for the other one.
                  constraints: const BoxConstraints(maxWidth: 140),
                  child: OutlinedButton(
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
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(texts.disconnect),
                    ),
                  ),
                ),
              ],
            )
          else
            FilledButton(
              onPressed: () =>
                  PairingScreen.open(context, mac, from: texts.connections),
              style: filled,
              child: Text(texts.pair),
            ),
        ],
      ),
    );
  }
}

/// The switch for the daily values. Turned off, it asks what becomes of those on the Mac.
class _DailyValuesCard extends StatelessWidget {
  const _DailyValuesCard(this.mac, {required this.now});

  final MacController mac;
  final DateTime now;

  Future<void> _set(BuildContext context, bool sends) async {
    if (!await saying(context, mac.setSendsDailyValues(sends))) return;
    if (sends || !mac.mayHaveDailyValues || !context.mounted) return;
    final texts = Texts.of(context);
    final deletes = await DeleteSheet.isSure(
      context,
      title: texts.deleteDailyValuesTitle,
      hint: texts.deleteDailyValuesHint,
      keep: texts.keep,
    );
    if (deletes && context.mounted) {
      await saying(context, mac.deleteDailyValues());
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return SwitchCard(
      texts.sendDailyValues,
      texts.sendDailyValuesHint,
      status: _status(context, texts),
      value: mac.sendsDailyValues,
      onChanged: (sends) => _set(context, sends),
    );
  }

  /// How they stand on the Mac; that its app is too old for them stands out.
  Widget _status(BuildContext context, Texts texts) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final style = theme.textTheme.bodySmall!.copyWith(
      height: 18 / 13,
      fontWeight: FontWeight.w500,
      color: colors.text,
    );
    if (mac.isToDeleteDailyValues) {
      return Text(texts.dailyValuesToDelete, style: style);
    }
    final dailyValues = mac.dailyValues;
    final text = Text(texts.dailyValuesOnMac(dailyValues, now), style: style);
    if (dailyValues.state != DailyValuesState.tooOld) return text;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.partly.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          LineIcon(LineIcons.warning, size: 18, color: colors.partly),
          Expanded(child: text),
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
    this.note,
    this.onTap,
  });

  final LineIcons icon;
  final String name;
  final String detail;
  final Widget trailing;

  /// Said across the whole width below.
  final String? note;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final note = this.note;
    final row = Row(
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
    );
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: note == null
          ? row
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                row,
                Text(note, style: theme.textTheme.bodySmall),
              ],
            ),
    );
  }
}

/// The button of the drafts; its row does what it says.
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
