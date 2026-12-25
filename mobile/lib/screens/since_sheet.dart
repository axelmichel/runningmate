import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';

/// Picks from which day on activities are transferred.
class SinceSheet extends StatefulWidget {
  const SinceSheet(this.since, {super.key, required this.last});

  final DateTime since;
  final DateTime last;

  /// The first day the desktop app asks Garmin for.
  static final first = DateTime(2000);

  /// Returns the day, null if the sheet was closed.
  static Future<DateTime?> open(
    BuildContext context,
    DateTime since, {
    required DateTime last,
  }) => showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).extension<AppColors>()!.background,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    barrierLabel: Texts.of(context).closeUnchanged,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => SinceSheet(since, last: last),
  );

  @override
  State<SinceSheet> createState() => _SinceSheetState();
}

class _SinceSheetState extends State<SinceSheet> {
  late DateTime _picked = widget.since;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        20,
        AppSpacing.page,
        MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          Semantics(
            header: true,
            child: Text(
              texts.activitiesSince,
              style: theme.textTheme.titleMedium!.copyWith(
                fontSize: 20,
                height: 1.3,
              ),
            ),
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
                initialDateTime: _picked,
                minimumDate: SinceSheet.first,
                maximumDate: widget.last,
                onDateTimeChanged: (day) =>
                    _picked = DateTime(day.year, day.month, day.day),
              ),
            ),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_picked),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
            child: Text(texts.done),
          ),
        ],
      ),
    );
  }
}
