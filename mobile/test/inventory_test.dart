import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/inventory.dart';
import 'package:runningmate_companion/health/model.dart';

import 'fake_health.dart';

void main() {
  final morning = DateTime(2030, 5, 20, 8);
  const hour = Duration(hours: 1);

  test('counts entries per source and kind over all batches', () async {
    final health = FakeHealth()
      ..entries = {
        HealthKind.steps: [
          [
            entry(morning, sourceName: 'Watch'),
            entry(morning, sourceId: phone, sourceName: 'phone'),
          ],
          [entry(morning, sourceName: 'Watch')],
        ],
        HealthKind.sleep: [
          [entry(morning, sourceId: other, sourceName: 'Zz')],
        ],
      };
    final inventory = await readInventory(health).last;
    expect(inventory.counting, isNull);
    expect(inventory.sources.map((source) => source.sourceName), [
      'phone',
      'Watch',
      'Zz',
    ]);
    expect(inventory.sources.map((source) => source.counts), [
      {HealthKind.steps: 1},
      {HealthKind.steps: 2},
      {HealthKind.sleep: 1},
    ]);
  });

  test('says how many workouts of a source have a route', () async {
    final next = DateTime(2030, 5, 21, 8);
    final health = FakeHealth()
      ..entries = {
        HealthKind.workouts: [
          [
            entry(morning, length: hour),
            entry(morning, length: hour, sourceId: other),
          ],
          [entry(next, length: hour)],
        ],
        HealthKind.routes: [
          // Two parts of one workout.
          [
            entry(morning, length: const Duration(minutes: 20)),
            entry(
              morning.add(const Duration(minutes: 30)),
              length: const Duration(minutes: 20),
            ),
          ],
        ],
      };
    final sources = (await readInventory(health).last).sources;
    final byId = {for (final source in sources) source.sourceId: source};
    expect(byId[watch]!.counts, {HealthKind.workouts: 2, HealthKind.routes: 2});
    expect(byId[watch]!.workoutsWithRoute, 1);
    expect(byId[other]!.workoutsWithRoute, 0);
  });

  test('a renamed source keeps its latest name', () async {
    final health = FakeHealth()
      ..entries = {
        HealthKind.steps: [
          [
            entry(morning, sourceName: 'Old name'),
            entry(morning, sourceName: 'New name'),
          ],
        ],
      };
    expect(
      (await readInventory(health).last).sources.single.sourceName,
      'New name',
    );
  });

  test(
    'an older entry of a later kind does not bring back the old name',
    () async {
      final health = FakeHealth()
        ..entries = {
          HealthKind.workouts: [
            [entry(morning, sourceName: 'New name')],
          ],
          HealthKind.weight: [
            [entry(DateTime(2024), sourceName: 'Old name')],
          ],
        };
      expect(
        (await readInventory(health).last).sources.single.sourceName,
        'New name',
      );
    },
  );

  test('shows the workouts while their routes are being counted', () async {
    final health = FakeHealth()
      ..entries = {
        HealthKind.workouts: [
          [entry(morning, length: hour)],
        ],
        HealthKind.routes: [
          [entry(morning, length: hour)],
        ],
      };
    final inventories = await readInventory(health).toList();
    final meanwhile = inventories
        .firstWhere((inventory) => inventory.counting == HealthKind.routes)
        .sources
        .single;
    // Also not changed by what was counted after it.
    expect(meanwhile.counts, {HealthKind.workouts: 1});
    expect(meanwhile.workoutsWithRoute, isNull);
    expect(inventories.last.sources.single.workoutsWithRoute, 1);
  });

  test('tells which kind is being counted, every kind once', () async {
    final counting = await readInventory(FakeHealth())
        .map((inventory) => inventory.counting)
        .toList();
    expect(counting, [...HealthKind.values, null]);
  });
}
