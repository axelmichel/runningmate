import 'dart:async';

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
  FakeProvider({this.id = 'test', this.name = 'Test provider'});

  final String id;
  final String name;

  /// The bundle identifier of its app.
  String get app => 'com.example.$id';

  late final provider = ActivityProvider(
    id: id,
    name: name,
    icon: LineIcons.folder,
    canImport: true,
    canExport: true,
    healthApps: {app},
    service: () => this,
  );

  final activities = <RemoteActivity>[];
  final files = <String, String>{};

  /// What was uploaded, by its name.
  final uploads = <String, String>{};

  /// What was asked, such as `load 7`.
  final requests = <String>[];

  /// What the user does on its page: these credentials, null to leave it, or an error.
  Object? login = 'secret';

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
  Future<String?> logIn() async {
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
  Future<String> load(String credentials, String id) async {
    await _asked(credentials, 'load $id');
    if (refuses[id] case final error?) throw error;
    return files[id]!;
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

/// The keychain and [store] as after signing in to Garmin and switching the export on.
Future<FakeProviderKeychain> connectedGarmin(
  HealthStore store,
  DateTime now,
) async {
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

  @override
  Future<String?> read(String provider) async =>
      error == null ? stored[provider] : throw error!;

  @override
  Future<void> write(String provider, String credentials) async =>
      error == null ? stored[provider] = credentials : throw error!;

  @override
  Future<void> delete(String provider) async =>
      error == null ? stored.remove(provider) : throw error!;
}
