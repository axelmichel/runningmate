import 'dart:async';
import 'dart:isolate';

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
import 'screens/home_screen.dart';
import 'texts.dart';
import 'theme/theme.dart';

void main() => runApp(
  CompanionApp(
    source: HealthKitSource(),
    store: HealthStore.onDevice(),
    mac: macOnDevice,
  ),
);

/// The companion app: shows what Apple Health has and exchanges activities with the desktop app.
class CompanionApp extends StatefulWidget {
  const CompanionApp({
    super.key,
    required this.source,
    required this.store,
    required this.mac,
    this.now = DateTime.now,
    this.background = Isolate.run,
  });

  final HealthSource source;
  final HealthStore store;
  final MacAccess mac;
  final DateTime Function() now;
  final Background background;

  @override
  State<CompanionApp> createState() => _CompanionAppState();
}

class _CompanionAppState extends State<CompanionApp> {
  late final _health = HealthController(
    widget.source,
    widget.store,
    now: widget.now,
  );
  late final _mac = MacController(
    health: _health,
    source: widget.source,
    healthStore: widget.store,
    access: widget.mac,
    background: widget.background,
  );
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _comeBack();
    _lifecycle = AppLifecycleListener(
      onHide: _health.leave,
      // Back from the background, e.g. from granting access in the settings.
      onShow: _comeBack,
    );
  }

  /// First what is new in Apple Health, then the exchange with the Mac, if one is paired.
  Future<void> _comeBack() async {
    unawaited(_mac.open());
    await _health.comeBack();
    await _mac.sync();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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
      home: HomeScreen(health: _health, mac: _mac),
    );
  }
}
