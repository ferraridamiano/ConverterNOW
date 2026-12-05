import 'package:http/http.dart';

/// Returns the HTTP client used to download the exchange rates.
///
/// On the web the default client is used. This file is replaced by
/// `http_client_io.dart` on platforms that support `dart:io`.
Client createHttpClient() => Client();
