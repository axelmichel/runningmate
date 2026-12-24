import 'package:flutter/material.dart';

import '../theme/colors.dart';
import '../theme/theme.dart';
import 'line_icon.dart';

/// The bar at the bottom: an icon with its label for each tab.
class AppTabBar extends StatelessWidget {
  const AppTabBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
    this.unavailable = const {},
  });

  final List<(LineIcons, String)> tabs;

  /// Index into [tabs].
  final int selected;
  final ValueChanged<int> onSelected;

  /// Indices of tabs that lead nowhere yet. They look like the others; VoiceOver says they are
  /// dimmed.
  final Set<int> unavailable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final position = MaterialLocalizations.of(context).tabLabel;
    return Material(
      color: colors.tabBar,
      shape: Border(top: BorderSide(color: colors.tabBarBorder)),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          // As iOS does, the labels grow only a little with the text size.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Row(
              spacing: 4,
              children: [
                for (final (index, (icon, label)) in tabs.indexed)
                  Expanded(
                    child: Semantics(
                      container: true,
                      button: true,
                      enabled: !unavailable.contains(index),
                      selected: index == selected,
                      child: InkWell(
                        onTap: unavailable.contains(index)
                            ? null
                            : () => onSelected(index),
                        borderRadius: BorderRadius.circular(AppRadius.tab),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 3,
                          children: [
                            Container(
                              width: 60,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: index == selected
                                    ? colors.activeTab
                                    : null,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.tab,
                                ),
                              ),
                              child: LineIcon(
                                icon,
                                size: 21,
                                color: index == selected
                                    ? colors.onActiveTab
                                    : colors.tabLabel,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                // VoiceOver also says which tab of how many.
                                semanticsLabel:
                                    '$label\n${position(tabIndex: index + 1, tabCount: tabs.length)}',
                                style: theme.textTheme.labelMedium!.copyWith(
                                  color: index == selected
                                      ? colors.text
                                      : colors.tabLabel,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
