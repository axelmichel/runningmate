import 'dart:async';

import 'package:flutter/material.dart';

import '../health/health_controller.dart';
import '../mac/mac_controller.dart';
import '../providers.dart';
import '../providers/provider_controller.dart';
import '../texts.dart';
import 'settings_parts.dart';

/// What the syncs of the flyout beside the title and of the connections have in common.

/// Why the last exchange with the Mac did not bring everything across, null if nothing did.
String? macProblem(Texts texts, MacController mac) => switch (mac.outcome) {
  SyncDone() when mac.details == DetailsMatch.failed => texts.notAllSynced,
  SyncDone(isComplete: true) when mac.syncedAt != null => null,
  SyncDone() => texts.notAllSynced,
  final MacNotReached missed => texts.whyNotReached(missed),
  HealthNotRead() => texts.healthNotRead,
  SyncFailed() => texts.syncFailed,
  DisconnectedByMac() || null => null,
};

/// What is wrong with the access to Apple Health, null if nothing is known to be.
String? healthAccessProblem(Texts texts, HealthAccess access) =>
    switch (access) {
      HealthAccess.denied => texts.noHealthAccess,
      HealthAccess.doubtful => texts.healthAccessMayBeMissing,
      HealthAccess.given || HealthAccess.unknown => null,
    };

/// Whether the sync with the Mac, or without one the read of Apple Health, is running.
bool isDeviceSyncing(MacController mac) =>
    mac.isSyncing || !mac.isPaired && mac.health.isReading;

/// How a signed-in provider stands: it syncs, its problem, or what is transferred and when it last
/// was.
String providerDetail(
  Texts texts,
  ProviderController providers,
  ActivityProvider provider,
  DateTime now,
) {
  final state = providers.stateOf(provider);
  if (state.isSyncing) return texts.syncing;
  if (state.problem case final problem?) return texts.providerProblem(problem);
  if (!providers.transfers(provider)) return texts.nothingTransferred;
  final settings = providers.settingsOf(provider);
  return texts.importedAt(
    texts.directions(canImport: settings.imports, canExport: settings.exports),
    state.syncedAt,
    now,
  );
}

/// Sets the switch **Keep all in sync**. Turned on, it starts the syncs that are not running.
Future<void> keepAllInSync(
  BuildContext context,
  ProviderController providers,
  MacController mac,
  bool keeps,
) async {
  if (!await saying(context, providers.setKeepsAllInSync(keeps)) || !keeps) {
    return;
  }
  if (!isDeviceSyncing(mac)) unawaited(mac.readAndSync());
  // Leaves those alone that sync already.
  unawaited(providers.readAll());
}
