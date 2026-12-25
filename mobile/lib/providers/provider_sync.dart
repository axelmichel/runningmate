import '../health/health_reader.dart';
import '../health/health_source.dart';
import '../health/health_store.dart';
import '../health/model.dart';
import '../health/same_recording.dart';
import '../mac/mac_sync.dart' show Background;
import '../mac/tcx.dart';
import '../providers.dart';
import 'provider_service.dart';
import 'provider_store.dart';

/// An activity without a route is uploaded this long after its end: the watch can write the route
/// later, and what is uploaded cannot be replaced.
const routePatience = Duration(days: 1);

/// The provider was disconnected while something was exchanged.
class Disconnected implements Exception {
  const Disconnected();
}

/// Whether [activity], with its copies, is to be uploaded with these [settings] if [provider] does
/// not have it. What its own app wrote to Apple Health came from there, even if it is gone there now.
bool isToUpload(
  ActivityProvider provider,
  TransferSettings settings,
  Workout activity,
) =>
    settings.exports &&
    settings.includes(activity.sport, activity.start) &&
    ![
      activity.sourceId,
      for (final copy in activity.copies) copy.app,
    ].any(provider.healthApps.contains);

/// Exchanges activities with one provider. What is done stays done if it is interrupted.
class ProviderSync {
  ProviderSync({
    required this.provider,
    required this._service,
    required this._credentials,
    required this._source,
    required this._health,
    required this._store,
    required this.settings,
    required this.isConnected,
    required this.now,
    required this.background,
  });

  final ActivityProvider provider;
  final ProviderService _service;
  final String _credentials;
  final HealthSource _source;
  final HealthStore _health;
  final ProviderStore _store;

  /// As they are now: they can be changed during the exchange.
  final TransferSettings Function() settings;
  final bool Function() isConnected;
  final DateTime Function() now;
  final Background background;

  /// How many activities could not be exchanged; the others were.
  int get failed => _failed;
  int _failed = 0;

  /// Before anything is stored: nothing of a provider comes after it was disconnected.
  void _check() {
    if (!isConnected()) throw const Disconnected();
  }

  /// Gets the activities from the first day on, or those since [listedAt] if everything before was
  /// exchanged. Also without import: what the provider has must not be uploaded. Returns how many were stored.
  Future<int> import({
    required DateTime? listedAt,
    Future<void> Function()? onSome,
  }) async {
    final since = settings().since;
    final from = switch (listedAt) {
      // Recordings can reach the provider late.
      final listed? => DateTime(
        listed.year,
        listed.month,
        listed.day - lateArrivalDays,
      ),
      null => since,
    };
    final listed = await _service.activitiesSince(
      _credentials,
      from.isBefore(since) ? since : from,
    );
    var stored = 0;
    for (final remote in [
      ...listed,
    ]..sort((a, b) => b.start.compareTo(a.start))) {
      await _each(() async {
        _open.add(remote);
        if (!await _take(remote, isFirst: listedAt == null)) return;
        if (++stored % _some == 0) await onSome?.call();
      });
    }
    return stored;
  }

  /// What the provider has and nothing here is known to be: it was not to be imported, or that
  /// failed. Apple Health can still bring it.
  final _open = <RemoteActivity>{};

  bool _mayImport(RemoteActivity remote) =>
      settings().imports && settings().includes(remote.sport, remote.start);

  /// After so many activities the screens show them.
  static const _some = 20;

  /// Trouble with one activity does not keep the others from being exchanged.
  Future<void> _each(Future<void> Function() exchange) async {
    _check();
    try {
      await exchange();
    } on ProviderFailure {
      rethrow;
    } on HealthLocked {
      rethrow;
    } on Exception {
      _failed++;
    }
  }

  /// Decides what becomes of an activity of the provider, and returns whether it was stored. Begins
  /// again if something else brought or changed the same recording meanwhile.
  Future<bool> _take(RemoteActivity remote, {required bool isFirst}) async {
    // Only once, however often it begins.
    late final track = _load(remote);
    while (true) {
      final mayImport = _mayImport(remote);
      final found = await _store.matches(
        provider.id,
        remote,
        apps: provider.healthApps,
      );
      if (found == null) {
        _open.remove(remote);
        return false;
      }
      final (:others, :fromItsApp) = found;
      Match? fixed(List<Match> of) => of.where((m) => m.isFixed).firstOrNull;
      // What the provider's own app wrote only stands for it if the Mac has that.
      final match =
          fixed(others) ??
          others.firstOrNull ??
          fixed(fromItsApp) ??
          // Or if nothing takes its place.
          (mayImport ? null : fromItsApp.firstOrNull);
      if (match == null && !mayImport) return false;
      final isBetter =
          mayImport &&
          (match == null ||
              !match.isFixed && await _isMore(() => track, match.activity));
      final standing = isBetter ? null : match?.activity;
      final dropped = [
        if (isBetter && match != null) match.activity,
        if (mayImport || others.isNotEmpty)
          for (final (:activity, isFixed: _) in fromItsApp)
            if (activity.id != match?.activity.id) activity,
      ];
      final recording = isBetter ? await track : null;
      _check();
      final isDone = standing == null
          ? await _store.add(
              provider.id,
              remote,
              recording,
              decided: found,
              apps: provider.healthApps,
              replaced: dropped,
              isFirst: isFirst,
              at: now(),
            )
          : await _store.link(
              provider.id,
              remote,
              decided: found,
              apps: provider.healthApps,
              mayImport: mayImport,
              standing: standing.id,
              dropped: dropped,
            );
      if (!isDone) continue;
      _open.remove(remote);
      return isBetter;
    }
  }

  /// Whether the recording of the provider is more complete than what is known of [standing]. It is
  /// only loaded if it can be.
  Future<bool> _isMore(Future<Track?> Function() load, Workout standing) async {
    final details = await readDetails(_source, _health, standing);
    final own = completeness(
      hasRoute: details.hasRoute,
      hasHeartRate: details.hasHeartRate,
    );
    if (own == completeness(hasRoute: true, hasHeartRate: true)) return false;
    final track = await load();
    return completeness(
          hasRoute: track?.route.isNotEmpty ?? false,
          hasHeartRate: track?.heartRate.isNotEmpty ?? false,
        ) >
        own;
  }

  /// The recording; null if it has none, as an activity that was entered by hand.
  Future<Track?> _load(RemoteActivity remote) async {
    final tcx = await _service.load(_credentials, remote.id);
    if (!tcx.contains('<TrainingCenterDatabase')) {
      throw const ProviderRefusal('no TCX file', isFinal: false);
    }
    return _read(background, tcx);
  }

  /// Uploads what the provider does not have, if that is wanted. Needs an [import] before, which
  /// notes what it has, and Apple Health to be read since.
  Future<void> export() async {
    for (final remote in [..._open]) {
      if (_mayImport(remote)) continue;
      await _each(() => _take(remote, isFirst: true));
    }
    for (final activity in await _store.missingAt(provider.id)) {
      // It can have been switched off meanwhile.
      if (!isToUpload(provider, settings(), activity)) continue;
      await _each(() => _upload(activity));
    }
  }

  Future<void> _upload(Workout stored) async {
    // It is there, but could not be loaded. That is tried again the next time.
    if (_open.any(
      (remote) => sameRecording(stored, remote.from(provider.id)),
    )) {
      return;
    }
    if (await _store.isThereAsAnother(provider.id, stored)) return;
    final activity = await readDetails(_source, _health, stored);
    if (!activity.hasRoute && now().difference(activity.end) < routePatience) {
      return;
    }
    final tcx = await _write(background, activity);
    // Also not once it was disconnected: that resets the settings.
    if (!isToUpload(provider, settings(), stored)) return;
    final Uploaded uploaded;
    try {
      uploaded = await _service.upload(
        _credentials,
        'runningmate-${activity.start.millisecondsSinceEpoch ~/ 1000}',
        tcx,
      );
    } on ProviderRefusal catch (refusal) {
      // Asking again every time would not help.
      if (refusal.isFinal) {
        await _store.setUploaded(provider.id, activity, HowThere.refused);
      }
      rethrow;
    }
    // Also if it was disconnected meanwhile: the provider has it now.
    await _store.setUploaded(
      provider.id,
      activity,
      uploaded.isNew ? HowThere.uploaded : HowThere.there,
      id: uploaded.id,
      at: now(),
    );
  }
}

// Not in the class: what runs in the background takes along everything it can see.

Future<String> _write(Background background, Workout activity) =>
    background(() => writeTcx(activity));

Future<Track?> _read(Background background, String tcx) => background(() {
  try {
    return readTcx(tcx);
  } on FormatException {
    return null;
  }
});
