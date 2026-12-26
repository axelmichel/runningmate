import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/map/map_controller.dart';
import 'package:runningmate_companion/map/map_store.dart';
import 'package:runningmate_companion/map/tile_source.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';

void main() {
  const tile = (zoom: 14, x: 8192, y: 8191);
  const other = (zoom: 14, x: 8193, y: 8191);
  late DateTime now;
  late HealthStore store;
  late FakeTiles tiles;
  late MapController map;

  /// Starts the app again; what is stored stays.
  Future<void> start() async {
    map = MapController(healthStore: store, source: tiles, background: inTest);
    await map.open();
  }

  setUp(() async {
    now = DateTime(2030, 5, 20, 15);
    store = memoryStore(now: () => now);
    tiles = FakeTiles();
    await start();
  });

  group('tiles', () {
    test('are not loaded before the user was asked, nor after a no', () async {
      expect(map.loads, isNull);
      expect(await map.find(tile), isNull);
      await map.setLoads(false);
      expect(await map.find(tile), isNull);
      expect(tiles.asked, isEmpty);
      await start();
      expect(map.loads, isFalse);
    });

    test('are loaded once and stored, also for the next start', () async {
      await map.setLoads(true);
      final both = await Future.wait([map.find(tile), map.find(tile)]);
      expect(both, everyElement(isNotNull));
      expect((await map.find(tile))!.coarser, 0);
      expect(tiles.asked, [tile]);
      await start();
      expect(map.loads, isTrue);
      expect(await map.find(tile), isNotNull);
      expect(tiles.asked, [tile]);
    });

    test('that are stored are there offline and switched off', () async {
      await map.setLoads(true);
      await map.find(tile);
      tiles.error = const TileUnavailable('offline');
      await start();
      expect(await map.find(tile), isNotNull);
      expect(await map.find(other), isNull);
      await map.setLoads(false);
      await start();
      tiles
        ..error = null
        ..asked.clear();
      expect(await map.find(tile), isNotNull);
      expect(await map.find(other), isNull);
      expect(tiles.asked, isEmpty);
    });

    test('are tried again after a failure', () async {
      await map.setLoads(true);
      tiles.error = const TileUnavailable('offline');
      expect(await map.find(tile), isNull);
      tiles
        ..error = null
        // As from a Wi-Fi with a page to sign in.
        ..answer = ((_) => Uint8List.fromList([60, 104, 116, 109, 108]));
      expect(await map.find(tile), isNull);
      expect(await MapStore(store).tile(tile), isNull);
      tiles.answer = null;
      expect(await map.find(tile), isNotNull);
    });

    test('that are broken in the store are loaded again', () async {
      await MapStore(store).saveTile(tile, Uint8List.fromList([60]));
      expect(await map.find(tile), isNull);
      await map.setLoads(true);
      expect(await map.find(tile), isNotNull);
      expect(tiles.asked, [tile]);
    });

    test('are shown from a coarser one that is stored', () async {
      await map.setLoads(true);
      await map.find((zoom: 12, x: 2048, y: 2047));
      tiles.error = const TileUnavailable('offline');
      for (final start in [() async {}, start]) {
        await start();
        expect((await map.find(tile))!.coarser, 2);
      }
      // Too far away.
      expect(await map.find((zoom: 14, x: 0, y: 0)), isNull);
    });

    test('take up no more than their share, the oldest go first', () async {
      final few = MapStore(store, mostBytes: 25);
      Future<void> later(Future<void> Function() work) {
        now = now.add(const Duration(minutes: 1));
        return work();
      }

      const third = (zoom: 14, x: 1, y: 1);
      await later(() => few.saveTile(tile, Uint8List(10)));
      await later(() => few.saveTile(other, Uint8List(10)));
      // Used again, so it is no longer the oldest.
      await later(() => few.tile(tile));
      await later(() => few.saveTile(third, Uint8List(10)));
      expect(await few.tile(other), isNull);
      expect(await few.tile(tile), isNotNull);
      expect(await few.tile(third), isNotNull);
    });

    test('that cannot be stored are shown all the same', () async {
      await map.setLoads(true);
      final database = await store.database;
      await database.execute('DROP TABLE map_tiles');
      expect(await map.find(tile), isNotNull);
      // Also in place of a finer one.
      await map.find((zoom: 13, x: 4097, y: 4095));
      tiles.error = const TileUnavailable('offline');
      expect((await map.find((zoom: 14, x: 8195, y: 8191)))!.coarser, 1);
    });
  });

  test('a choice that cannot be stored is taken back', () async {
    final database = await store.database;
    await database.execute('ALTER TABLE state RENAME TO gone');
    final seen = <bool?>[];
    map.addListener(() => seen.add(map.loads));
    await expectLater(map.setLoads(true), throwsException);
    expect(seen, [true, null]);
  });

  group('a preview', () {
    final morning = DateTime(2030, 5, 20, 8);
    const hour = Duration(hours: 1);
    late FakeHealth health;
    late FakeMac mac;
    late MacController controller;

    PreviewLook look({bool isDark = false, double height = 140}) => PreviewLook(
      size: Size(358, height),
      pixelRatio: 2,
      coveredBelow: 0,
      isDark: isDark,
    );

    Future<Uint8List?> draw([PreviewLook? wanted]) async =>
        map.preview('a', (await store.route('a'))!, wanted ?? look());

    /// What the next start has of it, without drawing.
    Future<Uint8List?> stored(String id) =>
        MapStore(store).preview(id, look().key);

    Future<void> sync() async {
      now = now.add(const Duration(minutes: 1));
      await controller.readAndSync();
    }

    setUp(() async {
      health = FakeHealth()
        ..allWorkouts = [
          workout('a', morning, distanceMeters: 10000),
          workout('b', morning.subtract(const Duration(days: 1))),
        ]
        ..allRoutes = [route(morning, hour)];
      mac = FakeMac(now: () => now)..pair();
      final shown = HealthController(health, store, now: () => now);
      controller = MacController(
        health: shown,
        profile: profileOf(shown, health, store),
        source: health,
        healthStore: store,
        access: mac.access,
        background: inTest,
      );
      await sync();
      expect(await store.route('a'), isNotNull);
    });

    test('of a segment is not stored', () async {
      await map.setLoads(true);
      final route = (await store.route('a'))!;
      expect(await map.preview(null, route, look()), isNotNull);
      final database = await store.database;
      expect(await database.query('map_previews'), isEmpty);
      expect(await map.preview(null, route, look()), isNotNull);
      expect(map.previewsDrawn, 2);
    });

    test('is drawn once for each look, also after a start', () async {
      await map.setLoads(true);
      final first = await draw();
      expect(await draw(), first);
      expect(map.previewsDrawn, 1);
      final dark = await draw(look(isDark: true));
      expect(dark, isNot(first));
      await draw(look(height: 176));
      expect(map.previewsDrawn, 3);
      tiles.asked.clear();
      await start();
      expect(await draw(), first);
      expect(await draw(look(isDark: true)), dark);
      expect(map.previewsDrawn, 0);
      expect(tiles.asked, isEmpty);
    });

    test('stays when the map is switched off', () async {
      await map.setLoads(true);
      final picture = await draw();
      await map.setLoads(false);
      await start();
      expect(await draw(), picture);
      // Another look of it is drawn from the stored tiles.
      expect(await draw(look(isDark: true)), isNotNull);
    });

    test('is not there without any tile', () async {
      expect(await draw(), isNull);
      await map.setLoads(true);
      tiles.error = const TileUnavailable('offline');
      expect(await draw(), isNull);
      expect(await stored('a'), isNull);
    });

    test('with only some of its tiles is not kept', () async {
      await map.setLoads(true);
      final some = <int>{};
      tiles.answer = (id) {
        some.add(id.x);
        if (some.length > 1 && id.x != some.first) {
          throw const TileUnavailable('offline');
        }
        return madeUpTile(id);
      };
      expect(await draw(), isNotNull);
      expect(await stored('a'), isNull);
      tiles.answer = null;
      expect(await draw(), isNotNull);
      expect(await stored('a'), isNotNull);
      expect(map.previewsDrawn, 2);
    });

    test('goes when the activity is deleted in Apple Health', () async {
      await map.setLoads(true);
      await draw();
      health.allWorkouts.removeWhere((workout) => workout.id == 'a');
      await sync();
      expect(await store.route('a'), isNull);
      expect(await stored('a'), isNull);
    });

    test('goes when the activity is deleted on the Mac', () async {
      await map.setLoads(true);
      await draw();
      mac.remove('a');
      await sync();
      expect(await store.route('a'), isNull);
      expect(await stored('a'), isNull);
    });

    test(
      'goes when the route is corrected on the Mac, not with another change',
      () async {
        await map.setLoads(true);
        final before = await draw();
        final there = mac.find('a')!;
        now = now.add(const Duration(hours: 3));
        there
          ..sport = 'Walking'
          ..tcx = there.tcx.replaceFirst('Sport="Running"', 'Sport="Other"')
          ..changed = mac.seconds;
        await sync();
        expect(await stored('a'), before);
        now = now.add(const Duration(hours: 3));
        there
          ..tcx = there.tcx.replaceAll(
            '<LatitudeDegrees>0',
            '<LatitudeDegrees>1',
          )
          ..changed = mac.seconds;
        await sync();
        expect(
          (await store.route('a'))!.first.latitude,
          greaterThanOrEqualTo(1),
        );
        expect(await stored('a'), isNull);
        expect(await draw(), isNot(before));
        expect(await stored('a'), isNotNull);
      },
    );

    test('of a route that changes while it is drawn is not kept', () async {
      await map.setLoads(true);
      final gate = tiles.gate = Completer<void>();
      final drawing = draw();
      await store.saveRoute('a', route(morning, hour, latitude: 1).points);
      gate.complete();
      await drawing;
      expect(await stored('a'), isNull);
    });

    test('of an activity that is gone meanwhile is not kept', () async {
      await map.setLoads(true);
      final gate = tiles.gate = Completer<void>();
      final drawing = draw();
      await Future<void>.delayed(Duration.zero);
      health.allWorkouts.removeWhere((workout) => workout.id == 'a');
      await sync();
      gate.complete();
      expect(await drawing, isNotNull);
      expect(await stored('a'), isNull);
    });
  });
}
