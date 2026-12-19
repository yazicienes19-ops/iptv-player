import 'content_type.dart';

/// Ein abspielbarer Eintrag: Live-Sender, Film, Serie oder Serienfolge.
///
/// Bei Serien ist [streamUrl] leer, abgespielt werden erst die Folgen.
class Channel {
  const Channel({
    required this.id,
    required this.name,
    required this.streamUrl,
    required this.type,
    this.logo,
    this.categoryId,
    this.epgChannelId,
    this.xtreamStreamId,
    this.imdbId,
    this.year,
    this.genres = const [],
    this.cast = const [],
    this.director,
    this.addedAt,
    this.seriesId,
    this.httpHeaders = const {},
  });

  /// Innerhalb einer Playlist eindeutig (Xtream-ID oder Stream-URL).
  final String id;
  final String name;
  final String streamUrl;
  final ContentType type;
  final String? logo;
  final String? categoryId;

  /// `tvg-id` aus M3U bzw. `epg_channel_id` aus Xtream.
  final String? epgChannelId;

  /// Nur bei Xtream gesetzt; nötig für die Kurz-EPG-Abfrage.
  final int? xtreamStreamId;

  /// Anbieter-Metadaten; Bewertungen werden separat mit ihrer Quelle geführt.
  final String? imdbId;
  final int? year;
  final List<String> genres;
  final List<String> cast;
  final String? director;

  /// When the provider added the entry to its playlist (not release date).
  final String? addedAt;

  /// Parent catalog series for an episode; playback history belongs to the show.
  final String? seriesId;

  /// Optionale Stream-Header aus M3U (`#EXTVLCOPT` oder `|User-Agent=...&Referer=...`).
  final Map<String, String> httpHeaders;

  bool get isPlayable => streamUrl.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'streamUrl': streamUrl,
    'type': type.name,
    'logo': logo,
    'categoryId': categoryId,
    'epgChannelId': epgChannelId,
    'xtreamStreamId': xtreamStreamId,
    'imdbId': imdbId,
    'year': year,
    'genres': genres,
    'cast': cast,
    'director': director,
    'addedAt': addedAt,
    'seriesId': seriesId,
    if (httpHeaders.isNotEmpty) 'httpHeaders': httpHeaders,
  };

  factory Channel.fromJson(Map<String, dynamic> json) => Channel(
    id: json['id'] as String,
    name: json['name'] as String,
    streamUrl: json['streamUrl'] as String,
    type: ContentType.fromName(json['type'] as String?),
    logo: json['logo'] as String?,
    categoryId: json['categoryId'] as String?,
    epgChannelId: json['epgChannelId'] as String?,
    xtreamStreamId: json['xtreamStreamId'] as int?,
    imdbId: json['imdbId'] as String?,
    year: json['year'] as int?,
    genres: (json['genres'] as List?)?.whereType<String>().toList() ?? const [],
    cast: (json['cast'] as List?)?.whereType<String>().toList() ?? const [],
    director: json['director'] as String?,
    addedAt: json['addedAt'] as String?,
    seriesId: json['seriesId'] as String?,
    httpHeaders: (json['httpHeaders'] as Map?)?.map((k, v) => MapEntry('$k', '$v')) ?? const {},
  );

  @override
  bool operator ==(Object other) => other is Channel && other.id == id && other.type == type;

  @override
  int get hashCode => Object.hash(id, type);
}
