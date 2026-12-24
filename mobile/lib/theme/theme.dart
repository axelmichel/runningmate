import 'package:flutter/material.dart';

import 'colors.dart';

/// Corner radii of the design.
abstract final class AppRadius {
  static const card = 18.0;
  static const row = 16.0;
  static const button = 14.0;
  static const segmentedOuter = 16.0;
  static const segmentedInner = 12.0;

  /// Behind the icon of the active tab; from the drafts.
  static const tab = 12.0;
}

/// Spacing of the design.
abstract final class AppSpacing {
  static const page = 16.0;
  static const betweenCards = 14.0;
  static const betweenRows = 8.0;

  /// The smallest width and height of anything to tap.
  static const tapTarget = 44.0;
}

/// The look of the app in light or dark.
ThemeData appTheme(Brightness brightness) {
  final colors = brightness == Brightness.light
      ? AppColors.light
      : AppColors.dark;
  // The seed only fills what the design does not name, such as the error colours.
  final scheme =
      ColorScheme.fromSeed(
        seedColor: colors.primary,
        brightness: brightness,
      ).copyWith(
        primary: colors.primary,
        onPrimary: colors.onPrimary,
        secondaryContainer: colors.surface,
        onSecondaryContainer: colors.text,
        surface: colors.background,
        onSurface: colors.text,
        onSurfaceVariant: colors.textMuted,
        surfaceContainer: colors.card,
        surfaceContainerHighest: colors.surface,
        outline: colors.textMuted,
        outlineVariant: colors.border,
      );
  final text = _textTheme(colors);
  final button = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(
      Size.square(AppSpacing.tapTarget),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
    ),
  );
  return ThemeData(
    colorScheme: scheme,
    textTheme: text,
    extensions: [colors],
    appBarTheme: AppBarTheme(
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge!.copyWith(color: colors.text),
    ),
    cardTheme: CardThemeData(
      color: colors.card,
      elevation: 0,
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.page,
        vertical: AppSpacing.betweenCards / 2,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: colors.border),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.row),
      ),
      subtitleTextStyle: text.bodySmall,
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(style: button),
    textButtonTheme: TextButtonThemeData(style: button),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.tabBar,
      indicatorColor: colors.activeTab,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.tab),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? colors.onActiveTab
              : colors.tabLabel,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelMedium!.copyWith(
          color: states.contains(WidgetState.selected)
              ? colors.text
              : colors.tabLabel,
        ),
      ),
    ),
  );
}

/// The sizes of the design: title 28, detail title 24, section 17, row 16, secondary 13, smallest
/// 11 (only "New"), and 12 for the tab labels as in the drafts. All figures are tabular.
TextTheme _textTheme(AppColors colors) {
  TextStyle style(double size, [FontWeight weight = FontWeight.w400]) =>
      TextStyle(
        fontFamily: 'Geist',
        fontSize: size,
        fontWeight: weight,
        // The drafts set the two title sizes tighter and leave the rest as the font is.
        letterSpacing: size >= 24 ? -0.02 * size : 0,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
  const medium = FontWeight.w500;
  const semiBold = FontWeight.w600;
  final title = style(28, semiBold);
  return TextTheme(
    displayLarge: title,
    displayMedium: title,
    displaySmall: title,
    headlineLarge: title,
    headlineMedium: title,
    headlineSmall: style(24, semiBold),
    titleLarge: style(24, semiBold),
    titleMedium: style(17, semiBold),
    titleSmall: style(16, semiBold),
    bodyLarge: style(16),
    bodyMedium: style(16),
    bodySmall: style(13).copyWith(color: colors.textMuted),
    labelLarge: style(16, semiBold),
    labelMedium: style(12, medium),
    labelSmall: style(11, semiBold),
  );
}
