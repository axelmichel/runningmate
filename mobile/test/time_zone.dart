/// Sets the time zone of the test process, so that clock changes are tested wherever the tests run.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

final _libc = DynamicLibrary.process();
final _malloc = _libc
    .lookupFunction<
      Pointer<Uint8> Function(IntPtr),
      Pointer<Uint8> Function(int)
    >('malloc');
final _free = _libc
    .lookupFunction<
      Void Function(Pointer<Uint8>),
      void Function(Pointer<Uint8>)
    >('free');
final _setenv = _libc
    .lookupFunction<
      Int Function(Pointer<Uint8>, Pointer<Uint8>, Int),
      int Function(Pointer<Uint8>, Pointer<Uint8>, int)
    >('setenv');
final _unsetenv = _libc
    .lookupFunction<Int Function(Pointer<Uint8>), int Function(Pointer<Uint8>)>(
      'unsetenv',
    );
final _tzset = _libc.lookupFunction<Void Function(), void Function()>('tzset');

/// Runs [body] in the time zone [name], e.g. 'Europe/Berlin'.
Future<void> inTimeZone(String name, Future<void> Function() body) async {
  final before = Platform.environment['TZ'];
  _set(name);
  try {
    await body();
  } finally {
    _set(before);
  }
}

void _set(String? zone) {
  final key = _string('TZ');
  if (zone == null) {
    _unsetenv(key);
  } else {
    final value = _string(zone);
    _setenv(key, value, 1);
    _free(value);
  }
  _free(key);
  // POSIX does not promise that reading local time notices a changed TZ without this.
  _tzset();
}

Pointer<Uint8> _string(String text) {
  final bytes = utf8.encode(text);
  final pointer = _malloc(bytes.length + 1);
  for (var i = 0; i < bytes.length; i++) {
    pointer[i] = bytes[i];
  }
  pointer[bytes.length] = 0;
  return pointer;
}
