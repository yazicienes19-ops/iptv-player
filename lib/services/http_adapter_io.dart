import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Konfiguriert den Dart-HTTP-Client für IPTV: optionale selbstsignierte Zertifikate,
/// höheres Verbindungslimit pro Host (für Turbo-Downloads) und deaktivierbares autoUncompress.
void configureHttpAdapter(
  Dio dio, {
  required bool allowBadCertificates,
  bool autoUncompress = true,
  int? maxConnectionsPerHost,
}) {
  if (!allowBadCertificates && autoUncompress && maxConnectionsPerHost == null) return;
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      if (allowBadCertificates) client.badCertificateCallback = (_, _, _) => true;
      client.autoUncompress = autoUncompress;
      if (maxConnectionsPerHost != null) client.maxConnectionsPerHost = maxConnectionsPerHost;
      return client;
    },
  );
}
