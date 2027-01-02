import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/map/map_tile.dart';

import 'fake_tiles.dart';

void main() {
  const square = [(0, 0), (100, 0), (100, 100), (0, 100)];
  const line = [(0, 0), (100, -50)];

  Set<MapShape> shapesOf(Map<String, List<Feature>> layers) =>
      MapTile.decode(encodeTile(layers)).shapes.keys.toSet();

  group('a vector tile', () {
    test('gives lines and rings in the same units whatever its extent', () {
      final tile = MapTile.decode(
        encodeTile({
          'transportation': [
            (
              lineType,
              {'class': 'minor'},
              [
                [(10, 20), (30, 5), (-8, 600)],
                [(1, 1), (2, 2)],
              ],
            ),
          ],
          'water': [
            (areaType, {}, [square]),
          ],
        }, extent: 512),
      );
      expect(tile.shapes[MapShape.smallRoad], [
        [80, 160, 240, 40, -64, 4800],
        [8, 8, 16, 16],
      ]);
      expect(tile.shapes[MapShape.water], [
        [0, 0, 800, 0, 800, 800, 0, 800],
      ]);
    });

    test('has nothing but green, water and roads', () {
      for (final (layer, type, name, shape) in [
        ('landcover', areaType, 'wood', MapShape.green),
        ('landcover', areaType, 'grass', MapShape.green),
        ('landcover', areaType, 'farmland', null),
        ('landcover', areaType, 'ice', null),
        ('landuse', areaType, 'cemetery', MapShape.green),
        ('landuse', areaType, 'residential', null),
        ('park', areaType, 'nature_reserve', null),
        ('building', areaType, '', null),
        ('water', areaType, 'lake', MapShape.water),
        ('waterway', lineType, 'river', MapShape.river),
        ('waterway', lineType, 'stream', MapShape.stream),
        ('waterway', lineType, 'ditch', MapShape.stream),
        ('transportation', lineType, 'motorway', MapShape.mainRoad),
        ('transportation', lineType, 'primary', MapShape.mainRoad),
        ('transportation', lineType, 'secondary', MapShape.road),
        ('transportation', lineType, 'tertiary', MapShape.road),
        ('transportation', lineType, 'minor', MapShape.smallRoad),
        ('transportation', lineType, 'service', MapShape.smallRoad),
        ('transportation', lineType, 'track', MapShape.path),
        ('transportation', lineType, 'path', MapShape.path),
        ('transportation', lineType, 'rail', null),
        ('transportation', lineType, 'ferry', null),
        ('transportation', areaType, 'path', null),
        ('place', 1, 'city', null),
      ]) {
        expect(
          shapesOf({
            layer: [
              (type, {'class': name}, [type == areaType ? square : line]),
            ],
          }),
          {?shape},
          reason: '$layer $name',
        );
      }
    });

    test('leaves out what is below the ground', () {
      for (final (layer, name) in [
        ('transportation', 'primary'),
        ('waterway', 'stream'),
      ]) {
        expect(
          shapesOf({
            layer: [
              (lineType, {'class': name, 'brunnel': 'tunnel'}, [line]),
            ],
          }),
          isEmpty,
        );
        expect(
          shapesOf({
            layer: [
              (lineType, {'class': name, 'brunnel': 'bridge'}, [line]),
            ],
          }),
          hasLength(1),
        );
      }
    });

    test('can be packed, and empty', () {
      final bytes = encodeTile({
        'water': [
          (areaType, {}, [square]),
        ],
      });
      final packed = Uint8List.fromList(gzip.encode(bytes));
      expect(MapTile.decode(packed).shapes.keys, [MapShape.water]);
      expect(MapTile.decode(Uint8List(0)).shapes, isEmpty);
    });

    test('that is none is a FormatException', () {
      final whole = encodeTile({
        'water': [
          (areaType, {'class': 'lake'}, [square]),
        ],
      });
      for (final bytes in [
        utf8.encode('<html>Sign in to the Wi-Fi</html>'),
        whole.sublist(0, whole.length - 9),
        [0x1f, 0x8b, 1, 2, 3],
        [0x1a, 0xff, 0xff, 0xff],
      ]) {
        expect(
          () => MapTile.decode(Uint8List.fromList(bytes)),
          throwsFormatException,
          reason: '$bytes',
        );
      }
    });
  });
}
