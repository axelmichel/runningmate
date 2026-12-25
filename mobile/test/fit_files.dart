/// Makes small FIT files for tests.
library;

import 'dart:convert';
import 'dart:typed_data';

/// 2030-05-20T06:00:00Z in the time of FIT.
const fitStart = 1274421600;

/// A field with its number, size and type.
typedef FitField = ({int number, int size, int type});

const FitField time = (number: 253, size: 4, type: 0x86);
const FitField lat = (number: 0, size: 4, type: 0x85);
const FitField long = (number: 1, size: 4, type: 0x85);
const FitField altitude = (number: 2, size: 2, type: 0x84);
const FitField bpm = (number: 3, size: 1, type: 0x02);

extension FitFieldBytes on FitField {
  List<int> get bytes => [number, size, type];
}

List<int> u16(int value) =>
    (ByteData(2)..setUint16(0, value, Endian.little)).buffer.asUint8List();
List<int> u32(int value) =>
    (ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List();
List<int> s32(int value) =>
    (ByteData(4)..setInt32(0, value, Endian.little)).buffer.asUint8List();

/// Says how the messages of the type [local] look: those with [number] in the FIT profile.
List<int> define(int local, int number, List<FitField> fields) => [
  0x40 | local,
  0,
  0,
  ...u16(number),
  fields.length,
  for (final field in fields) ...field.bytes,
];

List<int> record(int local, List<List<int>> values) => [
  local,
  for (final value in values) ...value,
];

/// What the file is: 4 is an activity, 6 a course.
List<List<int>> fitKind(int kind) => [
  define(0, 0, const [(number: 0, size: 1, type: 0)]),
  [0, kind],
];

Uint8List fitFile(List<List<int>> messages) {
  final data = [for (final message in messages) ...message];
  final file = [
    12,
    0x20,
    0,
    0,
    ...u32(data.length),
    ...ascii.encode('.FIT'),
    ...data,
  ];
  var crc = 0;
  for (final byte in file) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? crc >> 1 ^ 0xa001 : crc >> 1;
    }
  }
  return Uint8List.fromList([...file, ...u16(crc)]);
}

/// An activity with a heart rate at each second since [start], without GPS.
Uint8List indoorFit(
  List<(int second, int bpm)> beats, {
  int start = fitStart,
}) => fitFile([
  ...fitKind(4),
  define(1, 20, [time, bpm]),
  for (final (second, value) in beats)
    record(1, [
      u32(start + second),
      [value],
    ]),
]);
