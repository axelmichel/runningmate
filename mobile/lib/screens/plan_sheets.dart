/// What changes a whole training plan.
library;

import 'package:flutter/material.dart' hide Baseline;

import '../health/health_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../training/baseline.dart';
import '../training/baseline_reader.dart';
import '../training/training.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_text_field.dart';
import 'first_read_card.dart';
import 'settings_parts.dart';

/// Header, [children] and the button [done] of a sheet.
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.children,
    required this.done,
    required this.onDone,
  });

  final String title;
  final List<Widget> children;
  final String done;

  /// Null while there is nothing to do.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        20,
        AppSpacing.page,
        // The keyboard covers the home indicator.
        keyboard > 0
            ? keyboard + 16
            : MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          SheetHeader(
            title,
            closeLabel: Texts.of(context).closeUnchanged,
            onClose: Navigator.of(context).pop,
          ),
          ...children,
          Opacity(
            opacity: onDone == null ? 0.45 : 1,
            child: FilledButton(
              onPressed: onDone,
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.primary),
                foregroundColor: WidgetStatePropertyAll(colors.onPrimary),
              ),
              child: Text(done, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for another name of a plan.
class RenameSheet extends StatefulWidget {
  const RenameSheet(this.name, {super.key});

  final String name;

  /// The new name; null if it stays [name].
  static Future<String?> open(BuildContext context, String name) async {
    final entered = await showAppSheet<String>(
      context,
      barrierLabel: Texts.of(context).closeUnchanged,
      builder: (_) => RenameSheet(name),
    );
    return entered == name ? null : entered;
  }

  @override
  State<RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<RenameSheet> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final name = _name.text.trim();
    return _Sheet(
      title: texts.renamePlan,
      done: texts.save,
      onDone: name.isEmpty ? null : () => Navigator.of(context).pop(name),
      children: [
        AppTextField(
          label: texts.gearName,
          controller: _name,
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }
}

/// Says what adapting a plan does before it is done, and reads the runs it goes on from.
class AdaptSheet extends StatefulWidget {
  const AdaptSheet(this.health, this.state, {super.key});

  final HealthController health;

  /// Of the plan.
  final PlanState state;

  /// Where the plan is to go on from; null to leave it as it is.
  static Future<Baseline?> open(
    BuildContext context,
    HealthController health,
    PlanState state,
  ) => showAppSheet<Baseline>(
    context,
    barrierLabel: Texts.of(context).closeUnchanged,
    builder: (_) => AdaptSheet(health, state),
  );

  @override
  State<AdaptSheet> createState() => _AdaptSheetState();
}

class _AdaptSheetState extends State<AdaptSheet> {
  late final BaselineReader _reader = BaselineReader(widget.health);

  @override
  void dispose() {
    _reader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final style = Theme.of(context).textTheme.bodySmall!
        .copyWith(fontSize: 14, height: 20 / 14);
    return ListenableBuilder(
      listenable: _reader,
      builder: (context, _) {
        final baseline = _reader.baseline;
        return _Sheet(
          title: texts.adaptPlanQuestion,
          done: texts.adaptPlan,
          onDone: baseline == null
              ? null
              : () => Navigator.of(context).pop(baseline),
          children: [
            Text(texts.adaptPlanText(widget.state), style: style),
            if (baseline == null)
              FirstReadCard(texts.readingRuns, _reader.read?.share ?? 0)
            else if (_reader.isPartial)
              Text(texts.runsNotAllRead, style: style),
          ],
        );
      },
    );
  }
}
