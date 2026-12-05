import 'dart:io';
import 'package:cronet_http/cronet_http.dart';
import 'package:http/http.dart';
import 'package:http/io_client.dart';

/// Returns the HTTP client used to download the exchange rates.
///
/// On Android Cronet is used because the default client cannot connect to the
/// ECB API (see issue 447). On the other platforms a plain `HttpClient` with an
/// explicit user agent is enough.
Client createHttpClient() {
  if (Platform.isAndroid) {
    final engine = CronetEngine.build(
      cacheMode: CacheMode.memory,
      cacheMaxSize: 2 * 1024 * 1024,
      userAgent: 'Converter NOW',
    );
    return CronetClient.fromCronetEngine(engine, closeEngine: true);
  }
  return IOClient(HttpClient()..userAgent = 'Converter NOW');
}
