import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/values.dart';
import 'package:runningmate_companion/mac/tcx.dart';
import 'package:runningmate_companion/providers/provider_controller.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/provider_store.dart';

import 'fake_provider.dart';
import 'fit_files.dart' show indoorFit;
import 'provider_setup.dart';

/// Import, export, errors and signing in as the app does them, with the test provider.
void main() {
  late ProviderSetup app;
  late DateTime morning;
  late FakeProvider one;
  setUp(() {
    app = ProviderSetup();
    morning = app.morning;
    one = app.one;
  });
  const loads = ProviderSetup.loads;
  AtProvider? stateAt(FakeProvider fake, Workout activity) =>
      app.controller.at(fake.provider, activity)?.state;

  group('import', () {
    test('stores an activity with its recording', () async {
      one.add('7', morning, energy: 321);
      await app.connect(one);
      await app.sync();
      final activity = (await app.store.activities()).single;
      expect(activity.id, 'test/7');
      expect(
        (activity.sport, activity.start, activity.duration),
        ('running', morning, hour),
      );
      expect((activity.distanceMeters, activity.energyKcal), (5000, 321));
      expect(activity.inHealth, isFalse);
      final details = await app.shown.details(activity);
      expect(details.route.map((point) => point.latitude), [7, 7]);
      expect(details.heartRate.map((point) => point.bpm), [120, 150]);
      expect((app.state().problem, app.state().syncedAt), (null, app.now));
      expect(app.shown.allActivities.single.id, 'test/7');
      expect(one.uploads, isEmpty);
    });

    test('takes only what is chosen', () async {
      final since = DateTime(2030, 4, 20);
      one
        ..add('first', since)
        ..add(
          'before',
          since.subtract(const Duration(seconds: 1)),
          meters: 9000,
        )
        ..add('ride', morning, sport: 'biking')
        ..add('walk', DateTime(2030, 5, 19), sport: 'walking')
        ..add('yoga', DateTime(2030, 5, 18), sport: 'yoga');
      await app.connect(one);
      await app.sync();
      expect(await app.ids(), {'test/first', 'test/ride'});
      // Another sport brings the earlier ones of it, too, an earlier day those since then.
      app.now = DateTime(2030, 8);
      await app.sync();
      await app.change(
        one,
        (settings) => settings.copyWith(sports: {SportFamily.walking}),
      );
      await app.sync();
      expect(await app.ids(), {'test/first', 'test/ride', 'test/walk'});
      await app.change(
        one,
        (settings) => settings.copyWith(sports: {SportFamily.running}),
      );
      await app.sync();
      await app.change(
        one,
        (settings) => settings.copyWith(since: DateTime(2030, 4)),
      );
      await app.sync();
      expect(await app.ids(), contains('test/before'));
    });

    test('brings nothing while it is off, and all of it later', () async {
      await app.connect(one);
      await app.change(one, (settings) => settings.copyWith(imports: false));
      one.add('7', morning);
      await app.sync();
      expect(one.requests, isEmpty);
      // With export only it is asked, so that what it has is not sent.
      await app.exportTo(one);
      await app.sync();
      expect(await app.ids(), isEmpty);
      app.now = DateTime(2030, 8);
      await app.sync();
      await app.change(one, (settings) => settings.copyWith(imports: true));
      await app.sync();
      expect(await app.ids(), {'test/7'});
    });

    test('asks again only for what is new or late', () async {
      one.add('7', morning);
      await app.connect(one);
      await app.sync();
      expect(one.requests, ['list 2030-04-20', 'load 7']);
      app.now = DateTime(2030, 7, 20, 15);
      one.add('late', DateTime(2030, 7));
      await app.sync();
      expect(one.requests, ['list 2030-04-20', 'load late']);
      await app.sync();
      expect(one.requests, ['list 2030-06-20']);
      // Less does not need the earlier ones.
      await app.change(
        one,
        (settings) => settings.copyWith(sports: {SportFamily.running}),
      );
      await app.sync();
      expect(one.requests, ['list 2030-06-20']);
      // Nothing from before the first day.
      await app.change(
        one,
        (settings) => settings.copyWith(since: DateTime(2030, 7, 10)),
      );
      await app.sync();
      expect(one.requests, ['list 2030-07-10']);
    });

    test('keeps the first day that was chosen', () async {
      await app.connect(one);
      app
        ..now = DateTime(2030, 6, 20)
        ..start();
      await app.controller.open();
      expect(
        app.controller.settingsOf(one.provider).since,
        DateTime(2030, 4, 20),
      );
    });

    test('takes an activity entered by hand without a recording', () async {
      one
        ..add('7', morning)
        ..files['7'] =
            '<TrainingCenterDatabase><Activities/></TrainingCenterDatabase>';
      await app.connect(one);
      await app.sync();
      final details = await app.shown.details(
        (await app.store.activities()).single,
      );
      expect((details.hasRoute, details.hasHeartRate), (false, false));
      expect(details.end, morning.add(hour));
      // Nothing of the watch is taken for it.
      expect(app.health.routeReads, 0);
      expect(app.state().problem, isNull);
    });

    test('takes a FIT file as any other', () async {
      one
        ..add('7', morning)
        ..fits['7'] = indoorFit([(0, 120), (60, 150)]);
      await app.connect(one);
      await app.sync();
      final details = await app.shown.details(
        (await app.store.activities()).single,
      );
      expect(details.heartRate.map((beat) => beat.bpm), [120, 150]);
      expect(details.hasRoute, isFalse);
      expect(app.state().problem, isNull);
    });

    test('tries a damaged FIT file again the next time', () async {
      final fit = indoorFit([(0, 120), (60, 150)]);
      one
        ..add('7', morning)
        ..add('6', DateTime(2030, 5, 19))
        ..fits['7'] = fit.sublist(0, 40);
      await app.connect(one);
      await app.sync();
      expect(await app.ids(), {'test/6'});
      expect(app.state().problem, ProviderProblem.incomplete);
      one.fits['7'] = fit;
      await app.sync();
      expect(await app.ids(), {'test/6', 'test/7'});
      expect(app.state().problem, isNull);
    });

    test('marks none as new the first time, and later ones', () async {
      app.addRun('a', DateTime(2030, 5));
      await app.shown.comeBack();
      await app.shown.leave();
      app.now = app.now.add(hour);
      await app.shown.comeBack();
      one.add('7', morning);
      await app.connect(one);
      await app.sync();
      expect(app.shown.newIds, isEmpty);
      one.add('8', DateTime(2030, 5, 20, 12));
      await app.sync();
      expect(app.shown.newIds, {'test/8'});
    });

    test('shows many little by little', () async {
      await app.shown.refresh();
      for (var i = 0; i < 25; i++) {
        one.add('$i', morning.subtract(Duration(days: i)));
      }
      final shownThen = <int>[];
      one.onRequest = (request) {
        if (request == 'load 24') {
          shownThen.add(app.shown.allActivities.length);
        }
      };
      await app.connect(one);
      await app.sync();
      expect(shownThen, [20]);
    });
  });

  group('export', () {
    test('is off at first', () async {
      app.addRun('a', morning);
      await app.connect(one);
      expect(app.controller.settingsOf(one.provider).exports, isFalse);
      await app.sync();
      expect(one.uploads, isEmpty);
      final run = app.shown.allActivities.single;
      expect(stateAt(one, run), AtProvider.leftOut);
      // One that is not connected has nothing to say.
      expect(stateAt(app.two, run), isNull);
    });

    test('is a matter of each provider', () async {
      app.addRun('a', morning);
      await app.connect(one);
      await app.connect(app.two);
      await app.exportTo(app.two);
      await app.sync();
      expect((one.uploads.length, app.two.uploads.length), (0, 1));
    });

    test('uploads once, what was just read, too', () async {
      await app.connect(one);
      await app.exportTo(one);
      app.addRun('a', morning);
      await app.sync();
      final track = readTcx(one.uploads.values.single);
      expect((track.route.length, track.heartRate.length), (2, 2));
      expect(app.controller.at(one.provider, app.shown.allActivities.single), (
        state: AtProvider.uploaded,
        at: app.now,
      ));
      // Then it lists it, under the ID it told, whatever it made of it.
      one.add('up', morning.add(const Duration(minutes: 5)), meters: 6000);
      await app.sync();
      expect(one.requests, ['list 2030-04-20']);
      expect(await app.ids(), {'a'});
    });

    test('never sends anything back to where it came from', () async {
      final day = DateTime(2030, 5, 19);
      one.add('7', morning);
      app.two.add('9', day);
      for (final fake in [one, app.two]) {
        await app.connect(fake);
        await app.exportTo(fake);
      }
      await app.sync();
      await app.sync();
      expect(await app.ids(), {'test/7', 'second/9'});
      // Each has only got the one of the other.
      for (final (fake, start) in [(one, day), (app.two, morning)]) {
        expect(readTcx(fake.uploads.values.single).start, start);
      }
    });

    test('sends nothing back that the Mac had from the provider', () async {
      app.mac
        ..pair()
        ..add(const Origin('test', '7'), morning);
      await app.syncBoth();
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect(one.uploads, isEmpty);
    });

    test('does not send what the provider has, also without import', () async {
      // Nor does the more complete version come from there.
      app.addRun('a', morning, hasHeartRate: false);
      one.add('7', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.change(one, (settings) => settings.copyWith(imports: false));
      await app.shown.refresh();
      await app.sync();
      expect(one.requests, ['list 2030-04-20']);
      expect(await app.ids(), {'a'});
    });

    test('does not send what only the read afterwards brings', () async {
      app.addRun('a', morning);
      app.addRun('b', DateTime(2030, 5, 19), sourceId: one.app);
      one
        ..add('7', morning)
        ..add('8', DateTime(2030, 5, 19));
      await app.connect(one);
      await app.exportTo(one);
      await app.change(one, (settings) => settings.copyWith(imports: false));
      await app.sync();
      expect(one.requests, ['list 2030-04-20']);
      expect(await app.ids(), {'a', 'b'});
      for (final activity in app.shown.allActivities) {
        expect(stateAt(one, activity), AtProvider.there);
      }
    });

    test('nor what could not be loaded', () async {
      app.addRun('a', morning);
      one
        ..add('7', morning)
        ..refuses['7'] = const ProviderRefusal('HTTP 500', isFinal: false);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(one.requests, ['list 2030-04-20', 'load 7']);
      expect(app.state().problem, ProviderProblem.incomplete);
      await app.sync();
      expect(one.requests, ['list 2030-04-20']);
      expect(await app.copies(), {'test': HowThere.there});
      expect(app.state().problem, isNull);
    });

    test('looks again if Apple Health was not read so far', () async {
      final long = DateTime(2030, 2);
      app.addRun('new', morning);
      app.addRun('a', long);
      one
        ..add('6', morning)
        ..add('7', long);
      await app.connect(one);
      await app.change(
        one,
        (settings) => settings.copyWith(
          imports: false,
          exports: true,
          since: DateTime(2030),
        ),
      );
      app.health.historyError = Exception('no');
      await app.sync();
      expect(await app.ids(), {'new'});
      app.health.historyError = null;
      await app.sync();
      expect(await app.ids(), {'new', 'a'});
      expect(one.uploads, isEmpty);
      await app.sync();
      expect(one.requests, ['list 2030-04-20']);
    });

    test("never sends what the provider's app wrote", () async {
      // It was deleted there.
      app.addRun('a', morning, sourceId: one.app);
      await app.connect(one);
      await app.exportTo(one);
      await app.connect(app.two);
      await app.exportTo(app.two);
      await app.sync();
      expect(one.uploads, isEmpty);
      expect(stateAt(one, app.shown.allActivities.single), AtProvider.leftOut);
      // For another provider it is like any other.
      expect(app.two.uploads, hasLength(1));
    });

    test('also if another version stands for that', () async {
      app.two.add('9', morning);
      app.addRun('a', morning, sourceId: one.app);
      await app.connect(app.two);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(await app.ids(), {'second/9'});
      expect(one.uploads, isEmpty);
      expect(stateAt(one, app.shown.allActivities.single), AtProvider.leftOut);
    });

    test('nor if that was replaced', () async {
      app.addRun('a', morning, hasRoute: false, sourceId: one.app);
      await app.shown.refresh();
      app.two.add('9', morning);
      await app.connect(app.two);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(await app.ids(), {'second/9'});
      expect(one.uploads, isEmpty);
    });

    for (final isThere in [true, false]) {
      test('sends one of two versions in Apple Health, '
          '${isThere ? 'none if it is there' : 'and only once'}', () async {
        app.addRun('a', morning);
        app.addRun(
          'b',
          morning.add(const Duration(minutes: 1)),
          sourceId: 'com.example.other',
        );
        if (isThere) one.add('7', morning);
        // Without its ID, both are noted the same way.
        one.answersUpload = () => (id: null, isNew: true);
        await app.shown.refresh();
        await app.connect(one);
        await app.exportTo(one);
        for (var i = 0; i < 2; i++) {
          await app.sync();
          expect(one.uploads, hasLength(isThere ? 0 : 1));
          expect(await app.ids(), {'a', 'b'});
          expect(
            {for (final a in app.shown.allActivities) stateAt(one, a)},
            {AtProvider.there, if (!isThere) AtProvider.uploaded},
          );
        }
      });
    }

    test('of two versions the uploaded one goes', () async {
      app.addRun('a', morning);
      app.addRun('b', morning, sourceId: 'com.example.other');
      app.addRun('later', DateTime(2030, 5, 20, 12), sport: 'yoga');
      one.answersUpload = () => (id: null, isNew: true);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      app.lose(
        app.shown.allActivities
            .singleWhere((a) => stateAt(one, a) == AtProvider.uploaded)
            .id,
      );
      await app.sync();
      expect(one.uploads, hasLength(1));
      final left = app.shown.allActivities.singleWhere((a) => a.id != 'later');
      expect(stateAt(one, left), AtProvider.uploaded);
    });

    test('a version that was refused does not keep the other', () async {
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      one.refusesUpload = const ProviderRefusal('no', isFinal: true);
      await app.sync();
      one.refusesUpload = null;
      app.addRun('b', morning, sourceId: 'com.example.other');
      await app.sync();
      expect(one.uploads, hasLength(1));
    });

    test('what was deleted here and is back is still there', () async {
      app.addRun('other', DateTime(2030, 5, 19));
      app.addRun('a', morning);
      one.add('7', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      app.lose('a');
      await app.sync();
      expect(await app.ids(), {'other'});
      final sent = one.uploads.length;
      app.addRun('a2', morning);
      await app.sync();
      expect(await app.ids(), {'a2', 'other'});
      expect(one.uploads, hasLength(sent));
    });

    test('sends only what is chosen', () async {
      app.addRun('a', morning);
      app.addRun('walk', DateTime(2030, 5, 19), sport: 'walking');
      app.addRun('old', DateTime(2030, 4, 19, 23));
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(one.uploads, hasLength(1));
      // The others are not even read.
      expect(app.health.routeReads, 1);
      final walk = app.shown.allActivities.singleWhere((a) => a.id == 'walk');
      expect(stateAt(one, walk), AtProvider.leftOut);
    });

    test('recognises an upload whose ID it was not told', () async {
      one.answersUpload = () => (id: null, isNew: true);
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      // The provider calculates another distance.
      one.add('up', morning, meters: 5400);
      for (var i = 0; i < 2; i++) {
        await app.sync();
        expect(await app.ids(), {'a'});
        expect(await app.copies(), {'test': HowThere.uploaded});
      }
      expect(one.uploads, hasLength(1));
      // Known by its ID now, also after its start was corrected there.
      one.activities.clear();
      one
        ..add('up', morning.add(const Duration(minutes: 5)), meters: 5400)
        ..add('8', DateTime(2030, 5, 19));
      await app.sync();
      expect(await app.ids(), {'a', 'test/8'});
    });

    test('does not take another activity for the upload', () async {
      one.answersUpload = () => (id: null, isNew: true);
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      one.add('8', DateTime(2030, 5, 19));
      await app.sync();
      expect(await app.ids(), {'a', 'test/8'});
    });

    test('notes what the provider says it has', () async {
      one.answersUpload = () => (id: '5', isNew: false);
      app.addRun('a', morning);
      // It takes the way back for the same.
      app.addRun('b', DateTime(2030, 5, 20, 12));
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      await app.sync();
      expect(one.requests, isNot(contains('upload')));
      expect(app.shown.allActivities, hasLength(2));
      for (final activity in app.shown.allActivities) {
        expect(app.controller.at(one.provider, activity), (
          state: AtProvider.there,
          at: null,
        ));
      }
    });

    test('waits a day for a route', () async {
      app.addRun('a', morning, hasRoute: false);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(one.uploads, isEmpty);
      expect(stateAt(one, app.shown.allActivities.single), AtProvider.waiting);
      app.now = morning.add(const Duration(hours: 25));
      await app.sync();
      expect(one.uploads, hasLength(1));
    });

    test('does not ask again about what was refused', () async {
      one.refusesUpload = const ProviderRefusal('no', isFinal: true);
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(app.state().problem, ProviderProblem.incomplete);
      expect(stateAt(one, app.shown.allActivities.single), AtProvider.refused);
      await app.sync();
      expect(one.requests, isNot(contains('upload')));
      expect(app.state().problem, isNull);
      // It does not have it, so what its app wrote is no copy.
      app.addRun('b', morning, meters: 6000, sourceId: one.app);
      await app.sync();
      expect(await app.ids(), {'a', 'b'});
    });

    test('asks again after trouble that passes', () async {
      one.refusesUpload = const ProviderRefusal('busy', isFinal: false);
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      one.refusesUpload = null;
      await app.sync();
      expect(one.uploads, hasLength(1));
    });

    test('ends as soon as it is switched off', () async {
      app.addRun('a', morning);
      app.addRun('b', DateTime(2030, 5, 19));
      await app.connect(one);
      await app.exportTo(one);
      one.onRequest = (request) async {
        if (request != 'upload') return;
        await app.change(one, (settings) => settings.copyWith(exports: false));
      };
      await app.sync();
      expect(one.uploads, hasLength(1));
    });

    test('also while the recording is read', () async {
      app.addRun('a', morning);
      await app.shown.refresh();
      await app.connect(one);
      await app.exportTo(one);
      app.health.onRoutes = () =>
          app.change(one, (settings) => settings.copyWith(exports: false));
      await app.sync();
      expect(one.requests, ['list 2030-04-20']);
    });

    test('sends nothing while Apple Health is locked', () async {
      app.addRun('a', morning);
      await app.shown.refresh();
      await app.connect(one);
      await app.exportTo(one);
      app.health.accessError = const HealthLocked();
      await app.sync();
      expect(one.uploads, isEmpty);
      expect((app.state().problem, app.state().syncedAt), (null, null));
      app.health
        ..accessError = null
        ..routesError = const HealthLocked();
      await app.sync();
      expect((app.state().problem, app.state().syncedAt), (null, null));
    });
  });

  group('one fails', () {
    for (final (error, problem) in <(Exception, ProviderProblem)>[
      (const ProviderUnreachable('no'), ProviderProblem.unreachable),
      (const ProviderUnavailable('list: 1'), ProviderProblem.unavailable),
      (const SignInExpired(), ProviderProblem.signInExpired),
      (Exception('?'), ProviderProblem.failed),
    ]) {
      test('and the others go on: ${problem.name}', () async {
        one
          ..add('7', DateTime(2030, 5, 19))
          ..error = error;
        app.two.add('9', morning);
        app.addRun('a', DateTime(2030, 5, 18));
        await app.connect(one);
        await app.connect(app.two);
        await app.exportTo(one);
        await app.sync();
        expect(await app.ids(), {'second/9', 'a'});
        expect(app.state().problem, problem);
        expect(app.state().isConnected, isTrue);
        expect(app.state().syncedAt, isNull);
        expect(one.requests, isNot(contains('upload')));
        expect(app.state(app.two).problem, isNull);
        expect(app.shown.error, isNull);
        expect(
          app.state().reason,
          problem == ProviderProblem.unavailable ? 'list: 1' : null,
        );
        one.error = null;
        await app.sync();
        expect(await app.ids(), {'test/7', 'second/9', 'a'});
        expect(app.state().problem, isNull);
      });
    }

    test('and something is changed meanwhile: that is caught up on', () async {
      one
        ..add('7', morning)
        ..add('walk', DateTime(2030, 5, 20, 12), sport: 'walking');
      await app.connect(one);
      app.now = DateTime(2030, 8);
      one.onRequest = (request) async {
        if (request != 'load 7') return;
        await app.change(
          one,
          (settings) => settings.copyWith(
            sports: {...settings.sports, SportFamily.walking},
          ),
        );
      };
      await app.sync();
      await app.sync();
      expect(await app.ids(), {'test/7', 'test/walk'});
    });

    test('and says nothing more once nothing is to be transferred', () async {
      await app.connect(one);
      one.error = const ProviderUnreachable();
      await app.sync();
      expect(app.state().problem, isNotNull);
      await app.change(one, (settings) => settings.copyWith(imports: false));
      await app.sync();
      expect(app.state().problem, isNull);
    });

    test('in the middle: what came stays, and the rest follows', () async {
      one
        // The newest comes first, in whatever order they are listed.
        ..add('5', DateTime(2030, 5, 18))
        ..add('7', morning)
        ..add('6', DateTime(2030, 5, 19))
        ..refuses['6'] = const ProviderUnreachable();
      await app.connect(one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect(app.shown.allActivities, hasLength(1));
      expect(app.state().problem, ProviderProblem.unreachable);
      one.refuses.clear();
      await app.sync();
      expect(loads(one), ['load 6', 'load 5']);
      expect(await app.ids(), {'test/7', 'test/6', 'test/5'});
    });

    test('with one activity: the others come', () async {
      one
        ..add('7', morning)
        ..add('6', DateTime(2030, 5, 19))
        ..add('5', DateTime(2030, 5, 18))
        ..refuses['6'] = const ProviderRefusal('HTTP 404', isFinal: false)
        ..files['5'] = '<html></html>';
      await app.connect(one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect(app.state().problem, ProviderProblem.incomplete);
      expect(app.state().syncedAt, isNull);
      expect(loads(one), ['load 7', 'load 6', 'load 5']);
      // Also long afterwards.
      app.now = DateTime(2030, 8);
      await app.sync();
      one
        ..refuses.clear()
        ..files['5'] = one.files['7']!;
      await app.sync();
      expect(await app.ids(), {'test/7', 'test/6', 'test/5'});
    });

    test('by not answering: Apple Health does not wait for long', () async {
      app.start(patience: const Duration(milliseconds: 50));
      final gate = Completer<void>();
      one.add('7', morning);
      app.addRun('a', DateTime(2030, 5, 19));
      await app.connect(one);
      one.onRequest = (_) => gate.future;
      await app.controller.readAll();
      expect(await app.ids(), {'a'});
      expect(app.state().isBusy, isTrue);
      gate.complete();
      await app.sync();
      expect(await app.ids(), {'a', 'test/7'});
      expect(app.state().isBusy, isFalse);
    });

    test('after Apple Health was read: what came is shown', () async {
      app.start(patience: const Duration(milliseconds: 50));
      final gate = Completer<void>();
      one
        ..add('7', morning)
        ..add('6', DateTime(2030, 5, 19))
        ..refuses['6'] = const ProviderUnreachable();
      await app.connect(one);
      one.onRequest = (_) => gate.future;
      await app.controller.readAll();
      expect(app.shown.allActivities, isEmpty);
      final failed = Completer<void>();
      app.controller.addListener(() {
        if (!app.state().isBusy && !failed.isCompleted) failed.complete();
      });
      gate.complete();
      await failed.future;
      expect(app.shown.allActivities.single.id, 'test/7');
    });

    test('and Apple Health is locked: what came is shown', () async {
      await app.shown.refresh();
      one.add('7', morning);
      await app.connect(one);
      app.health.accessError = const HealthLocked();
      await app.sync();
      expect(app.shown.allActivities.single.id, 'test/7');
    });

    test('the same recording of two, synced one by one, is one', () async {
      one
        ..add('7', morning)
        ..onRequest = (_) => Future.delayed(const Duration(milliseconds: 5));
      app.two.add('8', morning);
      await app.connect(one);
      await app.connect(app.two);
      await Future.wait([
        app.controller.sync(one.provider),
        app.controller.sync(app.two.provider),
      ]);
      expect(await app.ids(), {'test/7'});
    });

    test('a single one imports, reads Apple Health and then uploads', () async {
      final order = <String>[];
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.shown.refresh();
      one.onRequest = (request) async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        order.add(request.split(' ').first);
      };
      app.health.onRead = () => order.add('health');
      final result = await app.controller.sync(one.provider);
      expect(order, ['list', 'health', 'upload']);
      expect(result, (problem: null, isDone: true));
    });

    test('one that syncs is left to that by all others', () async {
      final gate = Completer<void>();
      one.add('7', morning);
      await app.connect(one);
      await app.connect(app.two);
      one.onRequest = (_) => gate.future;
      one.requests.clear();
      app.two.requests.clear();
      final running = app.controller.sync(one.provider);
      await pumpEventQueue();
      expect(await app.controller.sync(one.provider), isNull);
      final all = app.controller.readAll();
      await pumpEventQueue();
      gate.complete();
      await running;
      await all;
      expect(one.requests.where((r) => r.startsWith('list')), hasLength(1));
      expect(app.two.requests.where((r) => r.startsWith('list')), hasLength(1));
    });

    test('one that is not connected is not synced', () async {
      expect(await app.controller.sync(one.provider), isNull);
      expect(one.requests, isEmpty);
    });

    test('a sync begun before signing out does not count any more', () async {
      final gate = Completer<void>();
      await app.connect(one);
      one.onRequest = (_) => gate.future;
      final running = app.controller.sync(one.provider);
      await pumpEventQueue();
      await app.controller.disconnect(one.provider);
      expect(app.state().isSyncing, isFalse);
      gate.complete();
      expect(await running, (problem: null, isDone: false));
    });

    test('the end of one from before signing out leaves the new one', () async {
      final read = Completer<void>();
      final other = Completer<void>();
      final again = Completer<void>();
      await app.connect(one);
      await app.connect(app.two);
      // The first one waits for Apple Health, and then behind the other provider.
      app.health.gate = read;
      final first = app.controller.sync(one.provider);
      await pumpEventQueue();
      app.two.onRequest = (_) => other.future;
      final second = app.controller.sync(app.two.provider);
      await pumpEventQueue();
      app.health.gate = null;
      read.complete();
      await pumpEventQueue();
      await app.controller.disconnect(one.provider);
      one.login = 'new secret';
      await app.connect(one);
      one.onRequest = (_) => again.future;
      final anew = app.controller.sync(one.provider);
      await pumpEventQueue();
      other.complete();
      await first;
      await pumpEventQueue();
      expect(app.state().isSyncing, isTrue);
      again.complete();
      await anew;
      await second;
      expect(app.state().isSyncing, isFalse);
    });

    test('two exchanges at once go one after the other', () async {
      one
        ..add('7', morning)
        ..onRequest = (_) => Future.delayed(const Duration(milliseconds: 5));
      await app.connect(one);
      await Future.wait([app.controller.readAll(), app.controller.readAll()]);
      expect(loads(one), ['load 7']);
    });
  });

  test(
    'providers are read first, Apple Health last, then it uploads',
    () async {
      final order = <String>[];
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      // All of Apple Health, so that it is asked only once afterwards.
      await app.shown.refresh();
      one.onRequest = (request) async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        order.add(request.split(' ').first);
      };
      app.health.onRead = () => order.add('health');
      await app.sync();
      expect(order, ['list', 'health', 'upload']);
    },
  );

  group('signing in', () {
    test('keeps the credentials only in the keychain', () async {
      one.login = 'very secret';
      await app.connect(one);
      await app.sync();
      expect(app.keychain.stored, {'test': 'very secret'});
      final database = await app.store.database;
      for (final table in await database.query(
        'sqlite_master',
        where: "type = 'table'",
      )) {
        final rows = await database.query(table['name']! as String);
        expect('$rows', isNot(contains('very secret')));
      }
      app.start();
      await app.controller.open();
      expect(app.state().isConnected, isTrue);
      expect(app.state().syncedAt, app.now);
    });

    test('is begun only once', () async {
      final both = await Future.wait([
        app.controller.connect(one.provider),
        app.controller.connect(one.provider),
      ]);
      expect(both, [true, false]);
      expect(one.requests, ['log in']);
    });

    test('is not done if the user leaves the page', () async {
      one.login = null;
      expect(await app.controller.connect(one.provider), isFalse);
      expect((app.state().isConnected, app.state().problem), (false, null));
      expect(app.keychain.stored, isEmpty);
    });

    test('says that the provider is unavailable', () async {
      one.login = const ProviderUnavailable('sign-in page: HTTP 404');
      expect(await app.controller.connect(one.provider), isFalse);
      expect(app.state().problem, ProviderProblem.unavailable);
      expect(app.state().reason, 'sign-in page: HTTP 404');
      expect(app.state().isConnected, isFalse);
      app.addRun('a', morning);
      await app.sync();
      expect(await app.ids(), {'a'});
      one.login = 'secret';
      await app.connect(one);
      expect(app.state().problem, isNull);
    });

    test('says that the keychain does not work', () async {
      await app.controller.open();
      app.keychain.error = Exception('full');
      expect(await app.controller.connect(one.provider), isFalse);
      expect(app.state().problem, ProviderProblem.failed);
      expect(app.state().isConnected, isFalse);
    });

    test('again after it expired keeps the settings', () async {
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      final synced = app.now;
      one.error = const SignInExpired();
      await app.sync();
      one
        ..error = null
        ..login = 'new';
      await app.connect(one);
      expect(app.keychain.stored['test'], 'new');
      expect(app.state().syncedAt, synced);
      expect(app.controller.settingsOf(one.provider).exports, isTrue);
      expect(app.state().problem, isNull);
    });

    test('waits for a keychain that is locked', () async {
      app.keychain
        ..stored['test'] = 'secret'
        ..error = Exception('locked');
      one.add('7', morning);
      await app.sync();
      expect(await app.ids(), isEmpty);
      app.keychain.error = null;
      one.error = const ProviderUnreachable();
      await app.sync();
      expect(await ProviderStore(app.store).all(), contains('test'));
      one.error = null;
      await app.sync();
      expect(await app.ids(), {'test/7'});
      // As after a new installation: export is off, and the first day is fixed.
      expect(app.controller.settingsOf(one.provider).exports, isFalse);
      expect(await ProviderStore(app.store).all(), contains('test'));
    });
  });

  group('signing out', () {
    test('keeps the activities, and forgets the rest', () async {
      one.add('7', morning);
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      await app.controller.disconnect(one.provider);
      expect(app.keychain.stored, isEmpty);
      expect(one.requests.last, 'log out');
      expect(await app.ids(), {'test/7'});
      expect((app.state().isConnected, app.state().syncedAt), (false, null));
      expect(app.controller.settingsOf(one.provider).exports, isFalse);
      expect(await ProviderStore(app.store).all(), isEmpty);
      await app.sync();
      expect(one.requests, isEmpty);
      // Nothing comes twice, or goes back.
      await app.connect(one);
      await app.exportTo(one);
      await app.sync();
      expect(await app.ids(), {'test/7'});
      expect(loads(one), isEmpty);
      expect(one.uploads, isEmpty);
    });

    test('takes along what did not work', () async {
      await app.connect(one);
      one.onRequest = (_) async {
        await app.controller.disconnect(one.provider);
        throw const ProviderUnreachable();
      };
      await app.sync();
      expect(app.state().problem, isNull);
      one
        ..onRequest = null
        ..error = const SignInExpired();
      await app.connect(one);
      await app.sync();
      expect(app.state().problem, isNotNull);
      await app.controller.disconnect(one.provider);
      expect(app.state().problem, isNull);
    });

    test('stops what is running', () async {
      one
        ..add('7', morning)
        ..add('6', DateTime(2030, 5, 19));
      await app.connect(one);
      one.onRequest = (request) async {
        if (request == 'load 7') await app.controller.disconnect(one.provider);
      };
      await app.sync();
      expect(await app.ids(), isEmpty);
      expect(loads(one), ['load 7']);
      expect(app.state().problem, isNull);
      expect(await ProviderStore(app.store).all(), isEmpty);
    });

    test('notes nothing more of what is just compared', () async {
      app.addRun('a', morning, hasHeartRate: false);
      await app.shown.refresh();
      one.add('7', morning, hasHeartRate: false);
      await app.connect(one);
      one.onRequest = (request) async {
        if (request == 'load 7') await app.controller.disconnect(one.provider);
      };
      await app.sync();
      expect(loads(one), ['load 7']);
      expect(await app.ids(), {'a'});
      expect(await app.copies(), isEmpty);
    });

    test('uploads nothing that is just read', () async {
      app.addRun('a', morning);
      await app.shown.refresh();
      await app.connect(one);
      await app.exportTo(one);
      app.health.onRoutes = () => app.controller.disconnect(one.provider);
      await app.sync();
      expect(one.requests, ['list 2030-04-20', 'log out']);
      expect(await app.copies(), isEmpty);
    });

    test('stops before the end of an exchange', () async {
      app.addRun('a', morning);
      await app.connect(one);
      await app.exportTo(one);
      one.onRequest = (request) async {
        if (request == 'upload') await app.controller.disconnect(one.provider);
      };
      await app.sync();
      expect(await ProviderStore(app.store).all(), isEmpty);
      // The provider has it, though.
      expect(await app.copies(), {'test': HowThere.uploaded});
    });

    test('is not done if the keychain does not work', () async {
      await app.connect(one);
      app.keychain.error = Exception('locked');
      await expectLater(
        app.controller.disconnect(one.provider),
        throwsException,
      );
      expect(app.state().isConnected, isTrue);
    });
  });

  test('a choice that cannot be stored does not count', () async {
    await app.connect(one);
    await (await app.store.database).execute('DROP TABLE providers');
    await expectLater(app.exportTo(one), throwsException);
    expect(app.controller.settingsOf(one.provider).exports, isFalse);
  });

  test('without a connected provider only Apple Health is read', () async {
    app.addRun('a', morning);
    await app.sync();
    expect(await app.ids(), {'a'});
    expect(one.requests, isEmpty);
    expect(app.state().problem, isNull);
  });
}
