import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/map/map_camera.dart';
import 'package:runningmate_companion/map/tile_source.dart';

/// The tiles of an app that never asks for any.
TileSource get noTiles => FakeTiles()..error = const TileUnavailable('offline');

/// A made-up map: blocks between roads, some of them green, and a river from north to south.
class FakeTiles implements TileSource {
  /// What was loaded, in this order.
  final asked = <TileId>[];

  /// Thrown instead of an answer.
  Exception? error;

  /// While set, loading waits for it.
  Completer<void>? gate;

  /// What is answered; the made-up map without it.
  Uint8List Function(TileId id)? answer;

  @override
  Future<Uint8List> load(TileId id, {required bool Function() mayLoad}) async {
    if (!mayLoad()) throw const TileUnavailable('switched off');
    asked.add(id);
    await gate?.future;
    if (error case final error?) throw error;
    return (answer ?? madeUpTile)(id);
  }
}

/// A feature of a layer: the number of its type, its tags and its lines in the units of the tile.
typedef Feature = (int type, Map<String, String> tags, List<List<(int, int)>>);

const lineType = 2;
const areaType = 3;

List<int> _varint(int value) {
  final bytes = <int>[];
  var left = value;
  while (left > 0x7f) {
    bytes.add(left & 0x7f | 0x80);
    left >>= 7;
  }
  return bytes..add(left);
}

List<int> _field(int number, List<int> bytes) => [
  ..._varint(number << 3 | 2),
  ..._varint(bytes.length),
  ...bytes,
];

List<int> _number(int number, int value) => [
  ..._varint(number << 3),
  ..._varint(value),
];

/// Writes a Mapbox Vector Tile.
Uint8List encodeTile(Map<String, List<Feature>> layers, {int extent = 4096}) {
  final tile = <int>[];
  for (final MapEntry(key: name, value: features) in layers.entries) {
    final keys = <String>[];
    final values = <String>[];
    int indexIn(List<String> list, String text) {
      if (!list.contains(text)) list.add(text);
      return list.indexOf(text);
    }

    final written = <int>[];
    for (final (type, tags, lines) in features) {
      var (x, y) = (0, 0);
      final geometry = <int>[];
      void point((int, int) to) {
        for (final by in [to.$1 - x, to.$2 - y]) {
          geometry.addAll(_varint(by >= 0 ? by * 2 : -by * 2 - 1));
        }
        (x, y) = to;
      }

      for (final line in lines) {
        geometry.addAll(_varint(1 << 3 | 1));
        point(line.first);
        geometry.addAll(_varint((line.length - 1) << 3 | 2));
        line.skip(1).forEach(point);
        if (type == areaType) geometry.addAll(_varint(1 << 3 | 7));
      }
      written.addAll(
        _field(2, [
          ..._field(2, [
            for (final MapEntry(:key, :value) in tags.entries) ...[
              ..._varint(indexIn(keys, key)),
              ..._varint(indexIn(values, value)),
            ],
          ]),
          ..._number(3, type),
          ..._field(4, geometry),
        ]),
      );
    }
    tile.addAll(
      _field(3, [
        ..._field(1, utf8.encode(name)),
        ...written,
        for (final key in keys) ..._field(3, utf8.encode(key)),
        for (final value in values) ..._field(4, _field(1, utf8.encode(value))),
        ..._number(5, extent),
        ..._number(15, 2),
      ]),
    );
  }
  return Uint8List.fromList(tile);
}

/// How wide a block is, in the units of a tile of the finest zoom.
const _block = 1100.0;

Uint8List madeUpTile(TileId id) {
  // In the units of the finest zoom, from the middle of the world.
  final size = 4096.0 * (1 << (finestTiles - id.zoom));
  final middle = 4096.0 * (1 << (finestTiles - 1));
  final (left, top) = (id.x * size - middle, id.y * size - middle);
  (int, int) inTile(double x, double y) =>
      (((x - left) / size * 4096).round(), ((y - top) / size * 4096).round());
  double noise(int a, int b, int seed) =>
      sin(a * 127.1 + b * 311.7 + seed * 74.7) * 43758.5453 % 1 - 0.5;
  (double, double) corner(int column, int row) => (
    (column + (row.isEven ? 0.25 : -0.25) + noise(column, row, 1) * 0.5) *
        _block,
    (row + noise(column, row, 2) * 0.5) * _block,
  );
  final firstColumn = (left / _block).floor() - 2;
  final firstRow = (top / _block).floor() - 2;
  final count = (size / _block).ceil() + 4;
  final roads = <Feature>[];
  final green = <Feature>[];
  for (var row = firstRow; row < firstRow + count; row++) {
    for (var column = firstColumn; column < firstColumn + count; column++) {
      final [a, b, c, d] = [
        for (final (x, y) in [
          corner(column, row),
          corner(column + 1, row),
          corner(column + 1, row + 1),
          corner(column, row + 1),
        ])
          inTile(x, y),
      ];
      final isMain = row % 6 == 0;
      roads
        ..add((
          lineType,
          {'class': isMain ? 'primary' : 'minor'},
          [
            [a, b],
          ],
        ))
        ..add((
          lineType,
          {'class': column % 5 == 0 ? 'path' : 'minor'},
          [
            [a, d],
          ],
        ));
      if (noise(column ~/ 2, row ~/ 2, 3) > 0.3) {
        green.add((
          areaType,
          {'class': 'grass'},
          [
            [a, b, c, d],
          ],
        ));
      }
    }
  }
  double river(double y) => 2350 + 250 * sin(y / 900);
  final steps = [for (var i = -1; i <= 17; i++) top + size * i / 16];
  return encodeTile({
    'landcover': green,
    'water': [
      (
        areaType,
        {'class': 'river'},
        [
          [
            for (final y in steps) inTile(river(y) - 350, y),
            for (final y in steps.reversed) inTile(river(y) + 350, y),
          ],
        ],
      ),
    ],
    'transportation': roads,
  });
}

/// Waits for the pictures of the previews, which the engine draws outside of the time of the test.
Future<void> drawMaps(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}
