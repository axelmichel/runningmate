import 'package:flutter/material.dart';

import '../gear/gear.dart';
import '../gear/gear_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import 'gear_sheet.dart';
import 'settings_parts.dart';

/// All shoes and bikes with their kilometres, from where they are added and changed.
class GearScreen extends StatelessWidget {
  const GearScreen(this.gear, {super.key});

  final GearController gear;

  static Future<void> open(BuildContext context, GearController gear) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => GearScreen(gear)));

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final note = theme.textTheme.bodySmall!.copyWith(height: 19 / 13);
    return ListenableBuilder(
      listenable: gear,
      builder: (context, _) => SettingsPage(
        title: texts.shoesAndBikes,
        children: [
          for (final kind in GearKind.values)
            Section(
              texts.gearKind(kind),
              action: TextButton(
                onPressed: () => GearSheet.open(context, gear, kind),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: colors.primary,
                  textStyle: theme.textTheme.labelLarge!.copyWith(fontSize: 15),
                ),
                child: Text(texts.add, semanticsLabel: texts.addGear(kind)),
              ),
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (gear.of(kind).isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(texts.noGear(kind), style: note),
                      ),
                    for (final (index, one) in gear.of(kind).indexed)
                      Opacity(
                        opacity: one.isInUse ? 1 : 0.6,
                        child: SettingsRow(
                          one.name,
                          detail: texts.gearState(one),
                          value: texts.number(gear.kilometers(one)),
                          unit: 'km',
                          valueStyle: theme.textTheme.bodyMedium!.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.text,
                          ),
                          isFirst: index == 0,
                          onTap: () => GearSheet.open(context, gear, kind, one),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Text(texts.aboutGear, style: note),
        ],
      ),
    );
  }
}
