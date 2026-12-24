import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'health/health_controller.dart';
import 'health/health_kit_source.dart';
import 'health/health_source.dart';
import 'screens/home_screen.dart';
import 'texts.dart';
import 'theme/theme.dart';

void main() => runApp(CompanionApp(source: HealthKitSource()));

/// The companion app: shows what Apple Health has; pairing with the desktop app follows.
class CompanionApp extends StatefulWidget {
  const CompanionApp({
    super.key,
    required this.source,
    this.now = DateTime.now,
    this.newActivities = const {},
  });

  final HealthSource source;
  final DateTime Function() now;

  /// The ids of the activities to mark as new; nothing tells them apart yet.
  final Set<String> newActivities;

  @override
  State<CompanionApp> createState() => _CompanionAppState();
}

class _CompanionAppState extends State<CompanionApp> {
  late final _health = HealthController(widget.source, now: widget.now);
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _health.refresh();
    // Back from the background, e.g. from granting access in the settings.
    _lifecycle = AppLifecycleListener(onShow: _health.refresh);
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
      home: HomeScreen(health: _health, newActivities: widget.newActivities),
    );
  }
}
