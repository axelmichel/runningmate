import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../profile/profile.dart';
import '../profile/profile_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/app_switch.dart';
import '../widgets/line_icon.dart';
import '../widgets/name_and_detail.dart';
import 'detail_sheet.dart';
import 'pairing_screen.dart';
import 'settings_parts.dart';
import 'zones_screen.dart';

/// What the user can say about themselves. All of it is optional.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.profile, required this.mac});

  final ProfileController profile;
  final MacController mac;

  static Future<void> open(
    BuildContext context, {
    required ProfileController profile,
    required MacController mac,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(profile: profile, mac: mac),
    ),
  );

  Future<void> _fill(BuildContext context, bool fills) async {
    final messenger = ScaffoldMessenger.of(context);
    final texts = Texts.of(context);
    if (await profile.setFillsFromHealth(fills)) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texts.healthNotRead)));
  }

  Future<void> _deleteAll(BuildContext context) async {
    final texts = Texts.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.card,
        title: Text(texts.deleteDetailsTitle),
        content: Text(texts.deleteDetailsHint(isPaired: mac.isPaired)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(texts.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(texts.delete),
          ),
        ],
      ),
    );
    if (sure == true && context.mounted) await saying(context, profile.clear());
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return ListenableBuilder(
      listenable: Listenable.merge([profile, mac]),
      builder: (context, _) {
        final known = profile.profile;
        final zones = known.zones;
        Widget rows(List<Detail> details) => AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              for (final (index, detail) in details.indexed)
                _DetailRow(
                  known,
                  detail,
                  isFirst: index == 0,
                  onTap: () => DetailSheet.open(context, profile, detail),
                ),
            ],
          ),
        );
        return SettingsPage(
          title: texts.settings,
          subtitle: texts.allOptional,
          children: [
            Section(
              texts.aboutYou,
              child: rows(const [Detail.birthday, Detail.sex, Detail.weight]),
            ),
            Section(
              texts.heartRate,
              child: rows(const [
                Detail.maximumHeartRate,
                Detail.restingHeartRate,
              ]),
            ),
            MergeSemantics(
              child: AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                onTap: () => ZonesScreen.open(context, profile),
                child: Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 9,
                        children: [
                          NameAndDetail(
                            texts.heartRateZones,
                            zones == null
                                ? texts.zonesNotSet
                                : texts.zoneMethod(known.method),
                          ),
                          if (zones != null) ZoneBar(zones),
                        ],
                      ),
                    ),
                    LineIcon(
                      LineIcons.chevronRight,
                      size: 18,
                      color: colors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            Section(
              texts.matching,
              child: _SwitchCard(
                texts.fillFromHealth,
                texts.fillFromHealthHint,
                value: known.fillsFromHealth,
                onChanged: (fills) => saying(context, _fill(context, fills)),
              ),
            ),
            // Matching the details with the Mac comes later; until then they stay here.
            if (mac.isPaired)
              _SwitchCard(
                texts.matchWithMac,
                texts.notMatched,
                value: false,
                onChanged: null,
              )
            else
              AppCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: NameAndDetail(texts.noMac, texts.detailsStayHere),
                    ),
                    FilledButton(
                      onPressed: () => PairingScreen.open(context, mac),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        textStyle: theme.textTheme.labelLarge!.copyWith(
                          fontSize: 14,
                        ),
                      ),
                      child: Text(texts.pair),
                    ),
                  ],
                ),
              ),
            if (!known.isEmpty)
              Center(
                child: TextButton(
                  onPressed: () => _deleteAll(context),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.newLabel,
                    textStyle: theme.textTheme.labelLarge!.copyWith(
                      fontSize: 15,
                    ),
                  ),
                  child: Text(texts.deleteDetails),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A detail with its value, or what it would be good for.
class _DetailRow extends StatelessWidget {
  const _DetailRow(
    this.profile,
    this.detail, {
    required this.isFirst,
    required this.onTap,
  });

  final Profile profile;
  final Detail detail;
  final bool isFirst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final value = profile[detail];
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              border: isFirst
                  ? null
                  : Border(top: BorderSide(color: colors.border)),
            ),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: NameAndDetail(
                    texts.detailName(detail),
                    texts.detailNote(profile, detail),
                  ),
                ),
                ConstrainedBox(
                  // Large text leaves some room for the name.
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value == null
                          ? texts.enterDetail
                          : texts.detailValue(detail, value),
                      style: theme.textTheme.bodyMedium!.copyWith(
                        fontWeight: value == null
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: value == null ? colors.primary : colors.text,
                      ),
                    ),
                  ),
                ),
                LineIcon(
                  LineIcons.chevronRight,
                  size: 18,
                  color: colors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchCard extends StatelessWidget {
  const _SwitchCard(
    this.name,
    this.detail, {
    required this.value,
    required this.onChanged,
  });

  final String name;
  final String detail;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Row(
          spacing: 12,
          children: [
            Expanded(child: NameAndDetail(name, detail)),
            AppSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    ),
  );
}
