import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../health/health_store.dart';
import '../health/model.dart';
import 'map_camera.dart';

/// Keeps the map in the database of the [HealthStore]: its tiles, the pictures of routes on it, and
/// whether tiles may be loaded.
class MapStore {
  MapStore(this._health, {this.mostBytes = 100 * 1000 * 1000});

  final HealthStore _health;

  /// What the tiles may take up; those that were not used for longest go first.
  final int mostBytes;

  static const _loads = 'loads_map';

  /// Null until the user was asked.
  Future<bool?> loads() async =>
      switch ((await HealthStore.stateOf(await _health.database))[_loads]) {
        null => null,
        final value => value == 1,
      };

  Future<void> saveLoads(bool loads) async =>
      HealthStore.setState(await _health.database, _loads, loads ? 1 : 0);

  static const _isTile = 'zoom = ? AND x = ? AND y = ?';
  static List<Object> _args(TileId id) => [id.zoom, id.x, id.y];

  int get _now => _health.now().millisecondsSinceEpoch;

  /// Null if it is not stored.
  Future<Uint8List?> tile(TileId id) async {
    final database = await _health.database;
    final found = (await database.query(
      'map_tiles',
      columns: const ['data'],
      where: _isTile,
      whereArgs: _args(id),
    )).firstOrNull;
    if (found == null) return null;
    await database.update(
      'map_tiles',
      {'used_ms': _now},
      where: _isTile,
      whereArgs: _args(id),
    );
    return found['data']! as Uint8List;
  }

  Future<void> saveTile(TileId id, Uint8List data) async =>
      (await _health.database).transaction((transaction) async {
        await transaction.insert('map_tiles', {
          'zoom': id.zoom,
          'x': id.x,
          'y': id.y,
          'used_ms': _now,
          'size': data.length,
          'data': data,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        final all =
            Sqflite.firstIntValue(
              await transaction.rawQuery('SELECT SUM(size) FROM map_tiles'),
            ) ??
            0;
        var tooMany = all - mostBytes;
        if (tooMany <= 0) return;
        for (final old in await transaction.query(
          'map_tiles',
          columns: const ['zoom', 'x', 'y', 'size'],
          orderBy: 'used_ms',
        )) {
          if (tooMany <= 0) break;
          await transaction.delete(
            'map_tiles',
            where: _isTile,
            whereArgs: [old['zoom'], old['x'], old['y']],
          );
          tooMany -= old['size']! as int;
        }
      });

  /// The picture of the route of an activity in this [look]; null if there is none.
  Future<Uint8List?> preview(String activity, String look) async =>
      (await (await _health.database).query(
            'map_previews',
            columns: const ['png'],
            where: '${HealthStore.isId} AND look = ?',
            whereArgs: [...HealthStore.idArgs(activity), look],
          )).firstOrNull?['png']
          as Uint8List?;

  /// Stores a picture of [route], unless the activity has another one meanwhile or is gone.
  Future<void> savePreview(
    String activity,
    String look,
    Uint8List png, {
    required List<RoutePoint> route,
  }) async => (await _health.database).transaction((transaction) async {
    final isSame = await transaction.query(
      'activities',
      columns: const ['id'],
      where: '${HealthStore.isId} AND route = ?',
      whereArgs: [
        ...HealthStore.idArgs(activity),
        HealthStore.routeJson(route),
      ],
    );
    if (isSame.isEmpty) return;
    final Origin(:source, :id) = Origin.of(activity);
    await transaction.insert('map_previews', {
      'source': source,
      'id': id,
      'look': look,
      'png': png,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  });
}
