import 'package:flutter/material.dart';

import '../gear/gear.dart';
import '../gear/gear_controller.dart';
import '../health/model.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_sheet.dart';
import '../widgets/line_icon.dart';
import '../widgets/radio_rows.dart';
import 'settings_parts.dart';

/// Shows with which shoes or bike an activity was done, and lets the user choose them.
class GearRow extends StatelessWidget {
  const GearRow(this.activity, {super.key, required this.gear});

  final Workout activity;
  final GearController gear;

  Future<void> _choose(BuildContext context) async {
    final picked = await showAppSheet<({Gear? gear})>(
      context,
      barrierLabel: Texts.of(context).cancel,
      builder: (_) => _GearChoice(activity, gear),
    );
    if (picked == null || !context.mounted) return;
    await saying(context, gear.choose(activity, picked.gear));
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final kind = GearKind.of(activity.sport);
    return MergeSemantics(
      child: AppCard(
        onTap: () => _choose(context),
        padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(13),
              ),
              child: LineIcon(
                kind == GearKind.bikes ? LineIcons.bike : LineIcons.shoe,
                size: 22,
                color: colors.primary,
              ),
            ),
            // Below each other if there is no room.
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(
                    texts.gearOfActivity(kind),
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    gear.chosenFor(activity)?.name ?? texts.chooseGear,
                    style: theme.textTheme.bodyMedium!.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: colors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Closes with what was picked, with null if nothing was.
class _GearChoice extends StatelessWidget {
  const _GearChoice(this.activity, this.gear);

  final Workout activity;
  final GearController gear;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final kind = GearKind.of(activity.sport);
    return ListenableBuilder(
      // The Mac can send others meanwhile.
      listenable: gear,
      builder: (context, _) {
        final offered = gear.offeredFor(activity);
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
              Semantics(
                header: true,
                child: Text(
                  texts.gearOfActivity(kind),
                  style: theme.textTheme.titleMedium!.copyWith(
                    fontSize: 20,
                    height: 1.3,
                  ),
                ),
              ),
              if (offered.isEmpty)
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    texts.noGearOffered(kind),
                    style: theme.textTheme.bodySmall!.copyWith(
                      fontSize: 14,
                      height: 20 / 14,
                    ),
                  ),
                )
              else
                RadioRows<String?>(
                  minHeight: 60,
                  rows: [
                    for (final one in offered)
                      (
                        one.id,
                        one.name,
                        '${texts.number(gear.kilometers(one))} km',
                      ),
                    (null, texts.noGearChosen, null),
                  ],
                  selected: gear.chosenFor(activity)?.id,
                  onChanged: (id) => Navigator.of(context).pop((
                    gear: offered.where((one) => one.id == id).firstOrNull,
                  )),
                ),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: largeButton.copyWith(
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
                child: Text(texts.cancel),
              ),
            ],
          ),
        );
      },
    );
  }
}
