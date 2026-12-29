import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/track.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/map/map_store.dart';
import 'package:runningmate_companion/screens/activity_screen.dart';
import 'package:runningmate_companion/screens/map_credits.dart';
import 'package:runningmate_companion/screens/map_preview.dart';
import 'package:runningmate_companion/screens/map_view.dart';
import 'package:runningmate_companion/screens/pairing_screen.dart';
import 'package:runningmate_companion/screens/routes_screen.dart';
import 'package:runningmate_companion/screens/segment_parts.dart';
import 'package:runningmate_companion/screens/segment_screen.dart';
import 'package:runningmate_companion/screens/segments_card.dart';
import 'package:runningmate_companion/theme/colors.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'sync_flyout.dart';

/// The segments of the Mac in the whole app.
void main() {
  final morning = DateTime(2030, 5, 23, 8);
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late FakeTiles tiles;
  late SegmentOnMac hill;

  EffortOnMac pass(
    String? activity,
    double seconds, {
    DateTime? start,
    double at = 0.01,
  }) => (
    activity: activity,
    start: start ?? morning,
    seconds: seconds,
    startKm: at,
    endKm: at + 0.05,
  );

  setUp(() {
    now = DateTime(2030, 5, 23, 15);
    tiles = FakeTiles();
    health = FakeHealth()
      ..allWorkouts = [workout('a', morning, distanceMeters: 5000)]
      ..allRoutes = [route(morning, const Duration(hours: 1))];
    mac = FakeMac(now: () => now)..pair();
    hill = SegmentOnMac(1, 'Hill', [
      pass('a', 372.4),
      pass(null, 360, start: DateTime(2030, 4, 2, 8)),
      pass(null, 390, start: DateTime(2030, 3, 5, 8)),
      pass(null, 400, start: DateTime(2029, 12, 24, 8)),
    ]);
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.last);
    await tester.pumpAndSettle();
    await tester.tap(finder.last);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {double height = 2400}) async {
    tester.view.physicalSize = Size(390, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: health,
        store: testStore,
        mac: mac.access,
        tiles: tiles,
        background: inTest,
        now: () => now,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openRoutes(WidgetTester tester) async {
    await open(tester);
    await tap(tester, find.text('More'));
    await tap(tester, find.text('Routes'));
  }

  Future<void> openActivity(WidgetTester tester) async {
    await open(tester);
    await tap(tester, find.text('Day'));
    await tap(tester, find.textContaining('5.00'));
  }

  String shown(WidgetTester tester, Finder finder) => [
    for (final text in tester.widgetList<RichText>(
      find.descendant(of: finder, matching: find.byType(RichText)),
    ))
      text.text.toPlainText(),
  ].join('|');

  Future<void> syncAgain(WidgetTester tester) async {
    now = now.add(const Duration(minutes: 1));
    final screen = tester.widget<RoutesScreen>(
      find.byType(RoutesScreen, skipOffstage: false),
    );
    await screen.mac.readAndSync();
    await tester.pumpAndSettle();
  }

  group('the routes', () {
    testWidgets('lead to the Mac without one', (tester) async {
      mac.stored = null;
      await openRoutes(tester);
      expect(find.text('No segments yet'), findsOneWidget);
      expect(
        find.textContaining('Pair your Mac, and they appear here'),
        findsOneWidget,
      );
      await tap(tester, find.text('Pair Mac'));
      expect(find.byType(PairingScreen), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 5));
    });

    testWidgets('do not ask for a Mac that is there', (tester) async {
      await openRoutes(tester);
      expect(find.text('No segments yet'), findsOneWidget);
      expect(find.textContaining('After the next sync'), findsOneWidget);
      expect(find.text('Pair Mac'), findsNothing);
    });

    testWidgets('show each segment with its best and last time', (
      tester,
    ) async {
      mac.segments.addAll([
        hill,
        SegmentOnMac(2, 'Canal', [], view: 'Cycling', grade: -1.1),
      ]);
      await openRoutes(tester);
      expect(find.text('2 segments from your Mac'), findsOneWidget);
      expect(find.textContaining('You mark new segments'), findsOneWidget);
      expect(find.text('1.05 km · +3.9% · 4 tries'), findsOneWidget);
      expect(find.text('Best 6:00', findRichText: true), findsOneWidget);
      expect(find.text('latest 6:12', findRichText: true), findsOneWidget);
      expect(tester.widget<Trophy>(find.byType(Trophy)).place, 2);
      expect(find.text('1.05 km · −1.1% · 0 tries'), findsOneWidget);

      await tap(tester, find.text('Cycling').first);
      expect(find.text('Hill'), findsNothing);
      expect(find.text('Canal'), findsOneWidget);
      // Without the last one of the chosen sport all are shown.
      mac.segments.removeLast();
      await syncAgain(tester);
      expect(find.text('Hill'), findsOneWidget);
      expect(find.text('All'), findsNothing);
      expect(find.text('1 segment from your Mac'), findsOneWidget);
    });

    testWidgets('keep the segments with their date after disconnecting', (
      tester,
    ) async {
      mac.segments.add(hill);
      await open(tester);
      now = now.add(const Duration(days: 2));
      await tap(tester, find.text('Connections'));
      await tap(tester, find.text('Disconnect'));
      await tap(tester, find.text('Disconnect'));
      await tap(tester, find.text('More'));
      expect(find.text('1 segment'), findsOneWidget);
      await tap(tester, find.text('Routes'));
      expect(find.text('1 segment, as of May 23'), findsOneWidget);
      expect(find.textContaining('They stay as they are'), findsOneWidget);
      expect(find.text('Pair Mac'), findsOneWidget);
      expect(find.text('Hill'), findsOneWidget);
    });

    testWidgets('say when they are not those of the Mac paired now', (
      tester,
    ) async {
      mac.segments.add(hill);
      await open(tester);
      final other = FakeMac(now: () => now, seed: 9)
        ..refusesSegments = 404
        ..pair();
      mac = other;
      await testStore.database.then(
        (database) => database.delete(
          'state',
          where: 'name = ?',
          whereArgs: ['mac_segments'],
        ),
      );
      await openRoutes(tester);
      expect(find.text('1 segment, as of May 23'), findsOneWidget);
      expect(find.textContaining('After the next sync'), findsOneWidget);
      expect(find.text('Pair Mac'), findsNothing);
    });
  });

  group('a segment', () {
    testWidgets('has its figures, and all passes in their order', (
      tester,
    ) async {
      mac.segments.add(hill);
      await openRoutes(tester);
      await tap(tester, find.text('Hill'));
      final screen = shown(tester, find.byType(SegmentScreen));
      for (final part in [
        'Running · 4 tries since December 2029',
        'Length|1.05 km',
        'Grade|3.9 %',
        'Climb|41 m',
        'Elevation profile|13–54 m, steepest part 8%',
        'Progress|Best 6:00',
        'Dec 2029|Mar 2030|May 2030',
        'Ranking|Tue, Apr 2|Not on this iPhone|6:00|5:43 /km|'
            'Thu, May 23 · latest|6:12|5:55 /km|'
            'Tue, Mar 5|Not on this iPhone|6:30|6:11 /km|'
            '4|Mon, Dec 24, 2029|Not on this iPhone|6:40|6:21 /km',
      ]) {
        expect(screen, contains(part));
      }
      expect(
        [
          for (final it in tester.widgetList<Trophy>(find.byType(Trophy)))
            it.place,
        ],
        [1, 2, 3],
      );
      expect(
        find.bySemanticsLabel('4 tries: 6:40 (Dec 24, 2029) to 6:12 (May 23)'),
        findsOneWidget,
      );
      // The trophies are in front of the other passes, the best one last.
      final dots = <int>[];
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint && widget.painter is ProgressPainter,
        ),
        paints..everything((method, arguments) {
          if (method == #drawCircle) {
            dots.add((arguments[2] as Paint).color.toARGB32());
          }
          return true;
        }),
      );
      const colors = AppColors.light;
      expect(
        [
          for (final color in dots)
            if (color != colors.card.toARGB32()) color,
        ],
        [
          for (final color in [
            colors.primary,
            colors.bronze,
            colors.silver,
            colors.gold,
          ])
            color.toARGB32(),
        ],
      );
      // Nothing to change.
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('leads to the activities that are here', (tester) async {
      mac.segments.add(hill);
      await openRoutes(tester);
      await tap(tester, find.text('Hill'));
      await tap(tester, find.text('Tue, Apr 2'));
      expect(find.byType(ActivityScreen), findsNothing);
      await tap(tester, find.textContaining('· latest'));
      expect(
        tester.widget<ActivityScreen>(find.byType(ActivityScreen)).activity.id,
        'a',
      );
    });

    testWidgets('of a ride has a speed, and one down no steepest part', (
      tester,
    ) async {
      mac.segments.add(
        SegmentOnMac(
          1,
          'Canal',
          [pass('a', 372.4)],
          view: 'Cycling',
          grade: -1.1,
          steepest: -0.2,
        ),
      );
      await openRoutes(tester);
      await tap(tester, find.text('Canal'));
      final screen = shown(tester, find.byType(SegmentScreen));
      expect(screen, contains('Cycling · 1 try in May'));
      expect(screen, contains('Grade|−1.1 %'));
      expect(screen, contains('13–54 m|'));
      expect(screen, contains('10.2 km/h'));
      expect(screen, isNot(contains('latest')));
    });

    testWidgets('can have no pass', (tester) async {
      mac.segments.add(SegmentOnMac(1, 'Hill', []));
      await openRoutes(tester);
      await tap(tester, find.text('Hill'));
      expect(find.textContaining('There are no tries'), findsOneWidget);
      expect(find.text('Ranking'), findsNothing);
      expect(find.text('Progress'), findsNothing);
    });

    testWidgets('changes, and goes, with that of the Mac', (tester) async {
      mac.segments.add(hill);
      await openRoutes(tester);
      await tap(tester, find.text('Hill'));
      hill.title = 'Steep hill';
      await syncAgain(tester);
      expect(find.text('Steep hill'), findsOneWidget);
      mac.segments.clear();
      await syncAgain(tester);
      expect(
        find.text('This segment is no longer on your Mac.'),
        findsOneWidget,
      );
    });

    testWidgets('says who made its map', (tester) async {
      mac.segments.add(hill);
      await openRoutes(tester);
      await tap(tester, find.text('Hill'));
      expect(find.byType(MapCreditsButton), findsNothing);
      await tester.runAsync(() => MapStore(testStore).saveLoads(true));
      await openRoutes(tester);
      await tap(tester, find.text('Hill'));
      await drawMaps(tester);
      expect(find.byType(MapCreditsButton), findsOneWidget);
    });
  });

  testWidgets('the credits of a map do not cover the segment', (tester) async {
    await tester.runAsync(() => MapStore(testStore).saveLoads(true));
    mac.segments.add(
      SegmentOnMac(
        1,
        'Hill',
        [],
        points: [
          for (var i = 0; i <= 10; i++)
            [0.0045 * i / 10, 0.0095 * i / 10, 20.0, i * 100.0],
        ],
      ),
    );
    await openRoutes(tester);
    await tap(tester, find.text('Hill'));
    await drawMaps(tester);
    expect(
      tester.getCenter(find.byType(MapCreditsButton)).dx,
      greaterThan(300),
    );
  });

  group('an activity', () {
    /// Up, down and up again: the first pass begins where the route is farthest up, the second one
    /// where it is farthest down.
    void zigzag() {
      health.allRoutes = [
        HealthRoute(
          start: morning,
          end: morning.add(const Duration(hours: 1)),
          sourceId: watch,
          sourceName: watch,
          points: [
            for (final (index, (north, east)) in const [
              (0.0, 0.0),
              (0.03, 0.004),
              (0.0, 0.008),
              (0.03, 0.012),
            ].indexed)
              RoutePoint(
                time: morning.add(Duration(minutes: 20 * index)),
                latitude: north,
                longitude: east,
              ),
          ],
        ),
      ];
      final leg = metersBetween(
        health.allRoutes.single.points[0],
        health.allRoutes.single.points[1],
      );
      mac.segments.addAll([
        for (final (id, title) in [(1, 'Top'), (2, 'Valley')])
          SegmentOnMac(id, title, [
            (
              activity: 'a',
              start: morning,
              seconds: 300,
              startKm: id * leg / 1000,
              endKm: id * leg / 1000 + 1,
            ),
          ]),
      ]);
    }

    /// Where the numbers are drawn, each with a ring.
    List<Offset> numbersIn(WidgetTester tester, Finder painted) {
      final places = <Offset>[];
      final color = AppColors.light.segment.toARGB32();
      expect(
        painted,
        paints..everything((method, arguments) {
          if (method == #drawCircle &&
              (arguments[2] as Paint).color.toARGB32() == color) {
            places.add(arguments[0] as Offset);
          }
          return true;
        }),
      );
      return places;
    }

    Finder painterOf(Type screen, String name) => find.descendant(
      of: find.byType(screen).last,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint && widget.painter.toString().contains(name),
      ),
    );

    testWidgets('has its numbers clear of what covers the map', (tester) async {
      zigzag();
      await openActivity(tester);
      final onPreview = numbersIn(
        tester,
        painterOf(MapPreview, '_MarksPainter'),
      );
      expect(onPreview, hasLength(2));
      final button = tester.getRect(find.bySemanticsLabel('Open map'));
      final preview = tester.getRect(find.byType(MapPreview).last);
      for (final at in onPreview) {
        expect(at.dy, greaterThan(13));
        expect(preview.top + at.dy + 13, lessThan(button.top));
      }

      await tap(tester, find.bySemanticsLabel('Open map'));
      await tap(tester, find.text('Only the route'));
      // The route fills the height.
      tester.view.physicalSize = const Size(390, 700);
      await tester.pumpAndSettle();
      final map = tester.widget<MapView>(find.byType(MapView));
      final onMap = numbersIn(tester, painterOf(MapView, 'MapPainter'));
      expect(onMap, hasLength(2));
      expect(onMap.first.dy - 13, greaterThan(map.covered.top));

      // They stay beside the starts when the map is moved.
      await tester.drag(find.byType(MapView), const Offset(30, 50));
      await tester.pumpAndSettle();
      final moved = numbersIn(tester, painterOf(MapView, 'MapPainter'));
      expect(moved.first.dx - onMap.first.dx, greaterThan(5));
      expect(moved.first.dy - onMap.first.dy, greaterThan(20));
    });

    testWidgets('has no segments before the Mac searched it', (tester) async {
      mac.segments.add(SegmentOnMac(1, 'Hill', [pass(null, 300)]));
      await openActivity(tester);
      expect(find.byType(SegmentsCard), findsNothing);
      expect(find.text('Segments'), findsNothing);
      expect(
        tester.widget<MapPreview>(find.byType(MapPreview).last).passes,
        isEmpty,
      );
    });

    testWidgets('lists each pass, and marks it on both maps', (tester) async {
      hill.efforts.add(pass('a', 500, at: 0.05));
      mac.segments.add(hill);
      await openActivity(tester);
      expect(
        shown(tester, find.byType(SegmentsCard)),
        'Segments|1|Hill|1.05 km · +3.9%|6:12|2 of 5'
        '|1|Hill|1.05 km · +3.9%|8:20|5 of 5',
      );
      expect(tester.widget<Trophy>(find.byType(Trophy)).place, 2);
      final preview = find.descendant(
        of: find.byType(MapPreview).last,
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is CustomPaint &&
              widget.painter.toString().contains('_MarksPainter'),
        ),
      );
      expect(
        preview,
        paints
          ..path(color: AppColors.light.segment, strokeWidth: 4)
          ..path(color: AppColors.light.segment, strokeWidth: 4)
          ..circle(color: AppColors.light.card, radius: 6)
          ..circle(color: AppColors.light.primary, radius: 6)
          ..circle(color: AppColors.light.card)
          ..circle(color: AppColors.light.segment),
      );

      await tap(tester, find.bySemanticsLabel('Open map'));
      await tap(tester, find.text('Only the route'));
      expect(find.bySemanticsLabel(RegExp('segments: 1 Hill')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(MapView),
          matching: find.byWidgetPredicate(
            (widget) => widget is CustomPaint && widget.painter is MapPainter,
          ),
        ),
        paints
          ..path(strokeWidth: 13)
          ..path(
            color: AppColors.light.primary.withValues(alpha: 0.28),
            strokeWidth: 18,
          )
          ..path(strokeWidth: 6)
          ..circle(color: AppColors.light.card, radius: 11)
          ..circle(color: AppColors.light.text, radius: 7)
          ..circle(color: AppColors.light.card)
          ..circle(color: AppColors.light.segment),
      );
    });

    testWidgets('leads to its segments', (tester) async {
      mac.segments.add(hill);
      await openActivity(tester);
      await tap(tester, find.text('Hill'));
      expect(find.byType(SegmentScreen), findsOneWidget);
    });

    testWidgets('shows them as soon as they arrive', (tester) async {
      await openActivity(tester);
      expect(find.byType(SegmentsCard), findsNothing);
      mac.segments.add(hill);
      now = now.add(const Duration(minutes: 1));
      await tester
          .widget<ActivityScreen>(find.byType(ActivityScreen))
          .mac
          .readAndSync();
      await tester.pumpAndSettle();
      expect(find.byType(SegmentsCard), findsOneWidget);
    });
  });

  testWidgets('the connections say if they could not be updated', (
    tester,
  ) async {
    await open(tester);
    mac.refusesSegments = 500;
    await tapSync(tester);
    await tester.pumpAndSettle();
    expect(find.text('Your segments were not updated'), findsOneWidget);
    await tap(tester, find.text('Connections'));
    expect(find.text('Not everything was synced'), findsOneWidget);
  });

  testWidgets('"More" counts them and the new places', (tester) async {
    mac.segments.add(hill);
    await open(tester);
    await tap(tester, find.text('More'));
    expect(find.text('1 segment'), findsOneWidget);
    await testStore.database;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    now = now.add(const Duration(hours: 3));
    final evening = DateTime(2030, 5, 23, 16);
    health.allWorkouts.add(workout('b', evening, distanceMeters: 7000));
    health.allRoutes.add(route(evening, const Duration(hours: 1)));
    hill.efforts.add(pass('b', 300, start: evening));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('1 segment, 1 new podium place'), findsOneWidget);
  });
}
