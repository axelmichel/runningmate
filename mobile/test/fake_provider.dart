import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/tcx.dart';
import 'package:runningmate_companion/providers.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/provider_store.dart';
import 'package:runningmate_companion/widgets/line_icon.dart';

import 'fake_health.dart';

/// The provider for tests: it keeps its activities in memory and needs no network.
class FakeProvider implements ProviderService {
  FakeProvider({
    this.id = 'test',
    this.name = 'Test provider',
    this.canImport = true,
    this.ownApp,
  });

  final String id;
  final String name;
  final bool canImport;
  final OwnApp? ownApp;

  /// The bundle identifier of its app.
  String get app => 'com.example.$id';

  late final provider = ActivityProvider(
    id: id,
    name: name,
    icon: LineIcons.folder,
    canImport: canImport,
    canExport: true,
    healthApps: {app},
    ownApp: ownApp,
    service: () => this,
  );

  final activities = <RemoteActivity>[];
  final files = <String, String>{};

  /// Recordings that are no text; they come before [files].
  final fits = <String, Uint8List>{};

  /// What was uploaded, by its name.
  final uploads = <String, String>{};

  /// What was asked, such as `load 7`.
  final requests = <String>[];

  /// What the user does on its page: these credentials, null to leave it, or an error.
  Object? login = 'secret';

  /// The keys it was asked to log in with.
  final keys = <ProviderKey?>[];

  /// Thrown by every request but the login.
  Exception? error;

  /// Thrown when this activity is loaded.
  final refuses = <String, Exception>{};
  Exception? refusesUpload;

  /// What it says about an upload.
  Uploaded Function() answersUpload = () => (id: 'up', isNew: true);

  /// Called with every request before it is answered.
  FutureOr<void> Function(String request)? onRequest;

  void add(
    String id,
    DateTime start, {
    String sport = 'running',
    int? meters = 5000,
    bool hasRoute = true,
    bool hasHeartRate = true,
    int? energy,
  }) {
    const length = Duration(hours: 1);
    activities.add(
      RemoteActivity(
        id: id,
        sport: sport,
        start: start,
        duration: length,
        distanceMeters: meters,
        energyKcal: energy,
      ),
    );
    files[id] = writeTcx(
      workout(id, start, sport: sport, distanceMeters: meters).withDetails(
        hasRoute
            ? [
                for (final (time, longitude) in [
                  (start, 0.0),
                  (start.add(length), 0.002),
                ])
                  RoutePoint(time: time, latitude: 7, longitude: longitude),
              ]
            : const [],
        hasHeartRate
            ? [
                HeartRatePoint(start, 120),
                HeartRatePoint(start.add(length), 150),
              ]
            : const [],
      ),
    );
  }

  Future<void> _asked(String credentials, String request) async {
    requests.add(request);
    await onRequest?.call(request);
    if (error case final error?) throw error;
  }

  @override
  Future<String?> logIn([ProviderKey? key]) async {
    keys.add(key);
    requests.add('log in');
    await onRequest?.call('log in');
    return switch (login) {
      final Exception error => throw error,
      final result => result as String?,
    };
  }

  @override
  Future<List<RemoteActivity>> activitiesSince(
    String credentials,
    DateTime from,
  ) async {
    await _asked(
      credentials,
      'list ${from.toIso8601String().substring(0, 10)}',
    );
    return [
      for (final activity in activities)
        if (!activity.start.isBefore(from)) activity,
    ];
  }

  @override
  Future<Uint8List> load(String credentials, String id) async {
    await _asked(credentials, 'load $id');
    if (refuses[id] case final error?) throw error;
    return fits[id] ?? utf8.encode(files[id]!);
  }

  @override
  Future<Uploaded> upload(String credentials, String name, String tcx) async {
    await _asked(credentials, 'upload');
    if (refusesUpload case final error?) throw error;
    uploads[name] = tcx;
    return answersUpload();
  }

  @override
  Future<void> logOut(String credentials) async => requests.add('log out');
}

/// The providers of the app, with [garmin] for the real one, which needs the network.
List<ActivityProvider> withFakeGarmin([FakeProvider? garmin]) => [
  for (final provider in activityProviders)
    provider.id == 'garmin'
        ? ActivityProvider(
            id: provider.id,
            name: provider.name,
            icon: provider.icon,
            canImport: provider.canImport,
            canExport: provider.canExport,
            healthApps: provider.healthApps,
            service: () => garmin ?? FakeProvider(),
          )
        : provider,
];

/// The keychain and [store] as after signing in to Garmin, switching the export on and keeping all in
/// sync.
Future<FakeProviderKeychain> connectedGarmin(
  HealthStore store,
  DateTime now,
) async {
  await ProviderStore(store).setKeepsAllInSync(true);
  await ProviderStore(store).save('garmin', (
    settings: TransferSettings.initial(now).copyWith(exports: true),
    listedAt: null,
    syncedAt: null,
  ));
  return FakeProviderKeychain()..stored['garmin'] = 'secret';
}

/// The keychain in memory.
class FakeProviderKeychain implements ProviderKeychain {
  final stored = <String, String>{};
  Exception? error;

  /// Waited for before something is written.
  Future<void> Function()? onWrite;

  @override
  Future<String?> read(String provider) async =>
      error == null ? stored[provider] : throw error!;

  @override
  Future<void> write(String provider, String credentials) async {
    await onWrite?.call();
    if (error case final error?) throw error;
    stored[provider] = credentials;
  }

  @override
  Future<void> delete(String provider) async =>
      error == null ? stored.remove(provider) : throw error!;
}
