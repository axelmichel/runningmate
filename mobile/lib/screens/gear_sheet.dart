import 'package:flutter/material.dart';

import '../gear/gear.dart';
import '../gear/gear_controller.dart';
import '../profile/profile.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_switch.dart';
import '../widgets/name_and_detail.dart';
import 'delete_sheet.dart';
import 'settings_parts.dart';
import 'stepper_row.dart';

/// Adds shoes or a bike, or changes or deletes them. Closing it changes nothing.
class GearSheet extends StatefulWidget {
  const GearSheet(this.gear, this.kind, this.before, {super.key});

  final GearController gear;
  final GearKind kind;

  /// Null for new ones.
  final Gear? before;

  /// The sheet closes with the change to make: if that fails, the screen below says so.
  static Future<void> open(
    BuildContext context,
    GearController gear,
    GearKind kind, [
    Gear? before,
  ]) async {
    final change = await showAppSheet<Future<void> Function()>(
      context,
      barrierLabel: Texts.of(context).closeUnchanged,
      builder: (_) => GearSheet(gear, kind, before),
    );
    if (change != null && context.mounted) await saying(context, change());
  }

  @override
  State<GearSheet> createState() => _GearSheetState();
}

class _GearSheetState extends State<GearSheet> {
  /// A bike weighs less, as in the desktop app.
  static const _tooHeavy = 50.0;

  late final _name = TextEditingController(text: widget.before?.name);
  late double? _weight = widget.before?.weight;
  late bool _isInUse = widget.before?.isInUse ?? true;

  bool get _isTooHeavy => (_weight ?? 0) >= _tooHeavy;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _close([Future<void> Function()? change]) =>
      Navigator.of(context).pop(change);

  void _done() {
    final name = _name.text;
    _close(
      () => widget.gear.save(
        widget.kind,
        gear: widget.before,
        name: name,
        weight: _weight,
        isInUse: _isInUse,
      ),
    );
  }

  Future<void> _delete(Gear gear) async {
    final texts = Texts.of(context);
    final isSure = await DeleteSheet.isSure(
      context,
      title: texts.deleteGearQuestion(gear.name),
      hint: texts.deleteGearHint(gear.kind, isShared: widget.gear.isShared),
    );
    if (isSure && mounted) _close(() => widget.gear.delete(gear));
  }

  static OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.row),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final before = widget.before;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final canStore = _name.text.trim().isNotEmpty && !_isTooHeavy;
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
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    before == null
                        ? texts.newGear(widget.kind)
                        : texts.editGear(widget.kind),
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              // The field says it to VoiceOver.
              ExcludeSemantics(
                child: Text(texts.gearName, style: theme.textTheme.bodySmall),
              ),
              Semantics(
                label: texts.gearName,
                child: TextField(
                  controller: _name,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  style: theme.textTheme.bodyMedium!.copyWith(
                    color: colors.text,
                  ),
                  decoration: InputDecoration(
                    hintText: texts.gearNameHint(widget.kind),
                    hintStyle: theme.textTheme.bodyMedium!.copyWith(
                      color: colors.textMuted,
                    ),
                    filled: true,
                    fillColor: colors.card,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 15,
                    ),
                    enabledBorder: _border(colors.border),
                    focusedBorder: _border(colors.primary),
                  ),
                ),
              ),
            ],
          ),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 2, 14, 2),
            child: Column(
              children: [
                if (widget.kind == GearKind.bikes)
                  StepperRow(
                    texts.detailName(Detail.weight),
                    detail: _isTooHeavy
                        ? texts.weightBelow(_tooHeavy)
                        : texts.optional,
                    isInCard: true,
                    value: _weight,
                    first: 9,
                    step: 0.1,
                    most: _tooHeavy - 0.1,
                    unit: 'kg',
                    empty: texts.noLimit,
                    format: StepperFormat.number(texts, decimals: 1),
                    onChanged: (weight) => setState(
                      () => _weight = switch (weight) {
                        final weight? => (weight * 10).round() / 10,
                        null => null,
                      },
                    ),
                  ),
                MergeSemantics(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 68),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: NameAndDetail(texts.inUse, texts.inUseHint),
                        ),
                        AppSwitch(
                          value: _isInUse,
                          onChanged: (isInUse) =>
                              setState(() => _isInUse = isInUse),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Opacity(
            opacity: canStore ? 1 : 0.45,
            child: FilledButton(
              onPressed: canStore ? _done : null,
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.primary),
                foregroundColor: WidgetStatePropertyAll(colors.onPrimary),
              ),
              child: Text(texts.done),
            ),
          ),
          if (before != null)
            Center(
              child: TextButton(
                onPressed: () => _delete(before),
                style: TextButton.styleFrom(
                  foregroundColor: colors.newLabel,
                  textStyle: theme.textTheme.labelLarge!.copyWith(fontSize: 15),
                ),
                child: Text(texts.delete),
              ),
            ),
        ],
      ),
    );
  }
}
