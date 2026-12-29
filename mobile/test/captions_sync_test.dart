import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_store.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/mac/mac_controller.dart';
import 'package:runningmate_companion/mac/mac_link.dart';

import 'fake_mac.dart';
import 'provider_setup.dart';

/// Title, description and corrected effect score of the activities, as iPhone and Mac exchange them, with both in memory.
void main() {
  const title = CaptionPart.title;
  const comment = CaptionPart.comment;
  const effectScore = CaptionPart.effectScore;
  late ProviderSetup app;
  late FakeMac mac;

  setUp(() async {
    app = ProviderSetup()..mac.pair();
    mac = app.mac;
    app.addRun('a', app.morning);
  });

  MacController controller() => app.macController;

  Future<SyncDone> sync() async {
    app.now = app.now.add(const Duration(minutes: 1));
    return (await controller().readAndSync())! as SyncDone;
  }

  Workout activity([String id = 'a']) =>
      app.shown.allActivities.singleWhere((activity) => activity.id == id);

  /// Typed on the iPhone, which tells the Mac if it is within reach.
  Future<void> type(
    Map<CaptionPart, String> typed, {
    String id = 'a',
    bool reaches = true,
  }) async {
    mac.isReachable = reaches;
    await controller().describe(activity(id), typed);
    // Until the exchange it began is over.
    await controller().sync();
    mac.isReachable = true;
  }

  Map<CaptionPart, String?> onMac([String key = 'a']) => {
    for (final MapEntry(key: part, :value)
        in (mac.captions[key] ?? const {}).entries)
      part: value.text,
  };

  /// Both say this, and nothing is left to tell.
  Future<void> expectSettled(
    Map<CaptionPart, String> said, {
    String id = 'a',
    String? there,
  }) async {
    for (var i = 0; i < 2; i++) {
      expect(activity(id).caption, said);
      expect({
        for (final MapEntry(:key, :value) in onMac(there ?? id).entries)
          key: ?value,
      }, said);
      mac.requests.clear();
      expect((await sync()).isComplete, isTrue);
      expect(
        mac.requests.where((request) => !request.startsWith('GET')),
        isEmpty,
      );
    }
  }

  test('added, changed and cleared on the iPhone it goes to the Mac', () async {
    await sync();
    await expectSettled({});
    expect(mac.captions, isEmpty);
    for (final (typed, said) in [
      ({title: ' Hill '}, {title: 'Hill'}),
      ({comment: 'Wet\nand cold'}, {title: 'Hill', comment: 'Wet\nand cold'}),
      ({title: 'Lake'}, {title: 'Lake', comment: 'Wet\nand cold'}),
      ({title: ' ', comment: ''}, <CaptionPart, String>{}),
    ]) {
      app.now = app.now.add(const Duration(minutes: 1));
      await type(typed);
      expect(activity().caption, said);
      await expectSettled(said);
    }
    expect(onMac(), {title: null, comment: null});
  });

  test('changed and cleared on the Mac it comes to the iPhone', () async {
    await sync();
    for (final (part, text) in [
      (title, 'Hill'),
      (comment, 'Wet'),
      (title, 'Lake'),
      (comment, null),
    ]) {
      app.now = app.now.add(const Duration(minutes: 1));
      mac.say('a', part, text);
      await sync();
      expect(activity().caption[part], text);
    }
    await expectSettled({title: 'Lake'});
  });

  for (final (name, mine, theirs, kept) in [
    ('later on the iPhone', 200, 100, 'iPhone'),
    ('later on the Mac', 100, 200, 'Mac'),
    ('at the same time', 100, 100, 'Mac'),
  ]) {
    test('changed on both, $name', () async {
      await sync();
      final now = app.now;
      final base = mac.seconds;
      app.now = now.add(Duration(seconds: mine));
      await type({title: 'iPhone'}, reaches: false);
      app.now = now;
      mac.say('a', title, 'Mac', changed: base + theirs);
      app.now = now.add(const Duration(minutes: 10));
      await sync();
      await expectSettled({title: kept});
    });
  }

  group('a corrected effect score', () {
    test('goes to the Mac and comes from there, beside the title', () async {
      await sync();
      await type({effectScore: '9'});
      expect(activity().correctedScore, 9);
      await expectSettled({effectScore: '9'});
      app.now = app.now.add(const Duration(minutes: 1));
      mac.say('a', effectScore, '4');
      await type({title: 'Hill'}, reaches: false);
      await sync();
      expect(activity().correctedScore, 4);
      await expectSettled({title: 'Hill', effectScore: '4'});
    });

    test('is cleared from both sides', () async {
      await sync();
      await type({effectScore: '9'});
      await type({effectScore: ''});
      expect(activity().correctedScore, isNull);
      expect(onMac(), {effectScore: null});
      await expectSettled({});
      await type({effectScore: '8'});
      app.now = app.now.add(const Duration(minutes: 1));
      mac.say('a', effectScore, null);
      await sync();
      expect(activity().correctedScore, isNull);
      await expectSettled({});
    });

    for (final (name, mine, theirs, kept) in [
      ('later on the iPhone', 200, 100, '3'),
      ('later on the Mac', 100, 200, '12'),
      ('at the same time', 100, 100, '12'),
    ]) {
      test('changed on both, $name', () async {
        await sync();
        final now = app.now;
        final base = mac.seconds;
        app.now = now.add(Duration(seconds: mine));
        await type({effectScore: '3'}, reaches: false);
        app.now = now;
        mac.say('a', effectScore, '12', changed: base + theirs);
        app.now = now.add(const Duration(minutes: 10));
        await sync();
        await expectSettled({effectScore: kept});
      });
    }

    test(
      'is ignored by a Mac that only knows titles, until its update',
      () async {
        mac.knowsEffectScores = false;
        await sync();
        await type({title: 'Hill', effectScore: '9'});
        expect((await sync()).isComplete, isTrue);
        expect(onMac(), {title: 'Hill'});
        expect(activity().correctedScore, 9);
        mac.knowsEffectScores = true;
        await sync();
        await expectSettled({title: 'Hill', effectScore: '9'});
      },
    );

    test(
      'goes with a deleted activity, stays with one written again',
      () async {
        app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
        await sync();
        await type({effectScore: '9'});
        await type({effectScore: '2'}, id: 'b');
        app
          ..lose('a')
          ..lose('b')
          ..addRun('again', app.morning, meters: 9000);
        await sync();
        expect(await app.ids(), {'again'});
        expect(activity('again').correctedScore, 9);
        final database = await app.store.database;
        expect(await database.query('activity_captions'), hasLength(1));
      },
    );
  });

  test('a title from here and a description from there both stay', () async {
    await sync();
    await type({title: 'Hill'}, reaches: false);
    mac.say('a', comment, 'Wet');
    await sync();
    await expectSettled({title: 'Hill', comment: 'Wet'});
  });

  test('a later clearing beats a change', () async {
    await sync();
    await type({title: 'Hill'});
    mac.say('a', title, 'Lake', changed: mac.seconds + 1);
    app.now = app.now.add(const Duration(minutes: 1));
    await type({title: ''}, reaches: false);
    await sync();
    await expectSettled({});
  });

  test('saved without a difference it is no change', () async {
    await sync();
    await type({title: 'Hill', comment: ''});
    final before = mac.captions['a']!;
    expect(before.keys, [title]);
    final changed = before[title]!.changed;
    app.now = app.now.add(const Duration(hours: 1));
    await type({title: 'Hill ', comment: ' '});
    expect(mac.captions['a']!.keys, [title]);
    expect(mac.captions['a']![title]!.changed, changed);
  });

  test('a change counts although the clock was set back', () async {
    await sync();
    await type({title: 'Hill'});
    final changed = mac.captions['a']![title]!.changed;
    app.now = app.now.subtract(const Duration(hours: 1));
    await type({title: 'Lake'});
    expect(mac.captions['a']![title], (text: 'Lake', changed: changed + 1));
  });

  test('it stays after a start, without the Mac', () async {
    await sync();
    await type({title: 'Hill', comment: 'Wet'}, reaches: false);
    app.start();
    await app.shown.comeBack();
    expect(activity().caption, {title: 'Hill', comment: 'Wet'});
  });

  test('it is shown at once, without a Mac', () async {
    mac.stored = null;
    await app.shown.refresh();
    var told = 0;
    app.shown.addListener(() => told++);
    final reads = app.shown.reads;
    await controller().describe(activity(), {title: 'Hill'});
    expect(activity().caption, {title: 'Hill'});
    expect(told, 1);
    // Then the details on the screen are read again.
    expect(app.shown.reads, reads + 1);
    expect((await app.shown.details(activity())).caption, {title: 'Hill'});
  });

  test('an older Mac does not know it, and that is no error', () async {
    mac.refusesCaptions = 404;
    await sync();
    await type({title: 'Hill'});
    expect((await sync()).isComplete, isTrue);
    expect(activity().caption, {title: 'Hill'});
    // After its update it gets it.
    mac.refusesCaptions = null;
    await sync();
    await expectSettled({title: 'Hill'});
  });

  test('it waits for an activity the Mac does not have yet', () async {
    app.addRun('indoors', DateTime(2030, 5, 19, 8), hasRoute: false);
    await sync();
    expect(activity('indoors').mac!.state, MacState.needsRoute);
    mac.requests.clear();
    await type({title: 'Treadmill'}, id: 'indoors');
    expect(mac.requests, isNot(contains(startsWith('PUT captions'))));
    expect((await sync()).isComplete, isTrue);
    expect(activity('indoors').caption, {title: 'Treadmill'});
  });

  test('one the Mac just lost is no error', () async {
    await sync();
    await type({title: 'Hill'}, reaches: false);
    mac.refusesEntry['a'] = 404;
    expect((await sync()).isComplete, isTrue);
    mac.refusesEntry.clear();
    await sync();
    await expectSettled({title: 'Hill'});
  });

  test('an error with one does not keep back the others', () async {
    app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
    await sync();
    await type({title: 'Hill'}, reaches: false);
    await type({title: 'Lake'}, id: 'b', reaches: false);
    mac.refusesEntry['a'] = 500;
    final told = <SyncProgress?>[];
    mac.onRequest = (request) {
      if (request.startsWith('PUT captions')) told.add(controller().progress);
    };
    expect((await sync()).failed, {SyncStep.captions});
    expect(told, [
      for (final done in [0, 1])
        (phase: SyncPhase.activities, done: done, total: 2),
    ]);
    expect(onMac('b'), {title: 'Lake'});
    mac.refusesEntry.clear();
    await sync();
    await expectSettled({title: 'Hill'});
  });

  for (final request in ['GET captions', 'PUT captions/healthkit/a']) {
    test('a disconnection noticed at $request counts', () async {
      await sync();
      await type({title: 'Hill'}, reaches: false);
      mac.onRequest = (asked) {
        if (asked == request) throw const MacRefusal(401);
      };
      app.now = app.now.add(const Duration(minutes: 1));
      expect(await controller().readAndSync(), isA<DisconnectedByMac>());
    });
  }

  test('it goes to the recording the Mac has from another source', () async {
    mac.add(const Origin('garmin', '7'), app.morning);
    await sync();
    await type({title: 'Hill'});
    expect(onMac('garmin/7'), {title: 'Hill'});
    await expectSettled({title: 'Hill'}, there: 'garmin/7');
    app.now = app.now.add(const Duration(minutes: 1));
    mac.say('garmin/7', title, 'Lake');
    await sync();
    await expectSettled({title: 'Lake'}, there: 'garmin/7');
  });

  group('an activity', () {
    test('that is deleted takes it along', () async {
      app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
      await sync();
      await type({title: 'Hill'});
      await type({title: 'Lake'}, id: 'b');
      app.lose('a');
      await sync();
      final database = await app.store.database;
      expect(await database.query('activity_captions'), [
        containsPair('id', 'b'),
      ]);
    });

    test('that was written again with other values keeps it', () async {
      await sync();
      await type({title: 'Hill', comment: 'Wet'});
      app
        ..lose('a')
        ..addRun('again', app.morning, meters: 9000);
      await sync();
      expect(await app.ids(), {'again'});
      await expectSettled({title: 'Hill', comment: 'Wet'}, id: 'again');
    });

    test('of two versions the later change of each part counts', () async {
      app.addRun('b', DateTime(2030, 5, 19, 8), meters: 7000);
      await sync();
      Future<void> set(String id, CaptionPart part, String text, int at) async {
        await (await app.store.database).insert('activity_captions', {
          'source': 'healthkit',
          'id': id,
          'part': part.name,
          'text': text,
          'changed_s': at,
        });
      }

      await set('b', title, 'late', 9);
      await set('b', comment, 'early', 5);
      await set('a', title, 'early', 5);
      await set('a', comment, 'late', 9);
      final database = await app.store.database;
      final batch = database.batch();
      HealthStore.moveCopies(batch, 'b', 'a');
      await batch.commit();
      await app.shown.reload();
      expect(activity().caption, {title: 'late', comment: 'late'});
      expect(await database.query('activity_captions'), hasLength(2));
    });
  });
}
