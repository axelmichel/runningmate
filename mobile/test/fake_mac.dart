import 'dart:async';
import 'dart:math';

import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/same_recording.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/mac/mac_sync.dart';
import 'package:runningmate_companion/mac/pairing_keys.dart';
import 'package:runningmate_companion/mac/tcx.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/segments/segment.dart';

/// An activity on the [FakeMac], under each of its sources.
class OnMac {
  OnMac(
    this.origins, {
    required this.start,
    required this.tcx,
    required this.changed,
    this.sport = 'Running',
    this.distanceMeters,
    this.duration = const Duration(hours: 1),
  });

  final List<Origin> origins;
  DateTime start;
  String tcx;

  /// Unix seconds.
  int changed;
  String sport;
  int? distanceMeters;
  Duration duration;

  /// Without one it waits there and is none of its activities yet.
  bool get hasRoute => readTcx(tcx).route.isNotEmpty;
}

/// A pass over a [SegmentOnMac]; [activity] is the [Origin.key] on the Mac, null without a file.
typedef EffortOnMac = ({
  String? activity,
  DateTime start,
  double seconds,
  double startKm,
  double endKm,
});

/// A segment on the [FakeMac], which can be renamed there: 41 m up to the east along the equator, if
/// nothing else is said.
class SegmentOnMac {
  SegmentOnMac(
    this.id,
    this.title,
    this.efforts, {
    this.view = 'Running',
    this.meters = 1050,
    this.grade = 3.9,
    this.steepest = 8,
    this.points,
  });

  final int id;
  String title;
  final List<EffortOnMac> efforts;
  final String view;
  final double meters;
  final double grade;
  final double steepest;

  /// Latitude, longitude, elevation and metres from the start.
  final List<List<double>>? points;

  Segment handedOver(List<EffortOnMac> efforts) {
    final points =
        this.points ??
        [
          for (var i = 0; i <= 10; i++)
            [0.0, i / 10 * meters / 111195, 13 + 4.1 * i, i / 10 * meters],
        ];
    final heights = [for (final point in points) point[2]];
    int rankOf(EffortOnMac effort) =>
        1 + efforts.where((other) => other.seconds < effort.seconds).length;
    return Segment(
      id,
      {
        'id': id,
        'title': title,
        'view': view,
        'distance': meters,
        'elevationGain': 41,
        'avgGrade': grade,
        'maxGrade': steepest,
        'minElevation': heights.reduce(min),
        'maxElevation': heights.reduce(max),
        'points': points,
      },
      [
        for (final effort in [
          ...efforts,
        ]..sort((a, b) => rankOf(a) - rankOf(b)))
          Effort(
            activity: effort.activity,
            start: effort.start,
            seconds: effort.seconds,
            bpm: 150,
            startKm: effort.startKm,
            endKm: effort.endKm,
            rank: rankOf(effort),
          ),
      ],
    );
  }
}

/// The desktop app as ADR-0009, ADR-0015 and ADR-0016 describe it, in memory: it can be found, paired, and
/// exchanges activities, details and goals. Nothing goes through a network.
class FakeMac implements MacFinder, MacKeychain {
  FakeMac({this.now = DateTime.now, int seed = 7})
    : certificate = List.filled(32, seed);

  final DateTime Function() now;

  /// The SHA-256 of its certificate.
  List<int> certificate;

  String get id => certificate
      .take(8)
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  MacAddress get address => (id: id, hosts: const ['192.0.2.1'], port: 1);

  MacAccess get access => (finder: this, keychain: this, connect: connect);

  /// What the search finds; others are found as soon as they are [announce]d.
  late List<MacAddress> found = [address];
  final _searches = <StreamController<MacAddress>>{};
  Exception? searchError;
  int searches = 0;

  /// How many are looking for a Mac right now.
  int get searching => _searches.length;

  void announce(MacAddress address) {
    for (final search in _searches) {
      search.add(address);
    }
  }

  @override
  Stream<MacAddress> search() {
    late final StreamController<MacAddress> search;
    return (search = StreamController(
      onListen: () {
        searches++;
        _searches.add(search);
        found.forEach(search.add);
        if (searchError case final error?) search.addError(error);
      },
      // A future of the zone of the test, whose clock is a fake one.
      onCancel: () async => _searches.remove(search),
    )).stream;
  }

  /// The keychain of the iPhone.
  PairedMac? stored;
  Exception? keychainError;

  @override
  Future<PairedMac?> read() async =>
      keychainError == null ? stored : throw keychainError!;

  @override
  Future<void> write(PairedMac mac) async =>
      keychainError == null ? stored = mac : throw keychainError!;

  @override
  Future<void> delete() async =>
      keychainError == null ? stored = null : throw keychainError!;

  /// The secret of the paired iPhone.
  List<int>? token;

  /// As if they had been paired before.
  void pair() {
    token = List.filled(32, 1);
    stored = PairedMac(id: id, fingerprint: certificate, token: token!);
  }

  bool isReachable = true;

  /// Called with every request, before it is answered.
  FutureOr<void> Function(String request)? onRequest;

  /// The requests of the paired iPhone, such as `PUT healthkit/a`.
  final requests = <String>[];

  int openLinks = 0;

  /// Someone asks for a sync on the Mac.
  bool wantsSync = false;

  /// How often it was asked whether it wants one, and whether its app knows that question.
  int questions = 0;
  bool knowsWishes = true;

  MacLink connect(
    MacAddress address, {
    List<int>? fingerprint,
    List<int>? token,
  }) {
    openLinks++;
    return _Link(this, address, fingerprint, token);
  }

  // Pairing.

  /// The name and messages of the iPhone that asks.
  (String, List<List<int>>)? asking;
  int _requests = 0;
  int _tries = 0;
  MacProof? _proof;
  PairingKeys? _keys;

  /// Sent instead of the real confirmation, by a Mac that does not know the code.
  List<int>? falseConfirmation;

  /// Whether it is paired but its answer is lost.
  bool losesConfirmation = false;

  /// Someone enters [code] on the Mac.
  void enter(String code) {
    final iphone = asking!.$2[_tries++];
    final exchange = CodeTry.onMac(code, certificate);
    _keys = exchange.keys(iphone);
    _proof = (
      message: exchange.message,
      confirmation: falseConfirmation ?? _keys!.macConfirmation,
    );
  }

  bool _confirm(List<int> confirmation) {
    _proof = null;
    if (!sameBytes(_keys!.iphoneConfirmation, confirmation)) {
      if (_tries == codeTries) asking = null;
      return false;
    }
    token = _keys!.token;
    asking = null;
    return true;
  }

  // Details.

  final _details = <Matched, Said>{};

  /// Whether its app is older and does not know about them.
  bool knowsDetails = true;

  /// Answers with this status when they are to be changed.
  int? refusesDetails;

  /// What it has of them.
  Map<Matched, Object> get details => {
    for (final MapEntry(key: matched, :value) in _details.entries)
      matched: ?value.value,
  };

  /// Someone changes a detail on the Mac, or removes it with null.
  void setDetail(Matched matched, Object? value, {DateTime? at}) =>
      _details[matched] = (
        value: value,
        changed: at == null ? seconds : at.millisecondsSinceEpoch ~/ 1000,
      );

  /// As if they had been entered before the time of a change was noted.
  void hadDetails(Map<Matched, Object> details) => _details.addAll({
    for (final MapEntry(key: matched, :value) in details.entries)
      matched: (value: value, changed: null),
  });

  // What is kept on both.

  /// All its entries, by their ID, and those that were deleted.
  final _entries = {
    for (final kind in EntryKind.values)
      kind: <String, ({int changed, Map<String, dynamic> value})>{},
  };
  final _deletedEntries = {
    for (final kind in EntryKind.values) kind: <String>{},
  };
  int _entryIds = 0;

  Map<String, ({int changed, Map<String, dynamic> value})> entriesOf(
    EntryKind kind,
  ) => _entries[kind]!;
  Set<String> deletedOf(EntryKind kind) => _deletedEntries[kind]!;

  /// Whether its app is older and only hands over its goals.
  bool knowsEntries = true;

  /// Answers with this status to changes of the entry with the ID, or of what an activity was done
  /// with, by its [Origin.key].
  final refusesEntry = <String, int>{};

  /// Someone sets an entry on the Mac, or changes the one with the [id]. Returns the ID.
  String setEntry(
    EntryKind kind,
    Map<String, Object?> value, {
    String? id,
    int? changed,
  }) {
    // Not the same as on another Mac.
    final key = id ?? '${certificate.first}-${++_entryIds}';
    entriesOf(kind)[key] = (changed: changed ?? seconds, value: {...value});
    return key;
  }

  /// Someone deletes an entry on the Mac. Of shoes and bikes the activities have none then; that is
  /// no choice, as in the desktop app (`db/gear.rs`). A plan takes its sessions along
  /// (`db/training.rs`).
  void deleteEntry(EntryKind kind, String id) {
    entriesOf(kind).remove(id);
    deletedOf(kind).add(id);
    if (kind == EntryKind.plans) {
      final sessions = entriesOf(EntryKind.sessions);
      for (final session in [...sessions.keys]) {
        if (sessions[session]!.value['plan'] == id) {
          deleteEntry(EntryKind.sessions, session);
        }
      }
    }
    for (final MapEntry(:key, value: (:gear, :changed)) in [
      ...chosen.entries,
    ]) {
      if (gear == id) chosen[key] = (gear: null, changed: changed);
    }
  }

  // Shoes and bikes.

  /// What was chosen for its activities, by the [Origin.key] of the first of their origins.
  final chosen = <String, ({String? gear, int changed})>{};

  /// Answers with this status when it is asked for [chosen].
  int? refusesChoices;

  /// Someone adds shoes or a bike on the Mac, or changes those with the [id]. Returns the ID.
  String setGear(
    EntryKind kind,
    String name, {
    double? weight,
    bool isInUse = true,
    String? id,
    int? changed,
  }) => setEntry(
    kind,
    {'name': name, 'weight': weight, 'inUse': isInUse},
    id: id,
    changed: changed,
  );

  /// Someone chooses on the Mac what the activity was done with.
  void choose(String activity, String? gear, {int? changed}) =>
      chosen[activity] = (gear: gear, changed: changed ?? seconds);

  /// The kilometres of the shoes or the bike, counted as the desktop app does.
  double kilometersOf(String gear) => [
    0.0,
    for (final activity in activities)
      if (chosen[activity.origins.first.key]?.gear == gear)
        (activity.distanceMeters ?? 0) / 1000,
  ].reduce((a, b) => a + b);

  /// The kind the activity can have been done with, as `equipment_table` in the desktop app.
  static EntryKind _gearOf(OnMac activity) =>
      activity.sport == 'Biking' ? EntryKind.bikes : EntryKind.shoes;

  // Titles and comments.

  /// What is said about its activities, by the [Origin.key] of the first of their origins.
  final captions = <String, Map<CaptionPart, CaptionText>>{};

  /// Answers with this status to requests about them; 404 as its app is older.
  int? refusesCaptions;

  /// Whether its app knows corrected effect scores; else it ignores them.
  bool knowsEffectScores = true;

  /// Someone changes the title, comment or effect score of the activity on the Mac, or clears it with
  /// null.
  void say(String activity, CaptionPart part, String? text, {int? changed}) =>
      (captions[activity] ??= {})[part] = (
        text: text,
        changed: changed ?? seconds,
      );

  // Segments.

  /// The real one finds the efforts itself; here each is said. The places are counted from them.
  final segments = <SegmentOnMac>[];

  /// Answers with this status when it is asked for them; 404 as its app is older.
  int? refusesSegments;

  // Daily values.

  /// Those it has, by day, and when they were read.
  final dailyValues = <DateTime, (DateTime, WholeDay)>{};

  /// The days of each request with some, in its order.
  final sentDays = <List<DateTime>>[];

  /// Answers with this status to requests about them; 404 as its app is older.
  int? refusesDailyValues;

  // How far an exchange is.

  /// What it was told of the running exchange and of the ends, with their IDs. These requests are not
  /// among the [requests].
  final progress = <(String, SyncProgress)>[];
  final results = <(String, SyncResult)>[];

  /// Answers with this status to both; 404 as its app is older.
  int? refusesReports;

  /// Called before it takes them.
  FutureOr<void> Function()? onReport;

  // Goals.

  Map<String, ({int changed, Map<String, dynamic> value})> get goalEntries =>
      entriesOf(EntryKind.goals);
  Set<String> get deletedGoals => deletedOf(EntryKind.goals);

  /// Someone sets a goal on the Mac, or changes the one with the [id]. Returns the ID.
  String setGoal(Map<String, Object?> goal, {String? id, int? changed}) =>
      setEntry(EntryKind.goals, goal, id: id, changed: changed);

  /// Someone deletes a goal on the Mac.
  void deleteGoal(String id) => deleteEntry(EntryKind.goals, id);

  /// Those that are not archived, each made by [goalOnMac].
  List<Map<String, Object?>> get goals => [
    for (final (changed: _, :value) in goalEntries.values)
      if (value['archived'] != true) value,
  ];

  /// Someone deletes all goals but those that are among these, and sets the others.
  set goals(List<Map<String, Object?>> goals) {
    final kept = <String>{
      for (final goal in goals)
        ?goalEntries.keys
            .where((id) => identical(goalEntries[id]!.value, goal))
            .firstOrNull,
    };
    [...goalEntries.keys].where((id) => !kept.contains(id)).forEach(deleteGoal);
    for (final goal in goals) {
      if (!goalEntries.values.any((entry) => identical(entry.value, goal))) {
        setGoal(goal);
      }
    }
  }

  /// What counts for them instead of its [activities], each made by [countedOnMac].
  List<Map<String, Object?>>? counted;

  /// Answers with this status when it is asked for them; 404 as its app is older.
  int? refusesGoals;

  /// Those that count activities: it leaves out steps, which it does not have.
  List<Map<String, Object?>> get _counted => [
    for (final goal in goals)
      if ((goal['spec']! as Map)['metric'] != 'steps') goal,
  ];

  MacGoals get _goals => MacGoals.fromJson({
    'goals': _counted,
    'activities': _counted.isEmpty
        ? <Object>[]
        : counted ??
              [
                for (final activity in [
                  ...activities,
                ]..sort((a, b) => a.start.compareTo(b.start)))
                  // Others wait for their route to be drawn.
                  if (readTcx(activity.tcx).route.isNotEmpty)
                    countedOnMac(
                      activity.start,
                      sport: switch (activity.sport) {
                        'Running' || 'Walking' => activity.sport,
                        'Biking' => 'Cycling',
                        _ => 'All',
                      },
                      kilometers: (activity.distanceMeters ?? 0) / 1000,
                      seconds: activity.duration.inSeconds,
                    ),
              ],
  });

  // Activities.

  final activities = <OnMac>[];
  final _deleted = <(Origin, DateTime, int)>[];

  /// The distance it calculates from a route, if it is not the one in the file.
  double? measures;

  /// Answers with this status to requests about the activity, by its [Origin.key].
  final refuses = <String, int>{};

  int get seconds => now().millisecondsSinceEpoch ~/ 1000;

  OnMac? find(String key) => activities
      .where((activity) => activity.origins.any((origin) => origin.key == key))
      .firstOrNull;

  /// Adds an activity, such as an imported file.
  OnMac add(
    Origin origin,
    DateTime start, {
    String? tcx,
    String sport = 'Running',
    int distanceMeters = 5000,
    Duration duration = const Duration(hours: 1),
    int? changed,
  }) {
    final activity = OnMac(
      [origin],
      start: start,
      tcx: tcx ?? trackOf(start, duration),
      changed: changed ?? seconds,
      sport: sport,
      distanceMeters: distanceMeters,
      duration: duration,
    );
    activities.add(activity);
    return activity;
  }

  /// Someone deletes an activity on the Mac. As in `db/activities.rs` and by the triggers, that takes
  /// it off its sessions, as a change of them.
  void remove(String key) {
    final activity = find(key)!;
    activities.remove(activity);
    chosen.remove(activity.origins.first.key);
    captions.remove(activity.origins.first.key);
    final sessions = entriesOf(EntryKind.sessions);
    for (final MapEntry(key: id, value: (:changed, :value)) in [
      ...sessions.entries,
    ]) {
      if (value['activity'] case {'source': final source, 'id': final name}
          when activity.origins.any(
            (origin) => origin.key == Origin('$source', '$name').key,
          )) {
        setEntry(
          EntryKind.sessions,
          {...value, 'activity': null},
          id: id,
          changed: max(seconds, changed + 1),
        );
      }
    }
    for (final origin in activity.origins) {
      _deleted.add((origin, activity.start, seconds));
    }
  }

  MacReply _put(Origin origin, int changed, String tcx) {
    if (_deleted.any((deleted) => deleted.$1.key == origin.key)) {
      return (answer: MacAnswer.deleted, kept: null);
    }
    final track = readTcx(tcx);
    // Not one that only has a copy of it, as in the desktop app (`by_origin` in `db/sources.rs`).
    if (find(origin.key) case final known?
        when known.origins.first.key == origin.key) {
      if (known.changed >= changed ||
          known.tcx == tcx ||
          !startsMatch(readTcx(known.tcx).start, track.start)) {
        return (answer: MacAnswer.unchanged, kept: null);
      }
      known
        ..tcx = tcx
        ..changed = changed
        ..sport = RegExp('Sport="(.+?)"').firstMatch(tcx)![1]!;
      // The gear of another sport goes; that is no choice.
      final (:gear, changed: chosenAt) =
          chosen[origin.key] ?? (gear: null, changed: 0);
      if (gear != null && !entriesOf(_gearOf(known)).containsKey(gear)) {
        chosen[origin.key] = (gear: null, changed: chosenAt);
      }
      return (answer: MacAnswer.replaced, kept: null);
    }
    String? tag(String name) =>
        RegExp('<$name>(.+?)</$name>').firstMatch(tcx)?[1];
    final meters = measures ?? double.parse(tag('DistanceMeters')!);
    for (final other in activities) {
      final day = other.start.day == track.start.day;
      final apart = (meters - (other.distanceMeters ?? 0)).abs();
      if (day && apart <= max(0.01 * meters, 50)) {
        // Deleting one of the same time deletes both.
        if (startsMatch(other.start, track.start) &&
            find(origin.key) != other) {
          other.origins.add(origin);
        }
        return (answer: MacAnswer.similar, kept: other.origins.first);
      }
    }
    activities.add(
      OnMac(
        [origin],
        start: track.start,
        tcx: tcx,
        changed: changed,
        sport: RegExp('Sport="(.+?)"').firstMatch(tcx)![1]!,
        distanceMeters: meters.round(),
        duration: Duration(
          milliseconds: (double.parse(tag('TotalTimeSeconds')!) * 1000).round(),
        ),
      ),
    );
    return (
      answer: track.route.isEmpty ? MacAnswer.needsRoute : MacAnswer.imported,
      kept: null,
    );
  }
}

class _Link implements MacLink {
  _Link(this._mac, this._address, this._pinned, this._token);

  final FakeMac _mac;
  final MacAddress _address;
  final List<int>? _pinned;
  final List<int>? _token;
  bool _isOpen = true;

  Future<void> _reach(String request) async {
    await _mac.onRequest?.call(request);
    if (!_isOpen ||
        !_mac.isReachable ||
        _address.id != _mac.id ||
        _pinned != null && !sameBytes(_pinned, _mac.certificate)) {
      throw const MacUnreachable();
    }
  }

  Future<void> _asPaired(String request, [Origin? origin]) async {
    _mac.requests.add(request);
    await _reach(request);
    if (_token == null ||
        _mac.token == null ||
        !sameBytes(_token, _mac.token!)) {
      throw const MacRefusal(401);
    }
    if (_mac.refuses[origin?.key] case final status?) throw MacRefusal(status);
  }

  @override
  Future<List<int>> fingerprint() async {
    await _reach('fingerprint');
    return _mac.certificate;
  }

  @override
  Future<String> beginPairing(String device, List<List<int>> messages) async {
    await _reach('begin');
    if (_mac.token != null) throw const MacRefusal(409);
    _mac
      ..asking = (device, messages)
      .._tries = 0
      .._proof = null;
    return '${++_mac._requests}';
  }

  @override
  Future<MacProof?> proof(String request) async {
    await _reach('proof');
    if (_mac.asking == null || request != '${_mac._requests}') {
      throw const MacRefusal(410);
    }
    return _mac._proof;
  }

  @override
  Future<bool> confirm(String request, List<int> confirmation) async {
    await _reach('confirm');
    final paired = _mac._confirm(confirmation);
    if (paired && _mac.losesConfirmation) throw const MacUnreachable();
    return paired;
  }

  @override
  Future<MacChanges> changes(int since) async {
    await _asPaired('GET since $since');
    return (
      until: _mac.seconds,
      activities: [
        for (final activity in _mac.activities)
          if (activity.changed >= since)
            (
              origin: activity.origins.first,
              start: activity.start,
              sport: activity.sport,
              distanceMeters: activity.distanceMeters,
              duration: activity.duration,
              changed: activity.changed,
            ),
      ],
      deleted: [
        for (final (origin, start, at) in _mac._deleted)
          if (at >= since) (origin: origin, start: start),
      ],
    );
  }

  @override
  Future<String> fetch(Origin origin) async {
    await _asPaired('GET ${origin.source}/${origin.id}', origin);
    return _mac.find(origin.key)?.tcx ?? (throw const MacRefusal(404));
  }

  @override
  Future<MacReply> send(
    Origin origin, {
    required int changed,
    required String tcx,
  }) async {
    await _asPaired('PUT ${origin.source}/${origin.id}', origin);
    return _mac._put(origin, changed, tcx);
  }

  @override
  Future<void> delete(Origin origin, DateTime start) async {
    await _asPaired('DELETE ${origin.source}/${origin.id}', origin);
    if (_mac.find(origin.key) != null) {
      _mac.remove(origin.key);
    } else {
      _mac._deleted.add((origin, start, _mac.seconds));
    }
  }

  @override
  Future<Map<Matched, Said>> details() async {
    await _asPaired('GET details');
    if (!_mac.knowsDetails) throw const MacRefusal(404);
    return {
      for (final matched in Matched.values)
        matched: _mac._details[matched] ?? saysNothing,
    };
  }

  @override
  Future<void> changeDetails(Map<Matched, DetailChange> changes) async {
    await _asPaired('PUT details');
    if (_mac.refusesDetails case final status?) throw MacRefusal(status);
    // As `db/details.rs` does.
    for (final MapEntry(key: matched, value: (:value, :seen))
        in changes.entries) {
      final current = _mac._details[matched] ?? saysNothing;
      if (current.changed != seen) continue;
      if ((value, current.value) case (
        final ZoneChoice zones,
        final ZoneChoice own,
      )) {
        _mac.setDetail(matched, zones.completedBy(own));
      } else {
        _mac.setDetail(matched, value);
      }
    }
  }

  @override
  Future<MacGoals> goals() async {
    await _asPaired('GET goals');
    if (_mac.refusesGoals case final status?) throw MacRefusal(status);
    return _mac._goals;
  }

  Future<void> _aboutEntries(
    String method,
    EntryKind kind, [
    String? id,
  ]) async {
    await _asPaired(
      [method, ' entries/', kind.name, if (id != null) '/$id'].join(),
    );
    if (!_mac.knowsEntries) throw const MacRefusal(404);
    if (_mac.refusesGoals case final status? when kind == EntryKind.goals) {
      throw MacRefusal(status);
    }
    if (_mac.refusesEntry[id] case final status?) throw MacRefusal(status);
  }

  @override
  Future<MacEntries> entries(EntryKind kind) async {
    await _aboutEntries('GET', kind);
    return (
      entries: [
        for (final MapEntry(key: id, value: (:changed, :value))
            in _mac.entriesOf(kind).entries)
          (id: id, changed: changed, value: value),
      ],
      deleted: [..._mac.deletedOf(kind)],
    );
  }

  @override
  Future<void> sendEntry(EntryKind kind, Entry entry) async {
    await _aboutEntries('PUT', kind, entry.id);
    // As `db/synced.rs` does.
    final current = _mac.entriesOf(kind)[entry.id]?.changed ?? -1;
    if (_mac.deletedOf(kind).contains(entry.id) || current >= entry.changed) {
      return;
    }
    // As `db/training_sync.rs` does: what it refers to has to be there first, a run under this name.
    if (kind == EntryKind.sessions) {
      final linked = switch (entry.value['activity']) {
        {'source': final String source, 'id': final String id} => Origin(
          source,
          id,
        ).key,
        _ => null,
      };
      if (!_mac.entriesOf(EntryKind.plans).containsKey(entry.value['plan']) ||
          linked != null &&
              !_mac.activities.any(
                (activity) =>
                    activity.origins.first.key == linked && activity.hasRoute,
              )) {
        throw const MacRefusal(404);
      }
    }
    // Of a plan a goal it does not have is forgotten.
    final forgets =
        kind == EntryKind.plans &&
        !_mac.entriesOf(EntryKind.goals).containsKey(entry.value['goal']);
    _mac.setEntry(
      kind,
      {...entry.value, if (forgets) 'goal': null},
      id: entry.id,
      changed: entry.changed,
    );
  }

  @override
  Future<void> deleteEntry(EntryKind kind, String id) async {
    await _aboutEntries('DELETE', kind, id);
    _mac.deleteEntry(kind, id);
  }

  @override
  Future<List<MacGearChoice>> gearChoices() async {
    await _asPaired('GET gear');
    if (!_mac.knowsEntries) throw const MacRefusal(404);
    if (_mac.refusesChoices case final status?) throw MacRefusal(status);
    return [
      for (final MapEntry(:key, value: (:gear, :changed))
          in _mac.chosen.entries)
        (origin: Origin.of(key), gear: gear, changed: changed),
    ];
  }

  @override
  Future<void> sendGearChoice(MacGearChoice choice) async {
    final (:origin, :gear, :changed) = choice;
    await _asPaired('PUT gear/${origin.source}/${origin.id}');
    if (_mac.refusesEntry[origin.key] case final status?) {
      throw MacRefusal(status);
    }
    // Not one that only has a copy of it.
    final key = origin.key;
    final activity = _mac.find(key);
    if (activity?.origins.first.key != key || !activity!.hasRoute) {
      throw const MacRefusal(404);
    }
    // As `db/gear.rs` does.
    final kind = FakeMac._gearOf(activity);
    if ((_mac.chosen[key]?.changed ?? -1) >= changed ||
        gear != null && !_mac.entriesOf(kind).containsKey(gear)) {
      return;
    }
    _mac.choose(key, gear, changed: changed);
  }

  @override
  Future<List<MacCaption>> captions() async {
    await _asPaired('GET captions');
    if (_mac.refusesCaptions case final status?) throw MacRefusal(status);
    return [
      for (final MapEntry(:key, value: texts) in _mac.captions.entries)
        (origin: Origin.of(key), texts: {...texts}),
    ];
  }

  @override
  Future<void> sendCaption(MacCaption caption) async {
    final (:origin, :texts) = caption;
    await _asPaired('PUT captions/${origin.source}/${origin.id}');
    final key = origin.key;
    if (_mac.refusesEntry[key] case final status?) throw MacRefusal(status);
    final activity = _mac.find(key);
    if (activity?.origins.first.key != key || !activity!.hasRoute) {
      throw const MacRefusal(404);
    }
    // As `db/captions.rs` does.
    for (final MapEntry(key: part, value: (:text, :changed)) in texts.entries) {
      if (part == CaptionPart.effectScore && !_mac.knowsEffectScores) continue;
      if ((_mac.captions[key]?[part]?.changed ?? -1) >= changed) continue;
      _mac.say(key, part, text, changed: changed);
    }
  }

  @override
  Future<List<Segment>> segments() async {
    await _asPaired('GET segments');
    if (_mac.refusesSegments case final status?) throw MacRefusal(status);
    return [
      for (final segment in [
        ..._mac.segments,
      ]..sort((a, b) => a.title.compareTo(b.title)))
        segment.handedOver([
          for (final effort in segment.efforts)
            // Deleting an activity deletes its efforts.
            if (effort.activity == null || _mac.find(effort.activity!) != null)
              effort,
        ]),
    ];
  }

  Future<void> _aboutDailyValues(String method) async {
    await _asPaired('$method daily-values');
    if (_mac.refusesDailyValues case final status?) throw MacRefusal(status);
  }

  @override
  Future<void> sendDailyValues(DateTime readAt, List<WholeDay> days) async {
    await _aboutDailyValues('PUT');
    _mac.sentDays.add([for (final day in days) day.values.day]);
    for (final day in days) {
      _mac.dailyValues[day.values.day] = (readAt, day);
    }
  }

  @override
  Future<void> deleteDailyValues() async {
    await _aboutDailyValues('DELETE');
    _mac.dailyValues.clear();
  }

  Future<void> _aboutReports() async {
    await _mac.onReport?.call();
    if (!_isOpen || !_mac.isReachable) throw const MacUnreachable();
    if (_mac.refusesReports case final status?) throw MacRefusal(status);
  }

  @override
  Future<bool> wantsSync() async {
    // Not among the requests: it is asked again and again beside the exchanges.
    if (!_isOpen || !_mac.isReachable) throw const MacUnreachable();
    if (_mac.token == null || !sameBytes(_token!, _mac.token!)) {
      throw const MacRefusal(401);
    }
    if (!_mac.knowsWishes) throw const MacRefusal(405);
    _mac.questions++;
    final isWanted = _mac.wantsSync;
    _mac.wantsSync = false;
    return isWanted;
  }

  @override
  Future<void> tellProgress(
    String id,
    DateTime startedAt,
    SyncProgress progress,
  ) async {
    await _aboutReports();
    _mac.progress.add((id, progress));
  }

  @override
  Future<void> tellResult(String id, SyncResult result) async {
    await _aboutReports();
    _mac.results.add((id, result));
  }

  @override
  void close() {
    if (_isOpen) _mac.openLinks--;
    _isOpen = false;
  }
}

/// A goal as the desktop app hands it over: 3 runs a week from 2030 on, if nothing else is said.
Map<String, Object?> goalOnMac({
  String name = 'Goal',
  String sport = 'Running',
  String metric = 'count',
  num target = 3,
  bool perActivity = false,
  int? maxDuration,
  String period = 'week',
  int? days,
  bool repeats = true,
  String start = '2030-01-01',
  String? end,
}) => {
  'id': 1,
  'name': name,
  'view': sport,
  'spec': {
    'metric': metric,
    'target': target,
    'perActivity': perActivity,
    'maxDuration': ?maxDuration,
    'period': period,
    'days': ?days,
    'repeat': repeats,
  },
  'start': start,
  'end': end,
  'archived': false,
  'created': 0,
};

/// Stores these goals on the iPhone, each made by [goalOnMac], as if they were made there.
Future<void> ownGoals(
  HealthStore store,
  List<Map<String, Object?>> goals,
) async {
  for (final goal in goals) {
    await EntryStore(store).add(EntryKind.goals, {...goal}..remove('id'));
  }
}

/// The goals of the drafts that are reached.
final reachedInDrafts = [
  goalOnMac(
    name: '150 km jeden Monat',
    sport: 'All',
    metric: 'distance',
    target: 150,
    period: 'month',
    start: '2026-01-01',
  ),
  goalOnMac(
    name: '40 km jede Woche',
    sport: 'All',
    metric: 'distance',
    target: 40,
    start: '2026-10-05',
  ),
  goalOnMac(
    name: '10.000 Schritte jeden Tag',
    sport: 'All',
    metric: 'steps',
    target: 10000,
    period: 'days',
    days: 1,
    start: '2026-11-24',
  ),
];

/// An activity as it comes with the goals.
Map<String, Object?> countedOnMac(
  DateTime start, {
  String sport = 'Running',
  num kilometers = 5,
  int seconds = 3600,
  num climbed = 50,
}) => {
  'view': sport,
  'date': start.millisecondsSinceEpoch ~/ 1000,
  'distance': kilometers,
  'duration': seconds,
  'elevation': climbed,
};

/// A recording as the desktop app hands it over: some points with a position, altitude and heart
/// rate.
String trackOf(
  DateTime start,
  Duration length, {
  double latitude = 0,
  bool withHeartRate = true,
}) => writeTcx(
  Workout(
    id: 'made-up',
    sport: 'running',
    start: start,
    end: start.add(length),
    duration: length,
    sourceId: '',
    sourceName: '',
    route: [
      for (var i = 0; i <= 4; i++)
        RoutePoint(
          time: start.add(length * (i / 4)),
          latitude: latitude,
          longitude: i / 1000,
          altitude: 10,
        ),
    ],
    heartRate: [
      if (withHeartRate)
        for (var i = 0; i <= 4; i++)
          HeartRatePoint(start.add(length * (i / 4)), 120.0 + i),
    ],
  ),
);

/// Works at once, as the clock of a test does not wait for other isolates.
Future<T> atOnce<T>(FutureOr<T> Function() work) async => work();

/// The type of [atOnce] is that of the app.
const Background inTest = atOnce;

/// The access of an app whose user has no Mac.
MacAccess get noMac => (FakeMac()..found = []).access;
