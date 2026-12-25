import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../health/model.dart';
import '../profile/profile.dart';
import '../profile/profile_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/line_icon.dart';
import '../widgets/radio_rows.dart';
import 'settings_parts.dart';

/// Enters, changes or removes a [Detail]. Closing it changes nothing.
class DetailSheet extends StatefulWidget {
  const DetailSheet(this.profile, this.detail, {super.key});

  final ProfileController profile;
  final Detail detail;

  /// The sheet closes with the change to make: if that fails, the screen below says so.
  static Future<void> open(
    BuildContext context,
    ProfileController profile,
    Detail detail,
  ) async {
    final change = await showModalBottomSheet<Future<void> Function()>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).extension<AppColors>()!.background,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      barrierLabel: Texts.of(context).closeUnchanged,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => DetailSheet(profile, detail),
    );
    if (change != null && context.mounted) await saying(context, change());
  }

  @override
  State<DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends State<DetailSheet> {
  ProfileController get _profile => widget.profile;
  Detail get _detail => widget.detail;

  bool get _isNumber => _detail != Detail.birthday && _detail != Detail.sex;
  int get _decimals => _detail == Detail.weight ? 1 : 0;

  /// The value when the sheet was opened; null without one.
  late final Object? _before = _profile.profile[_detail];

  /// The birthday or sex picked so far.
  late Object? _picked = _before ?? _start;

  /// The number typed so far.
  final _number = TextEditingController();
  bool _begun = false;

  /// Whether to say which numbers can be entered.
  bool _saysLimits = false;

  /// Where to begin without a value.
  Object? get _start => switch (_detail) {
    Detail.birthday => DateTime(1990),
    Detail.sex => null,
    Detail.weight => 70.0,
    Detail.maximumHeartRate => 180,
    Detail.restingHeartRate => 60,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun || !_isNumber) return;
    _begun = true;
    _show((_before ?? _start)! as num);
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _show(num value) {
    final text = Texts.of(context).number(value, decimals: _decimals);
    _number.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// What was entered so far; null for no answer, and for what is no number.
  Object? get _value {
    if (!_isNumber) return _picked;
    final number = double.tryParse(_number.text.replaceFirst(',', '.'));
    return _detail == Detail.weight ? number : number?.round();
  }

  void _step(int steps) {
    final (:lowest, :highest) = _profile.profile.limits(_detail);
    final value = (_value ?? _before ?? _start)! as num;
    final next = _detail == Detail.weight
        ? (value * 10 + steps).round() / 10
        : value + steps;
    setState(() {
      _show(next.clamp(lowest, highest));
      _saysLimits = false;
    });
  }

  void _close([Future<void> Function()? change]) =>
      Navigator.of(context).pop(change);

  void _done() {
    final value = _value;
    // No answer for the sex.
    if (value == null && !_isNumber) {
      return _close(() => _profile.remove(_detail));
    }
    // One of Apple Health goes on following it if it was not changed.
    if (value != null && value == _before) return _close();
    if (value == null || !_profile.profile.isValid(_detail, value)) {
      return setState(() => _saysLimits = true);
    }
    _close(() => _profile.enter(_detail, value));
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final large = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 18),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.row),
        ),
      ),
    );
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return ListenableBuilder(
      // Apple Health can be read meanwhile.
      listenable: _profile,
      builder: (context, _) {
        final offered = _profile.profile.offered(_detail)?.value;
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
            spacing: 18,
            children: [
              _header(texts, theme, colors),
              switch (_detail) {
                Detail.birthday => _birthday(theme, colors),
                Detail.sex => RadioRows<Object?>(
                  rows: [
                    for (final sex in const [Sex.female, Sex.male, null])
                      (sex, texts.sexName(sex), null),
                  ],
                  selected: _picked,
                  onChanged: (sex) => setState(() => _picked = sex),
                ),
                _ => _numberField(texts, theme, colors),
              },
              if (offered != null && offered != _value)
                OutlinedButton(
                  onPressed: () => _close(() => _profile.takeOffered(_detail)),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: colors.card,
                    side: BorderSide(color: colors.border),
                    textStyle: theme.textTheme.labelLarge!.copyWith(
                      fontSize: 15,
                    ),
                  ),
                  child: Text(
                    texts.takeFromHealth(texts.detailValue(_detail, offered)),
                    textAlign: TextAlign.center,
                  ),
                ),
              Row(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: () => _close(() => _profile.remove(_detail)),
                    style: large.copyWith(
                      backgroundColor: WidgetStatePropertyAll(colors.card),
                      foregroundColor: WidgetStatePropertyAll(colors.text),
                      side: WidgetStatePropertyAll(
                        BorderSide(color: colors.border),
                      ),
                      textStyle: WidgetStatePropertyAll(
                        theme.textTheme.bodyMedium!.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    child: Text(texts.remove),
                  ),
                  Expanded(
                    child: FilledButton(
                      onPressed: _done,
                      style: large,
                      child: Text(texts.done),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _header(Texts texts, ThemeData theme, AppColors colors) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 12,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 2,
          children: [
            Semantics(
              header: true,
              child: Text(
                texts.detailName(_detail),
                style: theme.textTheme.titleMedium!.copyWith(
                  fontSize: 20,
                  height: 1.3,
                ),
              ),
            ),
            Text(
              texts.whyDetail(_detail),
              style: theme.textTheme.bodySmall!.copyWith(
                fontSize: 14,
                height: 20 / 14,
              ),
            ),
          ],
        ),
      ),
      IconButton(
        tooltip: texts.closeUnchanged,
        onPressed: _close,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(AppSpacing.tapTarget),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.button),
          ),
        ),
        icon: LineIcon(LineIcons.close, size: 20, color: colors.text),
      ),
    ],
  );

  Widget _birthday(ThemeData theme, AppColors colors) => SizedBox(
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
        initialDateTime: _picked! as DateTime,
        minimumDate: Profile.firstBirthday,
        maximumDate: _profile.profile.lastBirthday,
        onDateTimeChanged: (day) =>
            setState(() => _picked = DateTime(day.year, day.month, day.day)),
      ),
    ),
  );

  Widget _numberField(Texts texts, ThemeData theme, AppColors colors) {
    final (:lowest, :highest) = _profile.profile.limits(_detail);
    final value = _value as num?;
    Widget stepper(String sign, String tooltip, int steps, bool possible) =>
        IconButton(
          tooltip: tooltip,
          onPressed: possible ? () => _step(steps) : null,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(60),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: colors.card,
            disabledBackgroundColor: colors.card,
            side: BorderSide(color: colors.border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          icon: ExcludeSemantics(
            child: Text(
              sign,
              textScaler: TextScaler.noScaling,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 28,
                height: 1,
                color: possible ? colors.text : colors.off,
              ),
            ),
          ),
        );
    return Column(
      spacing: 10,
      children: [
        Row(
          spacing: 10,
          children: [
            stepper('−', texts.less, -1, value == null || value > lowest),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    IntrinsicWidth(
                      child: Semantics(
                        label: texts.detailName(_detail),
                        child: _field(theme),
                      ),
                    ),
                    Text(
                      ' ${texts.detailUnit(_detail)}',
                      style: theme.textTheme.bodyMedium!.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            stepper('+', texts.more, 1, value == null || value < highest),
          ],
        ),
        if (_saysLimits)
          Semantics(
            liveRegion: true,
            child: Text(
              texts.detailLimits(_profile.profile, _detail),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall!.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
      ],
    );
  }

  /// Up to three digits, and one after the comma for the weight.
  static final _whole = RegExp(r'^\d{0,3}$');
  static final _oneDecimal = RegExp(r'^\d{0,3}([.,]\d?)?$');

  Widget _field(ThemeData theme) => TextField(
    controller: _number,
    onChanged: (_) => setState(() => _saysLimits = false),
    // Without this it would close the keyboard, also if the number cannot be entered.
    onEditingComplete: _done,
    keyboardType: TextInputType.numberWithOptions(decimal: _decimals > 0),
    inputFormatters: [
      TextInputFormatter.withFunction(
        (old, next) =>
            (_decimals > 0 ? _oneDecimal : _whole).hasMatch(next.text)
            ? next
            : old,
      ),
    ],
    textAlign: TextAlign.center,
    decoration: null,
    style: theme.textTheme.titleLarge!.copyWith(
      fontSize: 40,
      height: 1.2,
      letterSpacing: -0.8,
    ),
  );
}
