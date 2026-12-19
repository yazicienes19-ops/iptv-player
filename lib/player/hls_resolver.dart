import 'package:dio/dio.dart';

import '../services/http_client.dart';

/// Eine zusätzliche Tonspur aus `#EXT-X-MEDIA:TYPE=AUDIO`.
class HlsAudioRendition {
  const HlsAudioRendition({required this.url, required this.name, this.language, this.isDefault = false});

  final String url;
  final String name;
  final String? language;
  final bool isDefault;
}

/// Eine zusätzliche Untertitelspur aus `#EXT-X-MEDIA:TYPE=SUBTITLES`.
class HlsSubtitleRendition {
  const HlsSubtitleRendition({required this.url, required this.name, this.language, this.isDefault = false});

  final String url;
  final String name;
  final String? language;
  final bool isDefault;
}

/// Was libmpv tatsächlich öffnen soll.
class ResolvedStream {
  const ResolvedStream(this.url, {this.audio = const [], this.subtitles = const []});

  final String url;
  final List<HlsAudioRendition> audio;
  final List<HlsSubtitleRendition> subtitles;
}

/// Umgeht einen Hänger im HLS-Demuxer des mitgelieferten FFmpeg: Master-
/// Playlists mit separaten Ton-/Untertitelspuren (z. B. Das Erste, ARD-alpha)
/// bleiben dort beim Öffnen ewig stehen. Stattdessen öffnen wir direkt die
/// beste Bildvariante und hängen die Ton-/Untertitelspuren einzeln an.
class HlsResolver {
  const HlsResolver();

  static bool looksLikeHls(String url) => Uri.tryParse(url)?.path.toLowerCase().endsWith('.m3u8') ?? false;

  /// Xtream-Live-HLS (`/live/<user>/<pass>/<id>.m3u8`) ist eine einfache
  /// Medienliste mit Einmal-Token / 1-Verbindungs-Limit. Ein zusätzlicher
  /// Vorab-Abruf über Dio würde dort eine zweite Verbindung öffnen und den
  /// Stream bei strengen Anbietern sofort kicken.
  static bool isSingleConnectionXtreamLive(String url) {
    final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
    if (segments.length < 4) return false;
    return segments[0].toLowerCase() == 'live' && segments.last.toLowerCase().endsWith('.m3u8');
  }

  /// Bei Netzfehlern oder normalen Playlists bleibt es bei der Original-URL.
  Future<ResolvedStream> resolve(String url, Dio dio, {Map<String, String> headers = const {}}) async {
    if (!looksLikeHls(url) || isSingleConnectionXtreamLive(url)) return ResolvedStream(url);
    try {
      final response = await dio.get<String>(
        url,
        options: Options(
          responseType: ResponseType.plain,
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
          headers: {'Connection': 'close', ...headers},
        ),
      );
      final finalUrl = response.realUri.toString();
      return parseMaster(response.data ?? '', finalUrl) ?? ResolvedStream(finalUrl);
    } on DioException catch (e) {
      // Den Kill-Switch nicht verschlucken; alles andere fällt auf die Original-URL zurück.
      if (isKillSwitchError(e)) rethrow;
      return ResolvedStream(url);
    } catch (_) {
      return ResolvedStream(url);
    }
  }

  /// Gibt `null` zurück, wenn nichts umgangen werden muss.
  static ResolvedStream? parseMaster(String content, String baseUrl) {
    if (!content.contains('#EXT-X-STREAM-INF') || !content.contains('#EXT-X-MEDIA:')) return null;
    final base = Uri.parse(baseUrl);
    final lines = content.split(RegExp(r'\r?\n')).map((l) => l.trim()).toList();

    final audioByGroup = <String, List<HlsAudioRendition>>{};
    final subsByGroup = <String, List<HlsSubtitleRendition>>{};
    var hasSeparateTracks = false;
    _Variant? best;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.startsWith('#EXT-X-MEDIA:')) {
        final attrs = _attributes(line.substring(13));
        final uri = attrs['URI'];
        if (uri == null) continue;
        hasSeparateTracks = true;
        if (attrs['TYPE'] == 'AUDIO') {
          audioByGroup
              .putIfAbsent(attrs['GROUP-ID'] ?? '', () => [])
              .add(
                HlsAudioRendition(
                  url: base.resolve(uri).toString(),
                  name: attrs['NAME'] ?? attrs['LANGUAGE'] ?? 'Ton',
                  language: attrs['LANGUAGE'],
                  isDefault: attrs['DEFAULT'] == 'YES',
                ),
              );
        } else if (attrs['TYPE'] == 'SUBTITLES') {
          subsByGroup
              .putIfAbsent(attrs['GROUP-ID'] ?? '', () => [])
              .add(
                HlsSubtitleRendition(
                  url: base.resolve(uri).toString(),
                  name: attrs['NAME'] ?? attrs['LANGUAGE'] ?? 'Untertitel',
                  language: attrs['LANGUAGE'],
                  isDefault: attrs['DEFAULT'] == 'YES',
                ),
              );
        }
      } else if (line.startsWith('#EXT-X-STREAM-INF:')) {
        final attrs = _attributes(line.substring(18));
        final uri = lines.skip(i + 1).firstWhere((l) => l.isNotEmpty && !l.startsWith('#'), orElse: () => '');
        if (uri.isEmpty) continue;
        final variant = _Variant(
          url: base.resolve(uri).toString(),
          bandwidth: int.tryParse(attrs['BANDWIDTH'] ?? '') ?? 0,
          audioGroup: attrs['AUDIO'],
          subtitleGroup: attrs['SUBTITLES'],
        );
        if (best == null || variant.bandwidth > best.bandwidth) best = variant;
      }
    }

    if (!hasSeparateTracks || best == null) return null;
    final audio = [...?audioByGroup[best.audioGroup]]..sort((a, b) => (b.isDefault ? 1 : 0) - (a.isDefault ? 1 : 0));
    final subs = [...?subsByGroup[best.subtitleGroup]]..sort((a, b) => (b.isDefault ? 1 : 0) - (a.isDefault ? 1 : 0));
    return ResolvedStream(best.url, audio: audio, subtitles: subs);
  }

  static final _attributePattern = RegExp(r'([A-Z0-9-]+)=("[^"]*"|[^,]*)');

  static Map<String, String> _attributes(String text) => {
    for (final m in _attributePattern.allMatches(text)) m.group(1)!: m.group(2)!.replaceAll('"', ''),
  };
}

class _Variant {
  const _Variant({required this.url, required this.bandwidth, this.audioGroup, this.subtitleGroup});

  final String url;
  final int bandwidth;
  final String? audioGroup;
  final String? subtitleGroup;
}
