import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/captions.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/analysis_screen.dart';
import 'package:runningmate_companion/screens/effect_card.dart';
import 'package:runningmate_companion/screens/map_screen.dart';
import 'package:runningmate_companion/screens/score_sheet.dart';
import 'package:runningmate_companion/screens/workout_tile.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

/// Title, description and corrected effect score of an activity, in the whole app.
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

  /// Gives the run altitudes, for curves without heart rate and a calculated effect score.
  void climb() {
    health.allRoutes = [
      HealthRoute(
        start: morning,
        end: morning.add(const Duration(hours: 1)),
        sourceId: watch,
        sourceName: 'Watch',
        points: [
          for (var i = 0; i <= 360; i++)
            RoutePoint(
              time: morning.add(Duration(seconds: 10 * i)),
              latitude: i * 5000 / 360 / 110574,
              longitude: 0,
              altitude: 10 + i / 10,
            ),
        ],
      ),
    ];
  }

  testWidgets(
    'the effect score is corrected and cleared, and goes to the Mac',
    (tester) async {
      final semantics = tester.ensureSemantics();
      mac.pair();
      climb();
      await openActivity(tester);
      await tap(tester, find.text('Analysis'));
      final calculated = tester
          .widget<EffectCard>(find.byType(EffectCard))
          .calculatedScore!;
      void shows(int score, {required bool isEdited}) {
        expect(
          find.bySemanticsLabel(
            'Effect score $score of 12${isEdited ? ', Edited' : ''}',
          ),
          findsOneWidget,
        );
        expect(
          onScreen<EffectCard>('Edited'),
          isEdited ? findsOneWidget : findsNothing,
        );
        // Beside the other scale.
        expect(onScreen<EffectCard>('Aerobic'), findsOneWidget);
      }

      final correct = find.byTooltip('Correct the effect score');
      shows(calculated, isEdited: false);
      await tap(tester, correct);
      await tap(tester, find.byTooltip('Close without changing'));
      shows(calculated, isEdited: false);
      expect(mac.captions, isEmpty);

      final other = calculated == 12 ? 11 : 12;
      await tap(tester, correct);
      await tap(tester, onScreen<ScoreSheet>('$other'));
      shows(other, isEdited: true);
      expect(mac.captions['a']!.keys, [CaptionPart.effectScore]);
      expect(mac.captions['a']![CaptionPart.effectScore]!.text, '$other');

      await tap(tester, correct);
      await tap(tester, find.text('Calculated: $calculated'));
      shows(calculated, isEdited: false);
      expect(mac.captions['a']![CaptionPart.effectScore]!.text, isNull);
      semantics.dispose();
    },
  );

  testWidgets('without heart rate the score is given without a Mac, too', (
    tester,
  ) async {
    health.allSamples = {};
    climb();
    await openActivity(tester);
    // It is in the analysis.
    expect(find.byType(EffectCard), findsNothing);
    await tap(tester, find.text('Analysis'));
    expect(find.text('No heart rate'), findsOneWidget);
    expect(onScreen<EffectCard>('Edited'), findsNothing);
    await tap(tester, find.byTooltip('Correct the effect score'));
    await tap(tester, onScreen<ScoreSheet>('5'));
    expect(onScreen<EffectCard>('Edited'), findsOneWidget);
    expect(onScreen<EffectCard>('Aerobic'), findsNothing);
    await tap(tester, find.byTooltip('Correct the effect score'));
    expect(tester.widget<ScoreSheet>(find.byType(ScoreSheet)).corrected, 5);
    await tap(tester, find.text('No effect score'));
    expect(onScreen<EffectCard>('Edited'), findsNothing);
  });

  testWidgets('without any curve the score is on the screen of the activity', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    Finder score(int score) =>
        find.bySemanticsLabel('Effect score $score of 12, Edited');
    mac
      ..pair()
      ..say('a', CaptionPart.effectScore, '5');
    health
      ..allSamples = {}
      ..allRoutes = [];
    await openActivity(tester);
    expect(find.text('Analysis'), findsNothing);
    expect(score(5), findsOneWidget);
    await tap(tester, find.byTooltip('Correct the effect score'));
    expect(tester.widget<ScoreSheet>(find.byType(ScoreSheet)).corrected, 5);
    await tap(tester, find.text('No effect score'));
    expect(onScreen<EffectCard>('Edited'), findsNothing);
    await tap(tester, find.byTooltip('Correct the effect score'));
    await tap(tester, onScreen<ScoreSheet>('7'));
    expect(score(7), findsOneWidget);
    semantics.dispose();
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
    expect(onScreen<ActivityScreen>(long), findsOneWidget);
    // In the switch between the two.
    expect(onScreen<ActivityScreen>(short), findsOneWidget);
    await tap(tester, find.byTooltip('Next activity'));
    expect(onScreen<ActivityScreen>('Running · 7.00 km'), findsOneWidget);
    await tap(tester, find.byTooltip('Previous activity'));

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
