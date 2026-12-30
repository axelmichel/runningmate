import 'dart:async';
import 'dart:isolate';

import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'health/health_controller.dart';
import 'health/health_kit_source.dart';
import 'health/health_source.dart';
import 'health/health_store.dart';
import 'mac/mac_controller.dart';
import 'mac/mac_link.dart';
import 'mac/mac_on_device.dart';
import 'mac/mac_sync.dart';
import 'map/map_controller.dart';
import 'map/tile_source.dart';
import 'open_link.dart';
import 'profile/profile_controller.dart';
import 'providers.dart';
import 'providers/provider_controller.dart';
import 'providers/provider_on_device.dart';
import 'providers/provider_service.dart';
import 'screens/home_screen.dart';
import 'texts.dart';
import 'theme/theme.dart';

void main() => runApp(
  CompanionApp(
    source: HealthKitSource(),
    store: HealthStore.onDevice(),
    mac: macOnDevice,
    tiles: HttpTileSource(),
    providerKeychain: const IosProviderKeychain(),
  ),
);

/// The companion app: shows what Apple Health has, and exchanges activities with the providers and
/// the desktop app, with which it also matches the user's details.
class CompanionApp extends StatefulWidget {
  const CompanionApp({
    super.key,
    required this.source,
    required this.store,
    required this.mac,
    required this.tiles,
    required this.providerKeychain,
    this.now = DateTime.now,
    this.background = Isolate.run,
    this.providers = activityProviders,
    this.openSystemSettings = AppSettings.openAppSettings,
    this.openLink = openInBrowser,
  });

  final HealthSource source;
  final HealthStore store;
  final MacAccess mac;

  /// Where the map comes from.
  final TileSource tiles;
  final DateTime Function() now;
  final Background background;
  final List<ActivityProvider> providers;

  /// Where the credentials of the providers are.
  final ProviderKeychain providerKeychain;

  /// Opens the settings of iOS at those of the app, where its language and access are.
  final Future<void> Function() openSystemSettings;

  /// Shows a page of the web.
  final OpenLink openLink;

  @override
  State<CompanionApp> createState() => _CompanionAppState();
}

class _CompanionAppState extends State<CompanionApp> {
  late final _health = HealthController(
    widget.source,
    widget.store,
    now: widget.now,
    providerApps: ProviderController.appsOf(widget.providers),
  );
  late final _providers = ProviderController(
    providers: widget.providers,
    health: _health,
    source: widget.source,
    healthStore: widget.store,
    keychain: widget.providerKeychain,
    background: widget.background,
  );
  late final _profile = ProfileController(
    health: _health,
    source: widget.source,
    healthStore: widget.store,
  );
  late final _mac = MacController(
    health: _health,
    profile: _profile,
    source: widget.source,
    healthStore: widget.store,
    access: widget.mac,
    background: widget.background,
  );
  late final _map = MapController(
    healthStore: widget.store,
    source: widget.tiles,
    background: widget.background,
  );
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _comeBack();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _mac.ignoreWishes();
        unawaited(_health.leave());
      },
      // Back from the background, e.g. from granting access in the settings.
      onShow: _comeBack,
    );
  }

  /// First what is new in Apple Health. Then the exchange with the Mac, if one is paired, and, if all
  /// are kept in sync, that with the providers, each on its own: neither waits for the other or fails
  /// because of it.
  Future<void> _comeBack() async {
    // First, as the settings can be opened while the rest is still read.
    await _ifPossible(_profile.open);
    await _ifPossible(_map.open);
    unawaited(_mac.open());
    _mac.heedWishes();
    await _health.comeBack();
    unawaited(_providers.comeBack());
    await _ifPossible(_profile.readHealth);
    await _mac.sync();
  }

  /// What fails here is tried again the next time, and before a detail is changed.
  static Future<void> _ifPossible(Future<void> Function() work) async {
    try {
      await work();
    } on Exception {
      // Everything else works without the details.
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _mac.ignoreWishes();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RunningMate',
      theme: appTheme(Brightness.light),
      darkTheme: appTheme(Brightness.dark),
      localizationsDelegates: const [
        Texts.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: Texts.supportedLocales,
      // Above the screens and their sheets.
      builder: (_, child) => LinkOpener(
        open: widget.openLink,
        child: SystemSettings(open: widget.openSystemSettings, child: child!),
      ),
      home: HomeScreen(
        health: _health,
        mac: _mac,
        profile: _profile,
        map: _map,
        providers: _providers,
      ),
    );
  }
}
