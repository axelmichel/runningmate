import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:runningmate_companion/gear/gear.dart';
import 'package:runningmate_companion/goals/goal_draft.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/profile/zones.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/training/matching.dart';
import 'package:runningmate_companion/training/plan.dart';
import 'package:runningmate_companion/training/plan_draft.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/app_tab_bar.dart';
import 'package:runningmate_companion/widgets/segmented_switch.dart';
import 'package:runningmate_companion/widgets/value_tile.dart';

import 'daily_values_golden_test.dart' show around, madeUp;
import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';
import 'training_in_drafts.dart';

/// The whole app in each of its languages: that it follows the iPhone, that no text is in another
/// language, and that everything fits. `flutter test --update-goldens test/languages_test.dart` draws
/// the pictures again.
void main() {
  final start = DateTime(2026, 12, 24, 7, 12);
  var settingsOpened = 0;

  /// Months of values, the last run with its route and heart rate, and goals the Mac named in German.
  Future<void> openApp(
    WidgetTester tester,
    List<Locale> languages, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool isPaired = true,
    bool isFilled = true,
  }) async {
    await tester.runAsync(loadGeist);
    PackageInfo.setMockInitialValues(
      appName: 'RunningMate',
      packageName: 'test',
      version: '1.0.0',
      buildNumber: '42',
      buildSignature: '',
    );
    WidgetsApp.debugAllowBannerOverride = false;
    addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 20);
    tester.platformDispatcher.localesTestValue = languages;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    testStore = memoryStore();
    final now = DateTime(2026, 12, 24, 15);
    final health = isFilled ? madeUp(60) : FakeHealth();
    if (isFilled) {
      const length = Duration(minutes: 40);
      health
        ..allRoutes = [
          HealthRoute(
            start: start,
            end: start.add(length),
            sourceId: watch,
            sourceName: 'Watch',
            points: [
              for (var i = 0; i <= 240; i++)
                RoutePoint(
                  time: start.add(length * (i / 240)),
                  latitude: 0.01 * sin(2 * pi * i / 240),
                  longitude: 0.01 * cos(2 * pi * i / 240),
                  altitude: 60 - 40 * cos(2 * pi * i / 240),
                ),
            ],
          ),
        ]
        ..allSamples[HealthKind.heartRate] = [
          for (var i = 0; i <= 240; i++)
            sample(start.add(length * (i / 240)), around(150, 12, i, 7)),
        ];
      await ProfileStore(testStore).save(
        Profile(
          today: now,
          entered: {
            Detail.birthday: DateTime(1984, 6, 12),
            Detail.maximumHeartRate: 185,
            Detail.minimumHeartRate: 51,
          },
          chosenMethod: ZoneMethod.karvonen,
          matching: const Matching(isOn: true),
          fillsFromHealth: true,
        ),
      );
    }
    final mac = FakeMac(now: () => now);
    if (isFilled) {
      // Names that are no word of a language.
      for (final (kind, name) in [
        (EntryKind.shoes, '101'),
        (EntryKind.bikes, '202'),
      ]) {
        await EntryStore(testStore)
            .add(kind, {'name': name, 'weight': null, 'inUse': name == '101'});
      }
    }
    if (isPaired) {
      mac
        ..pair()
        ..goals = [
          goalOnMac(name: '3 Aktivitäten jede Woche', start: '2026-11-30'),
          goalOnMac(
            name: '150 km jeden Monat',
            metric: 'distance',
            target: 150,
            period: 'month',
            start: '2026-10-01',
          ),
          goalOnMac(
            name: 'Halbmarathon in 1:45:00',
            metric: 'distance',
            target: 21.0975,
            perActivity: true,
            maxDuration: 6300,
            period: 'open',
            repeats: false,
            start: '2026-12-01',
          ),
          reachedInDrafts.last,
        ]
        ..segments.addAll([
          SegmentOnMac(1, '#1', [
            for (final (index, activity) in ['run0', 'run0', null].indexed)
              (
                activity: activity,
                start: start.subtract(Duration(days: 40 * index)),
                seconds: 372.0 + 11 * index,
                startKm: 1.0 + index,
                endKm: 2.05 + index,
              ),
          ]),
          SegmentOnMac(2, '#2', [], view: 'Cycling', grade: -1.1),
        ])
        ..counted = [
          for (final day in [1, 3, 8, 21, 24])
            countedOnMac(DateTime(2026, 12, day, 8)),
        ];
      await addTenKilometers(onMac(mac), name: '#10');
      await addOtherPlans(onMac(mac), names: ('#21', '#22', '#23'));
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        providers: withFakeGarmin(),
        providerKeychain: await connectedGarmin(testStore, now),
        source: health,
        store: testStore,
        mac: mac.access,
        tiles: noTiles,
        background: inTest,
        openSystemSettings: () async => settingsOpened++,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Scrolls to it, as with large text not everything is built.
  Future<void> show(WidgetTester tester, Finder finder) async {
    final list = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .map((scrollable) => scrollable.position)
        .where((position) => position.axis == Axis.vertical)
        .firstOrNull;
    if (list != null) {
      for (
        var offset = 0.0;
        finder.evaluate().isEmpty && offset < list.maxScrollExtent + 200;
        offset += 200
      ) {
        list.jumpTo(min(offset, list.maxScrollExtent));
        await tester.pump();
      }
    }
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await show(tester, finder);
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) =>
      tap(tester, find.byType(AppBackButton).last);

  /// Goes through the app; [at] is called on every screen.
  Future<void> walk(
    WidgetTester tester,
    String language,
    Future<void> Function(String screen) at,
  ) async {
    final texts = Texts(Locale(language));
    Finder text(String text) => find.text(text);
    await at('month');
    await tap(tester, text(texts.weekPeriod));
    await at('week');
    await tap(tester, text(texts.dayPeriod));
    await at('day');
    await tap(tester, find.textContaining(texts.kilometers(7000)));
    await at('activity');
    await tap(tester, find.byTooltip(texts.editTitleAndDescription));
    await at('title of an activity');
    await tap(tester, text(texts.done));
    await tap(tester, text(texts.gearOfActivity(GearKind.shoes)));
    await at('shoes of an activity');
    await tap(tester, text(texts.cancel));
    await tap(tester, text(texts.analysis));
    await at('analysis');
    await tap(tester, find.byTooltip(texts.correctEffectScore));
    await at('effect score');
    await tap(tester, find.text('12'));
    await at('corrected effect score');
    await back(tester);
    await tap(tester, find.bySemanticsLabel(texts.openMap));
    await at('map question');
    await tap(tester, text(texts.loadMapNo));
    await at('map');
    await back(tester);
    await tap(tester, text('#1'));
    await at('segment of an activity');
    await back(tester);
    await back(tester);

    await tap(tester, text(texts.dailyValues));
    await tap(tester, text(texts.dayPeriod));
    await at('values day');
    await tap(tester, text(texts.weekPeriod));
    await at('values week');
    await tap(tester, text(texts.showAll));
    await at('goals');
    await tap(tester, find.byTooltip(texts.newGoal));
    await at('new goal');
    await tap(tester, text(texts.goalMetric(GoalMetric.distance)));
    await tap(tester, text(texts.inOneActivity));
    await tap(tester, text(texts.goalSpan(GoalSpan.days)));
    await tap(tester, find.byTooltip(texts.moreOf(texts.distance)));
    await at('goal without days');
    await tap(tester, find.byTooltip(texts.moreOf(texts.timeLimit)));
    await tap(
      tester,
      find.byTooltip(texts.moreOf(texts.goalSpan(GoalSpan.days))),
    );
    await at('goal');
    await tap(tester, text(texts.goalEnd));
    await at('end of a goal');
    await tap(tester, find.byTooltip(texts.closeUnchanged));
    await back(tester);
    await tap(tester, text(texts.edit));
    await at('editing a goal');
    await tap(tester, text(texts.deleteGoal));
    await at('deleting a goal');
    await tap(tester, text(texts.cancel));
    await back(tester);
    await back(tester);
    await tap(tester, text(texts.monthPeriod));
    await at('values month');
    await tap(tester, text(texts.showTrend));
    await at('trend');
    await back(tester);
    await tap(tester, text(texts.whatItMeans));
    await at('explained');
    await back(tester);

    await tap(tester, text(texts.connections));
    await at('connections');
    if (find.text(texts.disconnect).evaluate().isNotEmpty) {
      await tap(tester, text(texts.disconnect));
      await at('disconnecting');
      await tap(tester, text(texts.cancel));
    }
    await tap(tester, text('Garmin Connect'));
    await at('Garmin');
    await back(tester);
    await tap(tester, text(texts.more));
    await at('more');
    await tap(tester, text(texts.training));
    await at('training');
    await tap(tester, find.byTooltip(texts.nextWeek));
    await at('week of a plan');
    await tap(tester, text(texts.sessionKind(SessionKind.tempo)));
    await at('session');
    await tap(tester, text(texts.kindInShort(SessionKind.intervals)));
    await tap(tester, text(texts.date));
    await at('day of a session');
    await tap(tester, find.byTooltip(texts.closeUnchanged));
    await tap(tester, text(texts.deleteSession));
    await at('deleting a session');
    await tap(tester, text(texts.cancel));
    await back(tester);
    await tap(tester, find.byTooltip(texts.previousWeek));
    await tap(tester, text(texts.sessionKind(SessionKind.easy)));
    await at('session with a run');
    await back(tester);
    await tap(tester, text(texts.addSession));
    await at('new session');
    await tap(tester, text(texts.kindInShort(SessionKind.intervals)));
    await tester.enterText(find.byType(TextField).first, '201');
    await tester.pumpAndSettle();
    await at('new session that is too long');
    await back(tester);
    await tap(tester, text(texts.adaptPlan));
    await at('adapting a plan');
    await tap(tester, find.byTooltip(texts.closeUnchanged));
    await tap(tester, text(texts.rename));
    await at('renaming a plan');
    await tap(tester, find.byTooltip(texts.closeUnchanged));
    await tap(tester, text(texts.deletePlan));
    await at('deleting a plan');
    await tap(tester, text(texts.cancel));
    await tap(tester, text('#21'));
    await at('planned plan');
    await tap(tester, text('#22'));
    await at('plan that ended');
    await tap(tester, find.byType(AppSwitch));
    await tap(tester, text('#23'));
    await at('archived plan');
    await tap(tester, find.byTooltip(texts.newPlan));
    await at('new plan');
    await tap(tester, text(texts.planRace(PlanRace.other)));
    await at('new plan for another distance');
    await tap(tester, text(texts.planRace(PlanRace.half)));
    await tap(tester, find.byTooltip(texts.moreOf(texts.targetTime)));
    await tester.enterText(find.byType(TextField).last, '1:05:00');
    await tester.pumpAndSettle();
    await tap(tester, text(texts.next));
    await at('days of a new plan');
    await tester.enterText(find.byType(TextField).last, '53');
    await tester.pumpAndSettle();
    await at('new plan with too many weeks');
    await tester.enterText(find.byType(TextField).last, '4');
    await tester.pumpAndSettle();
    await tap(tester, text(texts.next));
    await at('new plan with warnings');
    await tap(tester, text(texts.back));
    await tap(tester, text(texts.back));
    await tap(tester, text(texts.trainingTarget(TrainingTarget.shape)));
    await tap(tester, text(texts.next));
    await tap(tester, text(texts.next));
    await at('new plan without a race');
    await back(tester);
    await back(tester);
    await tap(tester, text(texts.routes));
    await at('routes');
    await tap(tester, text('#2'));
    await at('segment without a try');
    await back(tester);
    await back(tester);
    await tap(tester, text(texts.settings));
    await at('settings');
    for (final detail in [Detail.birthday, Detail.sex, Detail.weight]) {
      await tap(tester, text(texts.detailName(detail)));
      await at('sheet of $detail');
      await tap(tester, find.byTooltip(texts.closeUnchanged));
    }
    await tap(tester, text(texts.shoesAndBikes));
    await at('shoes and bikes');
    await tap(tester, text('101'));
    await at('editing shoes');
    await tap(tester, text(texts.delete));
    await at('deleting shoes');
    await tap(tester, text(texts.cancel));
    await tap(tester, find.byTooltip(texts.closeUnchanged));
    await tap(tester, text('202'));
    await at('editing a bike');
    await tap(tester, text(texts.delete));
    await at('deleting a bike');
    await tap(tester, text(texts.cancel));
    await tap(tester, find.byTooltip(texts.closeUnchanged));
    for (final kind in GearKind.values) {
      await tap(tester, find.bySemanticsLabel(texts.addGear(kind)));
      await at('new $kind');
      if (kind == GearKind.bikes) {
        await tester.enterText(find.byType(TextField).last, '50');
        await tester.pumpAndSettle();
        await at('a bike that is too heavy');
      }
      await tap(tester, find.byTooltip(texts.closeUnchanged));
    }
    await back(tester);
    await tap(tester, text(texts.heartRateZones));
    await at('zones');
    await tap(tester, text(texts.zoneMethod(ZoneMethod.custom)));
    await at('own zones');
    await back(tester);
    await tap(tester, text(texts.deleteDetails));
    await at('deleting');
    await tap(tester, text(texts.cancel));
    await back(tester);
  }

  /// What is shown, and what VoiceOver reads.
  Set<String> textsOf(WidgetTester tester) => {
    for (final text in tester.widgetList<RichText>(find.byType(RichText)))
      text.text.toPlainText(),
    for (final tooltip in tester.widgetList<Tooltip>(find.byType(Tooltip)))
      ?tooltip.message,
    for (final semantics in tester.widgetList<Semantics>(
      find.byType(Semantics),
    )) ...[?semantics.properties.label, ?semantics.properties.value],
  };

  group('the language', () {
    for (final (name, languages, expected) in [
      ('is that of the iPhone', [const Locale('fr', 'FR')], 'fr'),
      ('is it for another country, too', [const Locale('fr', 'CA')], 'fr'),
      (
        'is the second one if the app does not have the first',
        [const Locale('es'), const Locale('de')],
        'de',
      ),
      ('is English if it has none', [const Locale('es')], 'en'),
    ]) {
      testWidgets(name, (tester) async {
        await openApp(tester, languages);
        expect(find.text(Texts(Locale(expected)).connections), findsOneWidget);
      });
    }

    for (final (language, row, name) in [
      ('en', 'Language', 'English'),
      ('fr', 'Langue', 'Français'),
      ('de', 'Sprache', 'Deutsch'),
    ]) {
      testWidgets('is chosen in the settings of iOS, in $name', (tester) async {
        settingsOpened = 0;
        await openApp(tester, [Locale(language)]);
        final texts = Texts(Locale(language));
        await tap(tester, find.text(texts.more));
        await tap(tester, find.text(texts.settings));
        expect(find.text(name), findsOneWidget);
        expect(settingsOpened, 0);
        await tap(tester, find.text(row));
        expect(settingsOpened, 1);
      });
    }
  });

  testWidgets('no text is in another language', (tester) async {
    final shown = <String, Map<String, String>>{};
    for (final language in ['en', 'fr', 'de']) {
      await openApp(tester, [Locale(language)], size: const Size(390, 3000));
      final texts = shown[language] = {};
      await walk(tester, language, (screen) async {
        for (final text in textsOf(tester)) {
          texts.putIfAbsent(text, () => screen);
        }
      });
    }
    // Names, units, and words that all share or French shares with one of the others.
    const same = {
      'RunningMate',
      'iPhone',
      'Mac',
      'Export',
      'Sport',
      'Sports',
      'Fatigue',
      'Apple Health',
      'Garmin Connect',
      'Strava',
      'Watch', //
      'Apple Watch', 'Geist · SIL Open Font License', 'VO2max', 'GAP',
      'Karvonen', 'Import', 'Version', 'Distance', 'Source', 'Pause',
      'Description',
      'Segments',
      '2 segments',
      'Base',
      '1 plan',
      'Marathon',
      'Date',
      'Note',
      'Structure',
    };
    final onlyValues = RegExp(
      r'^([\d\s.,:·/+−–()%]|km|kg|kcal|ml|ms|min|bpm|max|Max|Zone|h|m|k)*$',
    );
    bool counts(String text) =>
        !same.contains(text) &&
        !text.contains('GAP ') &&
        !onlyValues.hasMatch(text) &&
        text.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '').length > 2;
    for (final (one, other, both) in [
      ('en', 'fr', const <String>{}),
      (
        'en',
        'de',
        const {
          'Fitness',
          'Form',
          'Name',
          'Training',
          'Tempo',
          'HRV',
          'Start',
          'Status',
          'Trends', //
          'Nov', 'April', 'August', 'September', 'November',
        },
      ),
      ('fr', 'de', const <String>{}),
    ]) {
      expect(
        {
          for (final MapEntry(key: text, value: screen) in shown[one]!.entries)
            if (shown[other]!.containsKey(text) &&
                counts(text) &&
                !both.contains(text))
              text: screen,
        },
        isEmpty,
        reason: '$one and $other',
      );
    }
    // French writes the months with a small letter, but not as a title.
    final months = {
      for (var month = 1; month <= 12; month++)
        Texts(const Locale('fr')).month(DateTime(2026, month)),
    };
    expect(shown['fr']!.keys.toSet().intersection(months), isEmpty);
    // The walk saw the app, not an error on every screen.
    expect(shown['fr'], contains('3 courses par semaine'));
    expect(shown['fr'], contains('Semi-marathon en 1:45:00'));
    expect(shown['de'], contains('3 Läufe pro Woche'));
  });

  group('everything fits the narrowest iPhone', () {
    for (final language in ['en', 'fr', 'de']) {
      for (final scale in [1.0, 2.0, 3.0]) {
        testWidgets('in $language with text of ${scale}x', (tester) async {
          await openApp(
            tester,
            [Locale(language)],
            size: const Size(320, 568),
            textScale: scale,
          );
          await walk(tester, language, (screen) async {
            expect(tester.takeException(), isNull, reason: screen);
            final disconnect = find.text(Texts(Locale(language)).disconnect);
            if (screen == 'connections') {
              final button = tester.getRect(
                find.ancestor(
                  of: disconnect,
                  matching: find.byType(OutlinedButton),
                ),
              );
              final text = tester.getRect(disconnect);
              expect(button.expandToInclude(text), button);
            }
            if (scale > 1) return;
            for (final box in tester.renderObjectList<RenderFittedBox>(
              find.descendant(
                of: find.byWidgetPredicate(
                  (widget) =>
                      widget is AppTabBar ||
                      widget is SegmentedSwitch ||
                      widget is ValueTile,
                ),
                matching: find.byType(FittedBox),
              ),
            )) {
              // Smaller it would still fit, but not be easy to read.
              expect(
                box.size.width / box.child!.size.width,
                greaterThan(0.85),
                reason: screen,
              );
            }
          });
        });
      }

      testWidgets('without anything, in $language', (tester) async {
        await openApp(
          tester,
          [Locale(language)],
          size: const Size(320, 568),
          textScale: 2,
          isPaired: false,
          isFilled: false,
        );
        final texts = Texts(Locale(language));
        await show(tester, find.text(texts.noWorkouts));
        await tap(tester, find.text(texts.dailyValues));
        await show(tester, find.text(texts.noDailyValues));
        await tap(tester, find.text(texts.more));
        await tap(tester, find.text(texts.goals));
        await show(tester, find.text(texts.createGoal));
        await back(tester);
        await tap(tester, find.text(texts.training));
        await tap(tester, find.text(texts.createPlan));
        await tap(tester, find.text(texts.next));
        await tap(tester, find.text(texts.next));
        // It warns of little running and of missing paces.
        await show(tester, find.textContaining('VO2max'));
        await tap(tester, find.text(texts.createThisPlan));
        await show(tester, find.text(texts.deletePlan));
        expect(tester.takeException(), isNull);
        await back(tester);
        await tap(tester, find.text(texts.settings));
        await tap(tester, find.text(texts.shoesAndBikes));
        for (final kind in GearKind.values) {
          await show(tester, find.text(texts.noGear(kind)));
        }
        await back(tester);
        await back(tester);
        await tap(tester, find.text(texts.connections));
        await tap(tester, find.text(texts.pair));
        await tester.pump(const Duration(seconds: 20));
        expect(tester.takeException(), isNull);
        // The code expires, which ends the search.
        await tester.pump(const Duration(minutes: 5));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 1));
      });
    }
  });

  for (final language in ['en', 'fr', 'de']) {
    testWidgets(
      'the main screens in $language look like before',
      (tester) async {
        await openApp(tester, [Locale(language)]);
        await walk(tester, language, (screen) async {
          if (!const {
            'month', 'activity', 'values week', 'goals', 'connections', //
            'settings', 'more',
          }.contains(screen)) {
            return;
          }
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile(
              'goldens/languages/${screen.replaceAll(' ', '-')}-$language.png',
            ),
          );
        });
      },
      // Text is drawn differently on macOS, where the TestFlight build runs the tests.
      skip: !Platform.isLinux,
    );
  }
}
