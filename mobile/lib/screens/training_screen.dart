import 'dart:math';

import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/adapted_plan.dart';
import '../training/matching.dart';
import '../training/paces.dart';
import '../training/plan.dart';
import '../training/training.dart';
import '../widgets/app_card.dart';
import '../widgets/line_icon.dart';
import 'delete_sheet.dart';
import 'empty_card.dart';
import 'first_read_card.dart';
import 'new_plan_screen.dart';
import 'plan_sheets.dart';
import 'session_screen.dart';
import 'settings_parts.dart';
import 'training_parts.dart';

/// The training plans: one of them with its phases, how it stands and its weeks.
class TrainingScreen extends StatefulWidget {
  const TrainingScreen(this.mac, {super.key, this.plan});

  /// Has the plans, also without a paired Mac.
  final MacController mac;

  /// The ID of the plan to begin with, instead of the first one.
  final String? plan;

  static Future<void> open(
    BuildContext context,
    MacController mac, {
    String? plan,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => TrainingScreen(mac, plan: plan)),
  );

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  /// The ID of the picked plan. Without it, or once that is gone, the first one is shown.
  late String? _picked = widget.plan;
  bool _showsArchived = false;

  /// The new plan is the one to look at.
  Future<void> _create() async {
    final plan = await NewPlanScreen.open(context, widget.mac);
    if (plan != null && mounted) setState(() => _picked = plan);
  }

  Future<void> _rename(PlanProgress progress) async {
    final before = Texts.of(context).planName(progress.plan);
    final name = await RenameSheet.open(context, before);
    if (name == null || !mounted) return;
    await saying(context, widget.mac.training.rename(progress.plan, name));
  }

  Future<void> _adapt(PlanProgress progress) async {
    final mac = widget.mac;
    final done = Texts.of(context).planAdapted;
    final messenger = ScaffoldMessenger.of(context);
    final baseline = await AdaptSheet.open(context, mac.health, progress.state);
    if (baseline == null || !mounted) return;
    if (await saying(context, mac.training.adapt(progress.plan, baseline))) {
      messenger.showSnackBar(SnackBar(content: Text(done)));
    }
  }

  Future<void> _delete(PlanProgress progress) async {
    final texts = Texts.of(context);
    final training = widget.mac.training;
    final isSure = await DeleteSheet.isSure(
      context,
      title: texts.deletePlanQuestion,
      hint: texts.deletePlanHint(
        progress.sessions.length,
        isShared: training.isShared,
      ),
    );
    if (!isSure || !mounted) return;
    await saying(context, training.delete(progress.plan));
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final mac = widget.mac;
    final training = mac.training;
    return ListenableBuilder(
      listenable: Listenable.merge([mac, mac.health, training.runsRead]),
      builder: (context, _) {
        final now = mac.health.now();
        final inUse = inRow(training.plans(now));
        final archived = training.archived(now);
        final plans = [...inUse, if (_showsArchived) ...archived];
        final shown =
            plans.where((plan) => plan.plan.id == _picked).firstOrNull ??
            plans.firstOrNull;
        return SettingsPage(
          title: texts.training,
          subtitle: plans.isNotEmpty && mac.hasSyncedTraining
              ? texts.trainingSynced
              : null,
          action: plans.isEmpty ? null : _NewPlanButton(onPressed: _create),
          children: [
            if (plans.length > 1)
              _PlanRow(
                plans,
                selected: shown!,
                onSelected: (plan) => setState(() => _picked = plan.plan.id),
              ),
            // Until then what is over is not rated.
            if (training.runsRead.value case (:final from, :final share)
                when shown != null && !shown.isRated)
              FirstReadCard(texts.readingTraining(from), share),
            if (shown == null)
              EmptyCard(
                LineIcons.calendarCheck,
                title: texts.noPlan,
                hint: texts.noPlanHint,
                button: (texts.createPlan, _create),
              )
            else ...[
              _PlanCard(shown),
              if (shown.state != PlanState.finished)
                _WeekCard(mac, shown, key: ValueKey(shown.plan.id)),
              _ManageCard(
                shown,
                onAdapt: () => _adapt(shown),
                onRename: () => _rename(shown),
                onArchive: () => saying(context, training.archive(shown.plan)),
                onRestore: () => saying(context, training.restore(shown.plan)),
              ),
              Center(
                child: TextButton(
                  onPressed: () => _delete(shown),
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context)
                        .extension<AppColors>()!
                        .newLabel,
                    textStyle: Theme.of(context).textTheme.titleSmall!
                        .copyWith(fontSize: 15),
                  ),
                  child: Text(texts.deletePlan),
                ),
              ),
            ],
            if (archived.isNotEmpty)
              SwitchCard(
                texts.showArchivedPlans,
                texts.planCount(archived.length),
                value: _showsArchived,
                onChanged: (shows) => setState(() => _showsArchived = shows),
              ),
          ],
        );
      },
    );
  }
}

class _NewPlanButton extends StatelessWidget {
  const _NewPlanButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return IconButton(
      tooltip: Texts.of(context).newPlan,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(AppSpacing.tapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: colors.primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
        ),
      ),
      icon: LineIcon(LineIcons.plus, size: 20, color: colors.onPrimary),
    );
  }
}

/// The plans side by side, to swipe and pick.
class _PlanRow extends StatelessWidget {
  const _PlanRow(
    this.plans, {
    required this.selected,
    required this.onSelected,
  });

  final List<PlanProgress> plans;
  final PlanProgress selected;
  final ValueChanged<PlanProgress> onSelected;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.betweenRows,
          children: [
            for (final plan in plans)
              _PlanChip(
                plan,
                key: ValueKey(plan.plan.id),
                isSelected: plan.plan.id == selected.plan.id,
                onTap: () => onSelected(plan),
              ),
          ],
        ),
      ),
    ),
  );
}

class _PlanChip extends StatefulWidget {
  const _PlanChip(
    this.progress, {
    super.key,
    required this.isSelected,
    required this.onTap,
  });

  final PlanProgress progress;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_PlanChip> createState() => _PlanChipState();
}

class _PlanChipState extends State<_PlanChip> {
  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(_PlanChip old) {
    super.didUpdateWidget(old);
    if (!old.isSelected) _show();
  }

  /// Brings the selected one into sight.
  void _show() {
    if (!widget.isSelected) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Only sideways: the page stays where it is.
      Scrollable.of(context).position
          .ensureVisible(context.findRenderObject()!, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final PlanProgress(:plan) = widget.progress;
    final isSelected = widget.isSelected;
    final color = isSelected ? colors.onPrimary : colors.text;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isSelected,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: isSelected ? colors.primary : colors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.row),
            side: BorderSide(
              color: isSelected ? colors.primary : colors.border,
            ),
          ),
          child: InkWell(
            onTap: widget.onTap,
            child: Container(
              width: 158,
              constraints: const BoxConstraints(minHeight: 62),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    texts.planName(plan),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleSmall!.copyWith(
                      fontSize: 15,
                      height: 20 / 15,
                      color: color,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      plan.isArchived
                          ? texts.archivedState
                          : texts.planInShort(widget.progress),
                      maxLines: 1,
                      style: text.bodySmall!.copyWith(
                        height: 18 / 13,
                        color: isSelected ? color : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The name of a plan, when it is, its phases, how it stands and its paces.
class _PlanCard extends StatelessWidget {
  const _PlanCard(this.progress);

  final PlanProgress progress;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final PlanProgress(:plan, :state) = progress;
    final isActive = state == PlanState.active;
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        texts.planName(plan),
                        style: text.titleMedium!.copyWith(
                          fontSize: 20,
                          height: 26 / 20,
                        ),
                      ),
                    ),
                    Text(
                      texts.planDates(progress),
                      style: text.bodySmall!.copyWith(
                        fontSize: 14,
                        height: 20 / 14,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  plan.isArchived
                      ? texts.archivedState
                      : texts.planState(state),
                  style: text.labelMedium!.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.textMutedOnSurface,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: isActive ? 12 : 14),
          _PhaseBar(progress.weeks, current: isActive ? progress.week : null),
          const SizedBox(height: 14),
          _Facts(_standing(texts)),
          if (isActive && _paces(texts).isNotEmpty) ...[
            const SizedBox(height: 14),
            _Facts(_paces(texts), nameFirst: true),
          ],
        ],
      ),
    );
  }

  List<(String value, String name)> _standing(Texts texts) {
    final planned = progress.plannedKilometers;
    if (progress.state == PlanState.planned) {
      final PlanProgress(:sessions, :plan) = progress;
      return [
        (texts.number(sessions.length), texts.sessionsUnit(sessions.length)),
        (texts.number(plan.weeks), texts.weeksUnit(plan.weeks)),
        ('${texts.plannedKilometers(planned)} km', texts.planned),
      ];
    }
    String count(bool Function(Verdict verdict) isCounted) =>
        progress.isRated ? texts.number(progress.count(isCounted)) : '–';
    return [
      (count((verdict) => verdict == Verdict.done), texts.asPlanned),
      (count((verdict) => verdict.differs), texts.differently),
      (count((verdict) => verdict == Verdict.missed), texts.missed),
      (
        switch (progress.kilometers) {
          final done? => '${texts.plannedKilometers(done)} km',
          null => '– km',
        },
        texts.ofKilometers(planned),
      ),
    ];
  }

  List<(String value, String name)> _paces(Texts texts) {
    final TrainingPlan(:paces, :racePace, :target) = progress.plan;
    return [
      if (paces case Paces(:final easy, :final threshold)) ...[
        (texts.paceRange(easy), texts.easyPace),
        (texts.paceRange(threshold), texts.thresholdPace),
      ],
      if (racePace != null)
        (texts.paceRange(racePace), texts.racePace)
      // A plan for no race has this one instead.
      else if (paces != null && target != TrainingTarget.race)
        (texts.paceRange(paces.interval), texts.intervalPace),
    ];
  }
}

/// Values side by side, below a line.
class _Facts extends StatelessWidget {
  const _Facts(this.facts, {this.nameFirst = false});

  final List<(String value, String name)> facts;
  final bool nameFirst;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    return Container(
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          for (final (value, name) in facts)
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  verticalDirection: nameFirst
                      ? VerticalDirection.up
                      : VerticalDirection.down,
                  children: [
                    for (final (index, part) in [value, name].indexed)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          part,
                          style: index == 1
                              ? text.bodySmall!.copyWith(height: 18 / 13)
                              : text.titleSmall!.copyWith(
                                  fontSize: nameFirst ? 15 : 18,
                                  height: nameFirst ? 20 / 15 : 24 / 18,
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

/// The phases of a plan as long as their weeks, with a mark at the [current] one.
class _PhaseBar extends StatelessWidget {
  const _PhaseBar(this.weeks, {required this.current});

  final List<PlanWeek> weeks;

  /// From 0 on; null for a plan that is not running.
  final int? current;

  static const _gap = 3.0;

  /// So far the last label may stand out into the space at the edge of the card.
  static const _overhang = 8.0;

  static Color _colorOf(Phase phase, AppColors colors) => switch (phase) {
    Phase.base => colors.routeGradient[0],
    Phase.build => colors.routeGradient[2],
    Phase.peak => colors.routeGradient[3],
    Phase.taper => colors.routeGradient[4],
    Phase.recovery => colors.off,
  };

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final colors = Theme.of(context).extension<AppColors>()!;
    final parts = <(Phase, int weeks)>[];
    for (final week in weeks) {
      if (parts.lastOrNull case (final phase, final count)
          when phase == week.phase) {
        parts.last = (phase, count + 1);
      } else {
        parts.add((week.phase, 1));
      }
    }
    return Semantics(
      label: texts.phases(weeks, current),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          if (current case final current?)
            Align(
              alignment: Alignment((2 * current + 1) / weeks.length - 1, 0),
              child: CustomPaint(
                size: const Size(10, 8),
                painter: _Pointer(colors.text),
              ),
            ),
          Row(
            spacing: _gap,
            children: [
              for (final (phase, count) in parts)
                Expanded(
                  flex: count,
                  child: Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: _colorOf(phase, colors),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) => _labels(context, parts, box.maxWidth),
          ),
        ],
      ),
    );
  }

  /// Each at the start of its phase, or as far left of it as the last one needs; one that has no room
  /// behind the one before is left out.
  Widget _labels(
    BuildContext context,
    List<(Phase, int weeks)> parts,
    double width,
  ) {
    final texts = Texts.of(context);
    final style = Theme.of(context).textTheme.bodySmall!
        .copyWith(fontSize: 12, height: 16 / 12);
    final scaler = MediaQuery.textScalerOf(context);
    final perWeek = (width - _gap * (parts.length - 1)) / weeks.length;
    final shown = <(double, String)>[];
    var start = 0.0;
    var taken = 0.0;
    var height = 0.0;
    for (final (phase, count) in parts) {
      final name = texts.phase(phase);
      final painter = TextPainter(
        text: TextSpan(text: name, style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
      )..layout();
      final left = max(0.0, min(start, width + _overhang - painter.width));
      if (left >= taken) {
        shown.add((left, name));
        taken = left + painter.width;
        height = max(height, painter.height);
      }
      painter.dispose();
      start += count * perWeek + _gap;
    }
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (final (left, name) in shown)
            Positioned(
              left: left,
              child: Text(name, style: style, softWrap: false),
            ),
        ],
      ),
    );
  }
}

/// A triangle that points down.
class _Pointer extends CustomPainter {
  const _Pointer(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close(),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_Pointer old) => old.color != color;
}

/// The sessions of a week, with buttons to the others. Of a plan that has not begun only the first.
class _WeekCard extends StatefulWidget {
  const _WeekCard(this.mac, this.progress, {super.key});

  final MacController mac;
  final PlanProgress progress;

  @override
  State<_WeekCard> createState() => _WeekCardState();
}

class _WeekCardState extends State<_WeekCard> {
  /// The week that was turned to; null for the current one, which moves on with the clock.
  int? _turned;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final progress = widget.progress;
    final weeks = progress.weeks;
    final isActive = progress.state == PlanState.active;
    final shown = min(_turned ?? progress.week, weeks.length - 1);
    final week = weeks[isActive ? shown : 0];
    Widget turn(LineIcons icon, String label, int to) {
      final isThere = to >= 0 && to < weeks.length;
      return IconButton(
        tooltip: label,
        onPressed: isThere ? () => setState(() => _turned = to) : null,
        icon: LineIcon(
          icon,
          size: 20,
          color: isThere ? colors.text : colors.text.withValues(alpha: 0.35),
        ),
      );
    }

    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Row(
              children: [
                if (isActive)
                  turn(LineIcons.chevronLeft, texts.previousWeek, shown - 1),
                Expanded(
                  child: Column(
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          texts.weekOfPlan(week.number, weeks.length),
                          textAlign: TextAlign.center,
                          style: text.titleSmall!.copyWith(height: 21 / 16),
                        ),
                      ),
                      Text(
                        '${texts.shortWeek(week.start, week.lastDay)} · '
                        '${texts.phaseOfWeek(week)}',
                        textAlign: TextAlign.center,
                        style: text.bodySmall!.copyWith(height: 18 / 13),
                      ),
                    ],
                  ),
                ),
                if (isActive)
                  turn(LineIcons.chevronRight, texts.nextWeek, shown + 1),
              ],
            ),
          ),
          for (final (index, status) in week.sessions.indexed)
            SessionRow(
              status,
              isFirst: index == 0,
              isBrief: !isActive,
              onOpen: () => SessionScreen.open(context, widget.mac, status),
            ),
          if (isActive)
            Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                border: week.sessions.isEmpty
                    ? null
                    : Border(top: BorderSide(color: colors.border)),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runAlignment: WrapAlignment.center,
                spacing: 12,
                children: [
                  Semantics(
                    button: true,
                    child: InkWell(
                      onTap: () => SessionScreen.add(
                        context,
                        widget.mac,
                        progress,
                        week.number,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Text(
                          texts.addSession,
                          style: text.titleSmall!.copyWith(
                            fontSize: 15,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    texts.kilometersOfWeek(
                      week.kilometers,
                      week.plannedKilometers,
                    ),
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// What can be done with a plan.
class _ManageCard extends StatelessWidget {
  const _ManageCard(
    this.progress, {
    required this.onAdapt,
    required this.onRename,
    required this.onArchive,
    required this.onRestore,
  });

  final PlanProgress progress;
  final VoidCallback onAdapt;
  final VoidCallback onRename;
  final VoidCallback onArchive;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final PlanProgress(:plan, :state) = progress;
    final rows = [
      if (canAdapt(progress))
        (texts.adaptPlan, texts.adaptPlanHint(state), onAdapt),
      (texts.rename, texts.planName(plan), onRename),
      plan.isArchived
          ? (texts.restore, texts.restorePlanHint, onRestore)
          : (texts.archive, texts.archiveHint, onArchive),
    ];
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (final (index, (name, detail, onTap))
              in (state == PlanState.finished ? rows.reversed : rows).indexed)
            SettingsRow(
              name,
              detail: detail,
              isFirst: index == 0,
              onTap: onTap,
            ),
        ],
      ),
    );
  }
}
