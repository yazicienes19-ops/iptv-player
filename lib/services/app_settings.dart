import 'package:shared_preferences/shared_preferences.dart';

/// Vorlagen für die User-Agent-Tarnung.
enum UserAgentPreset {
  smarters('IPTV Smarters', 'IPTVSmartersPlayer'),
  vlc('VLC', 'VLC/3.0.20 LibVLC/3.0.20'),
  tivimate('TiviMate', 'TiviMate/4.7.0 (Linux; Android 11)'),
  appleTv('Apple TV', 'AppleCoreMedia/1.0.0.21A342 (Apple TV; U; CPU OS 17_0 like Mac OS X)'),
  custom('Benutzerdefiniert', '');

  const UserAgentPreset(this.label, this.value);

  final String label;
  final String value;
}

/// Bevorzugtes Container-Format für Xtream-Live-Sender.
enum LiveStreamFormat {
  auto('Automatisch', 'Wechselt bei Problemen selbstständig zwischen MPEG-TS und HLS'),
  ts('MPEG-TS (.ts)', 'Sehr schnelles Umschalten, von den meisten Anbietern unterstützt'),
  hls('HLS (.m3u8)', 'Oft flüssiger bei CDN-Anbietern und schwankender Verbindung');

  const LiveStreamFormat(this.label, this.description);

  final String label;
  final String description;

  String get extension => this == LiveStreamFormat.hls ? 'm3u8' : 'ts';
}

/// Puffer-Verhalten des Videoplayers.
enum BufferProfile {
  fast('Schnellstart', 'Minimaler Puffer für sofortiges Umschalten', 4, 15, 32),
  balanced('Ausgewogen', 'Gutes Gleichgewicht aus Startzeit und Stabilität', 10, 30, 64),
  stable('Stabil (Hoher Puffer)', 'Gleicht instabile IPTV-Server aus, verhindert Ruckler', 20, 60, 128);

  const BufferProfile(this.label, this.description, this.liveReadaheadSecs, this.vodReadaheadSecs, this.maxBufferMb);

  final String label;
  final String description;
  final int liveReadaheadSecs;
  final int vodReadaheadSecs;
  final int maxBufferMb;
}

/// Nicht-geheime Einstellungen; sie dürfen in SharedPreferences liegen.
class AppSettings {
  const AppSettings({
    this.killSwitch = false,
    this.userAgentPreset = UserAgentPreset.vlc,
    this.customUserAgent = '',
    this.liveFormat = LiveStreamFormat.auto,
    this.bufferProfile = BufferProfile.balanced,
    this.hardwareDecoding = true,
    this.turboDownloads = true,
  });

  final bool killSwitch;
  final UserAgentPreset userAgentPreset;
  final String customUserAgent;
  final LiveStreamFormat liveFormat;
  final BufferProfile bufferProfile;
  final bool hardwareDecoding;
  final bool turboDownloads;

  /// Der tatsächlich gesendete User-Agent. Ein leeres Feld bei
  /// „Benutzerdefiniert“ fällt auf VLC zurück, damit nie der Dart-Standard rausgeht.
  String get userAgent {
    if (userAgentPreset != UserAgentPreset.custom) return userAgentPreset.value;
    final custom = customUserAgent.trim();
    return custom.isEmpty ? UserAgentPreset.vlc.value : custom;
  }

  AppSettings copyWith({
    bool? killSwitch,
    UserAgentPreset? userAgentPreset,
    String? customUserAgent,
    LiveStreamFormat? liveFormat,
    BufferProfile? bufferProfile,
    bool? hardwareDecoding,
    bool? turboDownloads,
  }) => AppSettings(
    killSwitch: killSwitch ?? this.killSwitch,
    userAgentPreset: userAgentPreset ?? this.userAgentPreset,
    customUserAgent: customUserAgent ?? this.customUserAgent,
    liveFormat: liveFormat ?? this.liveFormat,
    bufferProfile: bufferProfile ?? this.bufferProfile,
    hardwareDecoding: hardwareDecoding ?? this.hardwareDecoding,
    turboDownloads: turboDownloads ?? this.turboDownloads,
  );

  static const _killSwitchKey = 'settings.killSwitch.v1';
  static const _presetKey = 'settings.userAgentPreset.v1';
  static const _customKey = 'settings.customUserAgent.v1';
  static const _liveFormatKey = 'settings.liveFormat.v1';
  static const _bufferProfileKey = 'settings.bufferProfile.v1';
  static const _hwDecKey = 'settings.hardwareDecoding.v1';
  static const _turboDownloadsKey = 'settings.turboDownloads.v1';

  factory AppSettings.load(SharedPreferences prefs) => AppSettings(
    killSwitch: prefs.getBool(_killSwitchKey) ?? false,
    userAgentPreset: UserAgentPreset.values.asNameMap()[prefs.getString(_presetKey)] ?? UserAgentPreset.vlc,
    customUserAgent: prefs.getString(_customKey) ?? '',
    liveFormat: LiveStreamFormat.values.asNameMap()[prefs.getString(_liveFormatKey)] ?? LiveStreamFormat.auto,
    bufferProfile: BufferProfile.values.asNameMap()[prefs.getString(_bufferProfileKey)] ?? BufferProfile.balanced,
    hardwareDecoding: prefs.getBool(_hwDecKey) ?? true,
    turboDownloads: prefs.getBool(_turboDownloadsKey) ?? true,
  );

  Future<void> save(SharedPreferences prefs) async {
    await prefs.setBool(_killSwitchKey, killSwitch);
    await prefs.setString(_presetKey, userAgentPreset.name);
    await prefs.setString(_customKey, customUserAgent);
    await prefs.setString(_liveFormatKey, liveFormat.name);
    await prefs.setString(_bufferProfileKey, bufferProfile.name);
    await prefs.setBool(_hwDecKey, hardwareDecoding);
    await prefs.setBool(_turboDownloadsKey, turboDownloads);
  }
}
