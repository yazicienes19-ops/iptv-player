import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../models/channel.dart';
import '../models/content_type.dart';
import '../providers/app_providers.dart';
import '../providers/imdb_providers.dart';
import '../services/app_settings.dart';
import '../services/download_manager.dart';
import '../services/http_client.dart';
import '../services/network_security.dart';
import '../services/personal_library.dart';
import '../services/recommendations.dart';
import '../services/webos.dart';
import 'hls_resolver.dart';
import 'mpv/mpv_bridge.dart';

/// Bildformat-Umschalter: Original, Zoom (beschneiden), Strecken.
enum VideoFit {
  contain('Original', BoxFit.contain),
  cover('Zoom', BoxFit.cover),
  fill('Strecken', BoxFit.fill);

  const VideoFit(this.label, this.boxFit);

  final String label;
  final BoxFit boxFit;

  VideoFit get next => VideoFit.values[(index + 1) % VideoFit.values.length];
}

/// Berechnet alternative Stream-URLs und User-Agents, falls ein Anbieter
/// `.ts` oder `.m3u8` oder einen bestimmten User-Agent ablehnt.
abstract final class StreamFallback {
  static final _xtreamLiveExt = RegExp(r'(/live/[^/?#]+/[^/?#]+/[^/?#]+)\.(ts|m3u8)(\?.*)?$', caseSensitive: false);

  /// Liefert die jeweils andere Live-Endung (`.ts` ↔ `.m3u8`) für Xtream-Live-URLs, sonst `null`.
  static String? swapLiveExtension(String url, {String? targetExt}) {
    final match = _xtreamLiveExt.firstMatch(url);
    if (match == null) return null;
    final current = match.group(2)!.toLowerCase();
    final next = targetExt ?? (current == 'ts' ? 'm3u8' : 'ts');
    if (current == next) return url;
    final prefix = url.substring(0, match.start);
    final query = match.group(3) ?? '';
    return '$prefix${match.group(1)}.$next$query';
  }

  /// Erkennt das aktive Live-Format einer URL (`'HLS'`, `'TS'` oder `null`).
  static String? formatLabelOf(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();
    if (path.endsWith('.m3u8')) return 'HLS';
    if (path.endsWith('.ts')) return 'TS';
    return null;
  }

  /// Erzeugt alternative User-Agents für automatische Wiederherstellung.
  static List<String> alternateUserAgents(String current) {
    const candidates = [
      'IPTVSmartersPlayer',
      'VLC/3.0.20 LibVLC/3.0.20',
      'TiviMate/4.7.0 (Linux; Android 11)',
    ];
    return [
      for (final ua in candidates)
        if (ua != current) ua,
    ];
  }
}

class PlaybackState {
  const PlaybackState({
    this.channel,
    this.queue = const [],
    this.isLoading = false,
    this.error,
    this.retryAttempt = 0,
    this.retryCountdown,
    this.autoRetry = true,
    this.fit = VideoFit.contain,
    this.recordingSince,
    this.playingOffline = false,
    this.activeFormat,
    this.statusHint,
  });

  final Channel? channel;

  /// Die Liste, aus der der Sender gestartet wurde (für Kanalwechsel).
  final List<Channel> queue;
  final bool isLoading;
  final String? error;
  final int retryAttempt;

  /// Sekunden bis zum nächsten automatischen Versuch, sonst `null`.
  final int? retryCountdown;
  final bool autoRetry;
  final VideoFit fit;

  /// Läuft gerade eine Aufnahme des Live-Senders, seit wann.
  final DateTime? recordingSince;

  /// Film oder Folge kommt aus einem fertigen Download.
  final bool playingOffline;

  /// Aktives Stream-Format (`'HLS'`, `'TS'` oder `null`).
  final String? activeFormat;

  /// Dezenter Hinweis bei automatischem Fallback (z. B. „Wechsle auf HLS …“).
  final String? statusHint;

  bool get hasError => error != null;
  bool get isRecording => recordingSince != null;

  PlaybackState copyWith({
    Channel? channel,
    List<Channel>? queue,
    bool? isLoading,
    String? Function()? error,
    int? retryAttempt,
    int? Function()? retryCountdown,
    bool? autoRetry,
    VideoFit? fit,
    DateTime? Function()? recordingSince,
    bool? playingOffline,
    String? Function()? activeFormat,
    String? Function()? statusHint,
  }) {
    return PlaybackState(
      channel: channel ?? this.channel,
      queue: queue ?? this.queue,
      isLoading: isLoading ?? this.isLoading,
      error: error != null ? error() : this.error,
      retryAttempt: retryAttempt ?? this.retryAttempt,
      retryCountdown: retryCountdown != null ? retryCountdown() : this.retryCountdown,
      autoRetry: autoRetry ?? this.autoRetry,
      fit: fit ?? this.fit,
      recordingSince: recordingSince != null ? recordingSince() : this.recordingSince,
      playingOffline: playingOffline ?? this.playingOffline,
      activeFormat: activeFormat != null ? activeFormat() : this.activeFormat,
      statusHint: statusHint != null ? statusHint() : this.statusHint,
    );
  }
}

/// Besitzt den einzigen libmpv-Player der App. Alle Ansichten (eingebettet,
/// Mini-Player, Vollbild) teilen sich denselben [VideoController].
class PlayerController extends Notifier<PlaybackState> {
  static const maxRetries = 4;
  static const _startTimeout = Duration(seconds: 18);
  static const _stallTimeout = Duration(seconds: 14);

  static const _hlsResolver = HlsResolver();

  late Player player;
  late VideoController videoController;

  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _watchdog;
  Timer? _stallWatchdog;
  Timer? _retryTimer;
  Timer? _watchFlushTimer;
  final _watchClock = Stopwatch()..start();
  final _viewingTime = LiveWatchAccumulator();
  late PersonalLibraryNotifier _personalLibrary;
  String? _watchPlaylistId;
  Channel? _watchChannel;
  List<String> _watchKeys = const [];

  /// Gelernte, funktionierende Einstellungen pro Playlist-ID (nur für diese Sitzung).
  final _learnedLiveExt = <String, String>{};
  final _learnedUserAgent = <String, String>{};

  /// Aktuell laufender Versuch (für das Merken bei Erfolg).
  String? _pendingLiveExt;
  String? _pendingUserAgent;
  bool _manualFormatSwapped = false;

  /// Erhöht sich bei jedem Öffnen; verhindert, dass Ereignisse eines alten
  /// Streams den Zustand des neuen überschreiben.
  int _session = 0;

  /// Erst nach `open()` des aktuellen Streams zählen Bild-/Positionsereignisse;
  /// vorher stammen sie noch vom vorherigen Stream.
  bool _acceptStartEvents = false;
  DateTime? _openedAt;

  /// Erst wenn der aktuelle Stream wirklich läuft, ist seine Position eine
  /// gültige Fortsetzungsstelle (vorher stammt sie vom alten Stream).
  bool _resumeReady = false;

  String? _recordingId;
  Timer? _recordingTimer;

  /// Beim Start gemerkt, damit das Beenden auch beim Schließen der App ohne `ref` klappt.
  DownloadEngine? _recordingEngine;

  @override
  PlaybackState build() {
    _personalLibrary = ref.read(personalLibraryProvider.notifier);
    final initialSettings = ref.read(settingsProvider);
    player = Player(
      configuration: PlayerConfiguration(
        title: 'IpFlix',
        bufferSize: initialSettings.bufferProfile.maxBufferMb * 1024 * 1024,
      ),
    );
    videoController = VideoController(
      player,
      configuration: VideoControllerConfiguration(enableHardwareAcceleration: initialSettings.hardwareDecoding),
    );

    _subscriptions.addAll([
      player.stream.error.listen(_onError),
      player.stream.width.listen((w) {
        if (w != null && w > 0) _markStarted();
      }),
      player.stream.position.listen((p) {
        // Echter Bild-/Positionsfortschritt beendet einen laufenden Hänger-Timer.
        if (p > Duration.zero && _stallWatchdog != null && !player.state.buffering) {
          _stallWatchdog?.cancel();
          _stallWatchdog = null;
        }
        // Bei separat angehängten Tonspuren läuft der Ton vor dem ersten Bild an.
        // Fortschritt zählt deshalb erst nach 3 s als Start (nur für reine Radio-Streams).
        final openedFor = _openedAt == null ? Duration.zero : DateTime.now().difference(_openedAt!);
        if (p > Duration.zero && openedFor > const Duration(seconds: 3)) _markStarted();
        _viewingTime.sample(
          position: p,
          elapsed: _watchClock.elapsed,
          rate: player.state.rate,
          eligible:
              _watchChannel != null &&
              _acceptStartEvents &&
              !state.isLoading &&
              !state.hasError &&
              player.state.playing &&
              !player.state.buffering,
        );
      }),
      player.stream.playing.listen((playing) {
        if (!playing) {
          _stallWatchdog?.cancel();
          _stallWatchdog = null;
          _viewingTime.resetSample();
          _flushWatch();
          _saveResume();
        }
      }),
      player.stream.buffering.listen((buffering) {
        if (buffering) {
          _viewingTime.resetSample();
          _flushWatch();
          _armStallWatchdog();
        } else {
          _stallWatchdog?.cancel();
          _stallWatchdog = null;
        }
      }),
      player.stream.completed.listen((done) {
        if (done && _acceptStartEvents && state.channel?.type != ContentType.live) {
          _flushWatch(reachedEnd: true);
          _saveResume(reachedEnd: true);
        }
        // Ein Live-Stream „endet“ nur, wenn die Verbindung abreißt.
        if (done && _acceptStartEvents && state.channel?.type == ContentType.live) {
          _onError('Der Stream wurde unterbrochen.');
        }
      }),
    ]);

    // Kill-Switch: Bricht das VPN während der Wiedergabe weg, sofort stoppen.
    ref.listen(networkBlockedProvider, (_, blocked) {
      if (blocked && state.channel != null) _blockByKillSwitch();
    });
    ref.listen(activePlaylistProvider, (before, after) {
      if (before?.id != after?.id && state.channel != null) unawaited(stop());
    });
    ref.listen(settingsProvider, (before, after) {
      if (before?.userAgent != after.userAgent) _learnedUserAgent.clear();
      if (before?.liveFormat != after.liveFormat) _learnedLiveExt.clear();
      if (before?.hardwareDecoding != after.hardwareDecoding || before?.bufferProfile != after.bufferProfile) {
        unawaited(_applyMpvTuning(isLive: state.channel?.type == ContentType.live));
      }
    });
    _watchFlushTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      _flushWatch();
      _saveResume();
    });

    // Grundeinstellungen für flüssige IPTV-Wiedergabe ohne Festplatten-Cache.
    unawaited(_applyMpvTuning(isLive: true));

    ref.onDispose(() {
      unawaited(stopRecording());
      _flushWatch();
      _saveResume();
      _watchFlushTimer?.cancel();
      _cancelTimers();
      for (final s in _subscriptions) {
        s.cancel();
      }
      _subscriptions.clear();
      player.dispose();
    });

    return const PlaybackState();
  }

  /// Konfiguriert libmpv optimal für IPTV ohne Hänger bei HLS/VOD oder Live-TS.
  Future<void> _applyMpvTuning({required bool isLive, String? streamUrl}) async {
    final settings = ref.read(settingsProvider);
    final profile = settings.bufferProfile;
    final backMb = (profile.maxBufferMb ~/ 4).clamp(8, 32);
    final isContinuousTs = isLive && StreamFallback.formatLabelOf(streamUrl ?? '') != 'HLS';
    final options = <String, String>{
      'cache': 'yes',
      'cache-on-disk': 'no',
      // media_kit nutzt vo=libmpv; 'auto' (Standard von VideoController) vermeidet
      // VideoToolbox-Frame-Stalls, 'no' schaltet Hardware-Dekodierung gezielt ab.
      'hwdec': settings.hardwareDecoding ? 'auto' : 'no',
      'network-timeout': '15',
      'tls-verify': 'no',
      'demuxer-max-bytes': '${profile.maxBufferMb}MiB',
      'demuxer-max-back-bytes': '${backMb}MiB',
      'demuxer-readahead-secs': '${isLive ? profile.liveReadaheadSecs : profile.vodReadaheadSecs}',
      // Live-Streams kommen in 1x Echtzeit an: cache-pause-initial=yes würde bei
      // jedem kleinen Puffer-Dip sofort einfrieren.
      'cache-pause': 'yes',
      'cache-pause-initial': 'no',
      'cache-pause-wait': isLive ? '0.3' : '1',
      // WICHTIG: Niemals reconnect_at_eof=1 setzen — das bricht HLS-Segmente und
      // VOD-Range-Anfragen (EOF ist dort normal und führt sonst zu Endlos-Hängern!).
      'stream-lavf-o': isContinuousTs
          ? 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=4'
          : 'reconnect=1,reconnect_delay_max=4',
    };
    for (final entry in options.entries) {
      try {
        await _setMpvOption(entry.key, entry.value);
      } catch (_) {
        // Ältere libmpv-Builds ignorieren unbekannte Einzeloptionen.
      }
    }
  }

  /// Erkennt dauerhaft eingefrorene Streams (z. B. halb-offene TCP-Verbindung vom
  /// IPTV-Server) und startet nach [_stallTimeout] automatisch neu / wechselt Format.
  void _armStallWatchdog() {
    if (!_acceptStartEvents || state.isLoading || state.hasError || state.playingOffline) return;
    if (!player.state.playing || _stallWatchdog != null) return;
    final session = _session;
    _stallWatchdog = Timer(_stallTimeout, () {
      _stallWatchdog = null;
      if (session != _session || state.isLoading || state.hasError) return;
      if (player.state.buffering && player.state.playing) {
        _onError('Der Stream hängt — verbinde neu …');
      }
    });
  }

  /// Filme und Folgen setzen an der gemerkten Stelle fort, außer mit [fromStart].
  Future<void> play(Channel channel, {List<Channel>? queue, bool fromStart = false}) async {
    if (!channel.isPlayable) return;
    if (channel != state.channel) await stopRecording();
    _saveResume();
    _resumeReady = false;
    _manualFormatSwapped = false;
    if (fromStart) await _personalLibrary.clearResume(channel).catchError((Object _) {});
    _flushWatch();
    _viewingTime.resetSample();
    _watchPlaylistId = ref.read(activePlaylistProvider)?.id;
    _watchChannel = channel.seriesId == null
        ? channel
        : ref
                  .read(catalogProvider(ContentType.series))
                  .value
                  ?.channels
                  .where((series) => series.id == channel.seriesId)
                  .firstOrNull ??
              channel;
    _watchKeys = recommendationKeys(_watchChannel!, ref.read(imdbCatalogProvider).value);
    state = state.copyWith(channel: channel, queue: queue, retryAttempt: 0, statusHint: () => null);
    await _open();
  }

  Future<void> retry() async {
    if (state.channel == null) return;
    state = state.copyWith(retryAttempt: 0, statusHint: () => null);
    await _open();
  }

  /// Wechselt bei Xtream-Live-Sendern sofort zwischen `.ts` und `.m3u8` und merkt
  /// sich das gewählte Format für diese Playlist.
  bool get canToggleLiveFormat {
    final channel = state.channel;
    return channel != null &&
        channel.type == ContentType.live &&
        StreamFallback.swapLiveExtension(channel.streamUrl) != null;
  }

  Future<void> toggleLiveFormat() async {
    final channel = state.channel;
    if (channel == null || !canToggleLiveFormat) return;
    final currentFormat = state.activeFormat ?? StreamFallback.formatLabelOf(channel.streamUrl);
    final nextExt = currentFormat == 'HLS' ? 'ts' : 'm3u8';
    final playlistId = _watchPlaylistId;
    if (playlistId != null) _learnedLiveExt[playlistId] = nextExt;
    _manualFormatSwapped = true;
    state = state.copyWith(
      retryAttempt: 0,
      statusHint: () => 'Wechsle auf ${nextExt == 'm3u8' ? 'HLS' : 'MPEG-TS'} …',
    );
    await _open();
  }

  Future<void> stop() async {
    await stopRecording();
    _flushWatch();
    _saveResume();
    _resumeReady = false;
    _viewingTime.resetSample();
    _watchChannel = null;
    _watchKeys = const [];
    _watchPlaylistId = null;
    _pendingLiveExt = null;
    _pendingUserAgent = null;
    _manualFormatSwapped = false;
    _session++;
    _cancelTimers();
    await player.stop();
    state = PlaybackState(autoRetry: state.autoRetry, fit: state.fit);
  }

  /// Beendet Filme und Folgen; Live-Sender laufen weiter.
  Future<void> stopIfOnDemand() async {
    final channel = state.channel;
    if (channel != null && channel.type != ContentType.live) await stop();
  }

  Future<void> next() => _step(1);

  Future<void> previous() => _step(-1);

  Future<void> _step(int delta) async {
    final queue = state.queue;
    final current = state.channel;
    if (queue.isEmpty || current == null) return;
    final index = queue.indexOf(current);
    final target = queue[((index < 0 ? 0 : index) + delta) % queue.length];
    await play(target);
  }

  void toggleAutoRetry() {
    state = state.copyWith(autoRetry: !state.autoRetry);
    if (!state.autoRetry) {
      _retryTimer?.cancel();
      state = state.copyWith(retryCountdown: () => null);
    }
  }

  void cycleFit() => state = state.copyWith(fit: state.fit.next);

  /// Bestimmt Stream-URL, User-Agent und optionalen Hinweis für den aktuellen Versuch.
  ({String url, String userAgent, String? liveExt, String? hint}) _planAttempt(Channel channel, int attempt) {
    final settings = ref.read(settingsProvider);
    final playlistId = _watchPlaylistId;
    final isLive = channel.type == ContentType.live;
    final channelUa = channel.httpHeaders['User-Agent'];

    var url = channel.streamUrl;
    var userAgent = channelUa ?? _learnedUserAgent[playlistId] ?? settings.userAgent;
    String? liveExt;
    String? hint;

    // Gelerntes oder per Einstellung gewähltes Live-Format anwenden.
    if (isLive && StreamFallback.swapLiveExtension(url) != null) {
      final preferredExt = _manualFormatSwapped
          ? _learnedLiveExt[playlistId]
          : settings.liveFormat == LiveStreamFormat.auto
          ? _learnedLiveExt[playlistId]
          : settings.liveFormat.extension;
      if (preferredExt != null) {
        url = StreamFallback.swapLiveExtension(url, targetExt: preferredExt) ?? url;
        liveExt = preferredExt;
      }
    }

    // Automatische Fallback-Kette bei Fehlschlägen:
    // Versuch 1: Live-Container tauschen (.ts ↔ .m3u8)
    // Versuch 2: Alternativen User-Agent testen (Smarters ↔ VLC)
    // Versuch 3: Alternativer User-Agent + alternativer Live-Container
    if (attempt >= 1) {
      final canSwapLive = isLive && settings.liveFormat == LiveStreamFormat.auto && !_manualFormatSwapped;
      final swappedUrl = canSwapLive ? StreamFallback.swapLiveExtension(url) : null;
      final altAgents = channelUa == null ? StreamFallback.alternateUserAgents(userAgent) : const <String>[];

      if (attempt == 1 && swappedUrl != null) {
        url = swappedUrl;
        liveExt = StreamFallback.formatLabelOf(url) == 'HLS' ? 'm3u8' : 'ts';
        hint = 'Wechsle automatisch auf ${liveExt == 'm3u8' ? 'HLS' : 'MPEG-TS'} …';
      } else if (attempt == 2 && altAgents.isNotEmpty) {
        userAgent = altAgents.first;
        hint = 'Teste kompatiblen User-Agent …';
      } else if (attempt == 3 && swappedUrl != null && altAgents.isNotEmpty) {
        url = swappedUrl;
        liveExt = StreamFallback.formatLabelOf(url) == 'HLS' ? 'm3u8' : 'ts';
        userAgent = altAgents.first;
        hint = 'Teste ${liveExt == 'm3u8' ? 'HLS' : 'MPEG-TS'} mit alternativem User-Agent …';
      } else if (attempt >= 3 && altAgents.length > 1) {
        userAgent = altAgents[1];
        hint = 'Teste weiteren User-Agent …';
      }
    }

    return (url: url, userAgent: userAgent, liveExt: liveExt, hint: hint);
  }

  Future<void> _open() async {
    _flushWatch();
    _viewingTime.resetSample();
    _resumeReady = false;
    final channel = state.channel!;
    final isLive = channel.type == ContentType.live;
    final resume = isLive ? null : ref.read(personalLibraryProvider).resumeFor(channel);
    final startAt = resume == null || resume.done ? null : resume.position;
    final session = ++_session;
    final attempt = state.retryAttempt;
    _cancelTimers();

    final plan = _planAttempt(channel, attempt);
    _pendingLiveExt = plan.liveExt;
    _pendingUserAgent = plan.userAgent;

    state = state.copyWith(
      isLoading: true,
      error: () => null,
      retryCountdown: () => null,
      activeFormat: () => StreamFallback.formatLabelOf(plan.url),
      statusHint: () => plan.hint ?? state.statusHint,
    );

    _watchdog = Timer(_startTimeout, () {
      if (session == _session && state.isLoading) {
        _onError('Zeitüberschreitung: Der Sender liefert keine Daten.');
      }
    });

    _acceptStartEvents = false;
    try {
      // Fertig geladene Filme und Folgen kommen von der Festplatte, auch ohne Internet und VPN.
      final local = kIsWeb
          ? null
          : channel.streamUrl.startsWith('/')
          ? channel.streamUrl
          : isLive
          ? null
          : ref.read(downloadsProvider.notifier).localPathFor(channel);
      state = state.copyWith(playingOffline: local != null);
      if (local == null) await ref.read(networkGuardProvider).ensureAllowed();

      // Puffer, Hardware-Dekodierung und Reconnect-Parameter für Live vs. VOD setzen.
      await _applyMpvTuning(isLive: isLive, streamUrl: plan.url);
      // Getarnter User-Agent & optionaler Referer über eigene mpv-Properties setzen
      // (nicht doppelt in http-header-fields, sonst senden strenge Server 403/Drops).
      await _setMpvOption('user-agent', plan.userAgent);
      await _setMpvOption('referrer', channel.httpHeaders['Referer'] ?? '');
      if (session != _session) return;

      final resolverHeaders = <String, String>{
        ...channel.httpHeaders,
        'User-Agent': plan.userAgent,
      };
      final extraHeaders = <String, String>{
        for (final entry in channel.httpHeaders.entries)
          if (entry.key.toLowerCase() != 'user-agent' && entry.key.toLowerCase() != 'referer')
            entry.key: entry.value,
      };
      // Im Browser spielt der Fernseher HLS selbst ab, samt separater Tonspuren.
      // Auf webOS läuft der Stream über den Hilfsdienst, damit der getarnte User-Agent gilt.
      final stream = local != null
          ? ResolvedStream(local)
          : kIsWeb
          ? ResolvedStream(proxiedUrl(plan.url, userAgent: plan.userAgent))
          : await _hlsResolver.resolve(plan.url, ref.read(iptvHttpClientProvider), headers: resolverHeaders);
      if (session != _session) return;
      // stop() setzt Breite und Position zurück, damit alte Werte nicht als Start zählen.
      await player.stop();
      if (session != _session) return;
      await player.open(
        Media(
          stream.url,
          start: startAt,
          httpHeaders: local != null || extraHeaders.isEmpty ? null : extraHeaders,
        ),
      );
      if (session == _session) {
        _acceptStartEvents = true;
        _openedAt = DateTime.now();
      }
      for (final (i, audio) in stream.audio.indexed) {
        if (session != _session) return;
        await mpvCommand(player, ['audio-add', audio.url, i == 0 ? 'select' : 'auto', audio.name, ?audio.language]);
      }
      for (final sub in stream.subtitles) {
        if (session != _session) return;
        await mpvCommand(player, ['sub-add', sub.url, 'auto', sub.name, ?sub.language]);
      }
    } catch (e) {
      if (session != _session) return;
      if (isKillSwitchError(e)) {
        _blockByKillSwitch();
      } else {
        _onError('$e');
      }
    }
  }

  /// Kein automatischer Neuversuch: Erst ein VPN hebt die Sperre auf.
  void _blockByKillSwitch() {
    _flushWatch();
    _saveResume();
    _resumeReady = false;
    _viewingTime.resetSample();
    _acceptStartEvents = false;
    _session++;
    _cancelTimers();
    player.stop();
    state = state.copyWith(
      isLoading: false,
      error: () => '${const KillSwitchException()}\nVerbinde dein VPN und versuche es erneut.',
      retryCountdown: () => null,
      statusHint: () => null,
    );
  }

  Future<void> _setMpvOption(String name, String value) => mpvSetProperty(player, name, value);

  /// Aufnahme nur für Live-Sender in der nativen App.
  bool get canRecord => !kIsWeb && state.channel?.type == ContentType.live && !state.isLoading && !state.hasError;

  Future<void> toggleRecording() => state.isRecording ? stopRecording() : startRecording();

  /// Schreibt den laufenden Live-Stream mit (mpv `stream-record`), bis [stopRecording].
  Future<void> startRecording() async {
    final channel = state.channel;
    if (!canRecord || channel == null || _recordingId != null) return;
    final downloads = ref.read(downloadsProvider.notifier);
    final (id, path) = await downloads.engine.beginRecording(
      channel,
      playlistId: ref.read(activePlaylistProvider)?.id,
      poster: channel.logo,
    );
    _recordingId = id;
    _recordingEngine = downloads.engine;
    await _setMpvOption('stream-record', path);
    state = state.copyWith(recordingSince: () => DateTime.now());
    _recordingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(downloads.engine.updateRecordingSize(id));
    });
  }

  Future<void> stopRecording({String? error}) async {
    final id = _recordingId;
    if (id == null) return;
    _recordingId = null;
    _recordingTimer?.cancel();
    _recordingTimer = null;
    await _setMpvOption('stream-record', '');
    if (ref.mounted) state = state.copyWith(recordingSince: () => null);
    final engine = _recordingEngine;
    _recordingEngine = null;
    await engine?.finishRecording(id, error: error);
  }

  void _markStarted() {
    if (!_acceptStartEvents || (!state.isLoading && !state.hasError)) return;
    _watchdog?.cancel();
    _resumeReady = true;
    // Wenn ein automatischer Fallback erfolgreich war, merken wir ihn für diese Playlist,
    // damit der nächste Sender sofort flüssig im funktionierenden Format startet.
    final playlistId = _watchPlaylistId;
    if (playlistId != null) {
      if (_pendingLiveExt != null) _learnedLiveExt[playlistId] = _pendingLiveExt!;
      if (_pendingUserAgent != null && _pendingUserAgent != ref.read(userAgentProvider)) {
        _learnedUserAgent[playlistId] = _pendingUserAgent!;
      }
    }
    state = state.copyWith(
      isLoading: false,
      error: () => null,
      retryAttempt: 0,
      retryCountdown: () => null,
      statusHint: () => null,
    );
  }

  void _onError(String message) {
    // Ein Abbruch beendet die Aufnahme; ein Neuversuch würde die Datei sonst überschreiben.
    if (_recordingId != null) unawaited(stopRecording(error: 'Der Sender ist während der Aufnahme abgebrochen.'));
    _flushWatch();
    _saveResume();
    _resumeReady = false;
    _viewingTime.resetSample();
    if (state.channel == null || _retryTimer?.isActive == true) return;
    _watchdog?.cancel();
    final attempt = state.retryAttempt + 1;
    final friendly = _describe(message);

    if (!state.autoRetry || attempt > maxRetries) {
      state = state.copyWith(isLoading: false, error: () => friendly, retryCountdown: () => null, statusHint: () => null);
      return;
    }

    // Beim ersten Format-/UA-Fallback schnell umschalten (1 s), sonst sanft steigern (2 s, 4 s, 6 s).
    final plan = _planAttempt(state.channel!, attempt);
    var remaining = attempt == 1 && plan.hint != null ? 1 : 2 * attempt;
    final session = _session;
    state = state.copyWith(
      isLoading: false,
      error: () => friendly,
      retryAttempt: attempt,
      retryCountdown: () => remaining,
      statusHint: () => plan.hint,
    );
    _retryTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (session != _session) return timer.cancel();
      remaining--;
      if (remaining > 0) {
        state = state.copyWith(retryCountdown: () => remaining);
      } else {
        timer.cancel();
        _open();
      }
    });
  }

  void _cancelTimers() {
    _watchdog?.cancel();
    _stallWatchdog?.cancel();
    _stallWatchdog = null;
    _retryTimer?.cancel();
  }

  void _flushWatch({bool reachedEnd = false}) {
    final watched = _viewingTime.take();
    final playlistId = _watchPlaylistId;
    final channel = _watchChannel;
    if (playlistId == null || channel == null || watched <= Duration.zero && !reachedEnd) return;
    // The captured playlist belongs to the playing session, even during an
    // account switch. A persistence failure never interrupts the video.
    final write = channel.type == ContentType.live
        ? _personalLibrary.addWatch(playlistId, channel, watched)
        : _personalLibrary.addVodWatch(
            playlistId,
            channel,
            watched,
            duration: player.state.duration,
            capturedKeys: _watchKeys,
            reachedEnd:
                reachedEnd ||
                player.state.duration > Duration.zero &&
                    player.state.position.inMilliseconds >= player.state.duration.inMilliseconds * 0.95,
          );
    unawaited(write.catchError((Object _) {}));
  }

  void _saveResume({bool reachedEnd = false}) {
    final channel = state.channel;
    final playlistId = _watchPlaylistId;
    final duration = player.state.duration;
    if (!_resumeReady || channel == null || playlistId == null || channel.type == ContentType.live) return;
    if (duration <= Duration.zero) return;
    final position = reachedEnd ? duration : player.state.position;
    unawaited(_personalLibrary.saveResume(playlistId, channel, position, duration).catchError((Object _) {}));
  }

  static String _describe(String raw) {
    final lower = raw.toLowerCase();
    return switch (lower) {
      _ when lower.contains('403') || lower.contains('forbidden') =>
        'Zugriff verweigert (403). Zu viele Verbindungen oder Abo abgelaufen?',
      _ when lower.contains('404') || lower.contains('not found') =>
        'Sender nicht gefunden (404). Er ist vermutlich offline.',
      _ when lower.contains('failed to open') || lower.contains('loading failed') =>
        'Der Stream ist offline oder nicht erreichbar.',
      _ => raw,
    };
  }
}

final playerControllerProvider = NotifierProvider<PlayerController, PlaybackState>(PlayerController.new);
