import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../models/catalog.dart';
import '../models/category.dart';
import '../models/channel.dart';
import '../models/content_type.dart';
import 'series_aggregator.dart';

/// Ergebnis einer M3U-Analyse, nach Inhaltsart getrennt.
class M3uPlaylist {
  const M3uPlaylist(this.catalogs);

  final Map<ContentType, Catalog> catalogs;

  Catalog operator [](ContentType type) => catalogs[type] ?? Catalog.empty;
}

class M3uParser {
  /// Dekodiert und parst die Rohdaten in einem eigenen Isolate, damit auch
  /// 50-MB-Listen die Oberfläche nicht blockieren. `Isolate.run` gibt das
  /// Ergebnis per `Isolate.exit` zurück, also ohne teure Kopie.
  static Future<M3uPlaylist> parseInBackground(Uint8List bytes) {
    // Im Browser gibt es keine Isolates; dort wird direkt geparst.
    if (kIsWeb) {
      return Future(() => parse(utf8.decode(bytes, allowMalformed: true)));
    }
    return Isolate.run(() => parse(utf8.decode(bytes, allowMalformed: true)));
  }

  static final _attributePattern = RegExp(r'''([\w-]+)=(?:"([^"]*)"|'([^']*)'|([^\s,]+))''');

  static M3uPlaylist parse(String content) {
    // UTF-8 BOM entfernen, falls die Datei mit \uFEFF beginnt.
    final normalized = content.startsWith('\uFEFF') ? content.substring(1) : content;
    final channels = <ContentType, List<Channel>>{
      for (final t in ContentType.values) t: [],
    };
    final categories = <ContentType, Map<String, Category>>{
      for (final t in ContentType.values) t: {},
    };

    Map<String, String>? attributes;
    String? title;
    String? extGroup;
    final vlcHeaders = <String, String>{};

    for (final rawLine in const LineSplitter().convert(normalized)) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF')) {
        attributes = {
          for (final m in _attributePattern.allMatches(line))
            m.group(1)!.toLowerCase(): (m.group(2) ?? m.group(3) ?? m.group(4) ?? '').trim(),
        };
        title = _titleOf(line);
        extGroup = null;
        vlcHeaders.clear();
      } else if (line.startsWith('#EXTGRP:')) {
        extGroup = line.substring(8).trim();
      } else if (line.startsWith('#EXTVLCOPT:')) {
        _parseVlcOpt(line.substring(11).trim(), vlcHeaders);
      } else if (line.startsWith('#')) {
        continue;
      } else if (attributes != null) {
        final (url, pipeHeaders) = _splitUrlAndHeaders(line);
        if (url.isEmpty) {
          attributes = null;
          title = null;
          vlcHeaders.clear();
          continue;
        }
        final headers = <String, String>{
          ...vlcHeaders,
          ...pipeHeaders,
        };
        final type = _guessType(url, attributes);
        final groupName = attributes['group-title']?.isNotEmpty == true
            ? attributes['group-title']!
            : (extGroup?.isNotEmpty == true ? extGroup! : 'Ohne Kategorie');
        final category = categories[type]!.putIfAbsent(
          groupName,
          () => Category.cleaned(id: groupName, rawName: groupName, type: type),
        );
        final name =
            (title?.isNotEmpty == true ? title : attributes['tvg-name']) ?? url;
        final logo = attributes['tvg-logo'];

        channels[type]!.add(
          Channel(
            // Gleiche URLs kommen in manchen Listen mehrfach vor; der Index hält die ID eindeutig.
            id: '${channels[type]!.length}|$url',
            name: name,
            streamUrl: url,
            type: type,
            logo: logo?.isNotEmpty == true ? logo : null,
            categoryId: category.id,
            epgChannelId: attributes['tvg-id'],
            httpHeaders: headers.isEmpty ? const {} : Map.unmodifiable(headers),
          ),
        );
        attributes = null;
        title = null;
        vlcHeaders.clear();
      }
    }

    // Einzelfolgen zu Serien zusammenfassen (sonst zehntausende Karten im Serien-Tab).
    final series = SeriesAggregator.aggregate(channels[ContentType.series]!);
    return M3uPlaylist({
      for (final type in ContentType.values)
        type: type == ContentType.series
            ? Catalog(
                categories: categories[type]!.values.toList(),
                channels: series.series,
                seriesSeasons: series.seasons,
              )
            : Catalog(
                categories: categories[type]!.values.toList(),
                channels: channels[type]!,
              ),
    });
  }

  /// Liest `#EXTVLCOPT:http-user-agent=...`, `http-referrer=...`, `http-origin=...`.
  static void _parseVlcOpt(String option, Map<String, String> out) {
    final sep = option.indexOf('=');
    if (sep <= 0) return;
    final key = option.substring(0, sep).trim().toLowerCase();
    final value = option.substring(sep + 1).trim();
    if (value.isEmpty) return;
    switch (key) {
      case 'http-user-agent':
        out['User-Agent'] = value;
      case 'http-referrer':
      case 'http-referer':
        out['Referer'] = value;
      case 'http-origin':
        out['Origin'] = value;
    }
  }

  /// Trennt Kodi/VLC-Header nach `|` (z. B. `http://.../a.m3u8|User-Agent=VLC&Referer=...`).
  static (String, Map<String, String>) _splitUrlAndHeaders(String raw) {
    final pipe = raw.indexOf('|');
    if (pipe < 0) return (raw.trim(), const {});
    final url = raw.substring(0, pipe).trim();
    final tail = raw.substring(pipe + 1).trim();
    if (tail.isEmpty) return (url, const {});
    final headers = <String, String>{};
    for (final part in tail.split('&')) {
      final eq = part.indexOf('=');
      if (eq <= 0) continue;
      final rawKey = part.substring(0, eq).trim();
      var rawValue = part.substring(eq + 1).trim();
      try {
        rawValue = Uri.decodeComponent(rawValue);
      } catch (_) {
        // Rohwert behalten, wenn bereits unkodiert.
      }
      if (rawKey.isEmpty || rawValue.isEmpty) continue;
      final lower = rawKey.toLowerCase();
      final headerName = switch (lower) {
        'user-agent' => 'User-Agent',
        'referer' || 'referrer' => 'Referer',
        'origin' => 'Origin',
        'cookie' => 'Cookie',
        'authorization' => 'Authorization',
        _ => rawKey,
      };
      headers[headerName] = rawValue;
    }
    return (url, headers);
  }

  /// Der Anzeigename beginnt nach dem ersten Komma außerhalb von
  /// Anführungszeichen und darf selbst Kommas enthalten („ZDF, HD“).
  static String _titleOf(String line) {
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') inQuotes = !inQuotes;
      if (char == ',' && !inQuotes) return line.substring(i + 1).trim();
    }
    return '';
  }

  static final _vodExtension = RegExp(
    r'^[^?#]*\.(mp4|mkv|avi|mov|m4v|wmv|flv|webm|ogv|mpg|mpeg|m2ts|vob)([?#]|$)',
  );

  /// Gruppennamen wie „Movies“ allein reichen nicht: Viele Listen führen dort
  /// 24/7-Live-Sender. Filme/Serien erkennen wir an der URL-Struktur, an
  /// Videodatei-Endungen oder an „VOD“ im Gruppennamen.
  static ContentType _guessType(String url, Map<String, String> attributes) {
    final lower = url.toLowerCase();
    if (lower.contains('/series/')) return ContentType.series;
    if (lower.contains('/movie/')) return ContentType.movie;
    final group = (attributes['group-title'] ?? '').toLowerCase();
    final isOnDemand =
        _vodExtension.hasMatch(lower) || RegExp(r'\bvod\b').hasMatch(group);
    if (!isOnDemand) return ContentType.live;
    return group.contains('serie') ? ContentType.series : ContentType.movie;
  }
}
