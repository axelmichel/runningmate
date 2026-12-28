import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/captions.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/analysis_screen.dart';
import 'package:runningmate_companion/screens/map_screen.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// Title and description of an activity, in the whole app.
void main() {
  final now = DateTime(2030, 5, 23, 15);
  final morning = DateTime(2030, 5, 23, 8);
  late FakeHealth health;
  late FakeMac mac;

  setUp(() {
    health = FakeHealth()
      ..allWorkouts = [workout('a', morning, distanceMeters: 5000)]
      ..allRoutes = [route(morning, const Duration(hours: 1))]
      ..allSamples = {
        HealthKind.heartRate: [
          for (var minute = 0; minute < 60; minute++)
            sample(morning.add(Duration(minutes: minute)), 100 + minute / 2),
        ],
      };
    mac = FakeMac(now: () => now);
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Future<void> back(WidgetTester tester) async {
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
  }

  Future<void> openActivity(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CompanionApp(
        key: UniqueKey(),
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
    await tap(tester, find.text('Day'));
    await tap(tester, find.byType(WorkoutTile));
  }

  final edit = find.byTooltip('Edit title and description');
  final fields = find.byType(TextField);
  Finder onScreen<T>(String text) =>
      find.descendant(of: find.byType(T), matching: find.text(text));

  Future<void> type(WidgetTester tester, String title, String comment) async {
    await tap(tester, edit);
    await tester.enterText(fields.first, title);
    await tester.enterText(fields.last, comment);
    await tap(tester, find.text('Done'));
  }

  testWidgets('both are added, changed and cleared, and stay after a start', (
    tester,
  ) async {
    await openActivity(tester);
    expect(onScreen<ActivityScreen>('Running'), findsOneWidget);
    await type(tester, 'Hill', 'Wet\nand cold');
    expect(fields, findsNothing);
    expect(onScreen<ActivityScreen>('Hill'), findsOneWidget);
    expect(onScreen<ActivityScreen>('Running'), findsNothing);
    expect(onScreen<ActivityScreen>('Wet\nand cold'), findsOneWidget);

    await openActivity(tester);
    expect(onScreen<ActivityScreen>('Hill'), findsOneWidget);
    expect(onScreen<ActivityScreen>('Wet\nand cold'), findsOneWidget);

    await type(tester, 'Lake', 'Dry');
    expect(onScreen<ActivityScreen>('Lake'), findsOneWidget);
    expect(onScreen<ActivityScreen>('Dry'), findsOneWidget);

    await type(tester, ' ', '');
    expect(onScreen<ActivityScreen>('Running'), findsOneWidget);
    expect(onScreen<ActivityScreen>('Dry'), findsNothing);
  });

  testWidgets('closing the sheet changes nothing', (tester) async {
    await openActivity(tester);
    await tap(tester, edit);
    await tester.enterText(fields.first, 'Hill');
    await tap(tester, find.byTooltip('Close without changing'));
    expect(onScreen<ActivityScreen>('Running'), findsOneWidget);
  });

  testWidgets('what was not edited stays as the Mac changed it', (
    tester,
  ) async {
    await openActivity(tester);
    await type(tester, '', 'Before');
    await tap(tester, edit);
    // As an exchange stores it while the sheet is open.
    await CaptionStore(testStore)
        .change('a', {CaptionPart.comment: 'From the Mac'});
    await tester.enterText(fields.first, 'Hill');
    await tap(tester, find.text('Done'));
    expect(onScreen<ActivityScreen>('Hill'), findsOneWidget);
    expect(onScreen<ActivityScreen>('From the Mac'), findsOneWidget);
  });

  testWidgets('it goes to the paired Mac and comes from there', (tester) async {
    mac.pair();
    await openActivity(tester);
    await type(tester, 'Hill', '');
    expect(mac.captions['a']![CaptionPart.title]!.text, 'Hill');
    mac.say('a', CaptionPart.comment, 'Wet');
    await openActivity(tester);
    expect(onScreen<ActivityScreen>('Hill'), findsOneWidget);
    expect(onScreen<ActivityScreen>('Wet'), findsOneWidget);
  });

  testWidgets('it says so if it cannot be stored', (tester) async {
    await openActivity(tester);
    await (await testStore.database).execute(
      "CREATE TRIGGER full BEFORE INSERT ON activity_captions "
      "BEGIN SELECT RAISE(FAIL, 'full'); END",
    );
    await type(tester, 'Hill', '');
    expect(
      find.text('The change could not be saved. Try again.'),
      findsOneWidget,
    );
    expect(onScreen<ActivityScreen>('Running'), findsOneWidget);
  });

  testWidgets('the title names the activity everywhere', (tester) async {
    // The rest of a long one is only on the screen of the activity and in the lists.
    const long = 'Around the lake and back over the hill';
    const short = 'Around the lake and back ov…';
    await openActivity(tester);
    // Another one of the day, to choose between them.
    health.allWorkouts.add(
      workout('b', DateTime(2030, 5, 23, 11), distanceMeters: 7000),
    );
    await type(tester, long, '');
    await openActivity(tester);
    // The first in the list is the later one.
    await tap(tester, find.text(short));
    expect(onScreen<ActivityScreen>(long), findsOneWidget);
    expect(find.text('Running · 7.00 km'), findsOneWidget);

    await tap(tester, find.text('Open map'));
    await tap(tester, find.text('Only the route'));
    expect(onScreen<MapScreen>(short), findsOneWidget);
    await back(tester);
    await tap(tester, find.text('Analysis'));
    expect(
      find.descendant(
        of: find.byType(AnalysisScreen),
        matching: find.textContaining('$short · '),
      ),
      findsOneWidget,
    );
    await back(tester);
    await back(tester);
    expect(onScreen<WorkoutTile>(long), findsOneWidget);
    expect(onScreen<WorkoutTile>('Running'), findsOneWidget);
  });
}
