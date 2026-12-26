/// Recordings as a provider hands them over: TCX, or FIT as sports watches write it. The desktop app
/// reads FIT by the same rules (`importer/fit.rs`).
library;

import 'dart:convert';
import 'dart:typed_data';

import '../mac/tcx.dart';
import 'provider_service.dart';

/// The recording in [file]; null if it has none, as an activity that was entered by hand. Throws a
/// [ProviderRefusal] if the file cannot be read.
Track? readRecording(Uint8List file) {
  try {
    if (_isFit(file)) return readFit(file);
    final tcx = utf8.decode(file, allowMalformed: true);
    if (!tcx.contains('<TrainingCenterDatabase')) {
      throw const ProviderRefusal('no TCX or FIT file', isFinal: false);
    }
    return readTcx(tcx);
  } on FormatException {
    return null;
  }
}

bool _isFit(Uint8List file) =>
    file.length >= 12 && String.fromCharCodes(file, 8, 12) == '.FIT';

const _damaged = ProviderRefusal(
  'damaged or incomplete FIT file',
  isFinal: false,
);

/// Where the times of FIT begin.
final _epoch = DateTime.utc(1989, 12, 31);

/// Smaller times count from when the device was switched on.
const _firstDate = 0x10000000;

/// Degrees per semicircle.
const _degrees = 180 / 0x80000000;

// Numbers of messages and fields in the FIT profile.
const _fileId = 0;
const _record = 20;
const _timestamp = 253;
const _activityFile = 4;

/// Reads every record with a time. Records of the same second are one: some devices write the
/// values of each sensor on their own. Throws a [FormatException] if there are none, and a
/// [ProviderRefusal] if the file is damaged or no activity.
Track readFit(Uint8List file) {
  final points = <TrackPoint>[];
  for (final (:number, :values) in _messages(file)) {
    if (number == _fileId && (values[0] ?? _activityFile) != _activityFile) {
      throw const ProviderRefusal(
        'FIT file without a recorded activity',
        isFinal: false,
      );
    }
    final seconds = values[_timestamp];
    if (number != _record || seconds == null || seconds < _firstDate) continue;
    // The enhanced altitude first.
    final altitude = values[78] ?? values[2];
    final hasPosition = values[0] != null && values[1] != null;
    final point = (
      time: _epoch.add(Duration(seconds: seconds)).toLocal(),
      latitude: hasPosition ? values[0]! * _degrees : null,
      longitude: hasPosition ? values[1]! * _degrees : null,
      altitude: altitude == null ? null : altitude / 5 - 500,
      bpm: values[3]?.toDouble(),
    );
    final before = points.lastOrNull;
    if (before == null || before.time != point.time) {
      points.add(point);
    } else {
      points.last = (
        time: before.time,
        latitude: before.latitude ?? point.latitude,
        longitude: before.longitude ?? point.longitude,
        altitude: before.altitude ?? point.altitude,
        bpm: before.bpm ?? point.bpm,
      );
    }
  }
  return trackFrom(points);
}

/// A message: the values that are set, by their field number.
typedef _Message = ({int number, Map<int, int> values});

/// How the messages of a local type are laid out. [developer] is how many bytes follow the fields.
typedef _Definition = ({
  int number,
  Endian endian,
  List<({int number, int size, int type})> fields,
  int developer,
});

/// All messages. A file can have several FIT files one after the other.
Iterable<_Message> _messages(Uint8List file) sync* {
  var rest = file;
  while (rest.isNotEmpty) {
    if (!_isFit(rest)) throw _damaged;
    final data = ByteData.sublistView(rest);
    final header = rest[0];
    final end = header + data.getUint32(4, Endian.little);
    if (header < 12 ||
        rest.length < end + 2 ||
        _checksum(rest, end) != data.getUint16(end, Endian.little)) {
      throw _damaged;
    }
    yield* _messagesIn(Uint8List.sublistView(rest, header, end));
    rest = Uint8List.sublistView(rest, end + 2);
  }
}

Iterable<_Message> _messagesIn(Uint8List data) sync* {
  final definitions = <int, _Definition>{};
  int? lastTime;
  var at = 0;
  Uint8List take(int count) {
    if (at + count > data.length) throw _damaged;
    return Uint8List.sublistView(data, at, at += count);
  }

  while (at < data.length) {
    final header = take(1)[0];
    final isCompressed = header & 0x80 != 0;
    if (!isCompressed && header & 0x40 != 0) {
      final start = take(5);
      final endian = start[1] == 1 ? Endian.big : Endian.little;
      final fields = take(3 * start[4]);
      var developer = 0;
      if (header & 0x20 != 0) {
        final described = take(3 * take(1)[0]);
        for (var i = 1; i < described.length; i += 3) {
          developer += described[i];
        }
      }
      definitions[header & 0x0f] = (
        number: ByteData.sublistView(start).getUint16(2, endian),
        endian: endian,
        fields: [
          for (var i = 0; i < fields.length; i += 3)
            (number: fields[i], size: fields[i + 1], type: fields[i + 2]),
        ],
        developer: developer,
      );
      continue;
    }
    final layout =
        definitions[isCompressed ? header >> 5 & 0x03 : header & 0x0f];
    if (layout == null) throw _damaged;
    final values = <int, int>{
      for (final field in layout.fields)
        field.number: ?_number(take(field.size), field.type, layout.endian),
    };
    take(layout.developer);
    if (isCompressed && lastTime != null) {
      // The last five bits of the time, which has gone on since the one before.
      values[_timestamp] = lastTime + (((header & 0x1f) - lastTime) & 0x1f);
    }
    lastTime = values[_timestamp] ?? lastTime;
    yield (number: layout.number, values: values);
  }
}

/// The first whole number in [bytes]; null for "not set" and for texts and fractions, which nothing
/// here needs.
int? _number(Uint8List bytes, int type, Endian endian) {
  // Whether it has a sign, and whether 0 instead of the largest value means "not set".
  final (size, signed, zero) = switch (type & 0x1f) {
    0x00 || 0x02 || 0x0d => (1, false, false),
    0x01 => (1, true, false),
    0x03 => (2, true, false),
    0x04 => (2, false, false),
    0x05 => (4, true, false),
    0x06 => (4, false, false),
    0x0a => (1, false, true),
    0x0b => (2, false, true),
    0x0c => (4, false, true),
    _ => (0, false, false),
  };
  if (size == 0 || bytes.length < size) return null;
  final data = ByteData.sublistView(bytes);
  final raw = switch (size) {
    1 => data.getUint8(0),
    2 => data.getUint16(0, endian),
    _ => data.getUint32(0, endian),
  };
  final bits = 8 * size;
  final unset = zero ? 0 : (1 << (signed ? bits - 1 : bits)) - 1;
  if (raw == unset) return null;
  return signed ? raw.toSigned(bits) : raw;
}

/// The checksum of FIT (CRC-16/ARC) of the first [length] bytes.
int _checksum(Uint8List bytes, int length) {
  var crc = 0;
  for (var i = 0; i < length; i++) {
    crc ^= bytes[i];
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc >> 1) ^ (crc & 1 == 1 ? 0xa001 : 0);
    }
  }
  return crc;
}
