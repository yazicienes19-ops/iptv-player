import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Erlaubt selbstsignierte Zertifikate für IPTV-Anbieter (wie VLC / TiviMate).
void configureHttpAdapter(Dio dio, {required bool allowBadCertificates}) {
  if (!allowBadCertificates) return;
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      client.badCertificateCallback = (_, _, _) => true;
      return client;
    },
  );
}
