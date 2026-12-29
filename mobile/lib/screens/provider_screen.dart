import 'dart:async';

import 'package:flutter/material.dart';

import '../health/values.dart';
import '../providers.dart';
import '../providers/provider_controller.dart';
import '../providers/provider_store.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_switch.dart';
import '../widgets/line_icon.dart';
import '../widgets/name_and_detail.dart';
import '../theme/screen_title.dart';
import '../widgets/sport_icon.dart';
import '../widgets/without_function.dart';
import 'key_sheet.dart';
import 'settings_parts.dart';
import 'since_sheet.dart';

/// What is transferred with a provider, and signing in and out there. Of a provider that cannot be
/// connected yet it shows the design, and nothing can be changed.
class ProviderScreen extends StatelessWidget {
  const ProviderScreen(
    this.provider, {
    super.key,
    required this.providers,
    required this.now,
    required this.sync,
  });

  final ActivityProvider provider;
  final ProviderController providers;
  final DateTime Function() now;

  /// Exchanges what is new with the providers.
  final Future<void> Function() sync;

  static Future<void> open(
    BuildContext context,
    ActivityProvider provider, {
    required ProviderController providers,
    required DateTime Function() now,
    required Future<void> Function() sync,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          ProviderScreen(provider, providers: providers, now: now, sync: sync),
    ),
  );

  bool get _canConnect => providers.canConnect(provider);

  /// What the design shows of a provider that cannot be connected yet.
  TransferSettings get _settings => _canConnect
      ? providers.settingsOf(provider)
      : TransferSettings.initial(now()).copyWith(exports: true);

  void _change(BuildContext context, TransferSettings settings) =>
      unawaited(saying(context, providers.change(provider, settings)));

  /// Whether the button of the screen signs in; else it syncs.
  bool get _signsIn {
    final state = providers.stateOf(provider);
    return !state.isConnected || (state.problem?.asksForSignIn ?? false);
  }

  /// Asks for the key of the user's own app first, if that is needed.
  Future<void> _signIn(BuildContext context) async {
    if (await providers.asksForKey(provider)) {
      if (!context.mounted || !await _enterKey(context)) return;
    }
    if (await providers.connect(provider)) await sync();
  }

  /// Returns whether a key was entered and stored.
  Future<bool> _enterKey(BuildContext context) async {
    final change = await KeySheet.open(
      context,
      provider,
      providers.stateOf(provider),
    );
    if (change == null || !context.mounted) return false;
    final key = change.key;
    final isStored = await saying(
      context,
      key == null
          ? providers.removeKey(provider)
          : providers.enterKey(provider, key),
    );
    return key != null && isStored;
  }

  /// Asks first, and says if it did not work.
  Future<void> _signOut(BuildContext context) async {
    final texts = Texts.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.card,
        // Large text does not fit a small iPhone.
        scrollable: true,
        title: Text(texts.signOutTitle(provider.name)),
        content: Text(
          [
            texts.signOutHint(provider.name),
            if (provider.ownApp != null) texts.keyStaysAfterSignOut,
          ].join(' '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(texts.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(texts.signOut),
          ),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await saying(context, providers.disconnect(provider));
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppSpacing.page,
        title: Row(
          spacing: 12,
          children: [
            const AppBackButton(),
            Flexible(
              child: DefaultTextStyle.merge(
                style: theme.textTheme.titleSmall,
                child: ScreenTitle(texts.connections),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        // As tall as the screen at least, with the button at its end.
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  8,
                  AppSpacing.page,
                  0,
                ),
                child: ListenableBuilder(
                  listenable: providers,
                  builder: (context, _) => _content(context, texts),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context, Texts texts) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final settings = _settings;
    final state = providers.stateOf(provider);
    final problem = state.problem;
    // Apple Health is always read.
    final canChange = provider.signsIn && _canConnect;
    final directions = [
      if (provider.canImport || provider.importIsToCome)
        (
          texts.import,
          texts.importFrom(provider.name),
          settings.imports,
          provider.canImport
              ? (bool isOn) => settings.copyWith(imports: isOn)
              : null,
        ),
      if (provider.canExport)
        (
          texts.export,
          texts.exportTo(provider.name),
          settings.exports,
          (bool isOn) => settings.copyWith(exports: isOn),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            spacing: 14,
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.card,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: LineIcon(provider.icon, size: 29, color: colors.text),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        provider.signsIn && !state.isConnected
                            ? texts.connectProvider(provider.name)
                            : provider.name,
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    Text(
                      provider.signsIn
                          ? texts.chooseTransfer
                          : texts.whatIsTransferred,
                      style: theme.textTheme.bodySmall!.copyWith(fontSize: 14),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          child: Column(
            children: [
              for (final (index, (name, detail, isOn, turned))
                  in directions.indexed)
                MergeSemantics(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 68),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      border: index == 0
                          ? null
                          : Border(top: BorderSide(color: colors.border)),
                    ),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(child: NameAndDetail(name, detail)),
                        AppSwitch(
                          value: isOn,
                          onChanged: canChange && turned != null
                              ? (isOn) => _change(context, turned(isOn))
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        // Apple Health has nothing to sign in to, and all of it is read.
        if (provider.signsIn) ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Semantics(
                header: true,
                child: Text(texts.sports, style: theme.textTheme.titleMedium),
              ),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    for (final sport in pickableSports)
                      Expanded(
                        child: _Sport(
                          sport,
                          isPicked: settings.sports.contains(sport),
                          onTap: canChange
                              ? () => _change(
                                  context,
                                  settings.copyWith(
                                    sports: settings.sports.contains(sport)
                                        ? settings.sports.difference({sport})
                                        : {...settings.sports, sport},
                                  ),
                                )
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          _Tappable(
            onTap: canChange
                ? () async {
                    final since = await SinceSheet.open(
                      context,
                      settings.since,
                      last: now(),
                    );
                    if (since == null || !context.mounted) return;
                    // What was changed meanwhile stays.
                    _change(context, _settings.copyWith(since: since));
                  }
                : null,
            child: AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Align(
                  heightFactor: 1,
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(
                          texts.activitiesSince,
                          style: theme.textTheme.bodyMedium!.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          texts.numericDate(settings.since),
                          style: theme.textTheme.bodyMedium!.copyWith(
                            color: colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (state.keyId case final id? when _signsIn)
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SettingsRow(
                texts.clientId,
                value: id,
                isFirst: true,
                onTap: state.isBusy
                    ? null
                    : () => unawaited(_enterKey(context)),
              ),
            ),
          if (problem != null)
            Semantics(
              liveRegion: true,
              child: Text(
                [
                  texts.providerProblemHint(problem, provider.name),
                  if (state.reason case final reason?) '($reason)',
                ].join(' '),
                style: theme.textTheme.bodySmall!.copyWith(
                  height: 19 / 13,
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          Text(
            texts.signInHint(provider.name),
            style: theme.textTheme.bodySmall!.copyWith(height: 19 / 13),
          ),
          const Spacer(),
          if (!_canConnect)
            WithoutFunction(child: _Button(texts.signInAt(provider.name)))
          else if (_signsIn)
            _Tappable(
              onTap: state.isBusy ? null : () => _signIn(context),
              child: _Button(texts.signInAt(provider.name)),
            )
          else
            _Tappable(
              onTap: state.isBusy ? null : sync,
              child: _Button(state.isBusy ? texts.syncing : texts.syncNow),
            ),
          if (state.isConnected)
            OutlinedButton(
              onPressed: () => _signOut(context),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: colors.text,
                side: BorderSide(color: colors.border),
              ),
              child: Text(texts.signOut),
            ),
        ],
      ],
    );
  }
}

/// The large button of the design.
class _Button extends StatelessWidget {
  const _Button(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Container(
      constraints: const BoxConstraints(minHeight: 54),
      padding: const EdgeInsets.all(12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(AppRadius.row),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: theme.textTheme.labelLarge!.copyWith(color: colors.onPrimary),
      ),
    );
  }
}

/// Something of the design that does [onTap]; without it, VoiceOver calls it dimmed.
class _Tappable extends StatelessWidget {
  const _Tappable({required this.onTap, required this.child, this.isSelected});

  final VoidCallback? onTap;
  final bool? isSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      enabled: onTap != null,
      selected: isSelected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    ),
  );
}

class _Sport extends StatelessWidget {
  const _Sport(this.family, {required this.isPicked, required this.onTap});

  final SportFamily family;
  final bool isPicked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final sport = switch (family) {
      SportFamily.cycling => 'biking',
      _ => family.name,
    };
    return _Tappable(
      onTap: onTap,
      isSelected: isPicked,
      child: Container(
        constraints: const BoxConstraints(minHeight: 84),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: colors.card,
          border: Border.all(
            color: isPicked ? colors.primary : colors.border,
            width: 2,
          ),
          borderRadius: BorderRadius.circular(AppRadius.row),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            LineIcon(
              SportIcon.iconOf(sport, colors),
              size: 26,
              color: SportIcon.colorOf(sport, colors),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                Texts.of(context).sport(sport),
                style: theme.textTheme.bodyMedium!.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
