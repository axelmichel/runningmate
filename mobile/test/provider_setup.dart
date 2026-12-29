import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/providers/provider_controller.dart';
import 'package:runningmate_companion/providers/provider_store.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';

const hour = Duration(hours: 1);

/// The app without its screens: two test providers, Apple Health and a Mac, all in memory.
class ProviderSetup {
  ProviderSetup() {
    start();
  }

  final morning = DateTime(2030, 5, 20, 8);
  DateTime now = DateTime(2030, 5, 20, 15);
  FakeHealth health = FakeHealth();
  late FakeMac mac = FakeMac(now: () => now);
  late HealthStore store = memoryStore(now: () => now);
  FakeProvider one = FakeProvider();
  FakeProvider two = FakeProvider(id: 'second', name: 'Second provider');
  FakeProviderKeychain keychain = FakeProviderKeychain();
  late HealthController shown;
  late ProviderController controller;
  late MacController macController;

  /// Starts the app again; what is stored stays.
  void start({Duration patience = const Duration(seconds: 10)}) {
    final providers = [one.provider, two.provider];
    shown = HealthController(
      health,
      store,
      now: () => now,
      providerApps: ProviderController.appsOf(providers),
    );
    controller = ProviderController(
      providers: providers,
      health: shown,
      source: health,
      healthStore: store,
      keychain: keychain,
      background: inTest,
      patience: patience,
    );
    macController = MacController(
      health: shown,
      profile: profileOf(shown, health, store),
      source: health,
      healthStore: store,
      access: mac.access,
      background: inTest,
    );
  }

  /// An activity in Apple Health.
  void addRun(
    String id,
    DateTime start, {
    int meters = 5000,
    String sport = 'running',
    String sourceId = watch,
    bool hasRoute = true,
    bool hasHeartRate = true,
  }) {
    health.allWorkouts.add(
      workout(
        id,
        start,
        distanceMeters: meters,
        sport: sport,
        sourceId: sourceId,
      ),
    );
    if (hasRoute) health.allRoutes.add(route(start, hour, sourceId: sourceId));
    if (hasHeartRate) {
      (health.allSamples[HealthKind.heartRate] ??= []).addAll([
        sample(start, 100, sourceId: sourceId),
        sample(
          start.add(hour - const Duration(seconds: 5)),
          150,
          sourceId: sourceId,
        ),
      ]);
    }
  }

  /// The user deletes an activity in Apple Health.
  void lose(String id) =>
      health.allWorkouts.removeWhere((workout) => workout.id == id);

  /// A little later everything is read.
  Future<void> sync() async {
    now = now.add(const Duration(minutes: 1));
    one.requests.clear();
    two.requests.clear();
    await controller.readAll();
  }

  /// The providers, then Apple Health and the Mac, as if each had been synced after the other.
  Future<SyncOutcome?> syncBoth() async {
    await controller.readAll();
    return macController.sync();
  }

  Future<void> connect(FakeProvider fake) async =>
      expect(await controller.connect(fake.provider), isTrue);

  Future<void> change(
    FakeProvider fake,
    TransferSettings Function(TransferSettings settings) changed,
  ) => controller.change(
    fake.provider,
    changed(controller.settingsOf(fake.provider)),
  );

  Future<void> exportTo(FakeProvider fake) =>
      change(fake, (settings) => settings.copyWith(exports: true));

  ProviderState state([FakeProvider? fake]) =>
      controller.stateOf((fake ?? one).provider);

  Future<Set<String>> ids() async => {
    for (final activity in await store.activities()) activity.id,
  };

  /// Where the only activity is, too, and how.
  Future<Map<String, HowThere>> copies() async => {
    for (final copy in (await store.activities()).single.copies)
      copy.place: copy.how,
  };

  static Iterable<String> loads(FakeProvider fake) =>
      fake.requests.where((request) => request.startsWith('load'));
}
