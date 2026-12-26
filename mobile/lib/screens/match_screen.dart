import 'package:flutter/material.dart';

import '../mac/mac_controller.dart';
import '../profile/matching.dart';
import '../profile/profile.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/screen_title.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';

/// Where iPhone and Mac have different details when they are matched for the first time, the user
/// chooses here. Going back changes nothing on either.
class MatchScreen extends StatefulWidget {
  const MatchScreen(this.mac, {super.key, required this.from});

  final MacController mac;

  /// The screen the back button leads to.
  final String from;

  /// [replaces] is whether the current screen is done.
  static Future<void> open(
    BuildContext context,
    MacController mac, {
    required String from,
    bool replaces = false,
  }) {
    final route = MaterialPageRoute<void>(
      builder: (_) => MatchScreen(mac, from: from),
    );
    final navigator = Navigator.of(context);
    return replaces ? navigator.pushReplacement(route) : navigator.push(route);
  }

  @override
  State<MatchScreen> createState() => _MatchScreenState();
}

class _MatchScreenState extends State<MatchScreen> {
  MacController get _mac => widget.mac;

  /// Stays while the screen closes.
  late Comparison _shown = _mac.comparison!;

  /// What of it Apple Health filled then.
  late Profile _compared = _mac.profile.profile;

  /// Where the Mac was chosen.
  final _onMac = <Matched>{};
  bool _isApplying = false;

  /// Why nothing was applied the last time.
  String? _problem;

  Side _side(Matched matched) =>
      _onMac.contains(matched) ? Side.mac : Side.iphone;

  @override
  void initState() {
    super.initState();
    _mac.addListener(_update);
  }

  @override
  void dispose() {
    _mac.removeListener(_update);
    super.dispose();
  }

  void _update() {
    if (_mac.comparison case final comparison?) {
      if (identical(comparison, _shown)) return;
      setState(() {
        _shown = comparison;
        _compared = _mac.profile.profile;
      });
    } else if (!_isApplying) {
      // Matched meanwhile, or no longer paired: there is nothing left to choose.
      _close();
    }
  }

  void _close() {
    _mac.removeListener(_update);
    // Not the one below if this is closing already.
    if (ModalRoute.of(context)!.isCurrent) Navigator.of(context).pop();
  }

  Future<void> _apply() async {
    final texts = Texts.of(context);
    setState(() {
      _isApplying = true;
      _problem = null;
    });
    final outcome = await _mac.matchDetails({
      for (final MapEntry(key: matched, value: difference)
          in _shown.differences.entries)
        matched: (between: difference, side: _side(matched)),
    });
    if (!mounted) return;
    if (_mac.comparison == null) return _close();
    setState(() {
      _isApplying = false;
      _problem = switch (outcome) {
        SyncDone(details: DetailsMatch.differs) => texts.changedMeanwhile,
        SyncDone() || SyncFailed() || null => texts.notMatchedNow,
        _ => texts.syncOutcome(outcome),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall!.copyWith(height: 19 / 13);
    final fits =
        _shown.agreedWith({
          for (final matched in _shown.differences.keys)
            matched: _side(matched),
        }) !=
        null;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppSpacing.page,
        title: Row(
          spacing: 12,
          children: [
            const AppBackButton(),
            Flexible(
              child: DefaultTextStyle.merge(
                style: theme.textTheme.titleSmall,
                child: ScreenTitle(widget.from),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        // As tall as the screen at least, with the button at its end.
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page,
                  8,
                  AppSpacing.page,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: AppSpacing.betweenCards,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 4,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            texts.whatApplies,
                            style: theme.textTheme.headlineSmall!.copyWith(
                              fontSize: 24,
                              height: 30 / 24,
                            ),
                          ),
                        ),
                        Text(
                          texts.howManyDiffer(_shown.differences.length),
                          style: theme.textTheme.bodySmall!.copyWith(
                            fontSize: 14,
                            height: 20 / 14,
                          ),
                        ),
                      ],
                    ),
                    for (final MapEntry(key: matched, value: difference)
                        in _shown.differences.entries)
                      _sides(texts, theme, matched, difference),
                    for (final side in Side.values.reversed)
                      if (_shown.onlyOn(side) case final only
                          when only.isNotEmpty)
                        Text(texts.onlyOn(side, only), style: small),
                    const Spacer(),
                    if (fits ? _problem : texts.heartRatesDoNotFit
                        case final problem?)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          problem,
                          style: small.copyWith(color: theme.colorScheme.error),
                        ),
                      ),
                    FilledButton(
                      onPressed: fits && !_isApplying ? _apply : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                      ),
                      child: Text(
                        texts.applyToBoth,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sides(
    Texts texts,
    ThemeData theme,
    Matched matched,
    Difference difference,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.betweenRows,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Semantics(
            header: true,
            child: Text(
              texts.matchedName(matched),
              style: theme.textTheme.titleSmall!.copyWith(height: 21 / 16),
            ),
          ),
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              for (final side in Side.values)
                Expanded(
                  child: _SideCard(
                    device: side == Side.iphone ? 'iPhone' : 'Mac',
                    says: texts.sideOf(matched, difference, side, _compared),
                    isChosen: _side(matched) == side,
                    onTap: _isApplying
                        ? null
                        : () => setState(() {
                            _problem = null;
                            side == Side.mac
                                ? _onMac.add(matched)
                                : _onMac.remove(matched);
                          }),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What a device has, with a border in the main colour if it is chosen.
class _SideCard extends StatelessWidget {
  const _SideCard({
    required this.device,
    required this.says,
    required this.isChosen,
    required this.onTap,
  });

  final String device;
  final (String, String) says;
  final bool isChosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final small = theme.textTheme.bodySmall!;
    final (value, detail) = says;
    return MergeSemantics(
      child: Semantics(
        checked: isChosen,
        inMutuallyExclusiveGroup: true,
        child: Material(
          color: colors.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.row),
            side: BorderSide(
              color: isChosen ? colors.primary : colors.border,
              width: 2,
            ),
          ),
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 84),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 2,
                children: [
                  Text(device, style: small.copyWith(height: 18 / 13)),
                  Text(
                    value,
                    style: theme.textTheme.titleMedium!.copyWith(
                      fontSize: 17,
                      height: 22 / 17,
                    ),
                  ),
                  Text(
                    detail,
                    style: small.copyWith(fontSize: 12, height: 16 / 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
