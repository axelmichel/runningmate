/// Signs requests as OAuth 1.0a wants it (HMAC-SHA1, RFC 5849), as `garmin/oauth1.rs` of the desktop
/// app does.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

/// A key with its secret.
typedef Secret = ({String key, String secret});

/// Percent-encoding of RFC 3986: everything but letters, digits and `-._~`.
String percentEncode(String value) => [
  for (final byte in utf8.encode(value))
    _unreserved.contains(byte)
        ? String.fromCharCode(byte)
        : '%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}',
].join();

final _unreserved = {
  ...'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~'
      .codeUnits,
};

/// The `Authorization` header of a request. The parameters of the query and of the form in [body]
/// are part of the signature.
String oauth1Header(
  String method,
  Uri url, {
  Map<String, String> body = const {},
  required Secret consumer,
  Secret? token,
  required String nonce,
  required int seconds,
}) {
  final oauth = {
    'oauth_consumer_key': consumer.key,
    'oauth_nonce': nonce,
    'oauth_signature_method': 'HMAC-SHA1',
    'oauth_timestamp': '$seconds',
    'oauth_version': '1.0',
    'oauth_token': ?token?.key,
  };
  final parameters =
      [
        for (final part in [oauth, url.queryParameters, body])
          for (final MapEntry(:key, :value) in part.entries)
            (percentEncode(key), percentEncode(value)),
      ]..sort((a, b) {
        final byName = a.$1.compareTo(b.$1);
        return byName == 0 ? a.$2.compareTo(b.$2) : byName;
      });
  final base = [
    method,
    '${url.origin}${url.path}',
    [for (final (name, value) in parameters) '$name=$value'].join('&'),
  ].map(percentEncode).join('&');
  final key =
      '${percentEncode(consumer.secret)}&${percentEncode(token?.secret ?? '')}';
  oauth['oauth_signature'] = base64.encode(
    Hmac(sha1, utf8.encode(key)).convert(utf8.encode(base)).bytes,
  );
  return 'OAuth ${[for (final MapEntry(:key, :value) in oauth.entries) '$key="${percentEncode(value)}"'].join(', ')}';
}
