import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:runningmate_companion/health/period.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/calendar_strip.dart';
import 'package:runningmate_companion/screens/period_card.dart';
import 'package:runningmate_companion/screens/period_switch.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

/// The button that leads back to today, this week or this month.
void main() {
  // A Thursday; its week is May 20 to 26.
  final now = DateTime(2030, 5, 23, 15);
  setUpAll(initializeDateFormatting);
  setUp(() => testStore = memoryStore());

  Future<void> open(WidgetTester tester, String language) async {
    await tester.runAsync(loadGeist);
    // The narrowest iPhone the app runs on.
    tester.view.physicalSize = const Size(375, 1600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: FakeHealth(),
        store: testStore,
        mac: noMac,
        tiles: noTiles,
        background: inTest,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  // Only what is on the shown tab is found.
  final back = find.descendant(
    of: find.byType(PeriodSwitch),
    matching: find.byType(OutlinedButton),
  );
  final strip = find.byType(CalendarStrip);
  final card = find.byType(PeriodCard);

  String title(WidgetTester tester) => tester.widget<PeriodCard>(card).title;

  /// Turns to an earlier day, week or month than the current one.
  Future<void> goBack(WidgetTester tester, PeriodKind kind) async {
    if (kind == PeriodKind.day) {
      await tester.fling(strip, const Offset(300, 0), 1000);
      await tester.pumpAndSettle();
    } else {
      await tap(
        tester,
        find.descendant(of: card, matching: find.byType(IconButton)).first,
      );
    }
  }

  const labels = {
    'en': ['Today', 'This week', 'This month'],
    'fr': ['Aujourd’hui', 'Cette semaine', 'Ce mois-ci'],
    'de': ['Heute', 'Diese Woche', 'Dieser Monat'],
  };
  const tabs = {
    'en': ('Activities', 'Daily values', ['Day', 'Week', 'Month']),
    'fr': ('Activités', 'Valeurs du jour', ['Jour', 'Semaine', 'Mois']),
    'de': ('Aktivitäten', 'Tageswerte', ['Tag', 'Woche', 'Monat']),
  };

  for (final MapEntry(key: language, value: (activities, values, views))
      in tabs.entries) {
    for (final tab in [activities, values]) {
      for (final kind in PeriodKind.values) {
        testWidgets('$language, $tab, ${kind.name}: one tap brings it back', (
          tester,
        ) async {
          await open(tester, language);
          await tap(tester, find.text(tab).last);
          await tap(
            tester,
            find.descendant(
              of: find.byType(PeriodSwitch),
              matching: find.text(views[kind.index]),
            ),
          );
          expect(back, findsNothing);
          final current = kind == PeriodKind.day ? null : title(tester);

          await goBack(tester, kind);
          if (kind == PeriodKind.day) {
            expect(
              tester.widget<CalendarStrip>(strip).selected,
              DateTime(2030, 5, 16),
            );
          } else {
            expect(title(tester), isNot(current));
          }
          expect(
            find.descendant(
              of: back,
              matching: find.text(labels[language]![kind.index]),
            ),
            findsOneWidget,
          );

          await tap(tester, back);
          expect(back, findsNothing);
          if (kind == PeriodKind.day) {
            expect(
              tester.widget<CalendarStrip>(strip).selected,
              DateTime(2030, 5, 23),
            );
            // The strip shows its week again, too.
            expect(
              find.descendant(of: strip, matching: find.text('23')),
              findsOneWidget,
            );
          } else {
            expect(title(tester), current);
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
