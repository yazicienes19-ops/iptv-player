import 'package:dio/dio.dart';

void configureHttpAdapter(
  Dio dio, {
  required bool allowBadCertificates,
  bool autoUncompress = true,
  int? maxConnectionsPerHost,
}) {}
