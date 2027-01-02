import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/model.dart';
import 'package:runningmate_companion/health/recording.dart';
import 'package:runningmate_companion/health/summary_reader.dart';
import 'package:runningmate_companion/health/training_effect.dart';
import 'package:runningmate_companion/profile/training.dart';

import 'fake_health.dart';
import 'fake_store.dart';

/// The load of the activities for the fitness is calculated once and kept.
void main() {
  final start = DateTime(2030, 5, 19, 8);
  final now = DateTime(2030, 5, 20, 12);
  final basis = HeartRateBasis(maximum: 185, measured: 52);
  late HealthController health;

  List<HeartRatePoint> beats(double bpm) => [
    for (var i = 0; i < 240; i++)
      HeartRatePoint(start.add(Duration(seconds: 5 * i)), bpm),
  ];
  Workout session(String id, {String sport = 'swimming'}) =>
      workout(id, start, sport: sport, length: const Duration(minutes: 20));

  Future<void> store(List<Workout> activities) =>
      testStore.mergeActivities(DateTime(2030), now, activities, readAt: now);

  Future<Map<String, double?>> read({
    HeartRateBasis? on,
    bool Function()? goOn,
    void Function(SummariesRead read)? onRead,
  }) async => health.peakEpocs(
    await testStore.activities(),
    basisOf: (_) => on ?? basis,
    goOn: goOn ?? () => true,
    onRead: onRead,
  );

  /// Makes the stored ones recognisable.
  Future<void> mark() async =>
      (await testStore.database).update('peak_epocs', {'peak': 1000.0});

  setUp(() async {
    testStore = memoryStore();
    health = HealthController(FakeHealth(), testStore, now: () => now);
    await store([session('a'), session('b', sport: 'yoga')]);
    await testStore.saveHeartRate('a', (points: beats(150), source: null));
    await testStore.saveHeartRate('b', (points: const [], source: null));
  });

  test('is that of the training effect, and null without heart rate', () async {
    final recording = Recording.of(
      session('a').withDetails(const [], beats(150)),
    );
    final effect = TrainingEffect.of(recording.samples, basis)!;
    final found = await read();
    expect(found, {'a': closeTo(effect.peakEpoc, 0.051), 'b': null});
    expect(found['a'], greaterThan(10));
  });

  test('of the activity shown is that of its recording, stored or not', () {
    final shown = session('a');
    final recording = Recording.of(shown.withDetails(const [], beats(150)));
    final trend = Training(shown, recording, const []).trend(basis, const {});
    expect(trend.single.fitness, recording.peakEpoc(basis)! / 42);
  });

  test('is kept, also that there is none', () async {
    final progress = <SummariesRead>[];
    await read(onRead: progress.add);
    expect([for (final (from: _, :share) in progress) share], [0.5, 1]);
    await mark();
    progress.clear();
    expect(await read(onRead: progress.add), {'a': 1000, 'b': 1000});
    expect(progress, isEmpty);
  });

  test('is calculated again for other heart rates', () async {
    final first = await read();
    for (final other in [
      HeartRateBasis(maximum: 195, measured: 52),
      HeartRateBasis(maximum: 195, measured: 45),
    ]) {
      await mark();
      final found = await read(on: other);
      expect(found['a'], isNot(1000));
      expect(found['a'], isNot(first['a']));
      expect(found['b'], isNull);
    }
  });

  test('is calculated again when the heart rate changed', () async {
    final first = (await read())['a']!;
    await testStore.saveHeartRate('a', (points: beats(120), source: null));
    expect((await testStore.peakEpocs()).keys, ['b']);
    expect((await read())['a'], lessThan(first));
  });

  test('goes with its activity', () async {
    await read();
    await store([session('a')]);
    expect((await testStore.peakEpocs()).keys, ['a']);
    expect(await testStore.calculatePeakEpoc('b', basis), isNull);
    expect((await testStore.peakEpocs()).keys, ['a']);
  });

  test('stops, and goes on where it was', () async {
    var left = 1;
    expect(await read(goOn: () => left-- > 0), hasLength(1));
    expect(await testStore.peakEpocs(), hasLength(1));
    expect(await read(), hasLength(2));
  });
}
