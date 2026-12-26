import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'provider_service.dart';

typedef WebAnswer = ({int status, String body});

/// Sends a request and returns the answer, whatever its status. Throws [ProviderUnreachable]. The
/// tests of a provider answer themselves.
typedef WebRequest = Future<WebAnswer> Function(
  String method,
  Uri url, {
  Map<String, String> headers,
  List<int>? body,
});

/// What an answer with an unexpected status means for the whole exchange. [step] says where.
ProviderFailure unexpectedAnswer(String step, WebAnswer answer) =>
    // Too slow, too many requests, or trouble at the provider that passes.
    const [408, 429].contains(answer.status) || answer.status >= 500
    ? ProviderUnreachable('$step: HTTP ${answer.status}')
    : ProviderUnavailable('$step: HTTP ${answer.status}');

/// The fields of an answer; one that is not as expected means that the provider changed something.
T readAnswer<T>(
  String step,
  WebAnswer answer,
  T Function(dynamic) read, {
  Object? Function(String body) decode = jsonDecode,
}) {
  try {
    return read(decode(answer.body));
  } on FormatException {
    throw ProviderUnavailable('$step: unknown answer');
    // ignore: avoid_catching_errors, a missing or different field, or a page instead of fields
  } on Error {
    throw ProviderUnavailable('$step: unknown answer');
  }
}

/// The JSON in [text]; null if it is none.
Object? jsonOf(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    return null;
  }
}

/// 32 random digits nobody can guess.
String randomHex() {
  final random = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// A form with [fields] and a [file], and its content type.
({String type, List<int> body}) formWithFile(
  ({String name, String content}) file, {
  Map<String, String> fields = const {},
}) {
  final boundary = 'runningmate-${randomHex()}';
  final parts = [
    for (final MapEntry(:key, :value) in fields.entries)
      'Content-Disposition: form-data; name="$key"\r\n\r\n$value',
    'Content-Disposition: form-data; name="file"; filename="${file.name}"\r\n'
        'Content-Type: application/octet-stream\r\n\r\n${file.content}',
  ];
  return (
    type: 'multipart/form-data; boundary=$boundary',
    body: utf8.encode(
      '${[for (final part in parts) '--$boundary\r\n$part\r\n'].join()}'
      '--$boundary--\r\n',
    ),
  );
}

/// The real one: HTTP requests from the iPhone to the provider, without anyone between.
class HttpRequests {
  HttpRequests({this._answering = const Duration(seconds: 30)});

  final Duration _answering;
  late final _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);

  Future<WebAnswer> call(
    String method,
    Uri url, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    HttpClientRequest? request;
    try {
      return await () async {
        final opened = request = await _client.openUrl(method, url);
        // Another address must not get the headers.
        opened.followRedirects = false;
        headers.forEach(opened.headers.set);
        if (body != null) {
          opened
            ..contentLength = body.length
            ..add(body);
        }
        final response = await opened.close();
        return (
          status: response.statusCode,
          body: await const Utf8Decoder(allowMalformed: true)
              .bind(response)
              .join(),
        );
      }().timeout(_answering);
    } on IOException catch (error) {
      throw ProviderUnreachable(error);
    } on TimeoutException catch (error) {
      request?.abort();
      throw ProviderUnreachable(error);
    }
  }
}
