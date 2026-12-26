import 'dart:async';

import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../map/map_controller.dart';
import '../open_link.dart';
import '../profile/profile.dart';
import '../profile/profile_controller.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../widgets/app_card.dart';
import '../widgets/app_switch.dart';
import '../widgets/line_icon.dart';
import '../widgets/name_and_detail.dart';
import '../widgets/without_function.dart';
import 'about_section.dart';
import 'detail_sheet.dart';
import 'match_screen.dart';
import 'pairing_screen.dart';
import 'settings_parts.dart';
import 'zones_screen.dart';

/// What the user can say about themselves, all of it optional, whether the map may be loaded, and
/// about the app.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.profile,
    required this.mac,
    required this.map,
  });

  final ProfileController profile;
  final MacController mac;
  final MapController map;

  static Future<void> open(
    BuildContext context, {
    required ProfileController profile,
    required MacController mac,
    required MapController map,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SettingsScreen(profile: profile, mac: mac, map: map),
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

  /// Turned on, it goes on with what differs, or says why nothing could be matched.
  Future<void> _match(BuildContext context, bool matches) async {
    final messenger = ScaffoldMessenger.of(context);
    final texts = Texts.of(context);
    final outcome = await mac.setMatches(matches);
    if (mac.comparison != null && context.mounted) {
      if (ModalRoute.of(context)?.isCurrent != true) return;
      return MatchScreen.open(context, mac, from: texts.settings);
    }
    if (outcome == null || outcome is SyncDone) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texts.syncOutcome(outcome))));
  }

  Future<void> _deleteAll(BuildContext context) async {
    final texts = Texts.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).extension<AppColors>()!.card,
        // Large text does not fit a small iPhone.
        scrollable: true,
        title: Text(texts.deleteDetailsTitle),
        content: Text(
          texts.deleteDetailsHint(
            profile.profile.matching,
            isPaired: mac.isPaired,
          ),
        ),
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
      listenable: Listenable.merge([profile, mac, map]),
      builder: (context, _) {
        final known = profile.profile;
        final zones = known.zones;
        final differing = mac.comparison?.differences.length ?? 0;
        Widget note(String text) => Text(
          text,
          style: theme.textTheme.bodySmall!.copyWith(height: 19 / 13),
        );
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
              texts.equipmentAndApp,
              child: AppCard(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    // Without a number: the app does not know any yet.
                    WithoutFunction(
                      child: SettingsRow(
                        texts.shoesAndBikes,
                        detail: texts.chooseForActivities,
                        isFirst: true,
                        leadsOn: true,
                      ),
                    ),
                    SettingsRow(
                      texts.language,
                      detail: texts.opensIosSettings,
                      value: texts.languageName,
                      onTap: SystemSettings.of(context),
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
            if (mac.isPaired) ...[
              _Ticking(
                builder: (context) => _SwitchCard(
                  texts.matchWithMac,
                  texts.matchState(
                    known.matching,
                    differing: differing,
                    details: mac.details,
                    now: mac.health.now(),
                  ),
                  value: known.matching.isOn,
                  onChanged: (matches) =>
                      saying(context, _match(context, matches)),
                ),
              ),
              if (differing > 0) ...[
                note(texts.untilChosen),
                OutlinedButton(
                  onPressed: () =>
                      MatchScreen.open(context, mac, from: texts.settings),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: colors.card,
                    side: BorderSide(color: colors.border),
                    textStyle: theme.textTheme.labelLarge!.copyWith(
                      fontSize: 15,
                    ),
                  ),
                  child: Text(texts.chooseDetails, textAlign: TextAlign.center),
                ),
              ] else if (known.matching.agreed != null)
                note(texts.appliesToBoth),
            ] else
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
                      onPressed: () => PairingScreen.open(
                        context,
                        mac,
                        from: texts.settings,
                      ),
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
            Section(
              texts.map,
              child: _SwitchCard(
                texts.loadMap,
                texts.loadMapHint,
                value: map.loads == true,
                onChanged: (loads) => saying(context, map.setLoads(loads)),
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
            const AboutSection(),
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
    return SettingsRow(
      texts.detailName(detail),
      detail: texts.detailNote(profile, detail),
      value: value == null
          ? texts.enterDetail
          : texts.detailValue(detail, value),
      // Without one it asks for it.
      valueStyle: value == null
          ? theme.textTheme.bodyMedium!.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.primary,
            )
          : null,
      isFirst: isFirst,
      onTap: onTap,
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
            Expanded(
              child: Padding(
                // For a detail of several lines.
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: NameAndDetail(name, detail),
              ),
            ),
            AppSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    ),
  );
}

/// Builds again now and then, which keeps "… ago" true while the screen stays open.
class _Ticking extends StatefulWidget {
  const _Ticking({required this.builder});

  final WidgetBuilder builder;

  @override
  State<_Ticking> createState() => _TickingState();
}

class _TickingState extends State<_Ticking> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(
      const Duration(seconds: 30),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}
