import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/gear/gear.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/entry_store.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'provider_setup.dart';

/// Shoes and bikes, and what the activities were done with, as iPhone and Mac exchange them, with
/// both in memory.
void main() {
  late ProviderSetup app;
  late FakeMac mac;
  late DateTime morning;

  setUp(() {
    app = ProviderSetup()..mac.pair();
    mac = app.mac;
    morning = app.morning;
    app.addRun('a', morning);
  });

  MacController controller() => app.macController;

  Future<SyncDone> sync() async {
    app.now = app.now.add(const Duration(minutes: 1));
    final done = await controller().readAndSync();
    // Until what arrived is counted.
    await pumpEventQueue();
    return done! as SyncDone;
  }

  Workout activity([String id = 'a']) =>
      app.shown.allActivities.singleWhere((activity) => activity.id == id);

  Gear gear(String name) =>
      [for (final kind in GearKind.values) ...controller().gear.of(kind)]
          .singleWhere((gear) => gear.name == name);

  /// Adds it on the iPhone, and tells the Mac.
  Future<Gear> add(String name, [GearKind kind = GearKind.shoes]) async {
    await controller().gear.save(kind, name: name, weight: null, isInUse: true);
    await pumpEventQueue();
    await sync();
    return gear(name);
  }

  /// Chosen on the iPhone.
  Future<void> choose(String? name, [String id = 'a']) async {
    await controller().gear.choose(
      activity(id),
      name == null ? null : gear(name),
    );
    // Until the Mac was told.
    await pumpEventQueue();
  }

  String? chosen([String id = 'a']) =>
      controller().gear.chosenFor(activity(id))?.name;

  /// Both say that the activity was done with this, each counts the kilometres for it, and nothing
  /// is left to say.
  Future<void> expectSettled(
    String? name, {
    String id = 'a',
    String? there,
    double kilometers = 5,
  }) async {
    final key = there ?? Origin.of(id).key;
    for (var i = 0; i < 2; i++) {
      expect(chosen(id), name);
      final onMac = mac.chosen[key]?.gear;
      expect(onMac, name == null ? null : gear(name).id);
      for (final kind in GearKind.values) {
        for (final one in controller().gear.of(kind)) {
          final expected = one.name == name ? kilometers : 0;
          expect(controller().gear.kilometers(one), expected, reason: one.name);
          expect(mac.kilometersOf(one.id), expected, reason: one.name);
        }
      }
      mac.requests.clear();
      expect((await sync()).hasGear, isTrue);
      expect(
        mac.requests.where((request) => !request.startsWith('GET')),
        isEmpty,
      );
    }
  }

  group('what an activity was done with', () {
    test('goes to the Mac, and the kilometres move with it', () async {
      await add('Blue');
      await add('Trail');
      await expectSettled(null);
      for (final name in ['Blue', 'Trail', null, 'Blue']) {
        await choose(name);
        await sync();
        await expectSettled(name);
      }
    });

    test('is counted while it goes to the Mac', () async {
      app.addRun('b', morning.subtract(const Duration(days: 1)));
      await add('Blue');
      mac.isReachable = false;
      await choose('Blue');
      await choose('Blue', 'b');
      await controller().sync();
      mac.isReachable = true;
      final counted = <SyncProgress?>[];
      mac.onRequest = (request) {
        if (request.startsWith('PUT gear')) counted.add(controller().progress);
      };
      await sync();
      expect(counted, [
        for (final done in [0, 1])
          (phase: SyncPhase.gear, done: done, total: 2),
      ]);
    });

    test('comes from the Mac, and the kilometres move with it', () async {
      final ids = {
        for (final name in ['Blue', 'Trail'])
          name: mac.setGear(EntryKind.shoes, name),
      };
      await sync();
      await expectSettled(null);
      for (final name in ['Blue', 'Trail', null, 'Blue']) {
        mac.choose('a', ids[name]);
        await sync();
        await expectSettled(name);
      }
    });

    test('of two choices the later one counts, on whatever device', () async {
      await add('Blue');
      await add('Trail');
      for (final hereFirst in [true, false]) {
        app.now = app.now.add(const Duration(hours: 1));
        void there() => mac.choose('a', gear('Trail').id);
        mac.isReachable = false;
        if (!hereFirst) there();
        app.now = app.now.add(const Duration(minutes: 1));
        await choose('Blue');
        app.now = app.now.add(const Duration(minutes: 1));
        if (hereFirst) there();
        mac.isReachable = true;
        await sync();
        await expectSettled(hereFirst ? 'Trail' : 'Blue');
        await choose(null);
        await sync();
      }
    });

    test('of two choices at the same time that of the Mac counts', () async {
      await add('Blue');
      await add('Trail');
      mac.isReachable = false;
      await choose('Blue');
      mac
        ..isReachable = true
        ..choose('a', gear('Trail').id);
      await sync();
      await expectSettled('Trail');
    });

    test('counts though the clock of the Mac is ahead', () async {
      await add('Blue');
      await add('Trail');
      mac.choose('a', gear('Trail').id, changed: mac.seconds + 5000);
      await sync();
      await choose('Blue');
      await sync();
      await expectSettled('Blue');
      // Choosing the same says nothing.
      final changed = mac.chosen['a']!.changed;
      await choose('Blue');
      await sync();
      expect(mac.chosen['a']!.changed, changed);
    });

    test('arrives on both for different activities at once', () async {
      app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
      await add('Blue');
      await choose('Blue');
      mac.choose('b', gear('Blue').id);
      await sync();
      expect([chosen(), chosen('b')], ['Blue', 'Blue']);
      expect(controller().gear.kilometers(gear('Blue')), 12);
      expect(mac.kilometersOf(gear('Blue').id), 12);
    });

    test('is a bike for a ride and shoes for a walk', () async {
      app
        ..addRun('ride', DateTime(2030, 5, 19, 8), sport: 'biking')
        ..addRun('walk', DateTime(2030, 5, 18, 8), sport: 'walking');
      await add('Blue');
      await add('Road', GearKind.bikes);
      final offered = {
        for (final id in ['a', 'ride', 'walk'])
          id: [
            for (final one in controller().gear.offeredFor(activity(id)))
              one.name,
          ],
      };
      expect(offered, {
        'a': ['Blue'],
        'ride': ['Road'],
        'walk': ['Blue'],
      });
      await choose('Road', 'ride');
      await sync();
      await expectSettled('Road', id: 'ride');
    });

    test('is known for an activity that came from the Mac', () async {
      app.health.allWorkouts.clear();
      mac.add(const Origin('garmin', '7'), morning);
      final id = mac.setGear(EntryKind.shoes, 'Blue');
      mac.choose('garmin/7', id);
      await sync();
      await expectSettled('Blue', id: 'garmin/7');
      await choose(null, 'garmin/7');
      await sync();
      await expectSettled(null, id: 'garmin/7');
    });

    test('goes along when Apple Health gets what came from the Mac', () async {
      app.health.allWorkouts.clear();
      mac.add(
        const Origin('garmin', '7'),
        morning,
        tcx: trackOf(morning, hour, withHeartRate: false),
      );
      await add('Blue');
      await choose('Blue', 'garmin/7');
      app.addRun('a', morning);
      await sync();
      expect(await app.ids(), {'a'});
      await expectSettled('Blue', there: 'garmin/7');
    });

    test('goes to the one the Mac has from another source', () async {
      mac.add(
        const Origin('garmin', '7'),
        morning,
        tcx: trackOf(morning, hour, withHeartRate: false),
      );
      await add('Blue');
      expect(mac.activities, hasLength(1));
      await choose('Blue');
      await sync();
      await expectSettled('Blue', there: 'garmin/7');
    });

    for (final ownFirst in [true, false]) {
      test('is that of the activity itself, not of a copy only the Mac '
          'has${ownFirst ? '' : ', in any order'}', () async {
        await sync();
        app.one.add('7', morning);
        await app.connect(app.one);
        await app.controller.readAll();
        await sync();
        expect((await app.copies()).keys, contains('test'));
        await add('Blue');
        await add('Trail');
        final choices = [('a', 'Blue'), ('test/7', 'Trail')];
        for (final (key, name) in ownFirst ? choices : choices.reversed) {
          mac.choose(key, gear(name).id);
        }
        await sync();
        await sync();
        expect(chosen(), 'Blue');
        expect(mac.chosen['test/7']!.gear, gear('Trail').id);
      });
    }

    test('is that of a copy only the Mac has, if it is the only one', () async {
      await sync();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.controller.readAll();
      await sync();
      await add('Blue');
      mac.choose('test/7', gear('Blue').id);
      await sync();
      expect(chosen(), 'Blue');
      expect(controller().gear.kilometers(gear('Blue')), 5);
    });

    test('is known for one the Mac has from another source', () async {
      mac.add(
        const Origin('garmin', '7'),
        morning,
        tcx: trackOf(morning, hour, withHeartRate: false),
      );
      final id = mac.setGear(EntryKind.shoes, 'Blue');
      mac.choose('garmin/7', id);
      await sync();
      expect(await app.ids(), {'a'});
      await expectSettled('Blue', there: 'garmin/7');
      await choose(null);
      await sync();
      await expectSettled(null, there: 'garmin/7');
    });
  });

  group('first exchange:', () {
    test('the same shoes on both are there once, with the choices '
        'of both', () async {
      app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
      await sync();
      await controller().disconnect();
      await add2(app, ' Blue ');
      await choose(' Blue ');
      final id = mac.setGear(EntryKind.shoes, 'Blue');
      mac.choose('b', id);
      mac.pair();
      app.start();
      await controller().open();
      for (var i = 0; i < 2; i++) {
        await sync();
        expect(mac.entriesOf(EntryKind.shoes).keys, [id]);
        expect(controller().gear.of(GearKind.shoes).single.id, id);
        expect(mac.chosen['a']!.gear, id);
        final only = controller().gear.of(GearKind.shoes).single;
        expect(controller().gear.kilometers(only), 12);
        expect(mac.kilometersOf(id), 12);
      }
    });

    test('shoes and a bike of the same name are two', () async {
      mac.setGear(EntryKind.shoes, 'Blue');
      await add2(app, 'Blue', GearKind.bikes);
      await sync();
      expect(mac.entriesOf(EntryKind.shoes), hasLength(1));
      expect(mac.entriesOf(EntryKind.bikes), hasLength(1));
      expect(controller().gear.count, 2);
    });

    test('other names are other shoes', () async {
      mac.setGear(EntryKind.shoes, 'Blue');
      await add('blue');
      expect(controller().gear.count, 2);
      expect(mac.entriesOf(EntryKind.shoes), hasLength(2));
    });
  });

  group('shoes', () {
    test('that are changed on one are changed on the other', () async {
      final id = (await add('Blue')).id;
      await choose('Blue');
      await controller().gear.save(
        GearKind.shoes,
        gear: gear('Blue'),
        name: 'Red',
        weight: null,
        isInUse: false,
      );
      await sync();
      expect(mac.entriesOf(EntryKind.shoes)[id]!.value, {
        'name': 'Red',
        'weight': null,
        'inUse': false,
      });
      // Not in use, they keep what was done with them.
      await expectSettled('Red');
      mac.setGear(EntryKind.shoes, 'Green', id: id);
      await sync();
      expect(gear('Green').isInUse, isTrue);
      await expectSettled('Green');
    });

    test('deleted here are gone there, and their activities have '
        'none', () async {
      await add('Blue');
      await add('Trail');
      await choose('Blue');
      await sync();
      final changed = mac.chosen['a']!.changed;
      await controller().gear.delete(gear('Blue'));
      expect(chosen(), isNull);
      await sync();
      expect(mac.entriesOf(EntryKind.shoes).keys, [gear('Trail').id]);
      // That was no choice: one made before still counts.
      expect(mac.chosen['a'], (gear: null, changed: changed));
      await expectSettled(null);
      await choose('Trail');
      await sync();
      await expectSettled('Trail');
    });

    test('deleted there are gone here, though chosen since', () async {
      await add('Blue');
      final id = gear('Blue').id;
      mac.deleteEntry(EntryKind.shoes, id);
      mac.isReachable = false;
      await choose('Blue');
      mac.isReachable = true;
      await sync();
      expect(controller().gear.count, 0);
      await expectSettled(null);
    });
  });

  group('another sport', () {
    test('drops the choice without the Mac, too, for good', () async {
      await add('Blue');
      mac.isReachable = false;
      await choose('Blue');
      for (final (sport, name) in [('biking', null), ('running', null)]) {
        app.health.allWorkouts = [
          workout('a', morning, sport: sport, distanceMeters: 5000),
        ];
        await app.shown.refresh();
        await pumpEventQueue();
        expect((activity().sport, chosen()), (sport, name));
      }
    });

    test('drops the choice, unless both take shoes', () async {
      await add('Blue');
      await add('Road', GearKind.bikes);
      await choose('Blue');
      await sync();
      Future<void> become(String sport) async {
        app.now = app.now.add(const Duration(hours: 1));
        app.health.allWorkouts = [
          workout('a', morning, sport: sport, distanceMeters: 5000),
        ];
        await sync();
      }

      await become('walking');
      expect(activity().sport, 'walking');
      await expectSettled('Blue');
      await become('biking');
      await expectSettled(null);
      // It does not come back with the sport.
      await become('running');
      await expectSettled(null);
    });
  });

  group('an activity', () {
    test('that is deleted takes its choice with it', () async {
      app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
      await add('Blue');
      await choose('Blue');
      await choose('Blue', 'b');
      await sync();
      app.lose('a');
      await sync();
      expect(await app.ids(), {'b'});
      expect(mac.chosen.keys, ['b']);
      expect(controller().gear.kilometers(gear('Blue')), 7);
      expect(await (await app.store.database).query('activity_gear'), [
        containsPair('id', 'b'),
      ]);
    });

    test('that was written again with other values keeps it', () async {
      await add('Blue');
      await choose('Blue');
      await sync();
      app
        ..lose('a')
        ..addRun('again', morning, meters: 9000);
      await sync();
      expect(await app.ids(), {'again'});
      await expectSettled('Blue', id: 'again', kilometers: 9);
    });

    test('replaced by the better version of a provider keeps it', () async {
      app.health.allRoutes.clear();
      await add('Blue');
      await app.connect(app.one);
      await choose('Blue');
      mac.isReachable = false;
      app.one.add('7', morning);
      app.now = app.now.add(const Duration(minutes: 1));
      await app.controller.readAll();
      expect(await controller().readAndSync(), isA<MacNotReached>());
      expect(await app.ids(), {'test/7'});
      expect(chosen('test/7'), 'Blue');
      expect(controller().gear.kilometers(gear('Blue')), 5);
    });

    test('of two versions with a choice the later one counts', () async {
      await add('Blue');
      await add('Trail');
      final database = await app.store.database;
      for (final (fromTime, toTime, kept) in [
        (5, 9, 'Trail'),
        (9, 5, 'Blue'),
      ]) {
        await database.delete('activity_gear');
        for (final (id, name, time) in [
          ('from', 'Blue', fromTime),
          ('a', 'Trail', toTime),
        ]) {
          await database.insert('activity_gear', {
            'source': 'healthkit',
            'id': id,
            'gear': gear(name).id,
            'changed_s': time,
          });
        }
        final batch = database.batch();
        HealthStore.moveCopies(batch, 'from', 'a');
        await batch.commit();
        await controller().gear.load();
        expect(chosen(), kept);
        expect(await database.query('activity_gear'), hasLength(1));
      }
    });

    test('the Mac does not have waits, and that is no error', () async {
      await add('Blue');
      app.addRun('indoors', DateTime(2030, 5, 19, 8), hasRoute: false);
      await sync();
      // It waits on the Mac for its route.
      expect(activity('indoors').mac!.state, MacState.needsRoute);
      await choose('Blue', 'indoors');
      mac.requests.clear();
      expect((await sync()).hasGear, isTrue);
      expect(mac.requests, isNot(contains(startsWith('PUT gear'))));
      expect(chosen('indoors'), 'Blue');

      // Nor if the Mac lost it since.
      await choose('Blue');
      mac.activities.clear();
      mac.chosen.clear();
      expect((await sync()).hasGear, isTrue);
      expect(mac.requests, contains('PUT gear/healthkit/a'));
      expect(chosen(), 'Blue');
    });

    test('only the Mac has is no trouble', () async {
      await add('Blue');
      mac.choose('garmin/99', gear('Blue').id);
      await choose('Blue');
      expect((await sync()).hasGear, isTrue);
      expect(chosen(), 'Blue');
      expect(controller().gear.kilometers(gear('Blue')), 5);
    });
  });

  group('without an answer of the Mac:', () {
    test('an older app there is no error, and nothing is lost', () async {
      mac.knowsEntries = false;
      await add('Blue');
      await choose('Blue');
      expect((await sync()).hasGear, isTrue);
      expect(controller().gear.isShared, isFalse);
      expect(chosen(), 'Blue');
      mac.knowsEntries = true;
      await sync();
      expect(controller().gear.isShared, isTrue);
      await expectSettled('Blue');
    });

    test('an error with one does not keep back the others', () async {
      app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
      await add('Blue');
      mac.refusesEntry['a'] = 500;
      await choose('Blue');
      await choose('Blue', 'b');
      final done = await sync();
      expect((done.hasGear, done.hasGoals), (false, true));
      expect(mac.chosen.keys, ['b']);
      mac.refusesEntry.clear();
      expect((await sync()).hasGear, isTrue);
      expect(mac.chosen, hasLength(2));
    });

    for (final request in [
      'GET entries/shoes',
      'GET entries/bikes',
      'GET gear',
    ]) {
      test('an error of $request leaves everything as it is', () async {
        await add('Blue');
        await choose('Blue');
        for (final error in [const MacRefusal(500), const MacUnreachable()]) {
          mac.onRequest = (asked) {
            if (asked == request) throw error;
          };
          expect((await sync()).hasGear, isFalse);
          expect(chosen(), 'Blue');
        }
        mac.onRequest = null;
        await sync();
        await expectSettled('Blue');
      });
    }

    test('shoes it does not take are said, but the bikes are '
        'exchanged', () async {
      final id = (await add('Blue')).id;
      app.now = app.now.add(const Duration(hours: 1));
      mac.refusesEntry[id] = 422;
      await controller().gear.save(
        GearKind.shoes,
        gear: gear('Blue'),
        name: 'Red',
        weight: null,
        isInUse: true,
      );
      mac.setGear(EntryKind.bikes, 'Road');
      expect((await sync()).hasGear, isFalse);
      expect(gear('Road').kind, GearKind.bikes);
    });

    for (final request in ['GET gear', 'PUT gear/healthkit/a']) {
      test('a disconnection noticed at $request counts', () async {
        await add('Blue');
        await choose('Blue');
        await sync();
        mac.isReachable = false;
        await choose(null);
        mac
          ..isReachable = true
          ..onRequest = (asked) {
            if (asked == request) throw const MacRefusal(401);
          };
        app.now = app.now.add(const Duration(minutes: 1));
        expect(await controller().readAndSync(), isA<DisconnectedByMac>());
      });
    }
  });

  test('every change is told at once', () async {
    await add('Blue');
    mac.requests.clear();
    await choose('Blue');
    await pumpEventQueue();
    expect(mac.requests, contains('PUT gear/healthkit/a'));
    mac.requests.clear();
    await controller().gear.delete(gear('Blue'));
    await pumpEventQueue();
    expect(mac.requests, contains(startsWith('DELETE entries/shoes/')));
  });

  test('everything is there without the Mac after a start', () async {
    await add('Blue');
    await choose('Blue');
    mac.isReachable = false;
    app.start();
    await controller().open();
    // Also before Apple Health was read.
    expect(controller().gear.count, 1);
    await app.shown.refresh();
    await pumpEventQueue();
    expect(chosen(), 'Blue');
    expect(controller().gear.kilometers(gear('Blue')), 5);
    // Another activity that is read is counted at once.
    app.addRun('b', DateTime(2030, 5, 20, 11), meters: 7000);
    await app.shown.refresh();
    await choose('Blue', 'b');
    app.lose('a');
    await app.shown.refresh();
    await pumpEventQueue();
    expect(controller().gear.kilometers(gear('Blue')), 7);
  });

  test('what a later version added stays when it is changed here', () async {
    final id = mac.setEntry(EntryKind.shoes, {
      'name': 'Blue',
      'inUse': true,
      'later': 1,
    });
    await sync();
    await controller().gear.save(
      GearKind.shoes,
      gear: gear('Blue'),
      name: 'Red',
      weight: null,
      isInUse: true,
    );
    final entry = (await EntryStore(app.store).all(EntryKind.shoes)).single;
    expect(
      (entry.id, entry.value['name'], entry.value['later']),
      (id, 'Red', 1),
    );
  });

  test('is there once an exchange is done, with nothing else new', () async {
    await sync();
    mac.setGear(EntryKind.shoes, 'Blue');
    await controller().sync();
    expect(controller().gear.count, 1);
  });

  test('belongs to no Mac after disconnecting', () async {
    await add('Blue');
    expect(controller().gear.isShared, isTrue);
    await controller().disconnect();
    expect(controller().gear.isShared, isFalse);
  });

  test('an error while following the activities is caught up on', () async {
    await add('Blue');
    await choose('Blue');
    final database = await app.store.database;
    await database.execute('ALTER TABLE activity_gear RENAME TO away');
    app.addRun('b', DateTime(2030, 5, 20, 11), meters: 7000);
    await app.shown.refresh();
    await pumpEventQueue();
    await database.execute('ALTER TABLE away RENAME TO activity_gear');
    await database.update('activity_gear', {'id': 'b'});
    await app.shown.refresh();
    await pumpEventQueue();
    expect(chosen('b'), 'Blue');
  });

  test('nothing follows once it is closed', () async {
    await add('Blue');
    final gears = controller().gear;
    final reading = gears.load();
    controller().dispose();
    await reading;
    expect(() => gears.addListener(() {}), throwsA(isA<FlutterError>()));
  });

  test('an entry this version cannot use is kept and skipped', () async {
    final id = mac.setEntry(EntryKind.shoes, {'name': 'Later', 'state': 2});
    mac.setGear(EntryKind.shoes, ' ');
    await add('Blue');
    expect(controller().gear.count, 1);
    expect([
      for (final entry in await EntryStore(app.store).all(EntryKind.shoes))
        entry.id,
    ], contains(id));
  });
}

/// Adds it on the iPhone without telling the Mac.
Future<void> add2(
  ProviderSetup app,
  String name, [
  GearKind kind = GearKind.shoes,
]) async {
  await EntryStore(app.store)
      .add(kind.entries, {'name': name, 'weight': null, 'inUse': true});
  await app.macController.gear.load();
}
