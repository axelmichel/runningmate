import 'package:flutter/foundation.dart';

import 'health_reader.dart';
import 'health_source.dart';
import 'model.dart';

/// Holds what was last read from Apple Health and reads it again on request.
class HealthController extends ChangeNotifier {
  HealthController(this.source, {this.now = DateTime.now});

  final HealthSource source;
  final DateTime Function() now;
  Future<void>? _running;
  bool _again = false;

  /// The last successful read; stays when a later one fails.
  HealthSnapshot? snapshot;

  /// Why the last read failed, null if it succeeded.
  Exception? error;

  /// Asks for access and reads. A call during a read makes it read once more afterwards: access
  /// can have been granted since it began.
  Future<void> refresh() {
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _readUntilCurrent();
  }

  Future<void> _readUntilCurrent() async {
    try {
      do {
        _again = false;
        await _read();
      } while (_again);
    } finally {
      _running = null;
    }
  }

  Future<void> _read() async {
    try {
      await source.requestAccess();
      snapshot = await readSnapshot(source, now());
      error = null;
    } on Exception catch (failure) {
      error = failure;
    }
    notifyListeners();
  }
}
