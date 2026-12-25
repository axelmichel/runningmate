import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/profile/profile_controller.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_health.dart';

/// The store of the running test; what it holds stays when the app is started again.
late HealthStore testStore;

/// An empty store in memory, without any file.
HealthStore memoryStore({DateTime Function() now = DateTime.now}) =>
    HealthStore(
      // In the isolate of the test, whose clock is a fake one.
      () => databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: HealthStore.version,
          singleInstance: false,
          onCreate: (database, _) => HealthStore.create(database),
        ),
      ),
      now: now,
    );

/// Stores what an earlier opening of the app would have read: every activity of [health] but
/// those in [added], all of Apple Health.
Future<void> openedBefore(
  FakeHealth health, {
  required Set<String> added,
}) async {
  final starts = [for (final activity in health.allWorkouts) activity.start];
  final newest = starts.reduce((a, b) => b.isAfter(a) ? b : a);
  await testStore.mergeActivities(
    DateTime.utc(1970),
    newest.add(const Duration(days: 1)),
    [
      for (final activity in health.allWorkouts)
        if (!added.contains(activity.id)) activity,
    ],
    readAt: newest,
  );
}

/// The details as the app of a test has them.
ProfileController profileOf(
  HealthController shown,
  FakeHealth health,
  HealthStore store,
) => ProfileController(health: shown, source: health, healthStore: store);
