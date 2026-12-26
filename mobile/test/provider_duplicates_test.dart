import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/providers/provider_controller.dart';
import 'package:runningmate_companion/providers/provider_store.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'provider_setup.dart';

/// The same recording from several places, and deleted ones, with the test provider.
void main() {
  late ProviderSetup app;
  late DateTime morning;
  setUp(() {
    app = ProviderSetup();
    morning = app.morning;
  });
  const loads = ProviderSetup.loads;

  group('duplicates', () {
    test('what is in Apple Health, too, is there once', () async {
      app.one.add('7', morning);
      app.addRun('a', morning.add(const Duration(minutes: 3)), meters: 5040);
      await app.connect(app.one);
      await app.sync();
      // The provider came first, and Apple Health has no more.
      expect(await app.ids(), {'test/7'});
      expect(await app.copies(), {
        'test': HowThere.imported,
        'healthkit': HowThere.there,
      });
      expect(app.shown.access, HealthAccess.given);
      // A complete one needs no comparison.
      expect(app.health.routeReads, 0);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      // Earlier activities are not read anew each time.
      app.health.workoutRanges.clear();
      await app.sync();
      expect(app.health.workoutRanges, hasLength(1));
    });

    test('one that was here first stays, and is not loaded', () async {
      app.addRun('a', morning);
      await app.shown.refresh();
      app.one.add('7', morning.add(const Duration(minutes: 3)), meters: 5040);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'a'});
      expect(await app.copies(), {'test': HowThere.there});
      expect(loads(app.one), isEmpty);
    });

    for (final (name, minutes, meters) in [
      ('another start', 11, 5000),
      ('another distance', 0, 5051),
    ]) {
      test('$name makes two', () async {
        app.addRun('a', morning);
        app.one.add(
          '7',
          morning.add(Duration(minutes: minutes)),
          meters: meters,
        );
        await app.connect(app.one);
        await app.sync();
        expect(await app.ids(), {'a', 'test/7'});
      });
    }

    for (final (name, first, second, secondWins) in [
      (
        'route and heart rate win over a route',
        (true, false),
        (true, true),
        true,
      ),
      ('a route wins over heart rate', (false, true), (true, false), true),
      ('heart rate wins over nothing', (false, false), (false, true), true),
      ('equal ones leave the first', (true, false), (true, false), false),
      ('heart rate loses against a route', (true, false), (false, true), false),
      ('less does not win', (true, true), (false, true), false),
    ]) {
      test('$name: Apple Health, then the provider', () async {
        app.addRun('a', morning, hasRoute: first.$1, hasHeartRate: first.$2);
        await app.shown.refresh();
        app.one.add('7', morning, hasRoute: second.$1, hasHeartRate: second.$2);
        await app.connect(app.one);
        for (var i = 0; i < 2; i++) {
          await app.sync();
          expect(await app.ids(), {secondWins ? 'test/7' : 'a'});
          expect((await app.copies()).keys, contains('test'));
        }
        expect(loads(app.one), isEmpty);
      });

      test('$name: the provider, then Apple Health', () async {
        app.one.add('7', morning, hasRoute: first.$1, hasHeartRate: first.$2);
        await app.connect(app.one);
        app.addRun('a', morning, hasRoute: second.$1, hasHeartRate: second.$2);
        for (var i = 0; i < 2; i++) {
          await app.sync();
          expect(await app.ids(), {secondWins ? 'a' : 'test/7'});
        }
        expect(loads(app.one), isEmpty);
        final details = await app.shown.details(
          (await app.store.activities()).single,
        );
        expect((
          details.hasRoute,
          details.hasHeartRate,
        ), secondWins ? second : first);
      });
    }

    test('the route that Apple Health gets later wins, too', () async {
      app.one.add('7', morning, hasRoute: false);
      app.addRun('a', morning, hasRoute: false);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      app.health.allRoutes.add(route(morning, hour));
      for (var i = 0; i < 2; i++) {
        await app.sync();
        expect(await app.ids(), {'a'});
        expect(await app.copies(), {'test': HowThere.imported});
      }
      expect(loads(app.one), isEmpty);
    });

    test('only the same recording is compared', () async {
      app.one.add('7', morning, hasRoute: false);
      await app.connect(app.one);
      app.addRun('a', morning);
      app.addRun('later', DateTime(2030, 5, 20, 12));
      await app.sync();
      expect(await app.ids(), {'a', 'later'});
      expect(app.health.routeReads, 1);
    });

    test(
      'also of long ago, when Apple Health is read the first time',
      () async {
        final long = DateTime(2030, 2);
        app.one
          ..add('7', long, hasRoute: false)
          ..add('8', DateTime(2030, 2, 2));
        app.addRun('a', long);
        app.addRun(
          'b',
          DateTime(2030, 2, 2),
          meters: 6000,
          sourceId: app.one.app,
        );
        await app.connect(app.one);
        await app.change(
          app.one,
          (settings) => settings.copyWith(since: DateTime(2030)),
        );
        await app.sync();
        expect(await app.ids(), {'a', 'test/8'});
      },
    );

    test("what the provider's app wrote to Apple Health is left out", () async {
      // Even if its distance is another one, and if it has more.
      app.addRun('b', morning, meters: 6000, sourceId: app.one.app);
      await app.shown.refresh();
      expect(await app.ids(), {'b'});
      app.one.add('7', morning, hasRoute: false);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      final noon = DateTime(2030, 5, 20, 12);
      app.one.add('8', noon, hasRoute: false);
      app.addRun('c', noon, meters: 6000, sourceId: app.one.app);
      app.addRun('d', noon, meters: 5000, sourceId: app.one.app);
      await app.sync();
      expect(await app.ids(), {'test/7', 'test/8'});
    });

    test('that goes, too, if the provider has more than the watch', () async {
      app.addRun('a', morning, hasRoute: false);
      app.addRun('b', morning, sourceId: app.one.app);
      await app.shown.refresh();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
    });

    test('that stays if the provider does not have it', () async {
      app.addRun('b', morning, sourceId: app.one.app);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'b'});
    });

    test('that stays if the sport is not transferred', () async {
      app.addRun('b', morning, sport: 'walking', sourceId: app.one.app);
      app.one.add('7', morning, sport: 'walking');
      await app.connect(app.one);
      await app.shown.refresh();
      await app.sync();
      await app.sync();
      expect(await app.ids(), {'b'});
      expect(await app.copies(), {'test': HowThere.there});
    });

    test(
      'an upload that comes back through Apple Health is left out',
      () async {
        app.addRun('a', morning);
        await app.connect(app.one);
        await app.exportTo(app.one);
        await app.sync();
        expect(app.one.uploads, hasLength(1));
        app.addRun('b', morning, sourceId: app.one.app);
        await app.sync();
        expect(await app.ids(), {'a'});
      },
    );

    test("of a watch and the provider's app the watch stays", () async {
      app.addRun('b', morning, sourceId: app.one.app);
      app.addRun('a', morning);
      await app.shown.refresh();
      expect(await app.ids(), {'a', 'b'});
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'a'});
      expect(await app.copies(), {
        'test': HowThere.there,
        'healthkit': HowThere.there,
      });
    });

    test('the same from three sources is there once', () async {
      app.one.add('7', morning);
      app.two.add('9', morning);
      app.addRun('a', morning);
      for (final provider in [app.one, app.two]) {
        await app.connect(provider);
        await app.exportTo(provider);
      }
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect(await app.copies(), {
        'test': HowThere.imported,
        'second': HowThere.there,
        'healthkit': HowThere.there,
      });
      expect([...app.one.uploads.keys, ...app.two.uploads.keys], isEmpty);
      expect(
        app.controller
            .at(app.two.provider, app.shown.allActivities.single)!
            .state,
        AtProvider.there,
      );
    });

    test('the best of three wins, and stands for all', () async {
      app.one.add('7', morning, hasRoute: false, hasHeartRate: false);
      app.two.add('9', morning, hasHeartRate: false);
      app.addRun('a', morning);
      await app.connect(app.one);
      await app.connect(app.two);
      for (var i = 0; i < 2; i++) {
        await app.sync();
        expect(await app.ids(), {'a'});
        expect((await app.copies()).keys, {'test', 'second'});
      }
      expect([...loads(app.one), ...loads(app.two)], isEmpty);
    });

    test('one that replaces a new one is new', () async {
      app.addRun('old', DateTime(2030, 5));
      await app.shown.comeBack();
      await app.shown.leave();
      app.now = app.now.add(hour);
      await app.shown.comeBack();
      app.addRun('a', morning, hasRoute: false);
      await app.shown.refresh();
      expect(app.shown.newIds, {'a'});
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      expect(app.shown.newIds, {'test/7'});
    });

    test('of several copies in Apple Health one can go', () async {
      app.one.add('7', morning);
      app.addRun('a', morning);
      app.addRun('b', morning.add(const Duration(minutes: 3)), sourceId: other);
      app.addRun('other', DateTime(2030, 5, 19));
      await app.connect(app.one);
      await app.sync();
      app.lose('a');
      await app.sync();
      expect(await app.ids(), {'test/7', 'other'});
      final run = app.shown.allActivities.singleWhere((a) => a.id == 'test/7');
      expect(run.copies.map((copy) => copy.place), {'test', 'healthkit'});
      app.lose('b');
      await app.sync();
      expect(await app.ids(), {'other'});
    });

    for (final (name, meters) in [('', 5000), (' with other values', 5600)]) {
      test('a copy written again$name is one', () async {
        app.one.add('7', morning);
        app.addRun('a', morning, sourceId: app.one.app);
        await app.connect(app.one);
        await app.sync();
        app
          ..lose('a')
          ..addRun('b', morning, meters: meters, sourceId: app.one.app);
        for (var i = 0; i < 2; i++) {
          await app.sync();
          expect(await app.ids(), {'test/7'});
          expect((await app.copies()).keys, {'test', 'healthkit'});
        }
      });

      test("what stays of the provider's app, written again$name", () async {
        app.addRun('a', morning, sport: 'walking', sourceId: app.one.app);
        app.addRun('other', DateTime(2030, 5, 19));
        app.one.add('7', morning, sport: 'walking');
        await app.connect(app.one);
        await app.shown.refresh();
        await app.sync();
        app
          ..lose('a')
          ..addRun(
            'b',
            morning,
            meters: meters,
            sport: 'walking',
            sourceId: app.one.app,
          );
        for (var i = 0; i < 2; i++) {
          await app.sync();
          expect(await app.ids(), {'b', 'other'});
          final walk = app.shown.allActivities.singleWhere((a) => a.id == 'b');
          expect(walk.copies.map((copy) => copy.place), ['test']);
        }
      });
    }

    test('a copy takes over from the one that stood for it', () async {
      // Its distance is another one, so that only this says that both are the same.
      app.addRun('a', morning);
      app.addRun('b', morning, meters: 5600, sourceId: app.one.app);
      app.addRun('other', DateTime(2030, 5, 19));
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.shown.refresh();
      await app.sync();
      expect(await app.ids(), {'a', 'other'});
      app.lose('a');
      for (var i = 0; i < 2; i++) {
        await app.sync();
        expect(await app.ids(), {'b', 'other'});
      }
      final run = app.shown.allActivities.singleWhere((a) => a.id == 'b');
      expect(run.copies.map((copy) => copy.place), ['test']);
    });

    for (final imports in [true, false]) {
      test("the provider's app wrote another activity minutes before, "
          '${imports ? 'with' : 'without'} import', () async {
        final run = morning.add(const Duration(minutes: 8));
        app.addRun(
          'walk',
          morning,
          meters: 800,
          sport: 'walking',
          sourceId: app.one.app,
        );
        app.addRun('run', run, sourceId: app.one.app);
        app.one
          ..add('6', morning, meters: 800, sport: 'walking')
          ..add('7', run);
        await app.connect(app.one);
        await app.change(
          app.one,
          (settings) => settings.copyWith(imports: imports, exports: true),
        );
        await app.shown.refresh();
        for (var i = 0; i < 2; i++) {
          await app.sync();
          expect(await app.ids(), {'walk', imports ? 'test/7' : 'run'});
        }
        expect(app.one.uploads, isEmpty);
        // Also if Apple Health comes last.
        app.addRun(
          'walk2',
          morning.add(const Duration(minutes: 1, seconds: 1)),
          meters: 900,
          sport: 'walking',
          sourceId: app.one.app,
        );
        await app.sync();
        expect(await app.ids(), contains('walk2'));
      });
    }

    test("one of the provider's app minutes before is another", () async {
      app.addRun(
        'walk',
        morning,
        meters: 800,
        sport: 'walking',
        sourceId: app.one.app,
      );
      await app.shown.refresh();
      app.one.add('7', morning.add(const Duration(minutes: 8)));
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'walk', 'test/7'});
    });

    test('of two laps the one with the closest start is it', () async {
      final second = morning.add(const Duration(minutes: 6));
      app
        ..addRun('a', morning, meters: 1000)
        ..addRun('b', second, meters: 1000);
      await app.shown.refresh();
      app.one.add('8', second, meters: 1000);
      await app.connect(app.one);
      await app.sync();
      for (final activity in app.shown.allActivities) {
        expect(activity.copies, hasLength(activity.id == 'b' ? 1 : 0));
      }
    });

    group('in one read', () {
      final later = DateTime(2030, 5, 20, 8, 3);
      setUp(() async {
        app.addRun('other', DateTime(2030, 5, 19));
        await app.connect(app.one);
      });
      Workout shown(String id) =>
          app.shown.allActivities.singleWhere((a) => a.id == id);

      test('a copy goes, and another one comes', () async {
        app.one.add('7', morning);
        app.addRun('a', morning);
        await app.sync();
        app
          ..lose('a')
          ..addRun('c', later, sourceId: other);
        await app.sync();
        expect(await app.ids(), {'test/7', 'other'});
      });

      test('a copy goes, and one of its time with other values', () async {
        app.one.add('7', morning);
        app.addRun('a', morning);
        await app.sync();
        app
          ..lose('a')
          ..addRun('c', morning, meters: 5600);
        await app.sync();
        expect(await app.ids(), {'test/7', 'c', 'other'});
      });

      test(
        'a copy goes, and a better one replaces what it stood for',
        () async {
          app.mac.pair();
          app.one.add('7', morning, hasRoute: false);
          app.addRun('a', morning, hasRoute: false);
          await app.sync();
          app
            ..lose('a')
            ..addRun('c', later, sourceId: other);
          final outcome = (await app.macController.readAndSync())! as SyncDone;
          expect(outcome.exchanged.deleted, 0);
          expect(app.mac.requests, isNot(contains(startsWith('DELETE'))));
          expect(await app.ids(), {'c', 'other'});
        },
      );

      test("one goes, and the provider's app brings its version", () async {
        app.addRun('a', morning.subtract(const Duration(minutes: 3)));
        await app.shown.refresh();
        app.one.add('7', morning);
        await app.sync();
        app
          ..lose('a')
          ..addRun('b', morning, meters: 5600, sourceId: app.one.app);
        await app.sync();
        expect(await app.ids(), {'b', 'other'});
      });

      test('one is written again, and the provider brings a copy', () async {
        app.addRun('a', morning.subtract(const Duration(minutes: 3)));
        await app.shown.refresh();
        app.one.add('7', morning);
        await app.sync();
        app
          ..lose('a')
          ..addRun('c', morning.subtract(const Duration(minutes: 3)))
          ..addRun('b', morning, meters: 5600, sourceId: app.one.app);
        await app.sync();
        expect(await app.ids(), {'c', 'other'});
        expect(shown('c').copies.map((copy) => copy.place), {
          'test',
          'healthkit',
        });
      });

      test('one goes that is like a copy of another', () async {
        app.one.add('7', morning);
        app.addRun('b', morning, meters: 5600, sourceId: app.one.app);
        app.addRun('a', later, meters: 5600);
        await app.sync();
        expect(await app.ids(), {'test/7', 'a', 'other'});
        app.lose('a');
        await app.sync();
        expect(await app.ids(), {'test/7', 'other'});
        expect(shown('test/7').copies, hasLength(2));
      });
    });

    test("laps of the provider's app stay apart", () async {
      final second = morning.add(const Duration(minutes: 6));
      app
        ..addRun('a', morning, meters: 1000, sourceId: app.one.app)
        ..addRun('b', second, meters: 1000, sourceId: app.one.app);
      await app.shown.refresh();
      app.one.add('8', second, meters: 1000);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'a', 'test/8'});
    });

    test("the provider's app is known by the start it has there", () async {
      // The watch began three minutes earlier.
      app.addRun('a', morning.subtract(const Duration(minutes: 3)));
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.shown.refresh();
      await app.sync();
      app.addRun('b', morning, meters: 5600, sourceId: app.one.app);
      await app.sync();
      expect(await app.ids(), {'a'});
    });

    test('Apple Health brings the same while it is loaded', () async {
      app.one.add('7', morning);
      app.addRun('b', DateTime(2030, 5, 19));
      app.addRun('a', morning);
      await app.connect(app.one);
      app.one.onRequest = (request) async {
        if (request == 'load 7') await app.shown.refresh();
      };
      for (var i = 0; i < 2; i++) {
        await app.sync();
        expect(await app.ids(), {'a', 'b'});
      }
      expect(app.state().problem, isNull);
    });

    test('and is more complete then only what stays', () async {
      app.one.add('7', morning);
      app.addRun('a', morning, hasRoute: false);
      await app.connect(app.one);
      app.one.onRequest = (request) async {
        if (request == 'load 7') await app.shown.refresh();
      };
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect((await app.copies()).keys, {'test', 'healthkit'});
      // It was loaded only once.
      expect(loads(app.one), ['load 7']);
    });

    test('the one it is compared with goes meanwhile', () async {
      app.addRun('a', morning, hasHeartRate: false);
      app.addRun('other', DateTime(2030, 5, 19));
      await app.shown.refresh();
      app.one.add('7', morning, hasHeartRate: false);
      await app.connect(app.one);
      app.one.onRequest = (request) async {
        if (request != 'load 7') return;
        app
          ..lose('a')
          ..addRun('c', morning, hasHeartRate: false);
        await app.shown.refresh();
      };
      await app.sync();
      expect(await app.ids(), {'c', 'other'});
      expect(
        app.shown.allActivities.singleWhere((a) => a.id == 'c').copies,
        hasLength(1),
      );
    });

    for (final (name, before)
        in <(String, TransferSettings Function(TransferSettings))>[
          ('the import', (settings) => settings.copyWith(imports: false)),
          ('the sport', (settings) => settings.copyWith(sports: {})),
        ]) {
      for (final byApp in [true, false]) {
        test(
          '$name is switched on later: the better version comes, '
          '${byApp ? "after the provider's app" : 'after the watch'}',
          () async {
            app.addRun(
              'a',
              morning,
              hasRoute: false,
              sourceId: byApp ? app.one.app : watch,
            );
            await app.shown.refresh();
            app.one.add('7', morning);
            await app.connect(app.one);
            final settings = app.controller.settingsOf(app.one.provider);
            await app.change(app.one, before);
            await app.exportTo(app.one);
            await app.sync();
            await app.sync();
            expect(await app.ids(), {'a'});
            expect(loads(app.one), isEmpty);
            await app.change(app.one, (_) => settings);
            await app.sync();
            expect(await app.ids(), {'test/7'});
            await app.sync();
            expect(loads(app.one), isEmpty);
            expect(app.one.uploads, isEmpty);
          },
        );
      }
    }

    test('nothing comes later if it was deleted, or the Mac has it', () async {
      app.addRun('a', morning, hasRoute: false);
      app.addRun('b', DateTime(2030, 5, 19), hasRoute: false);
      app.addRun('other', DateTime(2030, 5, 18));
      app.one
        ..add('7', morning)
        ..add('8', DateTime(2030, 5, 19));
      await app.connect(app.one);
      await app.change(
        app.one,
        (settings) => settings.copyWith(imports: false, exports: true),
      );
      app.mac.pair();
      await app.macController.readAndSync();
      app.lose('a');
      await app.sync();
      app.mac.find('b')!
        ..start = DateTime(2030, 5, 16)
        ..tcx = trackOf(DateTime(2030, 5, 19), hour)
        ..changed = app.mac.seconds + 1;
      await app.macController.readAndSync();
      await app.change(app.one, (settings) => settings.copyWith(imports: true));
      await app.sync();
      expect(await app.ids(), {'b', 'other'});
      expect(loads(app.one), isEmpty);
    });

    test(
      'a copy stays known if it is not looked for, or nothing is found',
      () async {
        app.one.add('7', morning);
        app.addRun('a', morning);
        await app.connect(app.one);
        await app.sync();
        app.now = DateTime(2030, 8);
        app.addRun('later', DateTime(2030, 7, 30), hasRoute: false);
        for (var i = 0; i < 2; i++) {
          await app.sync();
          final run = app.shown.allActivities.singleWhere(
            (activity) => activity.id == 'test/7',
          );
          expect(run.copies.map((copy) => copy.place), {'test', 'healthkit'});
          app.now = app.now.add(hour);
        }
        app
          ..now = DateTime(2030, 5, 20, 16)
          ..health.allWorkouts = [];
        await app.sync();
        final run = app.shown.allActivities.singleWhere(
          (activity) => activity.id == 'test/7',
        );
        expect(run.copies, hasLength(2));
      },
    );

    test('of two copies in Apple Health the other takes over', () async {
      app.addRun('a', morning);
      app.addRun('b', morning, sourceId: other);
      await app.shown.refresh();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      final standing = app.shown.allActivities
          .singleWhere((activity) => activity.copies.isNotEmpty)
          .id;
      app.lose(standing);
      await app.sync();
      expect(await app.ids(), {standing == 'a' ? 'b' : 'a'});
      expect(await app.copies(), {'test': HowThere.there});
    });
  });

  group('deleted', () {
    test('in Apple Health, it does not come back from a provider', () async {
      app.addRun('a', morning);
      app.addRun('other', DateTime(2030, 5, 19));
      await app.shown.refresh();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'a', 'other'});
      app.lose('a');
      await app.sync();
      await app.sync();
      expect(await app.ids(), {'other'});
      // Pairing forgets what was deleted here, but not this.
      app.mac
        ..pair()
        ..add(const Origin('test', '7'), morning);
      await app.macController.pair(app.mac.stored!);
      await app.macController.readAndSync();
      expect(await app.ids(), {'other'});
    });

    test('in Apple Health, when the provider was first', () async {
      app.one.add('7', morning);
      app.addRun('a', morning);
      app.addRun('other', DateTime(2030, 5, 19));
      app.mac.pair();
      await app.connect(app.one);
      await app.macController.readAndSync();
      expect(await app.ids(), {'test/7', 'other'});
      app.lose('a');
      app.now = app.now.add(const Duration(minutes: 1));
      final outcome = (await app.macController.readAndSync())! as SyncDone;
      expect(outcome.exchanged.deleted, 1);
      expect(app.mac.activities.single.origins.single.key, 'other');
      await app.sync();
      expect(await app.ids(), {'other'});
      expect(loads(app.one), isEmpty);
    });

    test('but not if a new iPhone does not have it yet', () async {
      app.one.add('7', morning);
      app.addRun('a', morning);
      app.addRun('other', DateTime(2030, 5, 19));
      await app.connect(app.one);
      await app.sync();
      app.mac.pair();
      await app.macController.pair(app.mac.stored!);
      app.lose('a');
      await app.macController.readAndSync();
      expect(await app.ids(), {'test/7', 'other'});
      // From then on it counts.
      app.addRun('a', morning);
      await app.sync();
      await app.macController.pair(app.mac.stored!);
      await app.sync();
      app.lose('a');
      await app.sync();
      expect(await app.ids(), {'other'});
    });

    test('nor if only the version that was replaced had been gone', () async {
      app.addRun('a', morning, hasRoute: false);
      app.addRun('other', DateTime(2030, 5, 19));
      await app.sync();
      app.mac.pair();
      await app.macController.pair(app.mac.stored!);
      app.lose('a');
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      await app.sync();
      expect(await app.ids(), {'test/7', 'other'});
    });

    test('it does not come under the ID it had on the Mac', () async {
      app.mac
        ..pair()
        ..add(
          const Origin('test', '7'),
          morning.add(const Duration(minutes: 3)),
        );
      app.addRun('a', morning);
      app.addRun('other', DateTime(2030, 5, 19));
      await app.macController.readAndSync();
      expect(await app.ids(), {'a', 'other'});
      app.lose('a');
      await app.shown.refresh();
      app.one.add('7', morning.add(const Duration(minutes: 3)));
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'other'});
    });

    test('before the provider was connected, it does not come', () async {
      app.addRun('a', morning);
      app.addRun('other', DateTime(2030, 5, 19));
      await app.shown.refresh();
      app.lose('a');
      await app.shown.refresh();
      app.one
        ..add('7', morning.add(const Duration(seconds: 30)))
        // The run that was begun again a little later is another one.
        ..add('8', morning.add(const Duration(minutes: 5)), meters: 9000);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'other', 'test/8'});
    });

    test('on the Mac, it comes back from nowhere', () async {
      app.mac.pair();
      app.one.add('7', morning);
      app.addRun('a', morning);
      await app.connect(app.one);
      await app.macController.readAndSync();
      app.mac.remove('test/7');
      for (var i = 0; i < 2; i++) {
        app.now = app.now.add(const Duration(minutes: 1));
        await app.macController.readAndSync();
        expect(await app.ids(), isEmpty);
      }
      app.two.add('9', morning.add(const Duration(seconds: 30)));
      await app.connect(app.two);
      await app.macController.readAndSync();
      expect(await app.ids(), isEmpty);
    });

    test('on the Mac, where its day was corrected before', () async {
      app.mac.pair();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.macController.readAndSync();
      app.now = app.now.add(const Duration(minutes: 1));
      app.mac.find('test/7')!
        ..start = morning.subtract(const Duration(days: 1))
        ..changed = app.mac.seconds;
      await app.macController.readAndSync();
      expect(
        (await app.store.activities()).single.start,
        morning.subtract(const Duration(days: 1)),
      );
      app.now = app.now.add(const Duration(minutes: 1));
      app.mac.remove('test/7');
      await app.macController.readAndSync();
      app.two.add('9', morning);
      await app.connect(app.two);
      await app.sync();
      expect(await app.ids(), isEmpty);
    });

    test('on the Mac that had it first, it does not come', () async {
      app.mac
        ..pair()
        ..add(const Origin('test', '7'), morning);
      await app.macController.readAndSync();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      app.mac.remove('test/7');
      for (var i = 0; i < 2; i++) {
        app.now = app.now.add(const Duration(minutes: 1));
        await app.macController.readAndSync();
        expect(await app.ids(), isEmpty);
      }
    });
  });

  group('with a Mac', () {
    Future<(int, int)> exchange() async {
      app.now = app.now.add(const Duration(minutes: 1));
      app.mac.requests.clear();
      final outcome = (await app.macController.readAndSync())! as SyncDone;
      expect((outcome.exchanged.deleted, outcome.exchanged.failed), (0, 0));
      return (outcome.exchanged.sent, outcome.exchanged.received);
    }

    test('what came from a provider goes there under its name', () async {
      app.mac.pair();
      app.one.add('7', morning);
      app.addRun('a', morning);
      await app.connect(app.one);
      expect(await exchange(), (1, 0));
      expect(app.mac.activities.single.origins.single.key, 'test/7');
      expect(await exchange(), (0, 0));
      expect(await app.ids(), {'test/7'});
    });

    test('also to the next Mac', () async {
      app.mac.pair();
      app.one.add('7', morning);
      await app.connect(app.one);
      await exchange();
      await app.macController.disconnect();
      app
        ..mac = (FakeMac(now: () => app.now, seed: 9)..pair())
        ..start();
      expect(await exchange(), (1, 0));
    });

    test(
      'what is deleted there is known by the start of its recording',
      () async {
        app.mac.pair();
        app.one
          ..add('7', morning)
          // Garmin counts from the button, the recording from the first point.
          ..files['7'] = trackOf(
            morning.add(const Duration(minutes: 15)),
            const Duration(minutes: 45),
          );
        await app.connect(app.one);
        await exchange();
        app.mac.remove('test/7');
        app.now = app.now.add(const Duration(minutes: 1));
        await app.macController.readAndSync();
        expect(await app.ids(), isEmpty);
      },
    );

    test('both have it from the same provider', () async {
      app.mac
        ..pair()
        ..add(const Origin('test', '7'), morning);
      app.one.add('7', morning);
      await app.connect(app.one);
      await exchange();
      expect(await app.ids(), {'test/7'});
      expect(await exchange(), (0, 0));
      expect(app.mac.activities, hasLength(1));
    });

    test("the Mac's own version from the provider stays", () async {
      // From before the Mac noted changes: it counts from its start.
      final own = app.mac.add(
        const Origin('test', '7'),
        morning,
        changed: morning.millisecondsSinceEpoch ~/ 1000,
      );
      final tcx = own.tcx;
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      app.mac.pair();
      for (var i = 0; i < 2; i++) {
        expect(await exchange(), (0, 0));
        expect(app.mac.requests, isNot(contains(startsWith('PUT test/7'))));
      }
      expect(own.tcx, tcx);
      expect((await app.store.activities()).single.mac?.state, MacState.there);
      // A later correction there still comes.
      app.now = app.now.add(const Duration(minutes: 1));
      own
        ..tcx = trackOf(morning, hour, latitude: 3)
        ..changed = app.mac.seconds;
      expect(await exchange(), (0, 1));
    });

    test('what the Mac brought first is not loaded again', () async {
      app.mac
        ..pair()
        ..add(const Origin('test', '7'), morning);
      await exchange();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.exportTo(app.one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect(app.one.requests, ['list 2030-04-20']);
    });

    test('what the Mac brings while it is loaded is no trouble', () async {
      app.one.add('7', morning);
      await app.connect(app.one);
      app.mac
        ..pair()
        ..add(const Origin('test', '7'), morning);
      await app.macController.open();
      app.one.onRequest = (request) async {
        if (request == 'load 7') await app.macController.sync();
      };
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect(app.state().problem, isNull);
    });

    test('a version of the Mac stays also without the Mac', () async {
      app.mac
        ..pair()
        ..add(
          const Origin('file', 'run.tcx'),
          morning,
          tcx: trackOf(morning, hour, withHeartRate: false),
        );
      await exchange();
      await app.macController.disconnect();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'file/run.tcx'});
    });

    test("a version of the provider's app that the Mac has stays", () async {
      app.mac.pair();
      app.addRun('b', morning, sourceId: app.one.app);
      await exchange();
      app.one.add('7', morning);
      await app.connect(app.one);
      expect(await exchange(), (0, 0));
      expect(await app.ids(), {'b'});
    });

    test('of two versions the one the Mac has counts', () async {
      app.mac
        ..pair()
        ..refuses['a'] = 422;
      app.addRun('a', morning, hasHeartRate: false);
      app.addRun('b', morning, hasHeartRate: false, sourceId: other);
      app.now = app.now.add(const Duration(minutes: 1));
      await app.macController.readAndSync();
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      expect(await app.ids(), {'a', 'b'});
      expect(loads(app.one), isEmpty);
    });

    test('the Mac has the recording as a file', () async {
      app.one.add('7', morning);
      await app.connect(app.one);
      await app.sync();
      app.mac
        ..pair()
        ..add(const Origin('file', 'run.tcx'), morning);
      expect((await exchange()).$2, 0);
      await exchange();
      expect(await app.ids(), {'test/7'});
      expect((await app.store.activities()).single.mac?.state, MacState.there);
    });

    test('also if the Mac did not take the one from the provider', () async {
      app.one.add('7', morning);
      await app.connect(app.one);
      app.mac
        ..pair()
        ..refuses['test/7'] = 500
        ..add(const Origin('file', 'run.tcx'), morning);
      await app.macController.readAndSync();
      expect(await app.ids(), {'test/7'});
      expect((await app.store.activities()).single.mac?.state, MacState.there);
    });

    test('a version the Mac has is not replaced', () async {
      app.mac.pair();
      app.addRun('a', morning, hasHeartRate: false);
      await exchange();
      app.one.add('7', morning);
      await app.connect(app.one);
      expect(await exchange(), (0, 0));
      expect(await app.ids(), {'a'});
      expect(await app.copies(), {'test': HowThere.there});
      expect(loads(app.one), isEmpty);
    });

    test('nor by Apple Health', () async {
      app.mac.pair();
      app.one.add('7', morning, hasHeartRate: false);
      await app.connect(app.one);
      await exchange();
      app.addRun('a', morning);
      expect(await exchange(), (0, 0));
      expect(await app.ids(), {'test/7'});
      expect((await app.copies()).keys, {'test', 'healthkit'});
    });

    test('one whose route was drawn there is still one', () async {
      app.mac.pair();
      app.addRun('a', morning, hasRoute: false);
      await exchange();
      app.now = app.now.add(const Duration(minutes: 1));
      app.mac.find('a')!
        ..tcx = trackOf(morning, hour)
        ..distanceMeters = 5300
        ..changed = app.mac.seconds;
      app.one.add('7', morning);
      await app.connect(app.one);
      await exchange();
      expect(await app.ids(), {'test/7'});
    });

    test(
      'one that only the Mac recognises keeps what is known of it',
      () async {
        app.mac
          ..pair()
          ..measures = 5300
          ..add(const Origin('file', 'run.tcx'), morning, distanceMeters: 5300);
        await exchange();
        app.one.add('7', morning, meters: 5300);
        await app.connect(app.one);
        await app.sync();
        app.addRun('a', morning);
        await exchange();
        expect(await app.ids(), {'a'});
        expect(await app.copies(), {'test': HowThere.there});
      },
    );

    test('one that waits there for its route gets it', () async {
      app.mac.pair();
      app.addRun('a', morning, hasRoute: false);
      await exchange();
      expect(
        (await app.store.activities()).single.mac?.state,
        MacState.needsRoute,
      );
      app.one.add('7', morning);
      await app.connect(app.one);
      await exchange();
      expect(await app.ids(), {'test/7'});
      expect(app.mac.requests, contains(startsWith('PUT test/7')));
      // Someone changes there the one that this one stands for here.
      app.mac.find('a')!.changed = app.mac.seconds + 1;
      await exchange();
      expect(await app.ids(), {'test/7'});
    });

    test('one replaced by Apple Health is still known there', () async {
      app.mac.pair();
      app.one.add('7', morning, hasRoute: false);
      await app.connect(app.one);
      await exchange();
      app.addRun('a', morning);
      await exchange();
      expect(await app.ids(), {'a'});
      await exchange();
      expect(await app.ids(), {'a'});
      expect(app.mac.activities, hasLength(1));
    });

    test('one replaced by Apple Health is not said to be there', () async {
      app.one.add('7', morning, hasRoute: false);
      await app.connect(app.one);
      await app.sync();
      app.addRun('a', morning);
      await app.sync();
      expect((await app.store.activities()).single.id, 'a');
      expect((await app.store.activities()).single.mac, isNull);
    });
  });
}
