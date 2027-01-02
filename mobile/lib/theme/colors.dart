import 'package:flutter/material.dart';

/// The colours of the design, section 4 of `mobile-screens/IMPLEMENTIERUNGSPLAN.md`.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.card,
    required this.surface,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.textMutedOnSurface,
    required this.selectedOnSurface,
    required this.primary,
    required this.onPrimary,
    required this.newLabel,
    required this.onNewLabel,
    required this.newDot,
    required this.tabBar,
    required this.tabBarBorder,
    required this.activeTab,
    required this.onActiveTab,
    required this.tabLabel,
    required this.running,
    required this.cycling,
    required this.walking,
    required this.runningTile,
    required this.cyclingTile,
    required this.walkingTile,
    required this.heartRate,
    required this.elevation,
    required this.paceBehind,
    required this.form,
    required this.sleep,
    required this.onSleep,
    required this.usualRange,
    required this.off,
    required this.usualSteps,
    required this.singleDays,
    required this.mapGround,
    required this.mapGreen,
    required this.mapWater,
    required this.mapRoad,
    required this.segment,
    required this.onSegment,
    required this.gold,
    required this.silver,
    required this.bronze,
    required this.asPlanned,
    required this.partly,
    required this.harder,
    required this.easier,
    required this.missed,
    required this.onVerdict,
    required this.routeGradient,
  });

  static const light = AppColors(
    background: Color(0xFFFAFAFA),
    card: Color(0xFFFFFFFF),
    surface: Color(0xFFF5F5F5),
    border: Color(0xFFE5E5E5),
    text: Color(0xFF0A0A0A),
    textMuted: Color(0xFF737373),
    textMutedOnSurface: Color(0xFF5F5F5F),
    selectedOnSurface: Color(0xFFFFFFFF),
    primary: Color(0xFF701F57),
    onPrimary: Color(0xFFFFFFFF),
    newLabel: Color(0xFFAD1759),
    onNewLabel: Color(0xFFFFFFFF),
    newDot: Color(0xFFE13342),
    tabBar: Color(0xFFFAFAFA),
    tabBarBorder: Color(0xFFE5E5E5),
    activeTab: Color(0xFF701F57),
    onActiveTab: Color(0xFFFFFFFF),
    tabLabel: Color(0xFF5F5F5F),
    running: Color(0xFFE13342),
    cycling: Color(0xFF7C4DDB),
    walking: Color(0xFFE8802F),
    runningTile: Color(0xFFFCE9EB),
    cyclingTile: Color(0xFFF0EAFB),
    walkingTile: Color(0xFFFDF0E6),
    heartRate: Color(0xFFE13342),
    elevation: Color(0xFFAD1759),
    paceBehind: Color(0xFFA3A3A3),
    form: Color(0xFF8F8F8F),
    sleep: Color(0xFFDDD0E1),
    onSleep: Color(0xFF35193D),
    usualRange: Color(0xFFE3CFDD),
    off: Color(0xFFC9C9C9),
    usualSteps: Color(0xFFE6E6E6),
    singleDays: Color(0xFFB9A3B3),
    mapGround: Color(0xFFEFECF0),
    mapGreen: Color(0xFFDFEADD),
    mapWater: Color(0xFFDFE8F0),
    mapRoad: Color(0xFFFDFCFD),
    segment: Color(0xFFF37651),
    onSegment: Color(0xFF35193E),
    gold: Color(0xFFB8860B),
    silver: Color(0xFF8A8F98),
    bronze: Color(0xFFA9683A),
    asPlanned: Color(0xFF05966A),
    partly: Color(0xFFB4530A),
    harder: Color(0xFFC2410D),
    easier: Color(0xFF0284C8),
    missed: Color(0xFF737373),
    onVerdict: Color(0xFFFFFFFF),
    routeGradient: [
      Color(0xFF35193E),
      Color(0xFF701F57),
      Color(0xFFAD1759),
      Color(0xFFE13342),
      Color(0xFFF37651),
    ],
  );

  static const dark = AppColors(
    background: Color(0xFF0A0A0A),
    card: Color(0xFF171717),
    surface: Color(0xFF262626),
    border: Color(0xFF2E2E2E),
    text: Color(0xFFFAFAFA),
    textMuted: Color(0xFFA1A1A1),
    textMutedOnSurface: Color(0xFFB4B4B4),
    selectedOnSurface: Color(0xFF454545),
    primary: Color(0xFFF37651),
    onPrimary: Color(0xFF35193E),
    newLabel: Color(0xFFF6B48F),
    onNewLabel: Color(0xFF35193E),
    newDot: Color(0xFFE13342),
    tabBar: Color(0xFF35193E),
    tabBarBorder: Color(0xFF4A2C54),
    activeTab: Color(0xFF701F57),
    onActiveTab: Color(0xFFFFFFFF),
    tabLabel: Color(0xFFD3C8D7),
    running: Color(0xFFE13342),
    cycling: Color(0xFF9B6CF0),
    walking: Color(0xFFD4762A),
    runningTile: Color(0xFF35191C),
    cyclingTile: Color(0xFF271D38),
    walkingTile: Color(0xFF302217),
    heartRate: Color(0xFFE13342),
    elevation: Color(0xFFF6B48F),
    paceBehind: Color(0xFF7D7D7D),
    form: Color(0xFF8F8F8F),
    sleep: Color(0xFF3D2B45),
    onSleep: Color(0xFFD9CDE0),
    usualRange: Color(0xFF4A2D25),
    off: Color(0xFF4A4A4A),
    usualSteps: Color(0xFF343434),
    singleDays: Color(0xFF7A6058),
    mapGround: Color(0xFF211D23),
    mapGreen: Color(0xFF1C2922),
    mapWater: Color(0xFF16232E),
    mapRoad: Color(0xFF0E0C0F),
    segment: Color(0xFFFDE3D3),
    onSegment: Color(0xFF35193E),
    gold: Color(0xFFB8860B),
    silver: Color(0xFF8A8F98),
    bronze: Color(0xFFA9683A),
    asPlanned: Color(0xFF34D39A),
    partly: Color(0xFFFBBF25),
    harder: Color(0xFFFB923D),
    easier: Color(0xFF38BDF9),
    missed: Color(0xFFA1A1A1),
    onVerdict: Color(0xFF171717),
    routeGradient: [
      Color(0xFFAD1759),
      Color(0xFFE13342),
      Color(0xFFF37651),
      Color(0xFFF6B48F),
      Color(0xFFFDE3D3),
    ],
  );

  /// Screen background.
  final Color background;

  /// Cards and rows.
  final Color card;

  /// Segmented controls and icon tiles.
  final Color surface;

  /// Borders and dividers.
  final Color border;

  /// Text.
  final Color text;

  /// Secondary text.
  final Color textMuted;

  /// Secondary text on [surface].
  final Color textMutedOnSurface;

  /// Behind the selected one of several activities on [surface]; from the drafts.
  final Color selectedOnSurface;

  /// Main colour.
  final Color primary;

  /// Text on [primary].
  final Color onPrimary;

  /// The "New" label.
  final Color newLabel;

  /// Text on [newLabel].
  final Color onNewLabel;

  /// The "New" dot in the calendar.
  final Color newDot;

  /// Tab bar.
  final Color tabBar;

  /// Line above the tab bar; from the drafts.
  final Color tabBarBorder;

  /// Behind the icon of the active tab.
  final Color activeTab;

  /// Icon on [activeTab]; from the drafts.
  final Color onActiveTab;

  /// Inactive tabs; from the drafts.
  final Color tabLabel;

  /// Sport colours are for icons and areas, not for text.
  final Color running;

  /// Cycling.
  final Color cycling;

  /// Walking.
  final Color walking;

  /// Behind the running icon.
  final Color runningTile;

  /// Behind the cycling icon.
  final Color cyclingTile;

  /// Behind the walking icon.
  final Color walkingTile;

  /// Heart rate curve; from the drafts.
  final Color heartRate;

  /// Elevation curve; from the drafts.
  final Color elevation;

  /// Pace curve behind the grade-adjusted one; from the drafts.
  final Color paceBehind;

  /// Fitness trend: form; from the drafts.
  final Color form;

  /// Daily values: time asleep.
  final Color sleep;

  /// Text on [sleep]; from the drafts.
  final Color onSleep;

  /// Daily values: the usual range.
  final Color usualRange;

  /// A switch that is off, a choice that is not picked, and what cannot be tapped; from the
  /// drafts.
  final Color off;

  /// Daily values: the usual steps.
  final Color usualSteps;

  /// Trends: the values of single days; from the drafts.
  final Color singleDays;

  /// Map: ground.
  final Color mapGround;

  /// Map: green areas.
  final Color mapGreen;

  /// Map: water.
  final Color mapWater;

  /// Map: roads.
  final Color mapRoad;

  /// Map: a segment on the route of an activity, and behind its number; from the drafts.
  final Color segment;

  /// The number on [segment]; from the drafts.
  final Color onSegment;

  /// The trophies of the first three places; from the drafts.
  final Color gold;
  final Color silver;
  final Color bronze;

  /// How a training session went: behind the sign and as text; from the drafts.
  final Color asPlanned;
  final Color partly;
  final Color harder;

  /// From the plan alone: no draft shows it.
  final Color easier;

  /// Missed, or skipped.
  final Color missed;

  /// The sign on these.
  final Color onVerdict;

  /// Colour of a route from low to high; heart rate zones 1 to 5 use the same.
  final List<Color> routeGradient;

  /// Nothing changes single colours: there is one set for light and one for dark.
  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color from, Color to) => Color.lerp(from, to, t)!;
    return AppColors(
      background: mix(background, other.background),
      card: mix(card, other.card),
      surface: mix(surface, other.surface),
      border: mix(border, other.border),
      text: mix(text, other.text),
      textMuted: mix(textMuted, other.textMuted),
      textMutedOnSurface: mix(textMutedOnSurface, other.textMutedOnSurface),
      selectedOnSurface: mix(selectedOnSurface, other.selectedOnSurface),
      primary: mix(primary, other.primary),
      onPrimary: mix(onPrimary, other.onPrimary),
      newLabel: mix(newLabel, other.newLabel),
      onNewLabel: mix(onNewLabel, other.onNewLabel),
      newDot: mix(newDot, other.newDot),
      tabBar: mix(tabBar, other.tabBar),
      tabBarBorder: mix(tabBarBorder, other.tabBarBorder),
      activeTab: mix(activeTab, other.activeTab),
      onActiveTab: mix(onActiveTab, other.onActiveTab),
      tabLabel: mix(tabLabel, other.tabLabel),
      running: mix(running, other.running),
      cycling: mix(cycling, other.cycling),
      walking: mix(walking, other.walking),
      runningTile: mix(runningTile, other.runningTile),
      cyclingTile: mix(cyclingTile, other.cyclingTile),
      walkingTile: mix(walkingTile, other.walkingTile),
      heartRate: mix(heartRate, other.heartRate),
      elevation: mix(elevation, other.elevation),
      paceBehind: mix(paceBehind, other.paceBehind),
      form: mix(form, other.form),
      sleep: mix(sleep, other.sleep),
      onSleep: mix(onSleep, other.onSleep),
      usualRange: mix(usualRange, other.usualRange),
      off: mix(off, other.off),
      usualSteps: mix(usualSteps, other.usualSteps),
      singleDays: mix(singleDays, other.singleDays),
      mapGround: mix(mapGround, other.mapGround),
      mapGreen: mix(mapGreen, other.mapGreen),
      mapWater: mix(mapWater, other.mapWater),
      mapRoad: mix(mapRoad, other.mapRoad),
      segment: mix(segment, other.segment),
      onSegment: mix(onSegment, other.onSegment),
      gold: mix(gold, other.gold),
      silver: mix(silver, other.silver),
      bronze: mix(bronze, other.bronze),
      asPlanned: mix(asPlanned, other.asPlanned),
      partly: mix(partly, other.partly),
      harder: mix(harder, other.harder),
      easier: mix(easier, other.easier),
      missed: mix(missed, other.missed),
      onVerdict: mix(onVerdict, other.onVerdict),
      routeGradient: [
        for (var i = 0; i < routeGradient.length; i++)
          mix(routeGradient[i], other.routeGradient[i]),
      ],
    );
  }
}
