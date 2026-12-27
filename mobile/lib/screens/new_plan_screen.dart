import 'dart:math';

import 'package:flutter/material.dart' hide Baseline;

import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/baseline.dart';
import '../training/baseline_reader.dart';
import '../training/generator.dart';
import '../training/new_plan.dart';
import '../training/plan.dart';
import '../training/plan_draft.dart';
import '../widgets/app_card.dart';
import '../widgets/choice_chips.dart';
import '../widgets/legend.dart';
import '../widgets/line_icon.dart';
import 'day_sheet.dart';
import 'first_read_card.dart';
import 'settings_parts.dart';
import 'stepper_row.dart';

/// Makes a training plan in three steps: what for, when, and a look at the plan with what may make it
/// less good.
class NewPlanScreen extends StatefulWidget {
  const NewPlanScreen(this.mac, {super.key});

  final MacController mac;

  /// Returns the ID of the plan that was made; null for none.
  static Future<String?> open(BuildContext context, MacController mac) =>
      Navigator.of(context)
          .push(MaterialPageRoute<String>(builder: (_) => NewPlanScreen(mac)));

  @override
  State<NewPlanScreen> createState() => _NewPlanScreenState();
}

enum _Step {
  target({PlanGap.distance, PlanGap.targetTime}),
  schedule({PlanGap.weeks, PlanGap.days, PlanGap.longDay}),
  preview({});

  const _Step(this.gaps);

  /// What has to be entered before it is left.
  final Set<PlanGap> gaps;
}

class _NewPlanScreenState extends State<NewPlanScreen> {
  late final DateTime _today = widget.mac.health.now();
  late final PlanDraft _draft = PlanDraft(today: _today);
  late final BaselineReader _reader = BaselineReader(widget.mac.health);

  _Step _step = _Step.target;
  final _targetTime = GlobalKey();
  final _weeks = GlobalKey();

  /// While it is stored, so that a second tap makes no second plan.
  bool _isStoring = false;

  @override
  void initState() {
    super.initState();
    // Begins to read while the first steps are filled in.
    _reader.addListener(_onRead);
  }

  @override
  void dispose() {
    _reader.dispose();
    super.dispose();
  }

  void _onRead() => setState(() {});

  /// Shows [step], with [field] in sight.
  void _go(_Step step, [GlobalKey? field]) {
    setState(() => _step = step);
    if (field == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = field.currentContext;
      if (context != null) Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  Future<void> _create(NewPlan plan) async {
    if (_isStoring) return;
    setState(() => _isStoring = true);
    String? id;
    await saying(context, () async {
      id = await widget.mac.training.create(
        plan,
        withGoal: _draft.hasGoal,
        language: Texts.of(context).languageCode,
      );
    }());
    if (!mounted) return;
    if (id != null) return Navigator.of(context).pop(id);
    setState(() => _isStoring = false);
  }

  Future<void> _pickStart() async {
    final picked = await DaySheet.open(
      context,
      title: Texts.of(context).goalStart,
      day: _draft.start,
    );
    if (picked != null) setState(() => _draft.start = picked.day!);
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final colors = Theme.of(context).extension<AppColors>()!;
    final input = _draft.input;
    final baseline = _reader.baseline;
    final plan = _step == _Step.preview && baseline != null
        ? NewPlan(baseline, input)
        : null;
    final VoidCallback? onNext = switch (_step) {
      _Step.preview => plan == null || _isStoring ? null : () => _create(plan),
      _ =>
        input.gaps.intersection(_step.gaps).isEmpty
            ? () => _go(_Step.values[_step.index + 1])
            : null,
    };
    return SettingsPage(
      // Each step begins at its top.
      key: ValueKey(_step),
      title: texts.newPlan,
      subtitle: texts.stepOf(_step.index, _Step.values.length),
      bottom: _Buttons(
        onBack: _step == _Step.target || _isStoring
            ? null
            : () => _go(_Step.values[_step.index - 1]),
        next: _step == _Step.preview ? texts.createThisPlan : texts.next,
        onNext: onNext,
      ),
      children: [
        ExcludeSemantics(
          child: Row(
            spacing: 4,
            children: [
              for (final step in _Step.values)
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: step.index <= _step.index
                          ? colors.primary
                          : colors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
        ),
        ...switch (_step) {
          _Step.target => _target(texts),
          _Step.schedule => _schedule(texts, input),
          _Step.preview when plan != null => _preview(texts, plan),
          _Step.preview => [
            FirstReadCard(texts.readingRuns, _reader.read?.share ?? 0),
          ],
        },
      ],
    );
  }

  List<Widget> _target(Texts texts) => [
    Section(
      texts.trainingFor,
      isField: true,
      child: ChoiceChips(
        choices: [
          for (final target in TrainingTarget.values)
            (target, texts.trainingTarget(target)),
        ],
        selected: _draft.target,
        onChanged: (target) => setState(() => _draft.target = target),
      ),
    ),
    if (_draft.isRace) ...[
      Section(
        texts.distance,
        isField: true,
        child: ChoiceChips(
          choices: [
            for (final race in PlanRace.values) (race, texts.planRace(race)),
          ],
          selected: _draft.race,
          onChanged: (race) => setState(() => _draft.race = race),
        ),
      ),
      if (_draft.race == PlanRace.other)
        StepperRow(
          texts.distance,
          detail: texts.kilometersFromTo(leastRace, mostRace),
          value: _draft.otherKilometers,
          step: 1,
          most: mostRace,
          unit: 'km',
          format: StepperFormat.number(texts, decimals: 2),
          onChanged: (value) => setState(() => _draft.otherKilometers = value),
        ),
      StepperRow(
        key: _targetTime,
        texts.targetTime,
        detail: texts.optional,
        value: _draft.targetSeconds?.toDouble(),
        step: 30,
        first: _draft.firstTargetSeconds,
        format: StepperFormat.time(texts),
        onChanged: (value) =>
            setState(() => _draft.targetSeconds = value?.round()),
      ),
    ],
  ];

  List<Widget> _schedule(Texts texts, PlanInput input) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return [
      Section(
        texts.goalPeriod,
        isField: true,
        child: AppCard(
          padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
          child: Column(
            children: [
              SettingsRow(
                texts.goalStart,
                value: texts.dayTitle(_draft.start, _today),
                valueStyle: theme.textTheme.bodyMedium!.copyWith(
                  fontWeight: FontWeight.w500,
                  color: colors.primary,
                ),
                isFirst: true,
                leadsOn: false,
                onTap: _pickStart,
              ),
              Divider(height: 1, color: colors.border),
              StepperRow(
                key: _weeks,
                texts.weeks,
                detail: input.gaps.contains(PlanGap.weeks)
                    ? texts.weeksFromTo(1, mostWeeks)
                    : null,
                value: _draft.weeks?.toDouble(),
                step: 1,
                most: mostWeeks.toDouble(),
                isInCard: true,
                format: StepperFormat.number(texts),
                onChanged: (value) =>
                    setState(() => _draft.weeks = value?.round()),
              ),
            ],
          ),
        ),
      ),
      Section(
        texts.trainingDays,
        isField: true,
        child: _Days(
          _draft.days,
          onTap: (day) => setState(() => _draft.toggle(day)),
        ),
      ),
      Section(
        texts.longRunOn,
        isField: true,
        child: ChoiceChips(
          choices: [
            for (final day in _draft.days) (day, texts.weekdayName(day)),
          ],
          selected: _draft.longDay,
          onChanged: (day) => setState(() => _draft.longDay = day),
        ),
      ),
    ];
  }

  List<Widget> _preview(Texts texts, NewPlan plan) => [
    if (plan.preview.warnings.isNotEmpty)
      _Warnings(
        plan,
        onAction: (warning) => switch (warning) {
          TooShort() => _go(_Step.schedule, _weeks),
          NoPaces() || Ambitious() => _go(_Step.target, _targetTime),
          LowVolume() => null,
        },
      ),
    _BaselineCard(plan.baseline, isPartial: _reader.isPartial),
    _PreviewCard(plan),
    SwitchCard(
      texts.alsoAsGoal,
      texts.goalOfPlan(plan.goal),
      value: _draft.hasGoal,
      onChanged: (hasGoal) => setState(() => _draft.hasGoal = hasGoal),
    ),
  ];
}

/// Back and on, side by side at the end of the screen.
class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.onBack,
    required this.next,
    required this.onNext,
  });

  final VoidCallback? onBack;
  final String next;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Row(
      spacing: AppSpacing.betweenRows,
      children: [
        ConstrainedBox(
          // With very large letters it leaves room for the other one.
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.42,
          ),
          child: Opacity(
            opacity: onBack == null ? 0.45 : 1,
            child: OutlinedButton(
              onPressed: onBack,
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.card),
                foregroundColor: WidgetStatePropertyAll(colors.text),
                side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
              ),
              child: Text(
                Texts.of(context).back,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ),
        Expanded(
          child: Opacity(
            opacity: onNext == null ? 0.45 : 1,
            child: FilledButton(
              onPressed: onNext,
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.primary),
                foregroundColor: WidgetStatePropertyAll(colors.onPrimary),
              ),
              child: Text(next, textAlign: TextAlign.center),
            ),
          ),
        ),
      ],
    );
  }
}

/// The days of the week, of which any can be on.
class _Days extends StatelessWidget {
  const _Days(this.days, {required this.onTap});

  final List<int> days;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return Row(
      spacing: 6,
      children: [
        for (var day = 0; day < 7; day++)
          Expanded(
            child: Semantics(
              button: true,
              toggled: days.contains(day),
              label: texts.weekdayName(day),
              excludeSemantics: true,
              onTap: () => onTap(day),
              child: Material(
                color: days.contains(day) ? colors.primary : colors.card,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                  side: BorderSide(
                    color: days.contains(day) ? colors.primary : colors.border,
                  ),
                ),
                child: InkWell(
                  onTap: () => onTap(day),
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        texts.weekdayInShort(day),
                        style: theme.textTheme.bodyMedium!.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: days.contains(day)
                              ? colors.onPrimary
                              : colors.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What may make a plan less good, and a way to where it can be changed. It keeps no plan from being
/// made.
class _Warnings extends StatelessWidget {
  const _Warnings(this.plan, {required this.onAction});

  final NewPlan plan;
  final ValueChanged<PlanWarning> onAction;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          for (final (index, warning) in plan.preview.warnings.indexed)
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                border: index == 0
                    ? null
                    : Border(top: BorderSide(color: colors.border)),
              ),
              child: switch (texts.planWarning(warning, plan)) {
                (:final title, text: final what, :final button) => Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: LineIcon(
                        LineIcons.warning,
                        size: 20,
                        color: colors.partly,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: text.titleSmall!.copyWith(
                                fontSize: 15,
                                height: 20 / 15,
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            what,
                            style: text.bodySmall!.copyWith(
                              fontSize: 14,
                              height: 20 / 14,
                              color: colors.textMutedOnSurface,
                            ),
                          ),
                          if (button == null)
                            const SizedBox(height: 12)
                          else
                            TextButton(
                              onPressed: () => onAction(warning),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                foregroundColor: colors.primary,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                textStyle: text.labelLarge!.copyWith(
                                  fontSize: 14,
                                ),
                              ),
                              child: Text(button),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              },
            ),
        ],
      ),
    );
  }
}

/// What the plan starts from.
class _BaselineCard extends StatelessWidget {
  const _BaselineCard(this.baseline, {required this.isPartial});

  final Baseline baseline;
  final bool isPartial;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Semantics(
            header: true,
            child: Text(
              texts.lastSixMonths,
              style: text.titleSmall!.copyWith(fontSize: 15, height: 20 / 15),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              for (final (value, name) in [
                ('${texts.number(baseline.weekly)} km', texts.perWeek),
                (texts.runsOnAverage(baseline.runsPerWeek), texts.perWeek),
                (
                  baseline.longest > 0
                      ? '${texts.plannedKilometers(baseline.longest)} km'
                      : '–',
                  texts.longestRun,
                ),
                (
                  switch (baseline.vo2max) {
                    final vo2max? => texts.number(vo2max),
                    null => '–',
                  },
                  'VO2max',
                ),
              ])
                Expanded(
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (part, style) in [
                          (value, text.titleMedium!.copyWith(height: 22 / 17)),
                          (name, text.bodySmall!.copyWith(height: 18 / 13)),
                        ])
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(part, style: style),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (isPartial) Text(texts.runsNotAllRead, style: text.bodySmall),
        ],
      ),
    );
  }
}

/// The weeks of the plan, each with its sessions as bars.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard(this.plan);

  final NewPlan plan;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final colors = theme.extension<AppColors>()!;
    final NewPlan(:input, :preview, :progress) = plan;
    final longest = preview.sessions
        .map((session) => session.kilometers)
        .reduce(max);
    final strong = text.bodySmall!.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      color: colors.text,
    );
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 1,
            children: [
              Semantics(
                header: true,
                child: Text(
                  texts.planTarget(
                    input.target,
                    input.kilometers,
                    input.targetSeconds,
                  ),
                  style: text.titleMedium!.copyWith(height: 22 / 17),
                ),
              ),
              Text(
                texts.sessionsUntil(preview.sessions.length, preview.end),
                style: text.bodySmall!.copyWith(height: 18 / 13),
              ),
            ],
          ),
          for (final week in progress.weeks)
            Semantics(
              container: true,
              label: texts.weekInWords(week),
              excludeSemantics: true,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Row(
                  spacing: 8,
                  children: [
                    SizedBox(
                      width: 22,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          texts.number(week.number + 1),
                          style: strong,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        texts.phaseOfWeek(week),
                        style: text.bodySmall,
                      ),
                    ),
                    SizedBox(
                      // On a narrow iPhone the name of the phase needs the room.
                      width: MediaQuery.sizeOf(context).width < 360 ? 60 : 96,
                      height: _Bar.most,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: 4,
                        children: [
                          for (final status in week.sessions)
                            Expanded(
                              child: _Bar(
                                status.session,
                                share: status.session.kilometers / longest,
                              ),
                            ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(
                          '${texts.plannedKilometers(week.plannedKilometers)} km',
                          style: strong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Legend([
            LegendEntry(texts.easySessions, colors.primary),
            LegendEntry(texts.hardSessions, colors.running),
          ]),
        ],
      ),
    );
  }
}

/// A session, as high as it is long.
class _Bar extends StatelessWidget {
  const _Bar(this.session, {required this.share});

  static const most = 24.0;

  final TrainingSession session;

  /// Of the longest session of the plan.
  final double share;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Container(
      height: max(3, most * share),
      decoration: BoxDecoration(
        color: session.kind.isEasy ? colors.primary : colors.running,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}
