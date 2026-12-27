import 'dart:async';

import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../mac/mac_pairing.dart';
import '../mac/pairing_keys.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/screen_title.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_card.dart';
import '../widgets/running_mate_mark.dart';
import 'delete_sheet.dart';
import 'match_screen.dart';
import 'settings_parts.dart';

/// Shows a code to enter on the Mac, and how the pairing goes.
class PairingScreen extends StatefulWidget {
  const PairingScreen(
    this.mac, {
    super.key,
    required this.from,
    this.newCode = randomCode,
  });

  final MacController mac;

  /// What the screen before is called, which back leads to.
  final String from;

  /// Makes up the code to show.
  final String Function() newCode;

  static Future<void> open(
    BuildContext context,
    MacController mac, {
    required String from,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PairingScreen(mac, from: from)),
  );

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  late MacPairing _pairing = _begin();

  MacPairing _begin() => MacPairing(
    widget.mac.access,
    onPaired: widget.mac.pair,
    now: widget.mac.health.now,
    newCode: widget.newCode,
  )..addListener(_ask);

  /// Asks once, as soon as the Mac is paired.
  Future<void> _ask() async {
    if (_pairing.status != PairingStatus.paired) return;
    _pairing.removeListener(_ask);
    final texts = Texts.of(context);
    final sends = await QuestionSheet.ask(
      context,
      title: texts.dailyValuesTitle,
      hint: texts.dailyValuesHint,
      yes: texts.send,
      no: texts.doNotSend,
    );
    if (!mounted) return;
    if (sends) await saying(context, widget.mac.setSendsDailyValues(true));
    if (!mounted) return;
    // It can have been found behind the question.
    _choose();
  }

  @override
  void initState() {
    super.initState();
    widget.mac.addListener(_choose);
  }

  /// Goes on with what differs between the two, once the first exchange found that.
  void _choose() {
    if (widget.mac.comparison == null) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    unawaited(
      MatchScreen.open(context, widget.mac, from: widget.from, replaces: true),
    );
  }

  void _newCode() {
    final old = _pairing;
    setState(() => _pairing = _begin());
    old.dispose();
  }

  @override
  void dispose() {
    widget.mac.removeListener(_choose);
    _pairing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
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
        child: ListenableBuilder(
          listenable: _pairing,
          // As tall as the screen at least, with the buttons at its end.
          builder: (context, _) => CustomScrollView(
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    18,
                    AppSpacing.page,
                    0,
                  ),
                  child: _content(texts, theme, colors),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(Texts texts, ThemeData theme, AppColors colors) {
    final status = _pairing.status;
    final paired = status == PairingStatus.paired;
    final hint = Text(
      texts.pairingHint(status),
      textAlign: TextAlign.center,
      style: theme.textTheme.bodySmall!.copyWith(height: 19 / 13),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: [
        const Center(child: RunningMateMark(width: 268)),
        Column(
          spacing: 6,
          children: [
            Semantics(
              header: true,
              child: Text(
                paired ? texts.macPaired : texts.pairTitle,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall!.copyWith(fontSize: 26),
              ),
            ),
            if (paired)
              hint
            else
              Text(
                texts.enterCode,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall!.copyWith(fontSize: 15),
              ),
          ],
        ),
        if (!paired) ...[
          _Code(_pairing.code, counts: !status.isOver),
          _Steps(texts.pairingSteps),
          hint,
        ],
        const Spacer(),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (paired)
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(54),
                ),
                child: Text(texts.done),
              )
            else ...[
              Semantics(
                container: true,
                liveRegion: true,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 54),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(AppRadius.row),
                  ),
                  child: Text(
                    texts.pairingStatus(status, _pairing.triesLeft),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.textMutedOnSurface,
                    ),
                  ),
                ),
              ),
              TextButton(
                onPressed: _newCode,
                style: TextButton.styleFrom(
                  textStyle: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                child: Text(texts.newCode),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// The digits, each in a box; pale when the code no longer [counts].
class _Code extends StatelessWidget {
  const _Code(this.code, {required this.counts});

  final String code;
  final bool counts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Semantics(
      container: true,
      label: Texts.of(context).codeSpoken(code),
      excludeSemantics: true,
      child: Row(
        spacing: 8,
        children: [
          for (final digit in code.split(''))
            Expanded(
              child: Container(
                height: 62,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.card,
                  border: Border.all(color: colors.border),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    digit,
                    style: theme.textTheme.headlineMedium!.copyWith(
                      fontSize: 30,
                      letterSpacing: 0,
                      color: counts ? colors.text : colors.border,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What to do on the Mac.
class _Steps extends StatelessWidget {
  const _Steps(this.steps);

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Column(
        children: [
          for (final (index, step) in steps.indexed)
            MergeSemantics(
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  border: index == 0
                      ? null
                      : Border(top: BorderSide(color: colors.border)),
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${index + 1}',
                          style: theme.textTheme.bodySmall!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.textMutedOnSurface,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        step,
                        style: theme.textTheme.bodyMedium!.copyWith(
                          fontSize: 15,
                          height: 20 / 15,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
