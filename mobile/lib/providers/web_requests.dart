import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
