import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'fake_store.dart';

/// Every test starts like a freshly installed app, with its own store in memory.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() => testStore = memoryStore());
  await testMain();
}
