import 'package:flutter/material.dart';

import '../open_link.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_card.dart';
import '../widgets/app_sheet.dart';
import '../widgets/line_icon.dart';
import 'settings_parts.dart';

/// On a map: leads to who made it, as the licence of its data asks for.
class MapCreditsButton extends StatelessWidget {
  const MapCreditsButton({super.key});

  /// Of the circle; around it there is room to tap.
  static const size = 28.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return IconButton(
      tooltip: Texts.of(context).mapData,
      onPressed: () => showMapCredits(context),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(AppSpacing.tapTarget),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const CircleBorder(),
      ),
      icon: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.card,
          shape: BoxShape.circle,
          border: Border.all(color: colors.border),
        ),
        child: LineIcon(LineIcons.info, size: 18, color: colors.text),
      ),
    );
  }
}

/// Who made the map, each with its page.
Future<void> showMapCredits(BuildContext context) => showAppSheet<void>(
  context,
  barrierLabel: Texts.of(context).close,
  builder: (_) => const _MapCredits(),
);

class _MapCredits extends StatefulWidget {
  const _MapCredits();

  @override
  State<_MapCredits> createState() => _MapCreditsState();
}

class _MapCreditsState extends State<_MapCredits> {
  /// Whether the page tapped last could not be opened.
  bool _failed = false;

  Future<void> _open(String address) async {
    setState(() => _failed = false);
    try {
      await LinkOpener.of(context)(Uri.parse(address));
    } on Exception {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final credits = [
      (
        texts.openStreetMapContributors,
        'https://www.openstreetmap.org/copyright',
      ),
      ('© OpenMapTiles', 'https://openmaptiles.org'),
      ('OpenFreeMap', 'https://openfreemap.org'),
    ];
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
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    texts.mapData,
                    style: theme.textTheme.titleMedium!.copyWith(
                      fontSize: 20,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                tooltip: texts.close,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (final (index, (name, address)) in credits.indexed)
                  SettingsRow(
                    name,
                    isFirst: index == 0,
                    onTap: () => _open(address),
                  ),
              ],
            ),
          ),
          if (_failed)
            Semantics(
              liveRegion: true,
              child: Text(
                texts.pageNotOpened,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall!.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
