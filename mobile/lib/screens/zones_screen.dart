import 'package:flutter/material.dart';

import '../profile/profile.dart';
import '../profile/profile_controller.dart';
import '../profile/zones.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/hint_card.dart';
import '../widgets/radio_rows.dart';
import 'settings_parts.dart';

/// The heart rate zones, how they are set, and what is missing for that.
class ZonesScreen extends StatelessWidget {
  const ZonesScreen(this.profile, {super.key, this.toSettings});

  final ProfileController profile;

  /// Opens the settings to enter what is missing; null if this was opened from there.
  final void Function(BuildContext context)? toSettings;

  static Future<void> open(
    BuildContext context,
    ProfileController profile, {
    void Function(BuildContext context)? toSettings,
  }) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ZonesScreen(profile, toSettings: toSettings),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final small = Theme.of(context).textTheme.bodySmall!;
    return ListenableBuilder(
      listenable: profile,
      builder: (context, _) {
        final known = profile.profile;
        final zones = known.zones;
        return SettingsPage(
          title: texts.heartRateZones,
          children: [
            if (zones == null)
              HintCard(
                title: texts.missingTitle(known.missing),
                text: texts.missingHint(known.missing),
                action: (
                  texts.enterInSettings,
                  switch (toSettings) {
                    final open? => () => open(context),
                    null => () => Navigator.of(context).pop(),
                  },
                ),
              )
            else
              _Zones(
                known,
                zones,
                onMoved: (index, steps) =>
                    saying(context, profile.moveBound(index, steps)),
              ),
            Section(
              texts.method,
              child: RadioRows(
                rows: [
                  for (final method in ZoneMethod.values)
                    (
                      method,
                      texts.zoneMethod(method),
                      texts.aboutMethod(method),
                    ),
                ],
                selected: known.method,
                onChanged: (method) => saying(context, profile.choose(method)),
                minHeight: 68,
              ),
            ),
            Text(
              texts.zonesNote(known),
              style: small.copyWith(height: 19 / 13),
            ),
          ],
        );
      },
    );
  }
}

class _Zones extends StatelessWidget {
  const _Zones(this.profile, this.zones, {required this.onMoved});

  final Profile profile;
  final ZoneBounds zones;
  final void Function(int index, int steps) onMoved;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    Widget mover(int index, int steps) => _Mover(
      steps < 0 ? '−' : '+',
      tooltip: texts.moveBound(index + 1, up: steps > 0),
      onPressed: profile.movedBounds(index, steps) == null
          ? null
          : () => onMoved(index, steps),
    );
    Widget range(int from, int to) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text.rich(
        TextSpan(
          text: texts.zoneRange(from, to),
          children: [
            TextSpan(
              text: ' ${texts.bpmUnit}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
        style: theme.textTheme.titleSmall,
      ),
    );
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          ZoneBar(zones),
          Column(
            children: [
              for (final (index, (:from, :to)) in zones.ranges.indexed)
                Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  decoration: BoxDecoration(
                    border: index == 0
                        ? null
                        : Border(top: BorderSide(color: colors.border)),
                  ),
                  child: Row(
                    spacing: 10,
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: colors.routeGradient[index],
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      Expanded(
                        child: MergeSemantics(
                          child: Row(
                            spacing: 8,
                            children: [
                              ConstrainedBox(
                                // Large text leaves some room for the range.
                                constraints: const BoxConstraints(maxWidth: 72),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    texts.zone(index + 1),
                                    style: theme.textTheme.bodyMedium!.copyWith(
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(child: range(from, to)),
                            ],
                          ),
                        ),
                      ),
                      if (profile.method == ZoneMethod.custom)
                        Row(
                          spacing: 4,
                          children: [mover(index, -1), mover(index, 1)],
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Moves a bound by one; pale if its neighbour is in the way.
class _Mover extends StatelessWidget {
  const _Mover(this.sign, {required this.tooltip, required this.onPressed});

  final String sign;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(AppSpacing.tapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: colors.surface,
        disabledBackgroundColor: colors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: ExcludeSemantics(
        child: Text(
          sign,
          textScaler: TextScaler.noScaling,
          style: theme.textTheme.bodyMedium!.copyWith(
            fontSize: 20,
            height: 1,
            color: onPressed == null ? colors.off : colors.text,
          ),
        ),
      ),
    );
  }
}
