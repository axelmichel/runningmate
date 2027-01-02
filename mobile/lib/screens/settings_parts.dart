/// What the settings and the heart rate zones have in common.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../profile/zones.dart';
import '../texts.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import '../widgets/app_back_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_switch.dart';
import '../widgets/line_icon.dart';
import '../widgets/name_and_detail.dart';

/// A screen of the settings: its header above [children].
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.bottom,
    required this.children,
  });

  final String title;
  final String? subtitle;

  /// At the right of the header.
  final Widget? action;

  /// Below [children], at the end of the screen if these leave room.
  final Widget? bottom;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final subtitle = this.subtitle;
    final bottom = this.bottom;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: AppSpacing.page,
        title: Row(
          spacing: 12,
          children: [
            const AppBackButton(),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleLarge!.copyWith(
                        fontSize: 20,
                        height: 1.25,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        style: text.bodySmall!.copyWith(height: 18 / 13),
                      ),
                  ],
                ),
              ),
            ),
            ?action,
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        // What is scrolled goes on below the home indicator.
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final padding = EdgeInsets.fromLTRB(
              AppSpacing.page,
              8,
              AppSpacing.page,
              max(16, MediaQuery.viewPaddingOf(context).bottom),
            );
            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.betweenCards,
              children: children,
            );
            return SingleChildScrollView(
              padding: padding,
              child: bottom == null
                  ? content
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: max(
                          0,
                          constraints.maxHeight - padding.vertical,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        spacing: AppSpacing.betweenCards,
                        children: [content, bottom],
                      ),
                    ),
            );
          },
        ),
      ),
    );
  }
}

/// A card below its title.
class Section extends StatelessWidget {
  const Section(
    this.title, {
    super.key,
    this.isField = false,
    this.action,
    required this.child,
  });

  final String title;

  /// Smaller, for one thing to enter.
  final bool isField;

  /// At the right of the title.
  final Widget? action;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.betweenRows,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium!
                      .copyWith(fontSize: isField ? 15 : null),
                ),
              ),
            ),
            ?action,
          ],
        ),
        child,
      ],
    ),
  );
}

/// A row of a card: [name] with [detail] below it, [value] at the right. With [onTap] it leads on,
/// which [leadsOn] also shows for a row that is still without function.
class SettingsRow extends StatelessWidget {
  const SettingsRow(
    this.name, {
    super.key,
    this.detail,
    this.value,
    this.unit,
    this.valueStyle,
    this.isFirst = false,
    this.onTap,
    bool? leadsOn,
  }) : leadsOn = leadsOn ?? onTap != null;

  final String name;
  final String? detail;
  final String? value;

  /// Smaller behind [value].
  final String? unit;

  /// Of [value], instead of the usual one.
  final TextStyle? valueStyle;

  /// The first one has no line above it.
  final bool isFirst;
  final VoidCallback? onTap;
  final bool leadsOn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final value = this.value;
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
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
                Expanded(child: NameAndDetail(name, detail)),
                if (value != null)
                  ConstrainedBox(
                    // Large text leaves some room for the name.
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text.rich(
                        TextSpan(
                          text: value,
                          children: [
                            if (unit case final unit?)
                              TextSpan(
                                text: ' $unit',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                        style:
                            valueStyle ??
                            theme.textTheme.bodyMedium!.copyWith(
                              fontWeight: FontWeight.w500,
                              color: colors.text,
                            ),
                      ),
                    ),
                  ),
                if (leadsOn)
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

/// A card with a switch: its [name], and in [detail] what it does.
class SwitchCard extends StatelessWidget {
  const SwitchCard(
    this.name,
    this.detail, {
    required this.value,
    required this.onChanged,
    this.status,
    super.key,
  });

  final String name;
  final String detail;

  /// How it stands, below the detail.
  final Widget? status;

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [NameAndDetail(name, detail), ?status],
                ),
              ),
            ),
            AppSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    ),
  );
}

/// The zones side by side, each as wide as its range.
class ZoneBar extends StatelessWidget {
  const ZoneBar(this.zones, {super.key});

  final ZoneBounds zones;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Row(
      spacing: 3,
      children: [
        for (final (index, (:from, :to)) in zones.ranges.indexed)
          Expanded(
            flex: max(1, to - from + 1),
            child: Container(
              height: 12,
              decoration: BoxDecoration(
                color: colors.routeGradient[index],
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
      ],
    );
  }
}

/// Says so if [change] could not be stored. Returns whether it was.
Future<bool> saying(BuildContext context, Future<void> change) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = Texts.of(context).notSaved;
  try {
    await change;
    return true;
  } on Exception {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(failed)));
    return false;
  }
}

/// The button at the end of a screen or sheet.
final largeButton = FilledButton.styleFrom(
  minimumSize: const Size(0, 52),
  padding: const EdgeInsets.symmetric(horizontal: 18),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.row),
  ),
);

/// What a screen is for and the other thing to do, side by side at its end. Without a function they are
/// off.
class TwoButtons extends StatelessWidget {
  const TwoButtons({
    super.key,
    required this.other,
    required this.onOther,
    required this.main,
    required this.onMain,
  });

  final String other;
  final VoidCallback? onOther;
  final String main;
  final VoidCallback? onMain;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Row(
      spacing: AppSpacing.betweenRows,
      children: [
        ConstrainedBox(
          // With very large letters it leaves room for the other one.
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.42,
          ),
          child: Opacity(
            opacity: onOther == null ? 0.45 : 1,
            child: OutlinedButton(
              onPressed: onOther,
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.card),
                foregroundColor: WidgetStatePropertyAll(colors.text),
                side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
              ),
              child: Text(
                other,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ),
        Expanded(
          child: Opacity(
            opacity: onMain == null ? 0.45 : 1,
            child: FilledButton(
              onPressed: onMain,
              style: largeButton.copyWith(
                backgroundColor: WidgetStatePropertyAll(colors.primary),
                foregroundColor: WidgetStatePropertyAll(colors.onPrimary),
              ),
              child: Text(main, textAlign: TextAlign.center),
            ),
          ),
        ),
      ],
    );
  }
}
