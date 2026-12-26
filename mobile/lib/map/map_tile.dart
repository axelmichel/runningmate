import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// What is drawn of the map, from bottom to top: green areas, water and roads, on the ground.
enum MapShape {
  green,
  water,
  river,
  stream,
  path,
  smallRoad,
  road,
  mainRoad;

  /// An area, not a line.
  bool get isArea => this == green || this == water;
}

/// One vector tile, reduced to the [shapes] the style of the app has. No names, houses or symbols.
class MapTile {
  const MapTile(this.shapes);

  /// Reads a Mapbox Vector Tile with the layers of OpenMapTiles, packed with gzip or not. Throws a
  /// [FormatException] if it is none.
  factory MapTile.decode(Uint8List packed) {
    final bytes = unpacked(packed);
    final shapes = <MapShape, List<Float32List>>{};
    final tile = _Fields(bytes);
    while (tile.next()) {
      if (tile.number == 3) _readLayer(tile.bytes, shapes);
    }
    return MapTile(shapes);
  }

  /// Every coordinate of a tile is from 0 to here; lines reach a little beyond it.
  static const side = 4096.0;

  /// Lines and the rings of areas: x and y of each point, one after the other.
  final Map<MapShape, List<Float32List>> shapes;
}

/// [bytes] without gzip, which not every server names in the header.
Uint8List unpacked(Uint8List bytes) {
  if (bytes.length < 2 || bytes[0] != 0x1f || bytes[1] != 0x8b) return bytes;
  return Uint8List.fromList(gzip.decode(bytes));
}

/// The shape of a feature by its layer and tags, null for one that is not drawn.
MapShape? _shapeOf(String layer, Map<String, String> tags, bool isArea) {
  final kind = tags['class'];
  // Below the ground.
  if (tags['brunnel'] == 'tunnel') return null;
  return switch (layer) {
    // Fields are ground: they would colour all of the countryside. Large protected areas have a
    // layer of their own, with whole villages in them.
    'landcover' when isArea && const {'wood', 'grass'}.contains(kind) =>
      MapShape.green,
    'landuse' when isArea && const {'cemetery', 'pitch'}.contains(kind) =>
      MapShape.green,
    'water' when isArea => MapShape.water,
    'waterway' when !isArea =>
      kind == 'river' ? MapShape.river : MapShape.stream,
    'transportation' when !isArea => switch (kind) {
      'motorway' || 'trunk' || 'primary' => MapShape.mainRoad,
      'secondary' || 'tertiary' => MapShape.road,
      'minor' || 'service' || 'busway' || 'raceway' => MapShape.smallRoad,
      'track' || 'path' => MapShape.path,
      // Railways and ferries.
      _ => null,
    },
    _ => null,
  };
}

const _layers = {'landcover', 'landuse', 'water', 'waterway', 'transportation'};

void _readLayer(Uint8List bytes, Map<MapShape, List<Float32List>> shapes) {
  var name = '';
  var extent = 4096;
  final features = <Uint8List>[];
  final keys = <String>[];
  final values = <String?>[];
  final layer = _Fields(bytes);
  while (layer.next()) {
    switch (layer.number) {
      case 1:
        name = layer.text;
      case 2:
        features.add(layer.bytes);
      case 3:
        keys.add(layer.text);
      case 4:
        final value = _Fields(layer.bytes);
        String? text;
        while (value.next()) {
          if (value.number == 1) text = value.text;
        }
        values.add(text);
      case 5:
        extent = layer.value;
    }
  }
  if (!_layers.contains(name)) return;
  if (extent <= 0) throw const FormatException('A layer without extent');
  for (final feature in features) {
    var type = 0;
    var tagged = Uint8List(0);
    var geometry = Uint8List(0);
    final fields = _Fields(feature);
    while (fields.next()) {
      switch (fields.number) {
        case 2:
          tagged = fields.bytes;
        case 3:
          type = fields.value;
        case 4:
          geometry = fields.bytes;
      }
    }
    // 2 is a line, 3 an area.
    if (type != 2 && type != 3) continue;
    final tags = <String, String>{};
    final pairs = _Fields(tagged);
    while (!pairs.atEnd) {
      final (key, value) = (pairs.varint(), pairs.varint());
      if (key >= keys.length || value >= values.length) {
        throw const FormatException('An unknown tag');
      }
      if (values[value] case final text?) tags[keys[key]] = text;
    }
    final shape = _shapeOf(name, tags, type == 3);
    if (shape == null) continue;
    shapes
        .putIfAbsent(shape, () => [])
        .addAll(_lines(geometry, MapTile.side / extent));
  }
}

/// The commands of a geometry: 1 begins a line, 2 goes on with it, 7 closes a ring.
List<Float32List> _lines(Uint8List geometry, double scale) {
  final lines = <Float32List>[];
  var line = <double>[];
  void end() {
    if (line.length > 2) lines.add(Float32List.fromList(line));
    line = [];
  }

  final numbers = _Fields(geometry);
  var (x, y) = (0, 0);
  while (!numbers.atEnd) {
    final command = numbers.varint();
    switch (command & 7) {
      case 7:
        continue;
      case final kind && (1 || 2):
        for (var i = command >> 3; i > 0; i--) {
          if (kind == 1) end();
          x += numbers.signed();
          y += numbers.signed();
          line
            ..add(x * scale)
            ..add(y * scale);
        }
      default:
        throw const FormatException('An unknown command');
    }
  }
  end();
  return lines;
}

/// Reads a message of Protocol Buffers field by field.
class _Fields {
  _Fields(this._bytes);

  final Uint8List _bytes;
  int _at = 0;

  bool get atEnd => _at >= _bytes.length;

  /// Of the current field; [bytes] for one with a length, [value] for one that is a number.
  int number = 0;
  Uint8List bytes = Uint8List(0);
  int value = 0;

  String get text => utf8.decode(bytes);

  bool next() {
    if (atEnd) return false;
    final tag = varint();
    number = tag >> 3;
    bytes = Uint8List(0);
    value = 0;
    switch (tag & 7) {
      case 0:
        value = varint();
      case 1:
        _take(8);
      case 2:
        bytes = _take(varint());
      case 5:
        _take(4);
      default:
        throw const FormatException('No vector tile');
    }
    return true;
  }

  Uint8List _take(int length) {
    if (length < 0 || length > _bytes.length - _at) {
      throw const FormatException('The tile ends too early');
    }
    return Uint8List.sublistView(_bytes, _at, _at += length);
  }

  int varint() {
    var result = 0;
    for (var shift = 0; shift < 64; shift += 7) {
      if (atEnd) throw const FormatException('The tile ends too early');
      final byte = _bytes[_at++];
      result |= (byte & 0x7f) << shift;
      if (byte < 0x80) return result;
    }
    throw const FormatException('A number without end');
  }

  int signed() {
    final number = varint();
    return (number >> 1) ^ -(number & 1);
  }
}
