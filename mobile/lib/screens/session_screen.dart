import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/matching.dart';
import '../training/session_form.dart';
import '../training/training.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/choice_chips.dart';
import '../widgets/radio_rows.dart';
import 'day_sheet.dart';
import 'delete_sheet.dart';
import 'settings_parts.dart';
import 'stepper_row.dart';
import 'training_card.dart';

/// Changes, skips or deletes a session of a plan, picks the run that did it, or adds a new one.
class SessionScreen extends StatefulWidget {
  const SessionScreen(this.mac, this.form, {super.key});

  /// Has the plans, also without a paired Mac.
  final MacController mac;
  final SessionForm form;

  static Future<void> open(
    BuildContext context,
    MacController mac,
    SessionStatus session,
  ) {
    final plan = mac.training.progressOf(session.plan.id, mac.health.now());
    return _push(context, mac, SessionForm.of(plan!, session));
  }

  /// For a new session in the [week] of the [plan], from 0 on.
  static Future<void> add(
    BuildContext context,
    MacController mac,
    PlanProgress plan,
    int week,
  ) => _push(context, mac, SessionForm.add(plan, week));

  static Future<void> _push(
    BuildContext context,
    MacController mac,
    SessionForm form,
  ) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => SessionScreen(mac, form)));

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  late final SessionForm _form = widget.form;
  late final _note = TextEditingController(text: _form.note);

  /// While it is stored, so that a second tap makes no second session.
  bool _isStoring = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _store(Future<void> Function() change) async {
    if (_isStoring) return;
    setState(() => _isStoring = true);
    final worked = await saying(context, change());
    if (!mounted) return;
    if (worked) return Navigator.of(context).pop();
    setState(() => _isStoring = false);
  }

  Future<void> _delete(SessionStatus status) async {
    final texts = Texts.of(context);
    final training = widget.mac.training;
    final isSure = await DeleteSheet.isSure(
      context,
      title: texts.deleteSessionQuestion,
      hint: texts.deleteSessionHint(isShared: training.isShared),
    );
    if (!isSure || !mounted) return;
    await _store(() => training.deleteSession(status.session));
  }

  Future<void> _pickDay() async {
    final picked = await DaySheet.open(
      context,
      title: Texts.of(context).date,
      day: _form.day,
      first: _form.firstDay,
      last: _form.lastDay,
    );
    if (picked != null) setState(() => _form.day = picked.day!);
  }

  @override
  Widget build(BuildContext context) {
    final mac = widget.mac;
    return ListenableBuilder(
      listenable: Listenable.merge([mac, mac.health]),
      builder: (context, _) {
        final now = mac.health.now();
        if (mac.training.progressOf(_form.progress.plan.id, now)
            case final progress?) {
          _form.update(progress);
        }
        return _page(context);
      },
    );
  }

  Widget _page(BuildContext context) {
    final texts = Texts.of(context);
    final colors = Theme.of(context).extension<AppColors>()!;
    final training = widget.mac.training;
    final form = _form;
    final before = form.before;
    final weeks = form.progress.weeks;
    final stand =
        '${texts.weekOfPlan(form.week, weeks.length)} · '
        '${texts.phaseOfWeek(weeks[form.week])}';
    final canStore = form.gap == null && !_isStoring;
    void save() => _store(() => training.saveSession(form));
    return SettingsPage(
      title: before == null ? texts.newSession : texts.weekdayAndDate(form.day),
      subtitle: stand,
      bottom: before == null
          ? Opacity(
              opacity: canStore ? 1 : 0.45,
              child: FilledButton(
                onPressed: canStore ? save : null,
                style: largeButton.copyWith(
                  backgroundColor: WidgetStatePropertyAll(colors.primary),
                  foregroundColor: WidgetStatePropertyAll(colors.onPrimary),
                ),
                child: Text(texts.addSession, textAlign: TextAlign.center),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.betweenRows,
              children: [
                TwoButtons(
                  other: before.session.isSkipped
                      ? texts.notSkipped
                      : texts.skipSession,
                  onOther: canStore
                      ? () => _store(
                          () => training.skipSession(
                            form,
                            isSkipped: !before.session.isSkipped,
                          ),
                        )
                      : null,
                  main: texts.save,
                  onMain: canStore ? save : null,
                ),
                TextButton(
                  onPressed: _isStoring ? null : () => _delete(before),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 52),
                    foregroundColor: colors.newLabel,
                  ),
                  child: Text(texts.deleteSession),
                ),
              ],
            ),
      children: [
        if (before != null && before.run != null && before.check != null)
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                VerdictLabel(before.check!.verdict),
                RunComparison(before, training.zoneTwo),
              ],
            ),
          ),
        if (training.runsFor(form) case final runs?)
          Section(texts.sessionRun, isField: true, child: _runs(texts, runs)),
        Section(
          texts.kindOfSession,
          isField: true,
          child: ChoiceChips(
            choices: [
              for (final kind in SessionKind.values)
                (kind, texts.kindInShort(kind)),
            ],
            selected: form.kind,
            onChanged: (kind) => setState(() => form.kind = kind),
          ),
        ),
        Section(texts.task, isField: true, child: _task(texts)),
        if (form.kind.hasWork)
          Section(texts.structure, isField: true, child: _structure(texts)),
        Section(
          texts.note,
          isField: true,
          child: AppTextField(
            label: texts.note,
            controller: _note,
            hint: texts.noteHint,
            lines: 2,
            onChanged: (note) => form.note = note,
          ),
        ),
      ],
    );
  }

  Widget _runs(Texts texts, RunChoices runs) => RadioRows<RunChoice>(
    rows: [
      (
        (run: null, isNone: false),
        texts.matchAutomatically,
        switch (runs.automatic) {
          final run? => texts.runOf(run.day, run.kilometers),
          null => texts.noMatchingRun,
        },
      ),
      for (final (run, other) in runs.others)
        (
          (run: run.id, isNone: false),
          texts.runOnDay(run.day, run.kilometers),
          other != null
              ? texts.belongsTo(other.day)
              : run.pace == null
              ? null
              : texts.paceWithUnit(run.pace!),
        ),
      (
        (run: null, isNone: true),
        texts.noRunForSession,
        texts.noRunHint(isOver: _form.day.isBefore(_form.progress.today)),
      ),
    ],
    selected: _form.run,
    onChanged: (run) => setState(() => _form.run = run),
  );

  /// A card with [rows] below each other.
  Widget _card(List<Widget> rows) => AppCard(
    padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
    child: Column(
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0)
            Divider(
              height: 1,
              color: Theme.of(context).extension<AppColors>()!.border,
            ),
          row,
        ],
      ],
    ),
  );

  Widget _task(Texts texts) {
    final theme = Theme.of(context);
    final form = _form;
    final isTooLong = (form.kilometers ?? 0) > SessionForm.mostKilometers;
    Widget pace(
      String name,
      double? value,
      ValueChanged<double?> onChanged, {
      required double? other,
      double? least,
      double? most,
    }) => StepperRow(
      name,
      detail: value == null && other != null ? texts.stillMissing : null,
      value: value,
      step: 1,
      first: other ?? 360,
      least: least,
      most: most,
      unit: '/km',
      isInCard: true,
      format: StepperFormat.time(texts),
      onChanged: (value) => setState(() => onChanged(value)),
    );
    return _card([
      SettingsRow(
        texts.date,
        value: texts.dayTitle(form.day, form.progress.today),
        valueStyle: theme.textTheme.bodyMedium!.copyWith(
          fontWeight: FontWeight.w500,
          color: theme.extension<AppColors>()!.primary,
        ),
        isFirst: true,
        leadsOn: false,
        onTap: _pickDay,
      ),
      StepperRow(
        texts.distance,
        detail: isTooLong
            ? texts.atMostKilometers(SessionForm.mostKilometers)
            : form.kilometers == null
            ? texts.stillMissing
            : null,
        value: form.kilometers,
        step: 0.5,
        first: 5,
        most: SessionForm.mostKilometers,
        unit: 'km',
        isInCard: true,
        // A half marathon has 21.0975 km.
        format: StepperFormat.number(texts, decimals: 4),
        onChanged: (value) => setState(() => form.kilometers = value),
      ),
      pace(
        texts.paceFrom,
        form.fast,
        (value) => form.fast = value,
        other: form.slow,
        most: form.slow,
      ),
      pace(
        texts.paceTo,
        form.slow,
        (value) => form.slow = value,
        other: form.fast,
        least: form.fast,
      ),
    ]);
  }

  Widget _structure(Texts texts) {
    final form = _form;
    Widget row(
      String name,
      double? value, {
      required double step,
      required String unit,
      required ValueChanged<double?> onChanged,
      bool isOptional = false,
      int decimals = 0,
    }) => StepperRow(
      name,
      detail: value == null && !isOptional ? texts.stillMissing : null,
      value: value,
      step: step,
      unit: unit,
      empty: isOptional ? '0' : '–',
      isInCard: true,
      format: StepperFormat.number(texts, decimals: decimals),
      onChanged: (value) => setState(() => onChanged(value)),
    );
    return _card([
      row(
        texts.repetitions,
        form.reps?.toDouble(),
        step: 1,
        unit: '×',
        onChanged: (value) => form.reps = value?.round(),
      ),
      row(
        form.isTimed ? texts.timeEach : texts.distanceEach,
        form.each,
        step: form.isTimed ? 1 : 100,
        unit: form.isTimed ? 'min' : 'm',
        decimals: form.isTimed ? 2 : 0,
        onChanged: (value) => form.each = value,
      ),
      row(
        texts.rest,
        form.rest == 0 ? null : form.rest?.toDouble(),
        step: 15,
        unit: 's',
        isOptional: true,
        onChanged: (value) => form.rest = value?.round(),
      ),
    ]);
  }
}
