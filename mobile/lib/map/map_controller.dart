import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../health/health_store.dart';
import '../health/model.dart';
import '../health/values.dart';
import '../mac/mac_sync.dart' show Background;
import '../theme/colors.dart';
import 'map_camera.dart';
import 'map_painting.dart';
import 'map_store.dart';
import 'map_tile.dart';
import 'tile_source.dart';

/// How a preview looks. It is stored for each look on its own.
class PreviewLook {
  const PreviewLook({
    required this.size,
    required this.pixelRatio,
    required this.coveredBelow,
    required this.isDark,
  });

  final Size size;
  final double pixelRatio;

  /// How much of the height something else covers at the bottom.
  final double coveredBelow;
  final bool isDark;

  /// Not those of the theme, which are mixed while it changes between light and dark.
  AppColors get colors => isDark ? AppColors.dark : AppColors.light;

  /// Under which it is stored.
  String get key =>
      '${size.width.round()}x${size.height.round()}@$pixelRatio-${coveredBelow.round()}-'
      '${isDark ? 'dark' : 'light'}';

  @override
  bool operator ==(Object other) => other is PreviewLook && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// Knows the tiles of the map: those stored, and the others from the internet if the user allowed
/// it. What cannot be had is just missing; nothing here fails because of it.
class MapController extends ChangeNotifier {
  MapController({
    required HealthStore healthStore,
    required this._source,
    required this._background,
  }) : _store = MapStore(healthStore);

  final MapStore _store;
  final TileSource _source;

  /// Where tiles are unpacked.
  final Background _background;

  /// Whether tiles may be loaded from the internet; null until the user was asked.
  bool? get loads => _loads;
  bool? _loads;

  Future<void>? _opening;

  /// Reads what the user chose; asked again the next time if that fails.
  Future<void> open() => _opening ??= () async {
    try {
      _loads = await _store.loads();
      notifyListeners();
    } on Exception {
      _opening = null;
      rethrow;
    }
  }();

  /// Allows or forbids to load tiles. Applies at once; taken back if it could not be stored.
  Future<void> setLoads(bool loads) async {
    await open();
    final before = _loads;
    _loads = loads;
    notifyListeners();
    try {
      await _store.saveLoads(loads);
    } on Exception {
      _loads = before;
      notifyListeners();
      rethrow;
    }
  }

  /// The tiles used last, at the end the latest one.
  final _tiles = <TileId, DrawnTile>{};
  static const _mostTiles = 64;

  /// Those being looked for, so that no tile is loaded twice at once.
  final _asked = <TileId, Future<DrawnTile?>>{};

  Future<DrawnTile?> _tile(TileId id) {
    if (_tiles.remove(id) case final known?) {
      _tiles[id] = known;
      return Future.value(known);
    }
    return _asked[id] ??= () async {
      try {
        final found = await _stored(id) ?? await _loaded(id);
        if (found != null) {
          _tiles[id] = found;
          if (_tiles.length > _mostTiles) _tiles.remove(_tiles.keys.first);
        }
        return found;
      } finally {
        unawaited(_asked.remove(id));
      }
    }();
  }

  Future<DrawnTile> _drawn(Uint8List data) async =>
      DrawnTile(await _decode(_background, data));

  /// Apart, so that only [data] goes to the other isolate.
  static Future<MapTile> _decode(Background background, Uint8List data) =>
      background(() => MapTile.decode(data));

  Future<DrawnTile?> _stored(TileId id) async {
    try {
      final data = await _store.tile(id);
      return data == null ? null : await _drawn(data);
    } on Exception {
      // Broken, so it is loaded again.
      return null;
    }
  }

  Future<DrawnTile?> _loaded(TileId id) async {
    final Uint8List data;
    final DrawnTile tile;
    try {
      data = await _source.load(id, mayLoad: () => _loads == true);
      tile = await _drawn(data);
    } on Exception {
      return null;
    }
    try {
      await _store.saveTile(id, data);
    } on Exception {
      // Loaded again the next time.
    }
    return tile;
  }

  /// How much coarser a tile may be that is shown for a missing one.
  static const _coarsest = 4;

  /// The tile [id], or one of the area that is stored and [coarser] by so many levels; null if there
  /// is neither.
  Future<({DrawnTile tile, int coarser})?> find(TileId id) async {
    if (await _tile(id) case final tile?) return (tile: tile, coarser: 0);
    for (var levels = 1; levels <= min(_coarsest, id.zoom); levels++) {
      final (id: other, at: _) = coarser(id, Rect.zero, levels);
      if (_tiles[other] ?? await _stored(other) case final tile?) {
        return (tile: tile, coarser: levels);
      }
    }
    return null;
  }

  /// How many previews were drawn, not taken from the store.
  @visibleForTesting
  int previewsDrawn = 0;

  /// A picture of [route] on the map; null without any tile. It is drawn once and stored, unless
  /// tiles were missing: then it is drawn anew the next time. Without an [activity] it is not stored.
  Future<Uint8List?> preview(
    String? activity,
    List<RoutePoint> route,
    PreviewLook look,
  ) async {
    if (activity != null) {
      try {
        if (await _store.preview(activity, look.key) case final stored?) {
          return stored;
        }
      } on Exception {
        // Drawn instead.
      }
    }
    final camera = previewCamera(route, look.size, look.coveredBelow);
    final shown = camera.tilesIn(look.size);
    final found = await Future.wait([for (final tile in shown) find(tile.id)]);
    final tiles = [
      for (final (index, (:id, :at)) in shown.indexed)
        if (found[index] case (:final tile, coarser: final levels))
          (tile: tile, at: coarser(id, at, levels).at, clip: at),
    ];
    if (tiles.isEmpty) return null;
    final colors = look.colors;
    previewsDrawn++;
    final png = await pictureOf(look.size, look.pixelRatio, (canvas) {
      paintMap(canvas, look.size, camera, tiles, colors);
      paintRoute(
        canvas,
        routeLines(routeParts(route), camera),
        line: colors.primary,
        start: colors.card,
        casing: colors.mapRoad,
      );
    });
    if (activity != null && found.every((tile) => tile?.coarser == 0)) {
      try {
        await _store.savePreview(activity, look.key, png, route: route);
      } on Exception {
        // Drawn again the next time.
      }
    }
    return png;
  }
}

/// Where the route of a preview is: also that of its shape without a map.
MapCamera previewCamera(
  Iterable<RoutePoint> route,
  Size size,
  double coveredBelow,
) => MapCamera.fit(
  route,
  size,
  padding: EdgeInsets.fromLTRB(18, 18, 18, 18 + coveredBelow),
);
