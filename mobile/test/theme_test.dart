import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/screens/activities_header.dart';
import 'package:runningmate_companion/widgets/app_tab_bar.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';

import 'fake_health.dart';
import 'geist.dart';

/// The button beside the title of the activities, which leads to what is in Apple Health.
final inventoryButton = find.descendant(
  of: find.byType(ActivitiesHeader),
  matching: find.byType(IconButton),
);

void main() {
  final morning = DateTime(2030, 5, 20, 8);

  Future<void> open(
    WidgetTester tester,
    Brightness brightness, {
    double width = 390,
    String language = 'en',
    String sport = 'running',
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final health = FakeHealth()
      ..allWorkouts = [
        workout('a', morning, sport: sport, distanceMeters: 10250),
      ]
      ..allSamples = {
        HealthKind.restingHeartRate: [sample(morning, 50)],
      };
    await tester.pumpWidget(
      CompanionApp(source: health, now: () => DateTime(2030, 5, 20, 15)),
    );
    await tester.pumpAndSettle();
  }

  /// The style the text is painted with.
  TextStyle styleOf(WidgetTester tester, String text) => tester
      .widget<RichText>(
        find.descendant(of: find.text(text), matching: find.byType(RichText)),
      )
      .text
      .style!;

  Color? materialColor(WidgetTester tester, Finder of) => tester
      .widget<Material>(
        find.descendant(of: of, matching: find.byType(Material)).first,
      )
      .color;

  void expectType(TextStyle style, double size, FontWeight weight) {
    expect(style.fontFamily, 'Geist');
    expect(style.fontSize, size);
    expect(style.fontWeight, weight);
    // As in the drafts: titles tighter, the rest without the spacing of Material.
    expect(style.letterSpacing, size >= 24 ? -0.02 * size : 0);
    expect(style.fontFeatures, const [FontFeature.tabularFigures()]);
  }

  for (final (brightness, colors) in [
    (Brightness.light, AppColors.light),
    (Brightness.dark, AppColors.dark),
  ]) {
    testWidgets('follows the system into ${brightness.name} mode', (
      tester,
    ) async {
      await open(tester, brightness);
      final context = tester.element(find.byType(Scaffold));
      final theme = Theme.of(context);
      expect(theme.brightness, brightness);
      expect(theme.extension<AppColors>(), same(colors));
      final scheme = theme.colorScheme;
      expect(
        [
          scheme.primary,
          scheme.onPrimary,
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          scheme.surface,
          scheme.onSurface,
          scheme.onSurfaceVariant,
          scheme.surfaceContainer,
          scheme.surfaceContainerHighest,
          scheme.outline,
          scheme.outlineVariant,
        ],
        [
          colors.primary,
          colors.onPrimary,
          colors.surface,
          colors.text,
          colors.background,
          colors.text,
          colors.textMuted,
          colors.card,
          colors.surface,
          colors.textMuted,
          colors.border,
        ],
      );
      // Nothing scrolled under the app bar tints or lifts it.
      expect(theme.appBarTheme.scrolledUnderElevation, 0);

      // Spacing and radii for rows, buttons and cards without their own margin.
      expect(
        theme.listTileTheme.contentPadding,
        const EdgeInsets.symmetric(horizontal: 16),
      );
      expect(
        theme.listTileTheme.shape,
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      );
      expect(
        theme.cardTheme.margin,
        const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      );
      for (final style in [
        theme.filledButtonTheme.style!,
        theme.outlinedButtonTheme.style!,
        theme.textButtonTheme.style!,
      ]) {
        expect(style.minimumSize!.resolve({}), const Size(44, 44));
        expect(
          style.shape!.resolve({}),
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        );
      }
      expect(materialColor(tester, find.byType(Scaffold)), colors.background);
      expect(materialColor(tester, find.byType(AppTabBar)), colors.tabBar);

      // Title of the screen, row and its secondary line.
      Finder tabLabel(String text) => find.descendant(
        of: find.byType(AppTabBar),
        matching: find.text(text),
      );
      TextStyle tabStyle(String text) => tester
          .widget<RichText>(
            find.descendant(
              of: tabLabel(text),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;
      final title = tester
          .widgetList<RichText>(
            find.descendant(
              of: find.byType(ListView),
              matching: find.text('Activities', findRichText: true),
            ),
          )
          .first
          .text
          .style!;
      expectType(title, 28, FontWeight.w600);
      expect(title.color, colors.text);
      expectType(styleOf(tester, 'Running'), 16, FontWeight.w600);
      final secondary = styleOf(tester, '1:00:00');
      expectType(secondary, 13, FontWeight.w400);
      expect(secondary.color, colors.textMuted);

      // Tab bar.
      final active = tabStyle('Activities');
      expectType(active, 12, FontWeight.w500);
      expect(active.color, colors.text);
      expect(styleOf(tester, 'Daily values').color, colors.tabLabel);
      Color iconColor(LineIcons icon) => tester
          .widget<LineIcon>(
            find.descendant(
              of: find.byType(AppTabBar),
              matching: find.byWidgetPredicate(
                (widget) => widget is LineIcon && widget.icon == icon,
              ),
            ),
          )
          .color;
      expect(iconColor(LineIcons.activity), colors.onActiveTab);
      expect(iconColor(LineIcons.heartPulse), colors.tabLabel);

      // Daily values: a card with a section title.
      await tester.tap(find.text('Daily values'));
      await tester.pumpAndSettle();
      expect(materialColor(tester, find.byType(AppBar)), colors.background);
      expectType(styleOf(tester, 'RunningMate'), 24, FontWeight.w600);
      expect(styleOf(tester, 'RunningMate').color, colors.text);
      final card = find.widgetWithText(Card, 'Mon, May 20, 2030');
      final material = tester.widget<Material>(
        find.descendant(of: card, matching: find.byType(Material)).first,
      );
      expect(material.color, colors.card);
      expect(material.elevation, 0);
      expect(
        material.shape,
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.border),
        ),
      );
      expectType(styleOf(tester, 'Mon, May 20, 2030'), 17, FontWeight.w600);
    });
  }

  testWidgets('fades its colours when the system changes mode', (tester) async {
    await open(tester, Brightness.light);
    AppColors colors() =>
        Theme.of(tester.element(find.byType(Scaffold))).extension<AppColors>()!;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // Halfway, both are still mixed.
    for (final (now, light, dark) in [
      (
        colors().background,
        AppColors.light.background,
        AppColors.dark.background,
      ),
      (
        colors().tabBarBorder,
        AppColors.light.tabBarBorder,
        AppColors.dark.tabBarBorder,
      ),
      (
        colors().selectedOnSurface,
        AppColors.light.selectedOnSurface,
        AppColors.dark.selectedOnSurface,
      ),
      (colors().elevation, AppColors.light.elevation, AppColors.dark.elevation),
      (
        colors().paceBehind,
        AppColors.light.paceBehind,
        AppColors.dark.paceBehind,
      ),
      (
        colors().routeGradient.first,
        AppColors.light.routeGradient.first,
        AppColors.dark.routeGradient.first,
      ),
    ]) {
      expect(now, isNot(light));
      expect(now, isNot(dark));
    }
    await tester.pumpAndSettle();
    expect(colors(), same(AppColors.dark));
  });

  testWidgets('a long sport name is shown in full', (tester) async {
    await tester.runAsync(loadGeist);
    await open(
      tester,
      Brightness.light,
      width: 375,
      language: 'de',
      sport: 'high_intensity_interval_training',
    );
    await tester.tap(find.text('Hochintensives Intervalltraining'));
    await tester.pumpAndSettle();
    final title = find.text('Hochintensives Intervalltraining');
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: title, matching: find.byType(RichText)),
    );
    expect(paragraph.didExceedMaxLines, isFalse);
    // Broken between its words, next to the icon.
    expect(paragraph.size.height, 2 * paragraph.preferredLineHeight);
    expect(tester.getRect(title).right, lessThanOrEqualTo(375 - 16));
  });

  // The second scale is larger than the first steps of the text size on iOS.
  for (final scale in [1.0, 1.23]) {
    testWidgets('the longest title fits on a narrow iPhone at scale $scale', (
      tester,
    ) async {
      await tester.runAsync(loadGeist);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, Brightness.light, width: 375, language: 'de');
      await tester.tap(inventoryButton);
      await tester.pumpAndSettle();
      final title = find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Was in Apple Health steht'),
      );
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: title, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(tester.getRect(title).right, lessThanOrEqualTo(375 - 16));
    });
  }

  test('ships Geist in four weights with its licence', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final manifest = jsonDecode(
      await rootBundle.loadString('FontManifest.json'),
    ) as List<dynamic>;
    final geist = manifest.cast<Map<String, dynamic>>().singleWhere(
      (family) => family['family'] == 'Geist',
    );
    final fonts = (geist['fonts'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(fonts.map((font) => font['weight']), [400, 500, 600, 700]);
    for (final font in fonts) {
      final data = await rootBundle.load(font['asset'] as String);
      expect(data.lengthInBytes, greaterThan(10000));
    }
    expect(
      await rootBundle.loadString('assets/fonts/OFL.txt'),
      contains('SIL OPEN FONT LICENSE'),
    );
  });
}
