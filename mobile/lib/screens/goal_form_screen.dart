import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../goals/goal_draft.dart';
import '../goals/goals.dart';
import '../health/period.dart';
import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_switch.dart';
import '../widgets/choice_chips.dart';
import '../widgets/name_and_detail.dart';
import 'settings_parts.dart';
import 'stepper_row.dart';

/// Makes a goal, or changes or deletes one. What it asks for stands at the top all the time.
class GoalFormScreen extends StatefulWidget {
  const GoalFormScreen(this.mac, this.goal, {super.key});

  final MacController mac;

  /// Null for a new one.
  final Goal? goal;

  static Future<void> open(
    BuildContext context,
    MacController mac, [
    Goal? goal,
  ]) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => GoalFormScreen(mac, goal)));

  @override
  State<GoalFormScreen> createState() => _GoalFormScreenState();
}

class _GoalFormScreenState extends State<GoalFormScreen> {
  late final DateTime _today = dayOf(widget.mac.health.now());
  late final GoalDraft _draft = switch (widget.goal) {
    final goal? => GoalDraft.of(goal),
    null => GoalDraft(today: _today),
  };

  /// While it is stored, so that a second tap makes no second goal.
  bool _isStoring = false;

  Future<void> _store(Future<void> Function() change) async {
    if (_isStoring) return;
    setState(() => _isStoring = true);
    final worked = await saying(context, change());
    if (!mounted) return;
    if (worked) return Navigator.of(context).pop();
    setState(() => _isStoring = false);
  }

  void _save() {
    final value = _draft.toStore(
      Texts.of(context).languageCode,
      widget.mac.health.now(),
    );
    if (value == null) return;
    _store(() => widget.mac.goals.save(value, goal: widget.goal));
  }

  Future<void> _delete(Goal goal) async {
    final texts = Texts.of(context);
    final isSure = await showAppSheet<bool>(
      context,
      barrierLabel: texts.cancel,
      builder: (_) => _DeleteSheet(
        texts.deleteGoalHint(
          hasStars: goal.metric != GoalMetric.steps,
          isShared: widget.mac.goals.isShared,
        ),
      ),
    );
    if (isSure != true || !mounted) return;
    await _store(() => widget.mac.goals.delete(goal));
  }

  Future<void> _pickStart() async {
    final picked = await _DaySheet.open(
      context,
      title: Texts.of(context).goalStart,
      day: _draft.start,
      last: _draft.end,
    );
    if (picked != null) setState(() => _draft.start = picked.day!);
  }

  Future<void> _pickEnd() async {
    final texts = Texts.of(context);
    final start = _draft.start;
    final picked = await _DaySheet.open(
      context,
      title: texts.goalEnd,
      // A goal that ended long ago can go on from today.
      day: _draft.end ?? (start.isAfter(_today) ? start : _today),
      first: start,
      none: texts.noEndDate,
    );
    if (picked != null) setState(() => _draft.end = picked.day);
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final draft = _draft;
    final goal = widget.goal;
    final canStore = draft.gap == null && !_isStoring;
    return SettingsPage(
      title: goal == null ? texts.newGoal : texts.editGoal,
      bottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.betweenRows,
        children: [
          Opacity(
            opacity: canStore ? 1 : 0.45,
            child: FilledButton(
              onPressed: canStore ? _save : null,
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.primary),
                foregroundColor: WidgetStatePropertyAll(colors.onPrimary),
              ),
              child: Text(
                goal == null ? texts.createGoal : texts.save,
                textAlign: TextAlign.center,
              ),
            ),
          ),
          if (goal != null)
            TextButton(
              onPressed: _isStoring ? null : () => _delete(goal),
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 52),
                foregroundColor: colors.newLabel,
              ),
              child: Text(texts.deleteGoal),
            ),
        ],
      ),
      children: [
        _Name(draft),
        Section(
          texts.goalFor,
          isField: true,
          child: ChoiceChips(
            choices: [
              for (final metric in GoalMetric.values)
                (metric, texts.goalMetric(metric)),
            ],
            selected: draft.metric,
            onChanged: (metric) => setState(() => draft.metric = metric),
          ),
        ),
        if (draft.hasSport)
          Section(
            texts.goalSport,
            isField: true,
            child: ChoiceChips(
              choices: [
                for (final sport in GoalSport.values)
                  (sport, texts.goalSportName(sport)),
              ],
              selected: draft.sport,
              onChanged: (sport) => setState(() => draft.sport = sport),
            ),
          ),
        if (draft.metric case final metric?) ...[
          Section(texts.target, isField: true, child: _target(texts, metric)),
          if (draft.canBeInOne)
            Section(
              texts.counted,
              isField: true,
              child: ChoiceChips(
                choices: [
                  (false, texts.allTogether),
                  (true, texts.inOneActivity),
                ],
                selected: draft.perActivity,
                onChanged: (inOne) => setState(() => draft.perActivity = inOne),
              ),
            ),
          if (draft.canHaveLimit)
            StepperRow(
              texts.timeLimit,
              detail: texts.optional,
              value: draft.maxDuration?.toDouble(),
              step: 60,
              empty: texts.noLimit,
              format: StepperFormat.time(texts),
              onChanged: (value) =>
                  setState(() => draft.maxDuration = value?.round()),
            ),
          Section(
            texts.goalPeriod,
            isField: true,
            child: ChoiceChips(
              choices: [
                for (final span in GoalSpan.of(metric))
                  (span, texts.goalSpan(span)),
              ],
              selected: draft.span,
              onChanged: (span) => setState(() => draft.span = span),
            ),
          ),
        ],
        if (draft.span == GoalSpan.days)
          StepperRow(
            texts.goalSpan(GoalSpan.days),
            value: draft.days?.toDouble(),
            step: 1,
            most: GoalDraft.mostDays.toDouble(),
            format: StepperFormat.number(texts),
            onChanged: (value) => setState(() => draft.days = value?.round()),
          ),
        if (draft.span != null) _when(texts, theme),
      ],
    );
  }

  Widget _target(Texts texts, GoalMetric metric) {
    // Times are stored in seconds and entered in hours.
    final factor = metric == GoalMetric.duration ? 3600 : 1;
    return StepperRow(
      texts.goalMetric(metric),
      value: switch (_draft.target) {
        final target? => target / factor,
        null => null,
      },
      step: switch (metric) {
        GoalMetric.distance => 5,
        GoalMetric.duration || GoalMetric.count => 1,
        GoalMetric.elevation => 100,
        GoalMetric.steps => 500,
      },
      unit: texts.goalUnit(metric),
      format: StepperFormat.number(
        texts,
        decimals: switch (metric) {
          // A half marathon has 21.0975 km.
          GoalMetric.distance => 4,
          GoalMetric.duration => 2,
          _ => 0,
        },
      ),
      onChanged: (value) => setState(
        () => _draft.target = value == null
            ? null
            : metric == GoalMetric.duration
            ? (value * factor).roundToDouble()
            : value,
      ),
    );
  }

  /// Whether it repeats, and from when to when.
  Widget _when(Texts texts, ThemeData theme) {
    final colors = theme.extension<AppColors>()!;
    final value = theme.textTheme.bodyMedium!.copyWith(
      fontWeight: FontWeight.w500,
      color: colors.primary,
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Column(
        children: [
          if (_draft.canRepeat)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: NameAndDetail(texts.repeat, texts.repeatHint),
                    ),
                    AppSwitch(
                      value: _draft.repeats,
                      onChanged: (repeats) =>
                          setState(() => _draft.repeats = repeats),
                    ),
                  ],
                ),
              ),
            ),
          SettingsRow(
            texts.goalStart,
            value: texts.goalDay(_draft.start, _today),
            valueStyle: value,
            isFirst: !_draft.canRepeat,
            leadsOn: false,
            onTap: _pickStart,
          ),
          SettingsRow(
            texts.goalEnd,
            value: switch (_draft.end) {
              final end? => texts.goalDay(end, _today),
              null => texts.noEndDate,
            },
            valueStyle: value,
            leadsOn: false,
            onTap: _pickEnd,
          ),
        ],
      ),
    );
  }
}

/// What the goal asks for as far as it is entered, or what to enter next. A name of its own stands
/// above it.
class _Name extends StatelessWidget {
  const _Name(this.draft);

  final GoalDraft draft;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    return Semantics(
      liveRegion: true,
      container: true,
      child: AppCard(
        fill: colors.primary,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [
            Text(
              draft.isNamed ? texts.goalName(draft.before!) : texts.yourGoal,
              style: text.bodySmall!.copyWith(
                height: 18 / 13,
                color: colors.onPrimary,
              ),
            ),
            Text(
              switch (draft.gap) {
                final gap? => texts.goalGap(gap),
                null => texts.goalInWords(draft.goal!),
              },
              style: text.titleMedium!.copyWith(
                fontSize: 20,
                height: 1.3,
                color: colors.onPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

EdgeInsets _inSheet(BuildContext context) => EdgeInsets.fromLTRB(
  AppSpacing.page,
  22,
  AppSpacing.page,
  MediaQuery.viewPaddingOf(context).bottom + 16,
);

/// Asks before a goal is deleted.
class _DeleteSheet extends StatelessWidget {
  const _DeleteSheet(this.hint);

  final String hint;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return SingleChildScrollView(
      padding: _inSheet(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.betweenRows,
        children: [
          Semantics(
            header: true,
            child: Text(
              texts.deleteGoalQuestion,
              style: theme.textTheme.titleMedium!.copyWith(
                fontSize: 20,
                height: 1.3,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              hint,
              style: theme.textTheme.bodySmall!.copyWith(
                fontSize: 14,
                height: 20 / 14,
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: largeButton.copyWith(
              backgroundColor: WidgetStatePropertyAll(colors.newLabel),
              foregroundColor: WidgetStatePropertyAll(colors.onNewLabel),
            ),
            child: Text(texts.delete),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            style: largeButton.copyWith(
              backgroundColor: WidgetStatePropertyAll(colors.card),
              foregroundColor: WidgetStatePropertyAll(colors.text),
              side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
            ),
            child: Text(texts.cancel),
          ),
        ],
      ),
    );
  }
}

/// The day that was picked; null for none.
typedef _PickedDay = ({DateTime? day});

/// Picks a day with the wheels of iOS. Closing it changes nothing.
class _DaySheet extends StatefulWidget {
  const _DaySheet({
    required this.title,
    required this.day,
    required this.first,
    required this.last,
    required this.none,
  });

  static final _first = DateTime(1900);
  static final _last = DateTime(2199, 12, 31);

  static Future<_PickedDay?> open(
    BuildContext context, {
    required String title,
    required DateTime day,
    DateTime? first,
    DateTime? last,
    String? none,
  }) => showAppSheet<_PickedDay>(
    context,
    barrierLabel: Texts.of(context).closeUnchanged,
    builder: (_) => _DaySheet(
      title: title,
      day: day,
      first: first ?? _first,
      last: last ?? _last,
      none: none,
    ),
  );

  final String title;
  final DateTime day;
  final DateTime first;
  final DateTime last;

  /// The label of the button for no day; null if there has to be one.
  final String? none;

  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  late DateTime _picked = widget.day;

  void _close([_PickedDay? picked]) => Navigator.of(context).pop(picked);

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return SingleChildScrollView(
      padding: _inSheet(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    widget.title,
                    style: theme.textTheme.titleMedium!.copyWith(
                      fontSize: 20,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                tooltip: texts.closeUnchanged,
                onPressed: _close,
              ),
            ],
          ),
          SizedBox(
            height: 216,
            child: CupertinoTheme(
              data: CupertinoThemeData(
                brightness: theme.brightness,
                textTheme: CupertinoTextThemeData(
                  dateTimePickerTextStyle: theme.textTheme.bodyMedium!.copyWith(
                    fontSize: 21,
                    color: colors.text,
                  ),
                ),
              ),
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                initialDateTime: widget.day,
                minimumDate: widget.first,
                maximumDate: widget.last,
                onDateTimeChanged: (day) => _picked = dayOf(day),
              ),
            ),
          ),
          FilledButton(
            onPressed: () => _close((day: _picked)),
            style: largeButton,
            child: Text(texts.done),
          ),
          if (widget.none case final none?)
            OutlinedButton(
              onPressed: () => _close((day: null)),
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.card),
                foregroundColor: WidgetStatePropertyAll(colors.text),
                side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
              ),
              child: Text(none),
            ),
        ],
      ),
    );
  }
}
