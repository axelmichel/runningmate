import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/gear/gear.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/gear_choice.dart';
import 'package:runningmate_companion/screens/gear_screen.dart';
import 'package:runningmate_companion/screens/gear_sheet.dart';
import 'package:runningmate_companion/screens/settings_parts.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'sync_flyout.dart';

/// Keeping shoes and bikes, and choosing them for an activity, in the whole app.
void main() {
  final now = DateTime(2030, 5, 23, 15);
  late FakeHealth health;
  late FakeMac mac;

  setUp(() {
    health = FakeHealth()
      ..allWorkouts = [
        workout('a', DateTime(2030, 5, 23, 8), distanceMeters: 5000),
      ]
      ..allRoutes = [route(DateTime(2030, 5, 23, 8), const Duration(hours: 1))];
    mac = FakeMac(now: () => now);
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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

  Future<void> openSettings(WidgetTester tester) async {
    await open(tester);
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Settings'));
  }

  Future<void> openGear(WidgetTester tester) async {
    await openSettings(tester);
    await tap(tester, find.text('Shoes and bikes'));
    expect(find.byType(GearScreen), findsOneWidget);
  }

  Future<void> openActivity(WidgetTester tester) async {
    await open(tester);
    await tap(tester, find.text('Day'));
    await tap(tester, find.textContaining('5.00'));
  }

  /// Kept on the iPhone before.
  Future<String> own(
    GearKind kind,
    String name, {
    double? weight,
    bool isInUse = true,
  }) => EntryStore(testStore)
      .add(kind.entries, {'name': name, 'weight': weight, 'inUse': isInUse});

  Future<List<Map<String, dynamic>>> stored(GearKind kind) async => [
    for (final entry in await EntryStore(testStore).all(kind.entries))
      entry.value,
  ];

  Finder row(String name) => find.widgetWithText(SettingsRow, name);

  String shown(WidgetTester tester, Finder finder) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: finder, matching: find.byType(RichText)),
    ))
      text.text.toPlainText(),
  ].join('|');

  bool canStore(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton).last).enabled;

  final typedName = find.byType(TextField);

  testWidgets('the settings say how many there are', (tester) async {
    await openSettings(tester);
    expect(shown(tester, row('Shoes and bikes')), contains('None'));
    await tap(tester, row('Shoes and bikes'));
    expect(find.text('No shoes yet'), findsOneWidget);
    expect(find.text('No bikes yet'), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Add shoes'));
    await tester.enterText(typedName, ' Blue ');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Done'));
    expect(find.text('No shoes yet'), findsNothing);
    expect(shown(tester, row('Blue')), 'Blue|In use|0 km');
    expect((await stored(GearKind.shoes)).single, {
      'name': 'Blue',
      'weight': null,
      'inUse': true,
    });
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(shown(tester, row('Shoes and bikes')), contains('1'));
  });

  testWidgets('shoes have no weight, and need a name', (tester) async {
    await openGear(tester);
    await tap(tester, find.bySemanticsLabel('Add shoes'));
    expect(find.text('New shoes'), findsOneWidget);
    expect(find.text('Weight'), findsNothing);
    expect(find.text('Delete'), findsNothing);
    expect(canStore(tester), isFalse);
    await tester.enterText(typedName, '  ');
    await tester.pumpAndSettle();
    expect(canStore(tester), isFalse);
    // Closing changes nothing.
    await tester.enterText(typedName, 'Blue');
    await tester.pumpAndSettle();
    expect(canStore(tester), isTrue);
    await tap(tester, find.byTooltip('Close without changing'));
    expect(find.byType(GearSheet), findsNothing);
    expect(await stored(GearKind.shoes), isEmpty);
  });

  testWidgets('a bike can have a weight', (tester) async {
    await openGear(tester);
    await tap(tester, find.bySemanticsLabel('Add a bike'));
    expect(find.text('New bike'), findsOneWidget);
    await tester.enterText(typedName.first, 'Road');
    await tester.pumpAndSettle();
    // It is optional.
    expect(canStore(tester), isTrue);
    await tap(tester, find.byTooltip('Increase: Weight'));
    for (var i = 0; i < 3; i++) {
      await tap(tester, find.byTooltip('Decrease: Weight'));
    }
    await tap(tester, find.text('Done'));
    expect((await stored(GearKind.bikes)).single['weight'], 8.7);
    expect(shown(tester, row('Road')), 'Road|In use · 8.7 kg|0 km');

    for (final (typed, kept) in [('49.9', 49.9), ('0', null)]) {
      await tap(tester, row('Road'));
      expect(find.text('Edit bike'), findsOneWidget);
      await tester.enterText(typedName.last, '50');
      await tester.pumpAndSettle();
      expect(find.text('Less than 50 kg'), findsOneWidget);
      expect(canStore(tester), isFalse);
      await tester.enterText(typedName.last, typed);
      await tester.pumpAndSettle();
      expect(find.text('Less than 50 kg'), findsNothing);
      // The next step would be too heavy.
      await tester.tap(find.byTooltip('Increase: Weight'));
      await tester.pumpAndSettle();
      if (kept == null) await tester.enterText(typedName.last, typed);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Done'));
      expect((await stored(GearKind.bikes)).single['weight'], kept);
    }
    expect(shown(tester, row('Road')), 'Road|In use|0 km');
  });

  testWidgets('what is no longer in use keeps its kilometres, and is not '
      'offered', (tester) async {
    await own(GearKind.shoes, 'Blue');
    await own(GearKind.shoes, 'Trail');
    await own(GearKind.shoes, 'Grey', isInUse: false);
    await own(GearKind.bikes, 'Road');
    await openActivity(tester);
    final choice = find.byType(GearRow);
    // Nothing is suggested.
    expect(shown(tester, choice), 'Shoes|Choose');
    await tap(tester, choice);
    expect(find.text('Blue'), findsOneWidget);
    expect(find.text('Trail'), findsOneWidget);
    expect(find.text('Grey'), findsNothing);
    expect(find.text('Road'), findsNothing);
    await tap(tester, find.text('Blue'));
    expect(shown(tester, choice), 'Shoes|Blue');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Settings'));
    await tap(tester, find.text('Shoes and bikes'));
    expect(shown(tester, row('Blue')), 'Blue|In use|5 km');
    await tap(tester, row('Blue'));
    await tap(tester, find.byType(AppSwitch));
    await tap(tester, find.text('Done'));
    expect(shown(tester, row('Blue')), 'Blue|No longer in use|5 km');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Only here it is still offered, as it is the answer.
    await tap(tester, find.text('Activities'));
    await tap(tester, find.textContaining('5.00'));
    expect(shown(tester, choice), 'Shoes|Blue');
    await tap(tester, choice);
    expect(find.text('Blue'), findsNWidgets(2));
    await tap(tester, find.text('Trail'));
    expect(shown(tester, choice), 'Shoes|Trail');
    await tap(tester, choice);
    expect(find.text('Blue'), findsNothing);
    await tap(tester, find.text('Not specified'));
    expect(shown(tester, choice), 'Shoes|Choose');
  });

  testWidgets('without any in use it is said where they are kept', (
    tester,
  ) async {
    await own(GearKind.shoes, 'Grey', isInUse: false);
    await openActivity(tester);
    await tap(tester, find.byType(GearRow));
    expect(find.textContaining('You have no shoes in use.'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.textContaining('You have no shoes in use.'), findsNothing);
  });

  testWidgets('a ride is asked for its bike, and a swim for nothing', (
    tester,
  ) async {
    for (final (sport, name) in [('biking', 'Bike'), ('swimming_pool', null)]) {
      health.allWorkouts = [
        workout(
          sport,
          DateTime(2030, 5, 23, 8),
          sport: sport,
          distanceMeters: 5000,
        ),
      ];
      await tester.pumpWidget(const SizedBox());
      await openActivity(tester);
      expect(
        find.byType(GearRow),
        name == null ? findsNothing : findsOneWidget,
      );
      if (name != null) {
        expect(shown(tester, find.byType(GearRow)), '$name|Choose');
        await tap(tester, find.byType(GearRow));
        expect(find.textContaining('You have no bike in use.'), findsOne);
        await tap(tester, find.text('Cancel'));
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('a swim shows the shoes the Mac has for it', (tester) async {
    final shoes = await own(GearKind.shoes, 'Blue');
    health.allWorkouts = [
      workout(
        'swim',
        DateTime(2030, 5, 23, 8),
        sport: 'swimming_pool',
        distanceMeters: 5000,
      ),
    ];
    await (await testStore.database).insert('activity_gear', {
      'source': 'healthkit',
      'id': 'swim',
      'gear': shoes,
      'changed_s': 0,
    });
    await openActivity(tester);
    expect(shown(tester, find.byType(GearRow)), 'Shoes|Blue');
  });

  testWidgets('deleting asks first, and leaves the activities without', (
    tester,
  ) async {
    mac.pair();
    final id = await own(GearKind.shoes, 'Blue');
    await openGear(tester);
    mac.choose('a', id, changed: mac.seconds + 5);
    await tap(tester, row('Blue'));
    await tap(tester, find.text('Delete'));
    expect(find.text('Delete “Blue”?'), findsOneWidget);
    expect(
      find.textContaining('This applies on the Mac, too.'),
      findsOneWidget,
    );
    await tap(tester, find.text('Cancel'));
    expect(find.byType(GearSheet), findsOneWidget);
    expect(mac.entriesOf(EntryKind.shoes), hasLength(1));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Delete'));
    expect(find.byType(GearSheet), findsNothing);
    expect(find.text('No shoes yet'), findsOneWidget);
    expect(mac.deletedOf(EntryKind.shoes), {id});
    expect(mac.chosen['a']!.gear, isNull);
  });

  testWidgets('without a Mac there is no word of it', (tester) async {
    await own(GearKind.bikes, 'Road');
    await openGear(tester);
    await tap(tester, row('Road'));
    await tap(tester, find.text('Delete'));
    expect(find.textContaining('Your activities with this bike'), findsOne);
    expect(find.textContaining('Mac'), findsNothing);
  });

  testWidgets('it is said if something could not be stored', (tester) async {
    await own(GearKind.shoes, 'Blue');
    await openGear(tester);
    await tap(tester, row('Blue'));
    await tester.enterText(typedName, 'Red');
    await tester.pumpAndSettle();
    final database = await testStore.database;
    await database.execute(
      "CREATE TRIGGER full BEFORE UPDATE ON entries BEGIN SELECT RAISE(FAIL, 'full'); END",
    );
    await tap(tester, find.text('Done'));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(row('Blue'), findsOneWidget);
    await database.execute('DROP TRIGGER full');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    await tap(tester, find.text('Activities'));
    await tap(tester, find.text('Day'));
    await tap(tester, find.textContaining('5.00'));
    await tap(tester, find.byType(GearRow));
    await database.execute(
      "CREATE TRIGGER full BEFORE INSERT ON activity_gear BEGIN SELECT RAISE(FAIL, 'full'); END",
    );
    await tap(tester, find.text('Blue'));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(shown(tester, find.byType(GearRow)), 'Shoes|Choose');
  });

  testWidgets('a weight that is none is not shown', (tester) async {
    await own(GearKind.shoes, 'Blue', weight: 0.3);
    await own(GearKind.bikes, 'Road', weight: 0);
    await openGear(tester);
    expect(shown(tester, row('Blue')), 'Blue|In use|0 km');
    expect(shown(tester, row('Road')), 'Road|In use|0 km');
  });

  /// The app is opened again, and syncs.
  Future<void> comeBack(WidgetTester tester) async {
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('what the Mac changed is shown', (tester) async {
    mac.pair();
    await openGear(tester);
    final id = mac.setGear(EntryKind.bikes, 'Road', weight: 8.4);
    await comeBack(tester);
    expect(shown(tester, row('Road')), 'Road|In use · 8.4 kg|0 km');
    expect(mac.entriesOf(EntryKind.bikes).keys, [id]);
  });

  testWidgets('what the Mac adds is offered at once', (tester) async {
    mac.pair();
    await openActivity(tester);
    await tap(tester, find.byType(GearRow));
    expect(find.text('Blue'), findsNothing);
    mac.setGear(EntryKind.shoes, 'Blue');
    await comeBack(tester);
    await tap(tester, find.text('Blue'));
    expect(shown(tester, find.byType(GearRow)), 'Shoes|Blue');
  });

  testWidgets('the keyboard does not cover what is entered', (tester) async {
    await openGear(tester);
    await tap(tester, find.text('Add'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.widgetWithText(FilledButton, 'Done')).dy,
      lessThanOrEqualTo(1500),
    );
  });

  testWidgets('a sync says if shoes and bikes could not be updated', (
    tester,
  ) async {
    mac.pair();
    await open(tester);
    mac.refusesChoices = 500;
    await tapSync(tester);
    await tester.pumpAndSettle();
    expect(find.text('Your shoes and bikes were not updated'), findsOneWidget);
    await tap(tester, find.text('Connections'));
    expect(find.text('Not everything was synced'), findsOneWidget);
    mac.refusesChoices = null;
    await tap(tester, find.text('Sync now'));
    expect(find.text('Not everything was synced'), findsNothing);
    expect(find.text('Everything is synced'), findsWidgets);
  });
}
