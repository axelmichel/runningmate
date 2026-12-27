import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../health/period.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_sheet.dart';
import 'settings_parts.dart';

/// The day that was picked; null for none.
typedef PickedDay = ({DateTime? day});

/// Picks a day with the wheels of iOS. Closing it changes nothing.
class DaySheet extends StatefulWidget {
  const DaySheet({
    super.key,
    required this.title,
    required this.day,
    required this.first,
    required this.last,
    required this.none,
  });

  static final _first = DateTime(1900);
  static final _last = DateTime(2199, 12, 31);

  static Future<PickedDay?> open(
    BuildContext context, {
    required String title,
    required DateTime day,
    DateTime? first,
    DateTime? last,
    String? none,
  }) => showAppSheet<PickedDay>(
    context,
    barrierLabel: Texts.of(context).closeUnchanged,
    builder: (_) => DaySheet(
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
  State<DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<DaySheet> {
  late DateTime _picked = widget.day;

  void _close([PickedDay? picked]) => Navigator.of(context).pop(picked);

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        22,
        AppSpacing.page,
        MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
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
