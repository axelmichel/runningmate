import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/gear/gear_store.dart';
import 'package:runningmate_companion/goals/goals.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/training_effect.dart';
import 'package:runningmate_companion/mac/captions.dart';
import 'package:runningmate_companion/mac/daily_store.dart';
import 'package:runningmate_companion/mac/mac_link.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/mac_on_device.dart';
import 'package:runningmate_companion/mac/mac_store.dart';
import 'package:runningmate_companion/map/map_store.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/providers/provider_store.dart';
import 'package:runningmate_companion/segments/segment_store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_health.dart';
import 'fake_mac.dart';

/// As before version 17.
Future<void> _dropPeakEpocs(Database database) async {
  await database.execute('DROP TABLE peak_epocs');
  for (final change in ['deleted', 'changed']) {
    await database.execute('DROP TRIGGER peak_epoc_of_$change');
  }
}

/// What the app uses on the iPhone, as far as it can be tested without one.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('an announced Mac', () {
    MacAddress? address({
      Map<String, String> attributes = const {'id': 'abc', 'v': '1'},
      List<String> hosts = const ['fe80::1', '192.0.2.1', '192.0.2.2'],
    }) => BonjourFinder.addressOf(
      BonsoirService.ignoreNorms(
        name: 'Mac',
        type: BonjourFinder.serviceType,
        port: 50123,
        hostAddresses: hosts,
        attributes: attributes,
      ),
    );

    test('is found by its IPv4 addresses', () {
      final (:id, :hosts, :port) = address()!;
      expect((id, port), ('abc', 50123));
      expect(hosts, ['192.0.2.1', '192.0.2.2']);
    });

    test('is none without an address, an ID or the right version', () {
      expect(address(hosts: const ['fe80::1']), isNull);
      expect(address(attributes: const {'v': '1'}), isNull);
      expect(address(attributes: const {'id': 'abc', 'v': '2'}), isNull);
    });
  });

  test('the keychain keeps the paired Mac', () async {
    FlutterSecureStorage.setMockInitialValues({});
    const keychain = IosKeychain();
    expect(await keychain.read(), isNull);
    await keychain.write(
      const PairedMac(id: 'abc', fingerprint: [1, 2], token: [3, 255]),
    );
    final mac = (await keychain.read())!;
    expect(mac.id, 'abc');
    expect(mac.fingerprint, [1, 2]);
    expect(mac.token, [3, 255]);
    await keychain.delete();
    expect(await keychain.read(), isNull);
  });

  test('summaries from before they had a climb are made again', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final before = HealthStore.onDevice();
    await before.mergeActivities(DateTime(2030), DateTime(2031), [
      workout('a', DateTime(2030, 5, 20, 8)),
    ]);
    await before.summarize('a', isFinal: true);
    final database = await before.database;
    // Without the climb at its end, as version 9 wrote it.
    final column = (await database.query('summaries')).single.entries
        .firstWhere((entry) => '${entry.value}'.startsWith('['))
        .key;
    await database.update('summaries', {column: '[1.0,60,[]]'});
    // Nor what the activities were done with, nor segments, nor daily values that were sent.
    for (final table in [
      'activity_gear',
      'segments',
      'segment_efforts',
      'sent_days',
      'activity_captions',
    ]) {
      await database.execute('DROP TABLE $table');
    }
    await _dropPeakEpocs(database);
    await database.setVersion(9);
    await database.close();

    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    expect(await store.summaries(), isEmpty);
    await store.summarize('a', isFinal: true);
    expect((await store.summaries()).keys, ['a']);
  });

  test('those from before the length of their splits, too', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final before = HealthStore.onDevice();
    await before.mergeActivities(DateTime(2030), DateTime(2031), [
      workout('a', DateTime(2030, 5, 20, 8)),
    ]);
    await before.summarize('a', isFinal: true);
    final database = await before.database;
    await database.execute('DROP TABLE activity_captions');
    await _dropPeakEpocs(database);
    await database.setVersion(13);
    await database.close();

    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    expect(await store.summaries(), isEmpty);
  });

  test('the version before had no shoes and bikes', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final before = await HealthStore.onDevice().database;
    for (final table in [
      'activity_gear',
      'segments',
      'segment_efforts',
      'sent_days',
      'activity_captions',
    ]) {
      await before.execute('DROP TABLE $table');
    }
    await _dropPeakEpocs(before);
    await before.setVersion(10);
    await before.close();
    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    expect(await GearStore(store).choices(), isEmpty);
  });

  test('the version before had no segments', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final before = await HealthStore.onDevice().database;
    for (final table in [
      'segments',
      'segment_efforts',
      'sent_days',
      'activity_captions',
    ]) {
      await before.execute('DROP TABLE $table');
    }
    await _dropPeakEpocs(before);
    await before.setVersion(11);
    await before.close();
    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    final segments = SegmentStore(store);
    expect((await segments.read()).at, isNull);
    expect((await segments.read()).all, isEmpty);
    final start = DateTime(2030, 5, 20, 8);
    await segments.replace([
      SegmentOnMac(1, 'Hill', []).handedOver([
        (activity: 'a', start: start, seconds: 300.5, startKm: 1, endKm: 2.05),
      ]),
    ], at: start);
    final (:all, :at, :isOfMac) = await segments.read();
    expect((all.single.title, at, isOfMac), ('Hill', start, true));
    expect(all.single.efforts.single.seconds, 300.5);
  });

  test('the version before sent no daily values', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final before = await HealthStore.onDevice().database;
    await before.execute('DROP TABLE sent_days');
    await before.execute('DROP TABLE activity_captions');
    await _dropPeakEpocs(before);
    await before.setVersion(12);
    await before.close();
    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    // Nor does it because of the update.
    expect(await DailyStore(store).state(), (
      isOn: false,
      isToDelete: false,
      mayBeThere: false,
      isTooOld: false,
      lastSentAt: null,
      daysSent: 0,
    ));
  });

  test('the version before had no titles', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final before = HealthStore.onDevice();
    await before.mergeActivities(DateTime(2030), DateTime(2031), [
      workout('a', DateTime(2030, 5, 20, 8)),
    ]);
    final database = await before.database;
    await database.execute('DROP TABLE activity_captions');
    await _dropPeakEpocs(database);
    await database.setVersion(14);
    await database.close();
    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    expect((await store.activities()).single.caption, isEmpty);
    await CaptionStore(store).change('a', {CaptionPart.title: 'Hill'});
    expect((await store.activities()).single.caption, {
      CaptionPart.title: 'Hill',
    });
  });

  test(
    'the version before called the minimum heart rate the resting one',
    () async {
      final folder = Directory.systemTemp.createTempSync('runningmate');
      addTearDown(() => folder.deleteSync(recursive: true));
      databaseFactory = databaseFactoryFfiNoIsolate;
      await databaseFactory.setDatabasesPath(folder.path);
      final today = DateTime(2030, 5, 20);
      final before = await HealthStore.onDevice().database;
      await before.delete('profile');
      for (final MapEntry(key: name, :value) in {
        'restingHeartRate': 52,
        'changed_restingHeartRate': 1234,
        'removed_restingHeartRate': 1,
        'matches': 1,
        'matched_at': 5678,
        for (final matched in Matched.values)
          'agreed_${matched.name}': jsonEncode(null),
      }.entries) {
        await before.insert('profile', {'name': name, 'value': value});
      }
      await before.update(
        'profile',
        {'name': 'agreed_restingHeartRate', 'value': '50'},
        where: 'name = ?',
        whereArgs: ['agreed_minimumHeartRate'],
      );
      await _dropPeakEpocs(before);
      await before.setVersion(15);
      await before.close();
      final store = HealthStore.onDevice();
      addTearDown(() async => (await store.database).close());
      final profile = await ProfileStore(store).read(today);
      expect(profile.minimumHeartRate, 52);
      expect(profile.changed, {Matched.minimumHeartRate: 1234});
      expect(profile.removed, {Matched.minimumHeartRate});
      expect(profile.matching.agreed![Matched.minimumHeartRate], 50);
    },
  );

  test('the version before had no peak EPOC', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final before = HealthStore.onDevice();
    await before.mergeActivities(DateTime(2030), DateTime(2031), [
      workout('a', DateTime(2030, 5, 20, 8)),
    ]);
    final database = await before.database;
    await _dropPeakEpocs(database);
    await database.setVersion(16);
    await database.close();
    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    expect(await store.peakEpocs(), isEmpty);
    await store.calculatePeakEpoc('a', HeartRateBasis());
    expect((await store.peakEpocs()).keys, ['a']);
  });

  test('what an earlier version of the app stored stays', () async {
    final folder = Directory.systemTemp.createTempSync('runningmate');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfiNoIsolate;
    await databaseFactory.setDatabasesPath(folder.path);
    final start = DateTime(2030, 5, 20, 8);
    final milliseconds = start.millisecondsSinceEpoch;
    final old = await openDatabase(
      'runningmate.db',
      version: 1,
      onCreate: (database, _) async {
        await database.execute('''
          CREATE TABLE activities (
            source TEXT NOT NULL, id TEXT NOT NULL, sport TEXT NOT NULL,
            start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL, duration_ms INTEGER NOT NULL,
            distance_m INTEGER, energy_kcal INTEGER, source_id TEXT NOT NULL,
            source_name TEXT NOT NULL, is_new INTEGER NOT NULL, heart_rate_source TEXT,
            heart_rate TEXT, route TEXT, PRIMARY KEY (source, id)
          )''');
        await database.execute(
          'CREATE INDEX activities_by_start ON activities (start_ms)',
        );
        await database.execute('''
          CREATE TABLE daily_values (
            day TEXT PRIMARY KEY, resting_heart_rate REAL, hrv_ms REAL, sleep_ms INTEGER,
            weight_kg REAL, vo2max REAL, steps INTEGER
          )''');
        await database.execute(
          'CREATE TABLE state (name TEXT PRIMARY KEY, value INTEGER NOT NULL)',
        );
        await database.insert('activities', {
          'source': 'healthkit',
          'id': 'a',
          'sport': 'running',
          'start_ms': milliseconds,
          'end_ms': milliseconds + 60000,
          'duration_ms': 50000,
          'distance_m': 300,
          'energy_kcal': 20,
          'source_id': watch,
          'source_name': 'Watch',
          'is_new': 1,
          'route': '[[$milliseconds,1,2,null]]',
        });
        await database.insert('daily_values', {
          'day': '2030-05-20',
          'steps': 4321,
        });
        await database.insert('state', {
          'name': 'activities_from',
          'value': milliseconds,
        });
      },
    );
    await old.close();

    final store = HealthStore.onDevice();
    addTearDown(() async => (await store.database).close());
    final activity = (await store.activities()).single;
    expect(
      (activity.id, activity.start, activity.distanceMeters),
      ('a', start, 300),
    );
    expect(activity.energyKcal, 20);
    expect(activity.sourceName, 'Watch');
    expect((activity.inHealth, activity.mac), (true, null));
    expect((await store.route('a'))!.single.latitude, 1);
    expect(await store.heartRate('a'), isNull);
    expect(await store.newIds(), {'a'});
    expect((await store.readSoFar()).activitiesFrom, start);
    // The new parts work: it can be deleted, and stays so on the Mac's word.
    expect(await store.hasFromHealth(), isTrue);
    await store.mergeActivities(DateTime(2030), DateTime(2031), [
      workout('b', start.add(const Duration(days: 1))),
    ]);
    expect([for (final Workout(:id) in await store.activities()) id], ['b']);
    // Its daily values are there, and the course of a day can be stored.
    final day = DateTime(2030, 5, 20);
    expect((await store.days())[day]!.steps, 4321);
    await store.saveDays({
      HealthKind.steps: (from: day, to: null, values: {day: 5000}),
    }, readAt: start);
    await store.saveHours({
      day: [1, 2],
    }, start);
    expect((await store.courses(day, day))[day]!.hours, [1, 2]);
    // And the summary of an activity, which goes with it.
    await store.summarize('b', isFinal: true);
    expect((await store.summaries()).keys, ['b']);
    await store.mergeActivities(DateTime(2030), DateTime(2031), [
      workout('c', start),
    ]);
    expect(await store.summaries(), isEmpty);
    // And so can the details.
    final profile = ProfileStore(store);
    expect((await profile.read(start)).isEmpty, isTrue);
    await profile.save(Profile(today: start, entered: {Detail.weight: 70.5}));
    expect((await profile.read(start))[Detail.weight], 70.5);
    // And the goals of the Mac.
    final mac = MacStore(store);
    expect(await mac.goals(), isNull);
    await mac.setGoals(
      MacGoals.fromJson({
        'goals': [goalOnMac(name: 'Three runs')],
        'activities': [countedOnMac(start)],
      }),
    );
    final goals = (await mac.goals())!;
    expect(goals.goals.single['name'], 'Three runs');
    expect(goals.activities.single.start, start);
    // And what is kept on both, also what was deleted of it.
    final entries = EntryStore(store);
    final id = await entries.add(EntryKind.goals, goalOnMac(name: 'Own'));
    expect((await entries.all(EntryKind.goals)).single.id, id);
    await entries.delete(EntryKind.goals, id);
    final left = await entries.match(EntryKind.goals, (
      entries: [],
      deleted: [],
    ));
    expect(left.changed, isEmpty);
    expect(left.deleted, [id]);
    // And what an activity was done with.
    final gear = GearStore(store);
    final shoes = await entries.add(EntryKind.shoes, {
      'name': 'Blue',
      'weight': null,
      'inUse': true,
    });
    await gear.choose('c', shoes);
    expect((await gear.choices())['c']!.gear, shoes);
    // And the map; a picture goes with its activity.
    final map = MapStore(store);
    expect(await map.loads(), isNull);
    await map.saveLoads(true);
    expect(await map.loads(), isTrue);
    const tile = (zoom: 14, x: 1, y: 2);
    await map.saveTile(tile, Uint8List.fromList([1, 2]));
    expect(await map.tile(tile), [1, 2]);
    final route = [RoutePoint(time: start, latitude: 1, longitude: 2)];
    await store.saveRoute('c', route);
    await map.savePreview('c', 'light', Uint8List(3), route: route);
    expect(await map.preview('c', 'light'), hasLength(3));
    await store.mergeActivities(DateTime(2030), DateTime(2031), [
      workout('d', start),
    ]);
    expect(await map.preview('c', 'light'), isNull);
    // And the providers, with what they have of the activities.
    final providers = ProviderStore(store);
    expect(await providers.all(), isEmpty);
    final row = (
      settings: TransferSettings.initial(start),
      listedAt: start,
      syncedAt: null,
    );
    await providers.save('test', row);
    final stored = (await providers.all())['test']!;
    expect(stored.settings.since, row.settings.since);
    expect(stored.settings.sports, row.settings.sports);
    expect((stored.listedAt, stored.syncedAt), (start, null));
    final kept = (await providers.missingAt('test')).single;
    await providers.setUploaded('test', kept, HowThere.uploaded, at: start);
    expect(await providers.missingAt('test'), isEmpty);
    expect((await store.activities()).single.copies, [
      (place: 'test', how: HowThere.uploaded, at: start, app: ''),
    ]);
  });
}
