import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Shows the page at [url]. Throws an [Exception] if it cannot be shown.
typedef OpenLink = Future<void> Function(Uri url);

/// In the browser of the iPhone, `AppDelegate.swift`.
Future<void> openInBrowser(Uri url) =>
    _channel.invokeMethod<void>('open', '$url');

const _channel = MethodChannel('runningmate/open_link');

/// Hands [open] to every screen below it.
class LinkOpener extends InheritedWidget {
  const LinkOpener({super.key, required this.open, required super.child});

  final OpenLink open;

  static OpenLink of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LinkOpener>()!.open;

  @override
  bool updateShouldNotify(LinkOpener old) => false;
}

/// Hands [open], which opens the settings of iOS at those of the app, to every screen below it.
class SystemSettings extends InheritedWidget {
  const SystemSettings({super.key, required this.open, required super.child});

  final Future<void> Function() open;

  static Future<void> Function() of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SystemSettings>()!.open;

  @override
  bool updateShouldNotify(SystemSettings old) => false;
}
