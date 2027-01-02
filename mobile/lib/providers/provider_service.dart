/// The interface every provider of activities implements (ADR-0010). The exchange, the check for
/// duplicates and the screens only know this, never a certain provider.
library;

import 'dart:typed_data';

import '../health/model.dart';

/// An activity as a provider lists it, without its recording.
class RemoteActivity {
  const RemoteActivity({
    required this.id,
    required this.sport,
    required this.start,
    required this.duration,
    this.distanceMeters,
    this.energyKcal,
  });

  /// Its ID there, which tells it from all others for good.
  final String id;

  /// As [Workout.sport].
  final String sport;
  final DateTime start;

  /// Without pauses.
  final Duration duration;
  final int? distanceMeters;
  final int? energyKcal;

  /// As an activity of the app from [source], without its recording.
  Workout from(String source) => Workout(
    id: Origin(source, id).key,
    sport: sport,
    start: start,
    end: start.add(duration),
    duration: duration,
    distanceMeters: distanceMeters,
    energyKcal: energyKcal,
    sourceId: '',
    sourceName: '',
    inHealth: false,
  );
}

/// What became of an upload. [id] is null if the provider does not say it; [isNew] is false if it
/// had the activity already.
typedef Uploaded = ({String? id, bool isNew});

/// An app the user made at the provider, for those that ask for one: its client ID and secret.
typedef ProviderKey = ({String id, String secret});

/// Reaches one provider. `test/fake_provider.dart` is one without network.
///
/// The credentials are a text only the provider understands; the app keeps it in the keychain. All
/// requests can throw [ProviderUnreachable], [ProviderUnavailable] and [SignInExpired], which end
/// the exchange with this provider, and [ProviderRefusal], which concerns one activity.
abstract interface class ProviderService {
  /// Lets the user log in on the provider's own page. Returns the credentials, null if the user
  /// left the page. [key] is that of the user's own app, if the provider asks for one.
  Future<String?> logIn([ProviderKey? key]);

  /// The activities that start on or after [from], in any order.
  Future<List<RemoteActivity>> activitiesSince(
    String credentials,
    DateTime from,
  );

  /// The recording of an activity as a TCX or FIT file.
  Future<Uint8List> load(String credentials, String id);

  /// Uploads a TCX file.
  Future<Uploaded> upload(String credentials, String name, String tcx);

  /// Tells the provider that the credentials are no longer used, if it wants to know.
  Future<void> logOut(String credentials);
}

/// A provider that replaces the credentials while they are used.
abstract interface class RenewsCredentials implements ProviderService {
  /// Is called with what counts from the next start of the app on. Until then the requests still get
  /// the credentials from before.
  set onRenewed(
    Future<void> Function(String credentials, String renewed) store,
  );
}

/// Why nothing can be exchanged with a provider for now.
sealed class ProviderFailure implements Exception {
  const ProviderFailure();
}

/// No connection, or no answer in time.
class ProviderUnreachable extends ProviderFailure {
  const ProviderUnreachable([this.reason]);

  final Object? reason;

  @override
  String toString() => 'ProviderUnreachable: $reason';
}

/// It answers, but not the way the app knows. [reason] says where, for whoever has to repair it; it
/// never contains credentials.
class ProviderUnavailable extends ProviderFailure {
  const ProviderUnavailable(this.reason);

  final String reason;

  @override
  String toString() => 'ProviderUnavailable: $reason';
}

/// The credentials no longer count: the user has to log in again.
class SignInExpired extends ProviderFailure {
  const SignInExpired();
}

/// The provider does not accept the client ID or the secret of the user's own app.
class KeyRefused extends ProviderFailure {
  const KeyRefused();
}

/// The user logged in, but did not allow everything the exchange needs.
class PermissionMissing extends ProviderFailure {
  const PermissionMissing();
}

/// The provider refuses one activity, or cannot hand it over.
class ProviderRefusal implements Exception {
  const ProviderRefusal(this.reason, {required this.isFinal});

  final String reason;

  /// Whether another try would not help.
  final bool isFinal;

  @override
  String toString() => 'ProviderRefusal: $reason';
}

/// Keeps secrets in a safe place: the credentials of each provider under its ID, and the key of the
/// user's own app there under [keyOf] that ID.
abstract interface class ProviderKeychain {
  static String keyOf(String provider) => '${provider}_key';

  Future<String?> read(String name);
  Future<void> write(String name, String secret);
  Future<void> delete(String name);
}
