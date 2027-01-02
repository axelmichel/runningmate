import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'map_camera.dart';
import 'map_tile.dart';

/// Where the map comes from: OpenStreetMap as vector tiles in the layers of OpenMapTiles, from
/// OpenFreeMap. It answers with a TileJSON that says where the tiles of the current week are.
const mapTilesAddress = 'https://tiles.openfreemap.org/planet';

/// Why there is no tile now; nobody is told, the map does without.
class TileUnavailable implements Exception {
  const TileUnavailable(this.reason);

  final Object reason;

  @override
  String toString() => 'TileUnavailable: $reason';
}

/// Loads tiles from the internet. `test/fake_tiles.dart` makes them up.
abstract interface class TileSource {
  /// The bytes of a vector tile, empty where there is nothing on the map. Asks nobody once
  /// [mayLoad] says no. Throws [TileUnavailable].
  Future<Uint8List> load(TileId id, {required bool Function() mayLoad});
}

/// The tiles at an address with a TileJSON.
class HttpTileSource implements TileSource {
  HttpTileSource([
    this._address = mapTilesAddress,
    this._answering = const Duration(seconds: 20),
  ]);

  final String _address;

  /// How long to wait for an answer, and for each further part of it.
  final Duration _answering;

  /// Far more than any tile has.
  static const _mostBytes = 8 * 1024 * 1024;

  late final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..maxConnectionsPerHost = 6
    // Tiles are stored as they come, packed.
    ..autoUncompress = false;

  /// Where the tiles are, with `{z}`, `{x}` and `{y}`; asked for again after a failure.
  Future<String>? _template;

  @override
  Future<Uint8List> load(TileId id, {required bool Function() mayLoad}) async {
    if (!mayLoad()) throw const TileUnavailable('switched off');
    final asked = _template ??= _findTiles(mayLoad);
    try {
      final template = await asked;
      return await _get(
        template
            .replaceAll('{z}', '${id.zoom}')
            .replaceAll('{x}', '${id.x}')
            .replaceAll('{y}', '${id.y}'),
        mayLoad,
      );
    } on TileUnavailable {
      // The tiles move with every update of the map.
      if (_template == asked) _template = null;
      rethrow;
    }
  }

  Future<String> _findTiles(bool Function() mayLoad) async {
    try {
      final data = await _get(_address, mayLoad);
      final json = jsonDecode(utf8.decode(unpacked(data)));
      if (json case {'tiles': [final String template, ...]}
          when Uri.parse(template).scheme == Uri.parse(_address).scheme) {
        return template;
      }
      throw const TileUnavailable('no address of tiles');
    } on FormatException catch (error) {
      throw TileUnavailable(error);
    }
  }

  /// Every way out of here gives its connection back; there are only a few.
  Future<Uint8List> _get(String address, bool Function() mayLoad) async {
    try {
      // Waits until a connection is free.
      final request = await _client.getUrl(Uri.parse(address));
      // It can have been switched off meanwhile.
      if (!mayLoad()) {
        request.abort();
        throw const TileUnavailable('switched off');
      }
      request.headers
        ..set(HttpHeaders.acceptEncodingHeader, 'gzip')
        ..set(HttpHeaders.userAgentHeader, 'RunningMate');
      final response = await request.close().timeout(
        _answering,
        onTimeout: () {
          request.abort();
          throw const TileUnavailable('no answer');
        },
      );
      if (response.statusCode == HttpStatus.noContent) return Uint8List(0);
      if (response.statusCode != HttpStatus.ok) {
        // Its page is of no use, but would keep the connection busy.
        unawaited(response.listen(null).cancel());
        throw TileUnavailable(response.statusCode);
      }
      final bytes = BytesBuilder(copy: false);
      // Leaving the loop closes the connection.
      await for (final part in response.timeout(_answering)) {
        bytes.add(part);
        if (bytes.length > _mostBytes) throw const TileUnavailable('too big');
      }
      return bytes.takeBytes();
    } on IOException catch (error) {
      throw TileUnavailable(error);
    } on TimeoutException catch (error) {
      throw TileUnavailable(error);
    }
  }
}
