import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/course.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/map/map_store.dart';
import 'package:runningmate_companion/map/tile_source.dart';
import 'package:runningmate_companion/screens/map_preview.dart';
import 'package:runningmate_companion/screens/map_screen.dart';
import 'package:runningmate_companion/screens/map_credits.dart';
import 'package:runningmate_companion/screens/map_view.dart';
import 'package:runningmate_companion/screens/route_map.dart';
import 'package:runningmate_companion/theme/colors.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/segmented_switch.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'geist.dart';

void main() {
  final morning = DateTime(2030, 5, 20, 8);
  const length = Duration(minutes: 30);
  late FakeHealth health;
  late FakeTiles tiles;

  /// 5 km to the north and east within half an hour.
  HealthRoute track({bool hasAltitude = true, int count = 180}) => HealthRoute(
    start: morning,
    end: morning.add(length),
    sourceId: watch,
    sourceName: 'Watch',
    points: [
      for (var i = 0; i <= count; i++)
        RoutePoint(
          time: morning.add(length * (i / max(1, count))),
          latitude: 0.0226 * min(1, i / 90),
          longitude: 0.0226 * max(0, i / 90 - 1),
          altitude: hasAltitude ? 20 + i / 4 : null,
        ),
    ],
  );

  setUp(() {
    tiles = FakeTiles();
    health = FakeHealth()
      ..allWorkouts = [
        workout('a', morning, length: length, distanceMeters: 5000),
      ]
      ..allRoutes = [track()]
      ..allSamples = {
        HealthKind.heartRate: [
          for (var i = 0; i <= 60; i++)
            sample(
              // Apple Health is only asked up to the end.
              morning.add((length - const Duration(seconds: 1)) * (i / 60)),
              120 + i / 2,
            ),
        ],
      };
  });

  Future<void> start(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    await tester.runAsync(loadGeist);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        providerKeychain: FakeProviderKeychain(),
        source: health,
        store: testStore,
        mac: noMac,
        tiles: tiles,
        background: inTest,
        now: () => DateTime(2030, 5, 20, 15),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    // With large text it can be further down.
    for (var i = 0; i < 20 && find.text(text).evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -150));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  /// The activity from the day, whose preview is drawn too.
  Future<void> toActivity(WidgetTester tester, {bool german = false}) async {
    await tapText(tester, german ? 'Tag' : 'Day');
    await tapText(tester, german ? 'Laufen' : 'Running');
  }

  Future<void> toMap(
    WidgetTester tester, {
    bool? loads = true,
    String language = 'en',
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    if (loads != null) await MapStore(testStore).saveLoads(loads);
    await start(tester, language: language, size: size, textScale: textScale);
    final german = language == 'de';
    await toActivity(tester, german: german);
    await tapText(tester, german ? 'Karte öffnen' : 'Open map');
    expect(find.byType(MapScreen), findsOneWidget);
  }

  MapPainter painter(WidgetTester tester) =>
      tester
              .widget<CustomPaint>(
                find
                    .descendant(
                      of: find.byType(MapView),
                      matching: find.byType(CustomPaint),
                    )
                    .first,
              )
              .painter!
          as MapPainter;

  /// There is no message anywhere.
  void expectNoError(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('could not'), findsNothing);
  }

  /// From now on nothing can be chosen.
  Future<void> breakState() async => (await testStore.database).execute(
    'CREATE TRIGGER broken BEFORE INSERT ON state '
    "BEGIN SELECT RAISE(ABORT, 'broken'); END",
  );

  final question = find.text('Load the map?');
  final note = find.byType(MapCreditsButton);

  group('the question whether the map may be loaded', () {
    testWidgets('comes with the map, and nothing is loaded before', (
      tester,
    ) async {
      await toMap(tester, loads: null);
      expect(question, findsOneWidget);
      expect(find.textContaining('IP address'), findsOneWidget);
      expect(tiles.asked, isEmpty);
      // Without an answer it comes again.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(question, findsNothing);
      expect(find.byType(MapScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Open map');
      expect(question, findsOneWidget);
      expect(tiles.asked, isEmpty);
    });

    testWidgets('answered with yes loads the map, now and later', (
      tester,
    ) async {
      await toMap(tester, loads: null);
      expect(painter(tester).tiles, isEmpty);
      await tapText(tester, 'Load the map');
      await drawMaps(tester);
      expect(painter(tester).tiles, isNotEmpty);
      expect(note, findsWidgets);
      await toMap(tester, loads: null);
      expect(question, findsNothing);
      expect(painter(tester).tiles, isNotEmpty);
    });

    testWidgets('answered with no is not asked again', (tester) async {
      await toMap(tester, loads: null);
      await tapText(tester, 'Only the route');
      expect(painter(tester).tiles, isEmpty);
      expect(painter(tester).stretches, isNotEmpty);
      await toMap(tester, loads: null);
      expect(question, findsNothing);
      expect(tiles.asked, isEmpty);
      expect(note, findsNothing);
      expectNoError(tester);
    });

    testWidgets('is there in German and fits large text', (tester) async {
      await toMap(
        tester,
        loads: null,
        language: 'de',
        size: const Size(320, 568),
        textScale: 2,
      );
      expect(find.text('Karte laden?'), findsOneWidget);
      expect(find.textContaining('IP-Adresse'), findsOneWidget);
      await tapText(tester, 'Nur die Strecke');
      expect(find.text('Karte laden?'), findsNothing);
      expectNoError(tester);
    });

    testWidgets('says so if the answer cannot be stored', (tester) async {
      await toMap(tester, loads: null);
      await breakState();
      await tapText(tester, 'Load the map');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('the switch in the settings', () {
    Future<Finder> toSwitch(WidgetTester tester) async {
      await tapText(tester, 'Connections');
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      final found = find.descendant(
        of: find.ancestor(
          of: find.text('Load the map from the internet'),
          matching: find.byType(MergeSemantics),
        ),
        matching: find.byType(AppSwitch),
      );
      await tester.ensureVisible(found);
      return found;
    }

    testWidgets('is off until the user allows it', (tester) async {
      await start(tester);
      final found = await toSwitch(tester);
      expect(tester.widget<AppSwitch>(found).value, isFalse);
      await tester.tap(found);
      await tester.pumpAndSettle();
      expect(tester.widget<AppSwitch>(found).value, isTrue);
      await toMap(tester, loads: null);
      expect(question, findsNothing);
      expect(tiles.asked, isNotEmpty);
    });

    testWidgets('says so if it cannot be stored', (tester) async {
      await start(tester);
      final found = await toSwitch(tester);
      await breakState();
      await tester.tap(found);
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(tester.widget<AppSwitch>(found).value, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stops loading, what is stored stays', (tester) async {
      await toMap(tester);
      final shown = painter(tester).tiles.length;
      await start(tester);
      final found = await toSwitch(tester);
      await tester.tap(found);
      await tester.pumpAndSettle();
      tiles.asked.clear();
      await toMap(tester, loads: null);
      expect(painter(tester).tiles, hasLength(shown));
      expect(note, findsWidgets);
      expect(tiles.asked, isEmpty);
    });

    testWidgets('is reached from the zones of an analysis, too', (
      tester,
    ) async {
      await start(tester);
      await toActivity(tester);
      await tapText(tester, 'Analysis');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('offline there is the route, and the map as soon as it can be', (
    tester,
  ) async {
    tiles.error = const TileUnavailable('offline');
    await toMap(tester);
    expect(painter(tester).tiles, isEmpty);
    expect(painter(tester).stretches, isNotEmpty);
    expect(note, findsNothing);
    expectNoError(tester);
    // While the screen stays open.
    tiles.error = null;
    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(painter(tester).tiles, isNotEmpty);
    expect(
      find.descendant(of: find.byType(MapScreen), matching: note),
      findsOneWidget,
    );
    // Offline again with the next start.
    tiles
      ..error = const TileUnavailable('offline')
      ..asked.clear();
    await toMap(tester);
    expect(painter(tester).tiles, isNotEmpty);
    expectNoError(tester);
  });

  testWidgets('switched off it does not look again and again', (tester) async {
    await toMap(tester, loads: false);
    await tester.pump(const Duration(minutes: 1));
    expect(tiles.asked, isEmpty);
    expectNoError(tester);
  });

  testWidgets(
    'the button of the credits is at the bottom left, above the sheet',
    (tester) async {
      await toMap(tester);
      final found = find.descendant(of: find.byType(MapScreen), matching: note);
      expect(found, findsOneWidget);
      expect(find.textContaining('OpenStreetMap'), findsNothing);
      expect(find.textContaining('OpenFreeMap'), findsNothing);
      // The circle, not the room around it to tap.
      final rect = tester.getRect(
        find.descendant(of: found, matching: find.byType(Container)),
      );
      expect(rect.size, const Size.square(MapCreditsButton.size));
      expect(rect.left, closeTo(8, 1));
      final sheet = tester.getRect(find.byType(SegmentedSwitch<CourseCurve>));
      expect(rect.bottom, inInclusiveRange(sheet.top - 60, sheet.top - 18));
      await tester.tap(found);
      await tester.pumpAndSettle();
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(find.text('© OpenMapTiles'), findsOneWidget);
      expect(find.text('OpenFreeMap'), findsOneWidget);
    },
  );

  group('the values', () {
    testWidgets('colour the route and change what is said below it', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await toMap(tester);
      expect(find.text('Mon, May 20 · 8:00\u202fAM'), findsOneWidget);
      expect(find.text('slow 6:00'), findsOneWidget);
      expect(find.text('5:58 fast'), findsOneWidget);
      expect(find.text('6:00 /km', findRichText: true), findsOneWidget);
      expect(find.text('5.00 km', findRichText: true), findsWidgets);
      expect(find.text('30:00', findRichText: true), findsWidgets);
      final byPace = painter(tester).stretches!;

      await tapText(tester, 'Heart rate');
      // 120 to 150 without the lowest and highest twentieth.
      expect(find.text('122 bpm'), findsOneWidget);
      expect(find.text('149 bpm'), findsOneWidget);
      expect(find.text('135 bpm', findRichText: true), findsOneWidget);
      final byHeartRate = painter(tester).stretches!;
      expect(byHeartRate.length, isNot(byPace.length));
      expect((byHeartRate.first.step, byHeartRate.last.step), (0, 11));
      expect(
        find.bySemanticsLabel(RegExp(r'^Heart rate over 5\.0 km: 120 to')),
        findsOneWidget,
      );

      await tapText(tester, 'Elevation');
      expect(find.text('22 m'), findsOneWidget);
      expect(find.text('63 m'), findsOneWidget);
      expect(find.text('Climb'), findsOneWidget);
      expect(find.text('45 m', findRichText: true), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('are only those there are', (tester) async {
      health
        ..allRoutes = [track(hasAltitude: false)]
        ..allSamples = {};
      await toMap(tester);
      final found = tester.widget<SegmentedSwitch<CourseCurve>>(
        find.byType(SegmentedSwitch<CourseCurve>),
      );
      expect(found.segments, [(CourseCurve.pace, 'Pace')]);
    });

    testWidgets('of a ride are its speed', (tester) async {
      health.allWorkouts = [
        workout(
          'a',
          morning,
          length: length,
          sport: 'biking',
          distanceMeters: 5000,
        ),
      ];
      await MapStore(testStore).saveLoads(false);
      await start(tester, language: 'de');
      await tapText(tester, 'Tag');
      await tapText(tester, 'Radfahren');
      await tapText(tester, 'Karte öffnen');
      expect(
        find.textContaining(RegExp(r'^langsam \d+,\d km/h$')),
        findsOneWidget,
      );
      expect(
        find.textContaining(RegExp(r'^\d+,\d km/h schnell$')),
        findsOneWidget,
      );
      expect(find.text('10,0 km/h', findRichText: true), findsWidgets);
    });

    testWidgets('are missing on a route of a single point', (tester) async {
      health
        ..allRoutes = [track(count: 0)]
        ..allSamples = {}
        ..allWorkouts = [workout('a', morning, length: length)];
      await toMap(tester);
      expect(find.byType(SegmentedSwitch<CourseCurve>), findsNothing);
      expect(painter(tester).stretches, isNull);
      expect(find.text('Duration'), findsWidgets);
      expect(
        find.descendant(
          of: find.byType(MapScreen),
          matching: find.text('Distance'),
        ),
        findsNothing,
      );
      expectNoError(tester);
    });
  });

  testWidgets('has the four layers, the route and its kilometres', (
    tester,
  ) async {
    await toMap(tester);
    const colors = AppColors.light;
    final fills = <int>{};
    expect(
      find
          .descendant(
            of: find.byType(MapView),
            matching: find.byType(CustomPaint),
          )
          .first,
      paints..everything((method, arguments) {
        if (arguments.isNotEmpty && arguments.last is Paint) {
          fills.add((arguments.last as Paint).color.toARGB32());
        }
        return true;
      }),
    );
    for (final color in [
      colors.mapGround,
      colors.mapGreen,
      colors.mapWater,
      colors.mapRoad,
      colors.routeGradient.first,
    ]) {
      expect(fills, contains(color.toARGB32()), reason: '$color');
    }
    // Measured on the ellipsoid it is a little less than 5 km.
    expect(
      [for (final mark in painter(tester).route.marks) mark.kilometer],
      [1, 2, 3, 4, 5],
    );
  });

  testWidgets(
    'moves and zooms with the fingers, but keeps the route in sight',
    (tester) async {
      await toMap(tester);
      Offset first() {
        final shown = painter(tester);
        final (:zoom, :offset) = shown.camera.from(shown.fitting);
        return shown.route.lines.first.first * zoom + offset;
      }

      final before = first();
      final middle = tester.getCenter(find.byType(MapView));
      final loaded = tiles.asked.length;
      await tester.dragFrom(middle, const Offset(-120, 60));
      await tester.pumpAndSettle();
      expect((first() - before).dx, lessThan(-80));
      expect((first() - before).dy, greaterThan(30));

      for (var i = 0; i < 12; i++) {
        await tester.dragFrom(middle, const Offset(-180, 0));
        await tester.pumpAndSettle();
      }
      final shown = painter(tester);
      final (:zoom, :offset) = shown.camera.from(shown.fitting);
      final right = shown.route.lines
          .expand((line) => line)
          .map((point) => (point * zoom + offset).dx)
          .reduce(max);
      expect(right, closeTo(40, 1));
      expect(tiles.asked.length, greaterThan(loaded));

      final scale = painter(tester).camera.scale;
      final one = await tester.startGesture(middle - const Offset(20, 0));
      final two = await tester.startGesture(middle + const Offset(20, 0));
      for (var i = 0; i < 4; i++) {
        await one.moveBy(const Offset(-20, 0));
        await two.moveBy(const Offset(20, 0));
      }
      await one.up();
      await two.up();
      await tester.pumpAndSettle();
      expect(painter(tester).camera.scale, greaterThan(1.5 * scale));
      expectNoError(tester);
    },
  );

  testWidgets('fits a narrow iPhone with very large text', (tester) async {
    for (final scale in [1.94, 3.1]) {
      await toMap(
        tester,
        loads: false,
        language: 'de',
        size: const Size(320, 568),
        textScale: scale,
      );
      expect(tester.takeException(), isNull, reason: '$scale');
      expect(tester.getSize(find.byType(MapView)).height, greaterThan(200));
    }
  });

  testWidgets('"Open map" is a button, and so is the preview', (tester) async {
    final semantics = tester.ensureSemantics();
    await MapStore(testStore).saveLoads(false);
    await start(tester);
    await toActivity(tester);
    await tester.ensureVisible(find.text('Open map'));
    expect(
      tester.getSemantics(find.text('Open map')),
      isSemantics(label: 'Open map', isButton: true, hasTapAction: true),
    );
    await tester.tapAt(
      tester.getTopLeft(find.byType(MapPreview).last) + const Offset(20, 20),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MapScreen), findsOneWidget);
    semantics.dispose();
  });

  group('a preview', () {
    final picture = find.descendant(
      of: find.byType(MapPreview),
      matching: find.byType(Image),
    );

    /// How many the running app has drawn.
    int drawn(WidgetTester tester) => tester
        .widget<MapPreview>(find.byType(MapPreview).first)
        .map
        .previewsDrawn;

    testWidgets('of day and activity is drawn once, not with the next start', (
      tester,
    ) async {
      await MapStore(testStore).saveLoads(true);
      await start(tester);
      await tapText(tester, 'Day');
      // Until it is there, the shape of the route.
      expect(find.byType(RouteMap), findsOneWidget);
      await drawMaps(tester);
      expect(picture, findsOneWidget);
      // The one of the day has neither text nor button.
      expect(note, findsNothing);
      expect(find.textContaining('OpenStreetMap'), findsNothing);
      expect(drawn(tester), 1);
      await tapText(tester, 'Running');
      await drawMaps(tester);
      expect(picture, findsOneWidget);
      expect(drawn(tester), 2);
      expect(find.textContaining('OpenStreetMap'), findsNothing);
      // The one of the activity has the button, left of the other one, which does not open the map.
      // It is in the lower left corner of the map, the other one in the lower right.
      expect(note, findsOneWidget);
      await tester.ensureVisible(note);
      await tester.pumpAndSettle();
      expect(
        tester.getRect(note).right,
        lessThan(tester.getRect(find.text('Open map')).left),
      );
      await tester.tap(note);
      await tester.pumpAndSettle();
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(find.byType(MapScreen), findsNothing);

      tiles.asked.clear();
      await start(tester);
      await toActivity(tester);
      await drawMaps(tester);
      expect(picture, findsOneWidget);
      expect(drawn(tester), 0);
      expect(tiles.asked, isEmpty);
    });

    testWidgets('of an activity without a map has no button of credits', (
      tester,
    ) async {
      await MapStore(testStore).saveLoads(false);
      await start(tester);
      await toActivity(tester);
      await drawMaps(tester);
      expect(find.text('Open map'), findsOneWidget);
      expect(note, findsNothing);
    });

    testWidgets('gets its map as soon as it is allowed', (tester) async {
      await toMap(tester, loads: null);
      await drawMaps(tester);
      expect(tiles.asked, isEmpty);
      await tapText(tester, 'Load the map');
      await drawMaps(tester);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(picture, findsOneWidget);
    });

    testWidgets('gets its map when the app comes back online', (tester) async {
      tiles.error = const TileUnavailable('offline');
      await MapStore(testStore).saveLoads(true);
      await start(tester);
      await tapText(tester, 'Day');
      await drawMaps(tester);
      expect(picture, findsNothing);
      expect(note, findsNothing);
      expectNoError(tester);
      tiles.error = null;
      const away = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      for (final state in [
        ...away,
        ...away.reversed.skip(1),
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      await drawMaps(tester);
      expect(picture, findsOneWidget);
    });

    testWidgets('changes with light and dark', (tester) async {
      await MapStore(testStore).saveLoads(true);
      await start(tester);
      await tapText(tester, 'Day');
      await drawMaps(tester);
      Uint8List shown() =>
          (tester.widget<Image>(picture).image as MemoryImage).bytes;
      final light = shown();
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      // Not the light one while the dark one is drawn.
      expect(picture, findsNothing);
      await drawMaps(tester);
      expect(picture, findsOneWidget);
      final dark = shown();
      expect(dark, isNot(light));
      expect(drawn(tester), 2);
      // In the colours it has without a change, not in those on the way there.
      await (await testStore.database).delete('map_previews');
      await start(tester);
      await tapText(tester, 'Day');
      await drawMaps(tester);
      expect(drawn(tester), 1);
      expect(shown(), dark);
    });

    testWidgets('that is ready late does not replace the newer one', (
      tester,
    ) async {
      await MapStore(testStore).saveLoads(true);
      void turn(Brightness brightness) =>
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
      turn(Brightness.dark);
      await start(tester);
      await tapText(tester, 'Day');
      await drawMaps(tester);
      await (await testStore.database).delete('map_tiles');
      Uint8List shown() =>
          (tester.widget<Image>(picture).image as MemoryImage).bytes;
      final dark = shown();

      // The light one waits for its tiles, the dark one is stored.
      turn(Brightness.light);
      final gate = tiles.gate = Completer<void>();
      await start(tester);
      await tapText(tester, 'Day');
      expect(picture, findsNothing);
      turn(Brightness.dark);
      await drawMaps(tester);
      expect(shown(), dark);
      gate.complete();
      await drawMaps(tester);
      expect(drawn(tester), 1);
      expect(shown(), dark);
    });

    for (final brightness in Brightness.values) {
      testWidgets('has its source bottom left, ${brightness.name}', (
        tester,
      ) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await MapStore(testStore).saveLoads(true);
        await start(tester);
        await toActivity(tester);
        await tester.ensureVisible(find.text('Open map'));
        await drawMaps(tester);
        final map = tester.getRect(find.byType(MapPreview));
        final source = tester.getRect(note);
        final openMap = tester.getRect(
          find.ancestor(
            of: find.text('Open map'),
            matching: find.byType(InkWell),
          ),
        );
        expect(source.left, closeTo(map.left + 10, 0.1));
        expect(openMap.right, closeTo(map.right - 10, 0.1));
        expect(source.bottom, closeTo(map.bottom - 10, 3));
        expect(source.overlaps(openMap), isFalse);
      });
    }

    testWidgets('leaves its source beside the button', (tester) async {
      await MapStore(testStore).saveLoads(true);
      await start(tester, size: const Size(320, 700));
      await toActivity(tester);
      await tester.ensureVisible(find.text('Open map'));
      await drawMaps(tester);
      final source = tester.getRect(note);
      expect(source.left, greaterThan(16));
      expect(
        source.right,
        lessThan(tester.getRect(find.text('Open map')).left),
      );
      expect(source.height, greaterThan(8));
    });
  });

  test('the choice survives a first read from the start', () async {
    final store = HealthStore(() => testStore.database);
    await MapStore(store).saveLoads(false);
    await store.startAnew();
    expect(await MapStore(store).loads(), isFalse);
  });
}
