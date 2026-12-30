import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runningmate_companion/screens/sync_menu.dart';

/// The button beside the title, which opens the flyout of the syncs.
final syncButton = find.descendant(
  of: find.byType(SyncMenu),
  matching: find.byType(IconButton),
);

/// The row of [name] in the open flyout, above whatever else says the same.
Finder syncRow(String name) => find.widgetWithText(InkWell, name).last;

/// Opens or closes the flyout.
Future<void> toggleFlyout(WidgetTester tester) async {
  await tester.tap(syncButton);
  await tester.pump();
}

/// Starts the sync with the Mac, or without one the read of Apple Health, in the flyout, and closes
/// it.
Future<void> tapSync(WidgetTester tester) async {
  await toggleFlyout(tester);
  final mac = find.widgetWithText(InkWell, 'Mac');
  await tester.tap(mac.evaluate().isEmpty ? syncRow('Apple Health') : mac.last);
  await tester.pump();
  await toggleFlyout(tester);
}
