import 'package:flutter/material.dart';

import '../providers.dart';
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

/// What is transferred with a provider, and signing in there. Nothing of it can be changed yet.
class ProviderScreen extends StatelessWidget {
  const ProviderScreen(this.provider, {super.key, required this.now});

  final ActivityProvider provider;
  final DateTime Function() now;

  static Future<void> open(
    BuildContext context,
    ActivityProvider provider, {
    required DateTime Function() now,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ProviderScreen(provider, now: now)),
  );

  /// The sports of the design, and whether it shows them picked.
  static const _sports = [
    ('running', true),
    ('biking', true),
    ('walking', false),
  ];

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
                child: _content(context, texts),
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
    final today = now();
    final directions = [
      if (provider.canImport)
        (texts.import, texts.importFrom(provider.name), true),
      if (provider.canExport)
        (texts.export, texts.exportTo(provider.name), true),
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
                        provider.signsIn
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
              for (final (index, (name, detail, isOn)) in directions.indexed)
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
                        AppSwitch(value: isOn, onChanged: null),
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
                    for (final (sport, isPicked) in _sports)
                      Expanded(child: _Sport(sport, isPicked: isPicked)),
                  ],
                ),
              ),
            ],
          ),
          WithoutFunction(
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
                          texts.numericDate(
                            DateTime(today.year, today.month, today.day - 30),
                          ),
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
          Text(
            texts.signInHint(provider.name),
            style: theme.textTheme.bodySmall!.copyWith(height: 19 / 13),
          ),
          const Spacer(),
          WithoutFunction(
            child: Container(
              constraints: const BoxConstraints(minHeight: 54),
              padding: const EdgeInsets.all(12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary,
                borderRadius: BorderRadius.circular(AppRadius.row),
              ),
              child: Text(
                texts.signInAt(provider.name),
                textAlign: TextAlign.center,
                style: theme.textTheme.labelLarge!.copyWith(
                  color: colors.onPrimary,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Sport extends StatelessWidget {
  const _Sport(this.sport, {required this.isPicked});

  final String sport;
  final bool isPicked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return WithoutFunction(
      child: Semantics(
        selected: isPicked,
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
      ),
    );
  }
}
