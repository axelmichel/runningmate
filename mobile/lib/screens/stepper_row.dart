import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/name_and_detail.dart';

/// How a value of a [StepperRow] is written and typed.
class StepperFormat {
  const StepperFormat({
    required this.shown,
    required this.typed,
    required this.parse,
    required this.allowed,
    required this.keyboard,
  });

  /// A number with up to [decimals]. With a comma or a point, whatever the keyboard has.
  factory StepperFormat.number(Texts texts, {int decimals = 0}) {
    String plain(double value) {
      final text = value.toStringAsFixed(decimals);
      return decimals == 0 ? text : text.replaceFirst(RegExp(r'\.?0+$'), '');
    }

    int decimalsOf(double value) => switch (plain(value).split('.')) {
      [_, final after] => after.length,
      _ => 0,
    };
    return StepperFormat(
      shown: (value) => texts.number(value, decimals: decimalsOf(value)),
      typed: (value) => texts.withDecimalSign(plain(value)),
      parse: (text) => double.tryParse(text.replaceFirst(',', '.')),
      allowed: RegExp(
        decimals == 0 ? r'^\d{0,7}$' : '^\\d{0,6}([.,]\\d{0,$decimals})?\$',
      ),
      keyboard: TextInputType.numberWithOptions(decimal: decimals > 0),
    );
  }

  /// A time in seconds: `45` are minutes, `50:00` minutes and seconds, `1:45:00` with hours.
  factory StepperFormat.time(Texts texts) {
    String clock(double value) => texts.clock(Duration(seconds: value.round()));
    return StepperFormat(
      shown: clock,
      typed: clock,
      parse: (text) {
        final parts = [
          for (final part in text.split(':')) int.tryParse(part) ?? 0,
        ];
        return switch (parts) {
          [final minutes] => minutes * 60.0,
          [final minutes, final seconds] => minutes * 60.0 + seconds,
          [final hours, final minutes, final seconds] =>
            hours * 3600.0 + minutes * 60 + seconds,
          _ => null,
        };
      },
      allowed: RegExp(r'^\d{0,3}(:\d{0,2}){0,2}$'),
      // Has the colon.
      keyboard: TextInputType.datetime,
    );
  }

  final String Function(double value) shown;
  final String Function(double value) typed;
  final double? Function(String text) parse;
  final RegExp allowed;
  final TextInputType keyboard;
}

/// A card with a value that is typed after a tap on it, or changed with a button at each side. Null
/// is no value.
class StepperRow extends StatefulWidget {
  const StepperRow(
    this.name, {
    super.key,
    this.detail,
    required this.value,
    required this.step,
    this.first,
    this.least,
    this.most,
    this.isInCard = false,
    this.unit = '',
    this.empty = '–',
    required this.format,
    required this.onChanged,
  });

  final String name;
  final String? detail;
  final double? value;

  /// How much a tap on a button adds or takes away.
  final double step;

  /// Where the button for more begins without a value, instead of a [step].
  final double? first;

  /// Down there the button for less is off. Without it, it goes on to no value.
  final double? least;

  /// Whether it stands in a card with others, and does not make its own.
  final bool isInCard;

  /// From there on the button for more is off.
  final double? most;
  final String unit;

  /// Instead of a value.
  final String empty;
  final StepperFormat format;

  /// Nothing above zero is no value.
  final ValueChanged<double?> onChanged;

  @override
  State<StepperRow> createState() => _StepperRowState();
}

class _StepperRowState extends State<StepperRow> {
  final _text = TextEditingController();
  late final _focus = FocusNode()..addListener(_show);

  /// What was typed last, to leave the text as it is while it says the same.
  double? _typed;

  @override
  void initState() {
    super.initState();
    _show();
  }

  @override
  void didUpdateWidget(StepperRow old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus || widget.value != _typed) _show();
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _show() {
    final value = widget.value;
    _typed = value;
    final format = widget.format;
    final text = value == null
        ? ''
        : _focus.hasFocus
        ? format.typed(value)
        : format.shown(value);
    if (text == _text.text) return;
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _change(double? value) {
    final next = value == null || value <= 0 ? null : value;
    _typed = next;
    widget.onChanged(next);
  }

  void _step(double by) {
    _change(switch ((widget.value, widget.first)) {
      (null, final first?) => first,
      (final value, _) => (value ?? 0) + by,
    });
    // Also in a field that is typed in.
    _typed = null;
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final StepperRow(:name, :value, :least, :most, :unit) = widget;
    Widget button(String sign, String label, double by, bool possible) =>
        IconButton(
          tooltip: label,
          onPressed: possible ? () => _step(by) : null,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(AppSpacing.tapTarget),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: colors.surface,
            disabledBackgroundColor: colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          icon: ExcludeSemantics(
            child: Text(
              sign,
              textScaler: TextScaler.noScaling,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 20,
                height: 1,
                color: possible ? colors.text : colors.off,
              ),
            ),
          ),
        );
    final style = theme.textTheme.titleMedium!;
    final row = Row(
      spacing: 8,
      children: [
        Expanded(child: NameAndDetail(name, widget.detail)),
        button(
          '−',
          texts.lessOf(name),
          -widget.step,
          value != null && (least == null || value > least),
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _focus.requestFocus,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: 78,
              maxWidth: 110,
              minHeight: AppSpacing.tapTarget,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  IntrinsicWidth(
                    child: Semantics(
                      label: name,
                      child: TextField(
                        controller: _text,
                        focusNode: _focus,
                        onChanged: (text) => _change(widget.format.parse(text)),
                        onTapOutside: (_) => _focus.unfocus(),
                        keyboardType: widget.format.keyboard,
                        inputFormatters: [
                          TextInputFormatter.withFunction(
                            (old, next) =>
                                widget.format.allowed.hasMatch(next.text)
                                ? next
                                : old,
                          ),
                        ],
                        textAlign: TextAlign.center,
                        decoration: InputDecoration.collapsed(
                          hintText: widget.empty,
                          hintStyle: style,
                        ),
                        style: style,
                      ),
                    ),
                  ),
                  if (unit.isNotEmpty && value != null)
                    Text(
                      ' $unit',
                      style: theme.textTheme.bodySmall!.copyWith(
                        fontWeight: FontWeight.w500,
                        color: colors.text,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        button(
          '+',
          texts.moreOf(name),
          widget.step,
          most == null || (value ?? 0) < most,
        ),
      ],
    );
    return widget.isInCard
        ? Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: row)
        : AppCard(padding: const EdgeInsets.fromLTRB(16, 8, 14, 8), child: row);
  }
}
