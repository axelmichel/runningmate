// The pictures are rendered on Linux; other systems smooth the edges of the letters differently.
@TestOn('linux')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/widgets/app_back_button.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';
import 'golden_test.dart' as drafts show sample;
import 'training_in_drafts.dart';

/// Training plans as screens 22, 23 and 35 show them, and the sessions in calendars and days, with
/// the made-up values of the drafts.
/// `flutter test --update-goldens test/training_golden_test.dart` draws the pictures again.
void main() {
  final now = DateTime(2026, 12, 24, 15);

  for (final brightness in Brightness.values) {
    Future<void> expectScreen(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name-${brightness.name}.png'),
    );

    Future<void> tap(WidgetTester tester, String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    Future<void> open(
      WidgetTester tester, {
      required double height,
      Future<void> Function(FakeMac mac)? plans,
    }) async {
      await tester.runAsync(loadGeist);
      WidgetsApp.debugAllowBannerOverride = false;
      addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
      tester.view.physicalSize = Size(390, height);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      tester.platformDispatcher.localesTestValue = [const Locale('de')];
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final mac = FakeMac(now: () => now)..pair();
      await plans?.call(mac);
      final health = FakeHealth()
        ..allWorkouts = [
          for (final (index, (day, sport, hour, minute, meters, seconds))
              in drafts.sample.indexed)
            workout(
              '$index',
              DateTime(2026, 12, day, hour, minute),
              sport: sport,
              distanceMeters: meters,
              length: Duration(seconds: seconds),
            ),
          ...runsOfAutumn,
        ]
        // Above zone 2 in the run of today.
        ..allSamples = {
          HealthKind.heartRate: [
            for (var minute = 0; minute < 46; minute++)
              sample(now.copyWith(hour: 7, minute: 12 + minute), 151),
          ],
        };
      await zonesInDrafts(testStore);
      await tester.pumpWidget(
        CompanionApp(
          providerKeychain: FakeProviderKeychain(),
          source: health,
          store: testStore,
          mac: mac.access,
          tiles: noTiles,
          background: inTest,
          now: () => now,
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openTraining(WidgetTester tester) async {
      await tap(tester, 'Mehr');
      await tap(tester, 'Training');
    }

    testWidgets('screens 22 and 22b in ${brightness.name}', (tester) async {
      await open(
        tester,
        height: 1012,
        plans: (mac) => addTenKilometers(onMac(mac)),
      );
      await openTraining(tester);
      await expectScreen('22-training');
      await tester.tap(find.byTooltip('Nächste Woche'));
      await tester.pumpAndSettle();
      await expectScreen('22-training-next-week');
      await tap(tester, 'Plan löschen');
      await expectScreen('22b-training-delete');
    });

    testWidgets('screen 25 in ${brightness.name}', (tester) async {
      await open(
        tester,
        height: 1033,
        plans: (mac) => addTenKilometers(onMac(mac)),
      );
      await openTraining(tester);
      await tester.tap(find.byTooltip('Nächste Woche'));
      await tester.pumpAndSettle();
      await tap(tester, 'Tempolauf');
      // As in the draft: 9 km with three parts.
      for (final button in [
        'Distanz erhöhen',
        'Distanz erhöhen',
        'Wiederholungen erhöhen',
      ]) {
        await tester.tap(find.byTooltip(button));
        await tester.pumpAndSettle();
      }
      await expectScreen('25-session');
      await tap(tester, 'Einheit löschen');
      await expectScreen('25-session-delete');
    });

    testWidgets('screen 26 in ${brightness.name}', (tester) async {
      await open(
        tester,
        height: 1266,
        plans: (mac) => addTenKilometers(onMac(mac)),
      );
      await openTraining(tester);
      await tester.tap(find.textContaining('Do, 24. Dez.'));
      await tester.pumpAndSettle();
      await expectScreen('26-session-with-run');
      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      await tap(tester, 'Einheit hinzufügen');
      await expectScreen('session-new');
      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      await tap(tester, 'Plan anpassen');
      await expectScreen('plan-adapt');
      await tester.tapAt(const Offset(195, 60));
      await tester.pumpAndSettle();
      await tap(tester, 'Umbenennen');
      await expectScreen('plan-rename');
    });

    testWidgets('screen 23 in ${brightness.name}', (tester) async {
      await open(tester, height: 844);
      await openTraining(tester);
      await expectScreen('23-training-empty');
    });

    testWidgets('screens 35, 35b and 35c in ${brightness.name}', (
      tester,
    ) async {
      await open(
        tester,
        height: 1175,
        plans: (mac) async {
          await addTenKilometers(onMac(mac));
          await addOtherPlans(onMac(mac));
        },
      );
      await openTraining(tester);
      await expectScreen('35-training-plans');
      await tap(tester, 'Halbmarathon');
      await expectScreen('35b-training-planned');
      await tap(tester, 'In Form kommen');
      await expectScreen('35c-training-ended');
      await tester.tap(find.byType(AppSwitch));
      await tester.pumpAndSettle();
      await tester.drag(
        find.text('In Form kommen').first,
        const Offset(-400, 0),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Frühjahr');
      await expectScreen('35d-training-archived');
    });

    testWidgets('sessions in 01 to 04 in ${brightness.name}', (tester) async {
      await open(
        tester,
        height: 1130,
        plans: (mac) => addTenKilometers(onMac(mac)),
      );
      await tap(tester, 'Woche');
      await expectScreen('02-week-training');
      await tap(tester, '27');
      await expectScreen('02-week-planned-day');
      await tap(tester, 'Tag');
      await expectScreen('03-day-planned');
      await tap(tester, 'Monat');
      await tap(tester, '6');
      await expectScreen('01-month-missed-day');
      await tap(tester, '21');
      await tap(tester, 'Laufen');
      await expectScreen('04-activity-as-planned');
      await tap(tester, '24');
      await tap(tester, 'Laufen · 8,42 km');
      await expectScreen('04-activity-harder');
    });
  }
}
