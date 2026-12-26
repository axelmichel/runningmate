import 'package:flutter/material.dart';

import '../health/daily.dart';
import '../health/model.dart';
import '../health/value_explanations.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_card.dart';
import '../widgets/day_fill.dart';
import 'kind_chips.dart';
import 'month_values.dart';

/// What the values of the month mean: one card per kind, without any value of the user.
class ExplanationScreen extends StatefulWidget {
  const ExplanationScreen({super.key, required this.kind});

  /// The one to begin with.
  final HealthKind kind;

  @override
  State<ExplanationScreen> createState() => _ExplanationScreenState();
}

class _ExplanationScreenState extends State<ExplanationScreen> {
  late HealthKind _kind = widget.kind;
  Future<ValueExplanations>? _texts;
  String? _language;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Texts.of(context).languageCode;
    if (language != _language) {
      _language = language;
      _texts = ValueExplanations.load(language);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: colors.background,
        titleSpacing: AppSpacing.page,
        title: Row(
          spacing: 12,
          children: [
            const AppBackButton(),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  texts.valuesExplained,
                  style: theme.textTheme.titleLarge!.copyWith(
                    fontSize: 20,
                    height: 1.25,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      body: FutureBuilder(
        future: _texts,
        builder: (context, snapshot) {
          final explanations = snapshot.data;
          if (explanations == null) return const SizedBox.shrink();
          return ListView(
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            children: [
              KindChips(
                kinds: monthKinds,
                selected: _kind,
                onChanged: (kind) => setState(() => _kind = kind),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  AppSpacing.betweenCards,
                  AppSpacing.page,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.betweenCards,
                  children: [
                    _Explanation(_kind, explanations),
                    Text(
                      explanations.disclaimer,
                      style: theme.textTheme.bodySmall!.copyWith(
                        height: 19 / 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Explanation extends StatelessWidget {
  const _Explanation(this.kind, this.texts);

  final HealthKind kind;
  final ValueExplanations texts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final explanation = texts.of(kind);
    final body = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 15,
      height: 22 / 15,
      color: colors.textMutedOnSurface,
    );
    Widget section(String title, List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: theme.textTheme.titleSmall!.copyWith(
              fontSize: 15,
              height: 20 / 15,
            ),
          ),
        ),
        ...children,
      ],
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [
              Semantics(
                header: true,
                // A long name gets smaller instead of being broken.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Texts.of(context).kindName(kind),
                    style: theme.textTheme.titleLarge!.copyWith(
                      fontSize: 22,
                      height: 28 / 22,
                      letterSpacing: -0.22,
                    ),
                  ),
                ),
              ),
              Text(
                explanation.summary,
                style: theme.textTheme.bodyMedium!.copyWith(height: 23 / 16),
              ),
            ],
          ),
          section(texts.meaningTitle, [Text(explanation.meaning, style: body)]),
          section(texts.calendarTitle, [
            Text(explanation.calendar, style: body),
            _examples(context),
          ]),
          section(texts.numbersTitle, [_numbers(context, body)]),
          section(texts.sourceTitle, [Text(explanation.source, style: body)]),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            child: Text(
              explanation.note,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 14,
                height: 20 / 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Days of a made-up month, filled as the month fills them.
  Widget _examples(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    // Nobody's values: only where they lie between nothing and the month's high.
    const lowest = 0.2;
    const highest = 1.0;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 22,
        runSpacing: 10,
        children: [
          for (final (name, value) in [
            (texts.low, lowest),
            (texts.medium, 0.55),
            (texts.monthHigh, highest),
            (texts.noValue, null),
          ])
            MergeSemantics(
              child: Column(
                spacing: 5,
                children: [
                  DayFill(
                    key: ValueKey(('example', name)),
                    fill: value == null
                        ? null
                        : fillOf(kind, value, lowest, highest),
                    color: colors.primary,
                    background: colors.surface,
                  ),
                  Text(
                    name,
                    style: theme.textTheme.bodySmall!.copyWith(
                      fontSize: 12,
                      height: 16 / 12,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The names of the tiles below the month, each with what it is: beside each other, or below
  /// each other with large text.
  Widget _numbers(BuildContext context, TextStyle body) {
    final names = Texts.of(context);
    final theme = Theme.of(context);
    final isLarge = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.15;
    final name = theme.textTheme.bodyMedium!.copyWith(
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w500,
    );
    final what = body.copyWith(fontSize: 14, height: 20 / 14);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        for (final (label, explained) in [
          (names.highest, texts.highest),
          (names.lowest, texts.lowest),
          (names.changeLabel, texts.change),
        ])
          MergeSemantics(
            child: Flex(
              direction: isLarge ? Axis.vertical : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              spacing: isLarge ? 0 : 10,
              children: [
                SizedBox(
                  width: isLarge ? null : 104,
                  child: Text(label, style: name),
                ),
                Flexible(child: Text(explained, style: what)),
              ],
            ),
          ),
      ],
    );
  }
}
