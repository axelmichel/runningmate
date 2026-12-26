import 'package:flutter/services.dart';

import 'provider_service.dart';

/// Shows [url], a page of the provider, and waits until it leads to [returnTo] with a ticket in the
/// query. The page with the title [successTitle] follows the login, too: if it does not go on by
/// itself, the address with the ticket is in its text. [endsAt] are hosts that are only reached after
/// a login. Getting to one of these without a ticket means that the page works differently now.
/// [title] is in the bar above the page; [note] below it, as long as the host of [url] is shown.
/// [script] runs on every page once it is loaded.
///
/// Returns the ticket, null if the user closed the page. Throws [ProviderUnreachable] and
/// [ProviderUnavailable].
typedef SignInPage = Future<String?> Function({
  required Uri url,
  required Uri returnTo,
  required Set<String> endsAt,
  required String successTitle,
  required String title,
  required String note,
  required String script,
});

/// The page in a web view of iOS, `SignInPage.swift`. The app sees none of what is entered there, and
/// the web view forgets everything when it closes.
Future<String?> showSignInPage({
  required Uri url,
  required Uri returnTo,
  required Set<String> endsAt,
  required String successTitle,
  required String title,
  required String note,
  required String script,
}) async {
  final end = await _asking(
    () => _channel.invokeMapMethod<String, String>('show', {
      'url': '$url',
      'returnTo': '$returnTo',
      'endsAt': [...endsAt],
      'successTitle': successTitle,
      'title': title,
      'note': note,
      'script': script,
    }),
  );
  return switch (end) {
    null => null,
    {'ticket': final ticket} => ticket,
    _ =>
      ticketIn(end['page'] ?? '', returnTo) ??
          (throw const ProviderUnavailable(
            'sign-in page: signed in without a ticket',
          )),
  };
}

/// Shows [url], a page of the provider, in a browser and waits until it leads to an address with
/// [scheme]. Returns that address, null if the user closed the page. Throws [ProviderUnreachable] and
/// [ProviderUnavailable].
typedef SignInBrowser = Future<Uri?> Function({
  required Uri url,
  required String scheme,
});

/// The browser iOS has for this, `SignInBrowser` in `SignInPage.swift`. The app cannot look into it,
/// and it forgets everything when it closes.
Future<Uri?> showSignInBrowser({
  required Uri url,
  required String scheme,
}) async {
  final end = await _asking(
    () => _channel.invokeMethod<String>('browse', {
      'url': '$url',
      'scheme': scheme,
    }),
  );
  return end == null ? null : Uri.parse(end);
}

Future<T?> _asking<T>(Future<T?> Function() show) async {
  try {
    return await show();
  } on PlatformException catch (error) {
    throw error.code == 'unreachable'
        ? ProviderUnreachable(error.message)
        : ProviderUnavailable('sign-in page: ${error.message}');
  } on MissingPluginException {
    throw const ProviderUnavailable('sign-in page: missing in this app');
  }
}

/// The ticket in the address [returnTo] somewhere in [page], as the desktop app finds it
/// (`garmin/client.rs`); null if there is none. In a script the slashes can be escaped.
String? ticketIn(String page, Uri returnTo) {
  final address = RegExp.escape('${returnTo.host}${returnTo.path}');
  final found = RegExp('$address\\?ticket=([^"\'&<>\\s\\\\]+)')
      .firstMatch(page.replaceAll(r'\/', '/'))
      ?.group(1);
  return found == null ? null : Uri.decodeQueryComponent(found);
}

const _channel = MethodChannel('runningmate/sign_in_page');
