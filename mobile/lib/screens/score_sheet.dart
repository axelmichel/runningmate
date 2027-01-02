import 'package:flutter/material.dart';

import '../health/model.dart';
import '../mac/mac_controller.dart';
import '../texts.dart';
import '../theme/theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/radio_rows.dart';
import 'settings_parts.dart';

/// Picks the effect score of an activity, or goes back to the calculated one. Closing it changes
/// nothing.
class ScoreSheet extends StatelessWidget {
  const ScoreSheet({
    super.key,
    required this.calculated,
    required this.corrected,
  });

  /// Null if there is none for the activity.
  final int? calculated;

  /// Null if the calculated one counts.
  final int? corrected;

  /// The sheet closes with what was picked: if that cannot be stored, the screen below says so.
  static Future<void> open(
    BuildContext context,
    Workout activity,
    MacController mac, {
    required int? calculated,
    required int? corrected,
  }) async {
    final picked = await showAppSheet<({int? score})>(
      context,
      barrierLabel: Texts.of(context).closeUnchanged,
      builder: (_) => ScoreSheet(calculated: calculated, corrected: corrected),
    );
    if (picked == null || !context.mounted) return;
    await saying(
      context,
      mac.describe(activity, {
        CaptionPart.effectScore: picked.score?.toString() ?? '',
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        20,
        AppSpacing.page,
        MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          SheetHeader(
            texts.effectScore,
            closeLabel: texts.closeUnchanged,
            onClose: () => Navigator.of(context).pop(),
          ),
          RadioRows<int?>(
            rows: [
              (null, texts.withoutCorrection(calculated), null),
              for (var score = 1; score <= 12; score++)
                (score, '$score', texts.aboutScore(score)),
            ],
            selected: corrected,
            onChanged: (score) => Navigator.of(context).pop((score: score)),
          ),
        ],
      ),
    );
  }
}
