import 'channel.dart';
import 'language.dart';

/// Qualitätsangaben, die aus Sendernamen als farbige Badges herausgelöst werden.
enum QualityTag {
  uhd('4K'),
  fhd('FHD'),
  hd('HD'),
  sd('SD'),
  hevc('HEVC'),
  fps50('50FPS'),
  raw('RAW');

  const QualityTag(this.label);

  final String label;
}

/// Aufbereiteter Sendername: sauberer Titel, Länder-Tag, Qualitäts-Badges.
class ChannelName {
  const ChannelName({
    required this.title,
    this.country,
    this.qualities = const [],
    this.notes = const [],
    this.isSeparator = false,
    this.year,
  });

  /// Erscheinungsjahr aus „Titel - 1991“ oder „Titel (2025)“; als Badge angezeigt.
  final int? year;

  /// Anzeigename ohne Präfix und Qualitätsangaben.
  final String title;

  /// z. B. `DE`, `AL`, `UK` aus `DE | …`, `AL: …`, `UK - …`.
  final String? country;
  final List<QualityTag> qualities;

  /// Hinweise aus eckigen Klammern, z. B. „Geo-blocked“.
  final List<String> notes;

  /// Unechter Eintrag wie `AL: ----- SPORT -----`, dient nur als Überschrift.
  final bool isSeparator;

  static final _cache = Expando<ChannelName>('ChannelName');

  /// Zwischengespeichert pro [Channel], damit lange Listen flüssig scrollen.
  static ChannelName of(Channel channel) => _cache[channel] ??= parse(channel.name);

  static final _separatorPattern = RegExp(r'(-{3,}|={3,}|\*{3,}|#{3,}|_{3,}|~{3,}|•{3,})');

  /// Anbieter-Präfixe wie `(DE-)`, `(V|DE)`, `(S|DE)`, `(DE)`; V = VOD, S = Serie.
  static final _providerPrefix = RegExp(r'^\s*\(\s*(?:[A-Z]{1,3}\s*\|\s*)?([A-Z]{2,4})\s*-?\s*\)\s*');
  static final _trailingYear = RegExp(r'\s*(?:[-–]\s*((?:19|20)\d{2})|\(\s*((?:19|20)\d{2})\s*\))\s*$');
  /// Nachgestellte Sprachkürzel wie „Arka Sokaklar_tr“ oder „Attack on Titan-DE“.
  static final _trailingCountry = RegExp(r'(?:_([A-Za-z]{2,3})|-([A-Z]{2,3}))$');
  static final _decorativeSymbols = RegExp(r'[✪★☆●◆■▶►✦✧✩✭✮✯]+');
  static final _countryPattern = RegExp(
    r'^\s*(?:\[([A-Za-z]{2,3})\]|\|([A-Za-z]{2,3})\||([A-Z]{2,3}(?:-[A-Z]{2})?)\s*(?::|\||\s-\s))\s*',
  );
  static final _bracketNote = RegExp(r'\[([^\]]+)\]');
  static final _resolution = RegExp(
    r'\(?\b(2160|1440|1080|720|576|540|480|360|270|240)[pi]\b\)?',
    caseSensitive: false,
  );

  static const _qualityTokens = <String, QualityTag>{
    '4K': QualityTag.uhd,
    'UHD': QualityTag.uhd,
    '2160P': QualityTag.uhd,
    'FHD': QualityTag.fhd,
    'FULLHD': QualityTag.fhd,
    '1080P': QualityTag.fhd,
    '1080I': QualityTag.fhd,
    'HD': QualityTag.hd,
    '720P': QualityTag.hd,
    'SD': QualityTag.sd,
    '576P': QualityTag.sd,
    '480P': QualityTag.sd,
    'HEVC': QualityTag.hevc,
    'H265': QualityTag.hevc,
    'H.265': QualityTag.hevc,
    '50FPS': QualityTag.fps50,
    '60FPS': QualityTag.fps50,
    'RAW': QualityTag.raw,
  };

  /// Hoch- und tiefgestellte Zeichen, mit denen Anbieter Qualitäten schreiben („ᴴᴰ“, „ᵁᴴᴰ“, „⁴ᴷ“).
  static const _superscripts = {
    'ᴬ': 'A',
    'ᴮ': 'B',
    'ᴰ': 'D',
    'ᴱ': 'E',
    'ᴳ': 'G',
    'ᴴ': 'H',
    'ᴵ': 'I',
    'ᴶ': 'J',
    'ᴷ': 'K',
    'ᴸ': 'L',
    'ᴹ': 'M',
    'ᴺ': 'N',
    'ᴼ': 'O',
    'ᴾ': 'P',
    'ᴿ': 'R',
    'ᵀ': 'T',
    'ᵁ': 'U',
    'ⱽ': 'V',
    'ᵂ': 'W',
    'ᶠ': 'F',
    'ˢ': 'S',
    'ᶜ': 'C',
    'ʰ': 'H',
    'ᵈ': 'D',
    'ᵏ': 'K',
    'ᵛ': 'V',
    'ᵉ': 'E',
    'ᵖ': 'P',
    'ᵗ': 'T',
    'ᵘ': 'U',
    '⁰': '0',
    '¹': '1',
    '²': '2',
    '³': '3',
    '⁴': '4',
    '⁵': '5',
    '⁶': '6',
    '⁷': '7',
    '⁸': '8',
    '⁹': '9',
    '₀': '0',
    '₁': '1',
    '₂': '2',
    '₃': '3',
    '₄': '4',
  };

  /// Hochgestellte Folgen werden zu einem eigenen Wort: „TRT 1 ᴴᴰ“ → „TRT 1 HD“.
  static final _anySuperscript = RegExp('[\u00B2\u00B3\u00B9\u02B0-\u02FF\u1D2C-\u1DBF\u2070-\u209F\u2C7D]');

  static String _normalizeSuperscripts(String text) {
    // Schneller Ausstieg: Fast alle Namen enthalten keine solchen Zeichen.
    if (!_anySuperscript.hasMatch(text)) return text;
    final out = StringBuffer();
    var inRun = false;
    for (final char in text.runes.map(String.fromCharCode)) {
      final plain = _superscripts[char];
      if (plain != null) {
        if (!inRun) out.write(' ');
        out.write(plain);
        inRun = true;
      } else {
        if (inRun && char.trim().isNotEmpty) out.write(' ');
        out.write(char);
        inRun = false;
      }
    }
    return out.toString();
  }

  static ChannelName parse(String raw) {
    var text = _normalizeSuperscripts(raw).trim();

    String? country;
    // Manche Anbieter stapeln Präfixe („(V|DE) DE: …“), daher bis zu zweimal.
    for (var i = 0; i < 2; i++) {
      final provider = _providerPrefix.firstMatch(text);
      if (provider != null) {
        country ??= provider.group(1)!.toUpperCase();
        text = text.substring(provider.end);
        continue;
      }
      final countryMatch = _countryPattern.firstMatch(text);
      if (countryMatch == null) break;
      country ??= (countryMatch.group(1) ?? countryMatch.group(2) ?? countryMatch.group(3))!.toUpperCase();
      text = text.substring(countryMatch.end);
    }

    if (_separatorPattern.hasMatch(text)) {
      final heading = text.replaceAll(_separatorPattern, ' ').replaceAll(RegExp(r'[|:]+'), ' ');
      return ChannelName(title: _squash(heading).toUpperCase(), country: country, isSeparator: true);
    }

    final notes = [for (final m in _bracketNote.allMatches(text)) m.group(1)!.trim()];
    text = text.replaceAll(_bracketNote, ' ');

    final qualities = <QualityTag>{};
    text = text.replaceAllMapped(_resolution, (m) {
      final tag = _qualityTokens['${m.group(1)}P'];
      if (tag != null) qualities.add(tag);
      return ' ';
    });

    final kept = <String>[];
    for (final word in text.split(RegExp(r'\s+'))) {
      final token = word.replaceAll(RegExp(r'^[(\[]+|[)\],]+$'), '').toUpperCase();
      final tag = _qualityTokens[token];
      // Nur am Wortende entfernen, damit „HD Plus“ oder „SD Sport“ als Name bleiben,
      // wenn das Wort am Anfang steht.
      if (tag != null && kept.isNotEmpty) {
        qualities.add(tag);
      } else if (word.isNotEmpty) {
        kept.add(word);
      }
    }

    var title = _squash(kept.join(' ')).replaceAll(RegExp(r'^[\s|:\-–]+|[\s|:\-–]+$'), '');
    final trailingMatch = _trailingCountry.firstMatch(title);
    if (trailingMatch != null && trailingMatch.start > 0) {
      final code = (trailingMatch.group(1) ?? trailingMatch.group(2))!.toUpperCase();
      if (Language.fromCode(code) != null) {
        country ??= code;
        title = title.substring(0, trailingMatch.start).replaceAll(RegExp(r'[\s|:\-–_]+$'), '');
      }
    }
    int? year;
    final yearMatch = _trailingYear.firstMatch(title);
    if (yearMatch != null && yearMatch.start > 0) {
      year = int.parse(yearMatch.group(1) ?? yearMatch.group(2)!);
      title = title.substring(0, yearMatch.start).replaceAll(RegExp(r'[\s|:\-–]+$'), '');
    }
    if (title.isEmpty) title = raw.trim();

    final sorted = qualities.toList()..sort((a, b) => a.index.compareTo(b.index));
    // „FHD“ und „HD“ zusammen sind doppelt; die höhere Stufe genügt.
    if (sorted.contains(QualityTag.uhd)) sorted.removeWhere((q) => q == QualityTag.fhd || q == QualityTag.hd);
    if (sorted.contains(QualityTag.fhd)) sorted.remove(QualityTag.hd);

    return ChannelName(title: title, country: country, qualities: sorted, notes: notes, year: year);
  }

  static String _squash(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// Kategorienamen ohne Anbieter-Kürzel, plus erkannte Sprache.
class CategoryTitle {
  const CategoryTitle(this.name, this.language);

  final String name;
  final Language? language;

  static final _yearOnly = RegExp(
    r'^(filme?|movies?|vod|kino|cinema|serien|series|tv[\s-]?shows?)\s*[-–:|]?\s*((?:19|20)\d{2})$',
    caseSensitive: false,
  );

  static final _barePrefix = RegExp(r'^([A-Z]{2,3})(?:\s+|$)');

  static CategoryTitle parse(String raw, {int? currentYear}) {
    final parsed = ChannelName.parse(raw);
    var name = parsed.title;
    var language = Language.fromCode(parsed.country);
    // Kürzel ohne Trennzeichen: „AL SPORTS“, „DE SPORT“, „TR ULUSAL“. Nur bekannte
    // Länderkürzel zählen, damit „TV Serien“ oder „HD Kanäle“ unangetastet bleiben.
    if (language == null) {
      final bare = _barePrefix.firstMatch(name);
      final candidate = bare == null ? null : Language.fromCode(bare.group(1));
      if (candidate != null) {
        language = candidate;
        final rest = name.substring(bare!.end).trim();
        name = rest.isEmpty ? candidate.label : rest;
      }
    }
    // Ländernamen und eindeutige Marken: „✪ SWITZERLAND“, „MAGENTA TV“, „TÜRKIYE ULUSAL“.
    language ??= Language.fromText(name);
    // Zierzeichen wie „✪ CUMA“ sauber entfernen.
    final cleaned = name.replaceAll(ChannelName._decorativeSymbols, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isNotEmpty) name = cleaned;
    // „Filme - 2026“ → „Neuerscheinungen 2026“ (bzw. „Filme 2019“ für ältere Jahre).
    final yearCategory = _yearOnly.firstMatch('$name${parsed.year != null ? ' ${parsed.year}' : ''}'.trim());
    if (yearCategory != null) {
      final year = int.parse(yearCategory.group(2)!);
      final now = currentYear ?? DateTime.now().year;
      final kind =
          yearCategory.group(1)!.toLowerCase().startsWith('seri') ||
              yearCategory.group(1)!.toLowerCase().startsWith('tv')
          ? 'Serien'
          : 'Filme';
      name = year >= now - 1 ? 'Neuerscheinungen $year' : '$kind $year';
    } else if (parsed.year != null) {
      name = '$name ${parsed.year}';
    }
    return CategoryTitle(name, language);
  }
}

extension ChannelNameX on Channel {
  ChannelName get display => ChannelName.of(this);

  bool get isSeparator => display.isSeparator;

  /// Erscheinungsjahr aus dem Namen, z. B. 1991 aus „K2 - 1991“.
  int? get releaseYear => display.year;
}
