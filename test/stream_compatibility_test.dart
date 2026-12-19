import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/models/content_type.dart';
import 'package:iptv_player/player/hls_resolver.dart';
import 'package:iptv_player/player/player_controller.dart';
import 'package:iptv_player/services/app_settings.dart';
import 'package:iptv_player/services/m3u_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('StreamFallback', () {
    test('tauscht .ts und .m3u8 bei Xtream-Live-URLs inkl. Query-Parametern', () {
      expect(
        StreamFallback.swapLiveExtension('http://tv.example:8080/live/alice/secret/42.ts'),
        'http://tv.example:8080/live/alice/secret/42.m3u8',
      );
      expect(
        StreamFallback.swapLiveExtension('https://tv.example/live/alice/secret/42.m3u8?token=abc'),
        'https://tv.example/live/alice/secret/42.ts?token=abc',
      );
      expect(StreamFallback.swapLiveExtension('http://tv.example/movie/alice/secret/42.mp4'), isNull);
    });

    test('erkennt aktive Live-Formate und liefert alternative User-Agents', () {
      expect(StreamFallback.formatLabelOf('http://x/live/u/p/1.m3u8?t=1'), 'HLS');
      expect(StreamFallback.formatLabelOf('http://x/live/u/p/1.ts'), 'TS');
      expect(StreamFallback.formatLabelOf('http://x/movie/u/p/1.mkv'), isNull);

      final alts = StreamFallback.alternateUserAgents('VLC/3.0.20 LibVLC/3.0.20');
      expect(alts, isNot(contains('VLC/3.0.20 LibVLC/3.0.20')));
      expect(alts.first, 'IPTVSmartersPlayer');
    });
  });

  group('HlsResolver', () {
    test('erkennt separate Untertitel-Spuren und überspringt Xtream-Live-Einzelverbindungen', () {
      const master = '''#EXTM3U
#EXT-X-MEDIA:TYPE=AUDIO,LANGUAGE="de",NAME="Deutsch",DEFAULT=YES,GROUP-ID="aud",URI="a_de.m3u8"
#EXT-X-MEDIA:TYPE=SUBTITLES,LANGUAGE="de",NAME="Untertitel DE",DEFAULT=YES,GROUP-ID="sub",URI="s_de.m3u8"
#EXT-X-STREAM-INF:BANDWIDTH=6000000,AUDIO="aud",SUBTITLES="sub"
video_1080.m3u8
''';
      final resolved = HlsResolver.parseMaster(master, 'https://cdn.example/master.m3u8')!;
      expect(resolved.url, 'https://cdn.example/video_1080.m3u8');
      expect(resolved.audio.single.url, 'https://cdn.example/a_de.m3u8');
      expect(resolved.subtitles.single.url, 'https://cdn.example/s_de.m3u8');
      expect(resolved.subtitles.single.name, 'Untertitel DE');

      expect(HlsResolver.isSingleConnectionXtreamLive('http://tv.example:8080/live/user/pass/123.m3u8'), isTrue);
      expect(HlsResolver.isSingleConnectionXtreamLive('https://ard.example/hls/master.m3u8'), isFalse);
    });
  });

  group('M3uParser Header & BOM', () {
    test('liest UTF-8 BOM, #EXTVLCOPT und Pipe-Header ohne Leck zum nächsten Sender', () {
      const m3u = '\uFEFF#EXTM3U\n'
          '#EXTINF:-1 group-title="DE",Sender 1\n'
          '#EXTVLCOPT:http-user-agent=CustomUA/1.0\n'
          '#EXTVLCOPT:http-referrer=https://ref.example/\n'
          'http://stream.example/1.m3u8\n'
          '#EXTINF:-1 group-title="DE",Sender 2\n'
          'http://stream.example/2.m3u8|User-Agent=PipeUA%2F2.0&Referer=https%3A%2F%2Fpipe.example\n'
          '#EXTINF:-1 group-title="DE",Sender 3\n'
          'http://stream.example/3.ts\n';

      final channels = M3uParser.parse(m3u)[ContentType.live].channels;
      expect(channels.length, 3);
      expect(channels[0].streamUrl, 'http://stream.example/1.m3u8');
      expect(channels[0].httpHeaders['User-Agent'], 'CustomUA/1.0');
      expect(channels[0].httpHeaders['Referer'], 'https://ref.example/');

      expect(channels[1].streamUrl, 'http://stream.example/2.m3u8');
      expect(channels[1].httpHeaders['User-Agent'], 'PipeUA/2.0');
      expect(channels[1].httpHeaders['Referer'], 'https://pipe.example');

      expect(channels[2].streamUrl, 'http://stream.example/3.ts');
      expect(channels[2].httpHeaders, isEmpty);
    });
  });

  group('AppSettings Wiedergabe-Optionen', () {
    test('speichert und lädt Live-Format, Puffer-Profil und Hardware-Dekodierung', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      const saved = AppSettings(
        userAgentPreset: UserAgentPreset.tivimate,
        liveFormat: LiveStreamFormat.hls,
        bufferProfile: BufferProfile.stable,
        hardwareDecoding: false,
      );
      await saved.save(prefs);
      final loaded = AppSettings.load(prefs);
      expect(loaded.userAgentPreset, UserAgentPreset.tivimate);
      expect(loaded.liveFormat, LiveStreamFormat.hls);
      expect(loaded.bufferProfile, BufferProfile.stable);
      expect(loaded.hardwareDecoding, isFalse);
    });
  });
}
