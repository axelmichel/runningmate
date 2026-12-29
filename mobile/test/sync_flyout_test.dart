import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/health/health_controller.dart';
import 'package:runningmate_companion/health/health_source.dart';
import 'package:runningmate_companion/main.dart';
import 'package:runningmate_companion/profile/matching.dart';
import 'package:runningmate_companion/profile/profile.dart';
import 'package:runningmate_companion/profile/profile_store.dart';
import 'package:runningmate_companion/providers/provider_service.dart';
import 'package:runningmate_companion/providers/provider_store.dart';
import 'package:runningmate_companion/screens/provider_screen.dart';
import 'package:runningmate_companion/providers/provider_controller.dart';
import 'package:runningmate_companion/texts.dart';
import 'package:runningmate_companion/widgets/app_switch.dart';
import 'package:runningmate_companion/widgets/progress_line.dart';

import 'fake_health.dart';
import 'fake_mac.dart';
import 'fake_provider.dart';
import 'fake_store.dart';
import 'fake_tiles.dart';
import 'sync_flyout.dart';

/// The flyout beside the title, the switch **Keep all in sync** and the syncs of each connection,
/// as the user sees them.
void main() {
  final morning = DateTime(2030, 5, 20, 8);
  late DateTime now;
  late FakeHealth health;
  late FakeMac mac;
  late FakeProvider garmin;
  late FakeProvider other;
  late FakeProviderKeychain keychain;

  setUp(() {
    now = DateTime(2030, 5, 20, 9, 20);
    health = FakeHealth()
      ..allWorkouts = [workout('a', morning, distanceMeters: 5000)];
    mac = FakeMac(now: () => now)..found = [];
    garmin = FakeProvider(id: 'garmin', name: 'Garmin Connect');
    other = FakeProvider(id: 'strava', name: 'Strava', canImport: false);
    keychain = FakeProviderKeychain();
    testStore = memoryStore(now: () => now);
  });

  void pair() => mac
    ..pair()
    ..found = [mac.address];

  void signIn([List<String> ids = const ['garmin', 'strava']]) {
    for (final id in ids) {
      keychain.stored[id] = 'secret';
    }
  }

  Future<void> open(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(390, 1400),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.localesTestValue = [Locale(language)];
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      CompanionApp(
        source: health,
        store: testStore,
        mac: mac.access,
        tiles: noTiles,
        background: inTest,
        now: () => now,
        providers: [...withFakeGarmin(garmin).take(2), other.provider],
        providerKeychain: keychain,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> comeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  /// Forgets what was asked so far.
  void clear() {
    garmin.requests.clear();
    other.requests.clear();
    mac.requests.clear();
    health.accessRequests = 0;
  }

  Future<void> openFlyout(WidgetTester tester) async {
    await toggleFlyout(tester);
    await tester.pumpAndSettle();
  }

  Future<void> tapRow(WidgetTester tester, String name) async {
    await tester.tap(syncRow(name));
    await tester.pumpAndSettle();
  }

  /// The switch of the open flyout.
  Finder flyoutSwitch() => find.byType(AppSwitch).last;

  bool isOn(WidgetTester tester) =>
      tester.widget<AppSwitch>(flyoutSwitch()).value;

  Future<bool> stored() => ProviderStore(testStore).keepsAllInSync();

  Future<void> keepInSync() => ProviderStore(testStore).setKeepsAllInSync(true);

  /// What the row of [name] says below it.
  String detail(WidgetTester tester, String name) => tester
      .widgetList<Text>(
        find.descendant(of: syncRow(name), matching: find.byType(Text)),
      )
      .elementAt(1)
      .data!;

  bool canTap(WidgetTester tester, String name) =>
      tester.widget<InkWell>(syncRow(name)).onTap != null;

  Finder snack(String text) =>
      find.descendant(of: find.byType(SnackBar), matching: find.text(text));

  group('the rows of the flyout', () {
    testWidgets('are Apple Health alone without Mac and providers', (
      tester,
    ) async {
      await open(tester);
      await openFlyout(tester);
      expect(find.text('Apple Health'), findsOneWidget);
      expect(find.text('Mac'), findsNothing);
      expect(find.text('Garmin Connect'), findsNothing);
      expect(find.text('Strava'), findsNothing);
      expect(find.text('Keep all in sync'), findsOneWidget);
      expect(isOn(tester), isFalse);
      expect(detail(tester, 'Apple Health'), 'Last synced just now');
    });

    testWidgets('are the Mac instead of Apple Health once paired', (
      tester,
    ) async {
      pair();
      signIn(['garmin']);
      await open(tester);
      await openFlyout(tester);
      expect(find.text('Apple Health'), findsNothing);
      expect(detail(tester, 'Mac'), 'Last synced just now');
      expect(detail(tester, 'Garmin Connect'), 'Import');
      // Only those signed in to.
      expect(find.text('Strava'), findsNothing);
    });

    testWidgets('are one for each provider signed in to', (tester) async {
      signIn();
      await open(tester);
      await openFlyout(tester);
      expect(detail(tester, 'Garmin Connect'), 'Import');
      // Nothing is transferred before the export is turned on.
      expect(detail(tester, 'Strava'), 'Nothing is transferred');
      expect(canTap(tester, 'Strava'), isFalse);
      expect(canTap(tester, 'Garmin Connect'), isTrue);
    });
  });

  testWidgets('a provider without a sport picked has nothing to transfer', (
    tester,
  ) async {
    signIn(['garmin']);
    await ProviderStore(testStore).save('garmin', (
      settings: TransferSettings.initial(now).copyWith(sports: const {}),
      listedAt: null,
      syncedAt: null,
    ));
    await open(tester);
    await openFlyout(tester);
    expect(detail(tester, 'Garmin Connect'), 'Nothing is transferred');
    expect(canTap(tester, 'Garmin Connect'), isFalse);
  });

  group('tapping a row syncs only that', () {
    Future<void> exportToStrava(WidgetTester tester) async {
      await ProviderStore(testStore).save('strava', (
        settings: TransferSettings.initial(now)
            .copyWith(imports: false, exports: true),
        listedAt: null,
        syncedAt: null,
      ));
    }

    testWidgets('Garmin Connect', (tester) async {
      pair();
      signIn();
      await exportToStrava(tester);
      await open(tester);
      clear();
      await openFlyout(tester);
      await tapRow(tester, 'Garmin Connect');
      expect(garmin.requests, isNotEmpty);
      expect(other.requests, isEmpty);
      expect(mac.requests, isEmpty);
      expect(snack('Garmin Connect synced'), findsOneWidget);
      expect(detail(tester, 'Garmin Connect'), 'Import · today, 9:20\u202fAM');
    });

    testWidgets('Strava', (tester) async {
      pair();
      signIn();
      await exportToStrava(tester);
      // Without a route it would wait a day.
      health.allRoutes = [route(morning, const Duration(hours: 1))];
      await open(tester);
      clear();
      await openFlyout(tester);
      await tapRow(tester, 'Strava');
      expect(other.requests, contains('upload'));
      expect(garmin.requests, isEmpty);
      expect(mac.requests, isEmpty);
      expect(snack('Strava synced'), findsOneWidget);
    });

    testWidgets('the Mac, with Apple Health', (tester) async {
      pair();
      signIn();
      await open(tester);
      clear();
      await openFlyout(tester);
      await tapRow(tester, 'Mac');
      expect(mac.requests, isNotEmpty);
      expect(health.accessRequests, 1);
      expect(garmin.requests, isEmpty);
      expect(other.requests, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('Apple Health', (tester) async {
      signIn();
      await open(tester);
      clear();
      await openFlyout(tester);
      await tapRow(tester, 'Apple Health');
      expect(health.accessRequests, 1);
      expect(garmin.requests, isEmpty);
      expect(snack('Updated: 1 activity'), findsOneWidget);
    });

    testWidgets('Apple Health, beside the daily values', (tester) async {
      await open(tester);
      await tester.tap(find.text('Daily values'));
      await tester.pumpAndSettle();
      await openFlyout(tester);
      await tapRow(tester, 'Apple Health');
      expect(snack('Daily values updated'), findsOneWidget);
    });
  });

  group('a running sync', () {
    testWidgets('of a provider says so and is not started twice', (
      tester,
    ) async {
      signIn(['garmin']);
      await open(tester);
      final gate = Completer<void>();
      garmin.onRequest = (_) => gate.future;
      clear();
      await openFlyout(tester);
      await tester.tap(syncRow('Garmin Connect'));
      await tester.pump();
      expect(detail(tester, 'Garmin Connect'), 'Syncing…');
      expect(canTap(tester, 'Garmin Connect'), isFalse);
      // Apple Health is not kept waiting for it.
      expect(canTap(tester, 'Apple Health'), isTrue);
      await tester.tap(syncRow('Garmin Connect'));
      // Also while it waits for its turn after the patience with it ran out, and Apple Health is
      // read.
      await tester.pump(const Duration(seconds: 11));
      expect(detail(tester, 'Garmin Connect'), 'Syncing…');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(
        garmin.requests.where((one) => one.startsWith('list')),
        hasLength(1),
      );
      expect(snack('Garmin Connect synced'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(canTap(tester, 'Garmin Connect'), isTrue);
    });

    testWidgets('says its end also if the flyout was closed meanwhile', (
      tester,
    ) async {
      signIn(['garmin']);
      await open(tester);
      final gate = Completer<void>();
      garmin.onRequest = (_) => gate.future;
      await openFlyout(tester);
      await tester.tap(syncRow('Garmin Connect'));
      await tester.pump();
      await toggleFlyout(tester);
      expect(find.text('Keep all in sync'), findsNothing);
      gate.complete();
      await tester.pumpAndSettle();
      expect(snack('Garmin Connect synced'), findsOneWidget);
    });

    testWidgets('of the Mac says how far it is and keeps no provider waiting', (
      tester,
    ) async {
      pair();
      signIn(['garmin']);
      await open(tester);
      final gate = Completer<void>();
      health.gate = gate;
      clear();
      await openFlyout(tester);
      await tester.tap(syncRow('Mac'));
      await tester.pump();
      expect(detail(tester, 'Mac'), 'Syncing…');
      expect(canTap(tester, 'Mac'), isFalse);
      expect(canTap(tester, 'Garmin Connect'), isTrue);
      health.gate = null;
      gate.complete();
      await tester.pumpAndSettle();
      expect(canTap(tester, 'Mac'), isTrue);
    });

    testWidgets('of the first read of Apple Health says how far it is', (
      tester,
    ) async {
      final gate = Completer<void>();
      health.gate = gate;
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        CompanionApp(
          source: health,
          store: testStore,
          mac: mac.access,
          tiles: noTiles,
          background: inTest,
          now: () => now,
          providers: const [],
          providerKeychain: keychain,
        ),
      );
      await tester.pump();
      await tester.pump();
      await toggleFlyout(tester);
      expect(detail(tester, 'Apple Health'), 'Syncing…');
      expect(canTap(tester, 'Apple Health'), isFalse);
      health.gate = null;
      gate.complete();
      await tester.pumpAndSettle();
      // The open flyout follows.
      expect(canTap(tester, 'Apple Health'), isTrue);
      expect(detail(tester, 'Apple Health'), 'Last synced just now');
    });
  });

  testWidgets('a provider waiting for Apple Health still says that it syncs', (
    tester,
  ) async {
    signIn(['garmin']);
    await open(tester);
    final gate = Completer<void>();
    health.gate = gate;
    await openFlyout(tester);
    await tester.tap(syncRow('Garmin Connect'));
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    expect(detail(tester, 'Garmin Connect'), 'Syncing…');
    expect(canTap(tester, 'Garmin Connect'), isFalse);
    health.gate = null;
    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the flyout follows a read it did not start', (tester) async {
    await open(tester);
    await openFlyout(tester);
    final gate = Completer<void>();
    health.gate = gate;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(canTap(tester, 'Apple Health'), isFalse);
    health.gate = null;
    gate.complete();
    await tester.pumpAndSettle();
    expect(canTap(tester, 'Apple Health'), isTrue);
  });

  test('the end of a read is told, and that it no longer reads', () async {
    final controller = HealthController(health, testStore, now: () => now);
    final reading = <bool>[];
    controller.addListener(() => reading.add(controller.isReading));
    await controller.refresh();
    expect(reading.last, isFalse);
  });

  group('the progress', () {
    double? share(WidgetTester tester, String name) => tester
        .widget<ProgressLine>(
          find.descendant(
            of: syncRow(name),
            matching: find.byType(ProgressLine),
          ),
        )
        .share;

    testWidgets('of the Mac is that of the exchange', (tester) async {
      pair();
      health.allWorkouts = [
        for (var i = 1; i <= 4; i++)
          workout('$i', DateTime(2030, 5, i, 8), distanceMeters: 5000),
      ];
      await open(tester);
      health.allWorkouts = [
        ...health.allWorkouts,
        for (var i = 11; i <= 14; i++)
          workout('$i', DateTime(2030, 5, i, 8), distanceMeters: 5000),
      ];
      final gate = Completer<void>();
      mac.onRequest = (request) =>
          request == 'PUT healthkit/13' ? gate.future : null;
      await openFlyout(tester);
      await tester.tap(syncRow('Mac'));
      for (var i = 0; i < 20; i++) {
        await tester.pump();
      }
      expect(detail(tester, 'Mac'), startsWith('Activities '));
      expect(share(tester, 'Mac'), inExclusiveRange(0, 1));
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ProgressLine), findsNothing);
    });

    testWidgets('of the first read is how far back it is', (tester) async {
      final gate = Completer<void>();
      health
        ..historyGate = gate
        ..allWorkouts = [workout('a', morning), workout('b', DateTime(2029))];
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        CompanionApp(
          source: health,
          store: testStore,
          mac: mac.access,
          tiles: noTiles,
          background: inTest,
          now: () => now,
          providers: const [],
          providerKeychain: keychain,
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump();
      }
      await toggleFlyout(tester);
      expect(
        detail(tester, 'Apple Health'),
        startsWith('Reading all your activities once'),
      );
      expect(share(tester, 'Apple Health'), isNotNull);
      health.historyGate = null;
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(ProgressLine), findsNothing);
    });
  });

  testWidgets('a setting that cannot be kept stays off and starts nothing', (
    tester,
  ) async {
    signIn(['garmin']);
    await open(tester);
    await (await testStore.database).execute(
      "CREATE TRIGGER no BEFORE INSERT ON state WHEN NEW.name = "
      "'keeps_all_in_sync' BEGIN SELECT RAISE(FAIL, 'full'); END",
    );
    clear();
    await openFlyout(tester);
    await tester.tap(flyoutSwitch());
    await tester.pumpAndSettle();
    expect(isOn(tester), isFalse);
    expect(garmin.requests, isEmpty);
    expect(health.accessRequests, 0);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a missing access is in the row of Apple Health', (tester) async {
    health.accessError = const HealthAccessDenied();
    await open(tester);
    await openFlyout(tester);
    expect(detail(tester, 'Apple Health'), 'No access');
  });

  group('a problem', () {
    testWidgets('of a provider is in its row and in the message', (
      tester,
    ) async {
      signIn(['garmin']);
      await open(tester);
      garmin.error = const ProviderUnreachable();
      await openFlyout(tester);
      await tapRow(tester, 'Garmin Connect');
      expect(detail(tester, 'Garmin Connect'), 'Not reached');
      expect(snack('Garmin Connect: Not reached'), findsOneWidget);
      // It can be tried again.
      expect(canTap(tester, 'Garmin Connect'), isTrue);
    });

    testWidgets('of another provider is not in the message', (tester) async {
      signIn();
      await ProviderStore(testStore).save('strava', (
        settings: TransferSettings.initial(now).copyWith(exports: true),
        listedAt: null,
        syncedAt: null,
      ));
      await open(tester);
      other.error = const ProviderUnreachable();
      await openFlyout(tester);
      await tapRow(tester, 'Strava');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tapRow(tester, 'Garmin Connect');
      expect(snack('Garmin Connect synced'), findsOneWidget);
    });

    testWidgets('that Apple Health is locked is no end to speak of', (
      tester,
    ) async {
      signIn(['garmin']);
      await open(tester);
      health.accessError = const HealthLocked();
      await openFlyout(tester);
      await tapRow(tester, 'Garmin Connect');
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('of the details is in the row of the Mac', (tester) async {
      pair();
      health.allWorkouts = [workout('a', morning, distanceMeters: 5000)];
      mac.refusesDetails = 422;
      await ProfileStore(testStore).save(
        Profile(
          today: now,
          entered: const {Detail.weight: 70.0},
          matching: const Matching(isOn: true),
        ),
      );
      await open(tester);
      await openFlyout(tester);
      await tapRow(tester, 'Mac');
      expect(detail(tester, 'Mac'), 'Not everything was synced');
    });

    testWidgets('that the iPhone is locked is no end of a read', (
      tester,
    ) async {
      await open(tester);
      health.accessError = const HealthLocked();
      await openFlyout(tester);
      await tapRow(tester, 'Apple Health');
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('of the Mac is in its row', (tester) async {
      pair();
      await open(tester);
      mac.isReachable = false;
      await openFlyout(tester);
      await tapRow(tester, 'Mac');
      expect(detail(tester, 'Mac'), 'The Mac does not answer');
    });

    testWidgets('of Apple Health is in its row', (tester) async {
      await open(tester);
      health.accessError = const FormatException('broken');
      await openFlyout(tester);
      await tapRow(tester, 'Apple Health');
      expect(
        detail(tester, 'Apple Health'),
        'Apple Health could not be read. Pull down to try again.',
      );
      expect(
        snack('Apple Health could not be read. Pull down to try again.'),
        findsOneWidget,
      );
    });
  });

  test('what was kept is told also without providers', () async {
    await keepInSync();
    final keeps = <bool>[];
    final controller = ProviderController(
      providers: const [],
      health: HealthController(health, testStore, now: () => now),
      source: health,
      healthStore: testStore,
      keychain: keychain,
      background: inTest,
    );
    controller.addListener(() => keeps.add(controller.keepsAllInSync));
    await controller.open();
    expect(keeps, [true]);
  });

  group('keeping all in sync', () {
    testWidgets('off, opening the app leaves the providers alone', (
      tester,
    ) async {
      pair();
      signIn();
      await open(tester);
      expect([...garmin.requests, ...other.requests], isEmpty);
      expect(mac.requests, isNotEmpty);
      expect(health.accessRequests, greaterThan(0));
      clear();
      await comeBack(tester);
      expect([...garmin.requests, ...other.requests], isEmpty);
      expect(mac.requests, isNotEmpty);
    });

    testWidgets('on, opening the app and coming back sync them, too', (
      tester,
    ) async {
      signIn(['garmin']);
      await keepInSync();
      await open(tester);
      expect(garmin.requests, isNotEmpty);
      clear();
      await comeBack(tester);
      expect(garmin.requests, isNotEmpty);
    });

    testWidgets(
      'turned on in the flyout starts what does not run, and is kept',
      (tester) async {
        pair();
        signIn(['garmin']);
        await open(tester);
        clear();
        await openFlyout(tester);
        await tester.tap(flyoutSwitch());
        await tester.pumpAndSettle();
        expect(isOn(tester), isTrue);
        expect(await stored(), isTrue);
        expect(garmin.requests, isNotEmpty);
        expect(mac.requests, isNotEmpty);
        // Several syncs, so no message of one.
        expect(find.byType(SnackBar), findsNothing);
        clear();
        await tester.tap(flyoutSwitch());
        await tester.pumpAndSettle();
        expect(isOn(tester), isFalse);
        expect(await stored(), isFalse);
        expect([...garmin.requests, ...mac.requests], isEmpty);
      },
    );

    testWidgets('turned on does not start a running sync again', (
      tester,
    ) async {
      signIn(['garmin']);
      await open(tester);
      final gate = Completer<void>();
      garmin.onRequest = (_) => gate.future;
      clear();
      await openFlyout(tester);
      await tester.tap(syncRow('Garmin Connect'));
      await tester.pump();
      await tester.tap(flyoutSwitch());
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(
        garmin.requests.where((one) => one.startsWith('list')),
        hasLength(1),
      );
    });

    testWidgets('turned on does not exchange with the Mac a second time', (
      tester,
    ) async {
      pair();
      await open(tester);
      final gate = Completer<void>();
      // What one exchange with the Mac asks first.
      clear();
      await openFlyout(tester);
      await tapRow(tester, 'Mac');
      final first = mac.requests.first;
      mac.onRequest = (request) => request == first ? gate.future : null;
      clear();
      await tester.tap(syncRow('Mac'));
      await tester.pump();
      await tester.tap(flyoutSwitch());
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();
      expect(mac.requests.where((one) => one == first), hasLength(1));
    });

    testWidgets('turned on without a Mac reads Apple Health, once', (
      tester,
    ) async {
      await open(tester);
      final gate = Completer<void>();
      health.gate = gate;
      clear();
      await openFlyout(tester);
      await tester.tap(syncRow('Apple Health'));
      await tester.pump();
      await tester.tap(flyoutSwitch());
      await tester.pump();
      health.gate = null;
      gate.complete();
      await tester.pumpAndSettle();
      // One read, and one more for the providers, of which there are none.
      expect(health.accessRequests, 2);
    });

    testWidgets('is the same switch on the connections', (tester) async {
      signIn(['garmin']);
      await open(tester);
      await tester.tap(find.text('Connections'));
      await tester.pumpAndSettle();
      expect(isOn(tester) || await stored(), isFalse);
      // At the top of the screen.
      expect(
        tester.getTopLeft(find.text('Keep all in sync')).dy,
        lessThan(tester.getTopLeft(find.text('iPhone')).dy),
      );
      clear();
      await tester.tap(find.byType(AppSwitch).first);
      await tester.pumpAndSettle();
      expect(await stored(), isTrue);
      expect(
        tester.widget<AppSwitch>(find.byType(AppSwitch).first).value,
        isTrue,
      );
      expect(garmin.requests, isNotEmpty);
      await tester.tap(find.text('Activities'));
      await tester.pumpAndSettle();
      await openFlyout(tester);
      expect(isOn(tester), isTrue);
      await tester.tap(flyoutSwitch());
      await tester.pumpAndSettle();
      await toggleFlyout(tester);
      await tester.tap(find.text('Connections'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppSwitch>(find.byType(AppSwitch).first).value,
        isFalse,
      );
    });
  });

  group('the sync now of a provider', () {
    final buttons = find.widgetWithText(OutlinedButton, 'Sync now');

    Future<void> connections(WidgetTester tester) async {
      await open(tester);
      await tester.tap(find.text('Connections'));
      await tester.pumpAndSettle();
    }

    testWidgets('syncs that one alone, and says that it does', (tester) async {
      pair();
      signIn();
      await connections(tester);
      // Nothing is transferred with Strava.
      expect(
        [
          for (final one in tester.widgetList<OutlinedButton>(buttons))
            one.onPressed != null,
        ],
        // Garmin Connect and Strava; the Mac card has a filled one.
        [true, false],
      );
      final gate = Completer<void>();
      garmin.onRequest = (_) => gate.future;
      clear();
      await tester.tap(buttons.first);
      await tester.pump();
      expect(find.widgetWithText(OutlinedButton, 'Syncing…'), findsOneWidget);
      gate.complete();
      await tester.pumpAndSettle();
      expect(garmin.requests, isNotEmpty);
      expect(other.requests, isEmpty);
      expect(mac.requests, isEmpty);
      // And Apple Health.
      expect(find.text('Import · today, 9:20\u202fAM'), findsNWidgets(2));
    });

    testWidgets('leaves the row leading to the provider', (tester) async {
      signIn(['garmin']);
      await connections(tester);
      await tester.tap(find.text('Garmin Connect'));
      await tester.pumpAndSettle();
      expect(find.byType(ProviderScreen), findsOneWidget);
    });

    testWidgets('on the screen of a provider syncs that one alone', (
      tester,
    ) async {
      signIn();
      await ProviderStore(testStore).save('strava', (
        settings: TransferSettings.initial(now).copyWith(exports: true),
        listedAt: null,
        syncedAt: null,
      ));
      await connections(tester);
      await tester.tap(find.text('Garmin Connect'));
      await tester.pumpAndSettle();
      clear();
      await tester.tap(find.text('Sync now').last);
      await tester.pumpAndSettle();
      expect(garmin.requests, isNotEmpty);
      expect(other.requests, isEmpty);
    });
  });

  for (final language in ['en', 'fr', 'de']) {
    testWidgets('the flyout fits a small iPhone with large text ($language)', (
      tester,
    ) async {
      pair();
      signIn();
      garmin.error = const ProviderUnavailable('x');
      await keepInSync();
      await open(
        tester,
        language: language,
        size: const Size(320, 568),
        textScale: 2,
      );
      await openFlyout(tester);
      expect(tester.takeException(), isNull);
      final texts = Texts(Locale(language));
      expect(find.text(texts.keepAllInSync), findsOneWidget);
      expect(
        find.text(texts.providerProblem(ProviderProblem.unavailable)),
        findsOneWidget,
      );
    });
  }
}
