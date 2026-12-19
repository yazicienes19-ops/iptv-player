import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:wakelock_plus/wakelock_plus.dart';

import 'player/player_controller.dart';
import 'providers/app_providers.dart';
import 'services/device.dart';
import 'services/local_store.dart';
import 'services/secure_store.dart';
import 'services/webos.dart';
import 'ui/home/home_shell.dart';
import 'ui/effects.dart';
import 'ui/onboarding/add_playlist_screen.dart';
import 'ui/theme.dart';
import 'ui/tv_scale.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  // Keine Konsolenausgaben in Release-Builds: macOS/iOS schreiben sie sonst ins Systemprotokoll.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  final prefs = await SharedPreferences.getInstance();
  final store = await LocalStore.open(prefs, SecureStore());
  final isTelevision = isWebOs || await detectTelevision();
  // TV-Sticks schaffen keine Weichzeichner ohne Ruckeln.
  Effects.reduced = isTelevision;
  if (isWebOs) {
    final ping = Dio();
    Timer.periodic(const Duration(minutes: 1), (_) => ping.get<void>(webOsPingUrl).ignore());
  }

  runApp(
    ProviderScope(
      // Fehler (z. B. Server offline) sofort zeigen statt still im Hintergrund zu wiederholen.
      retry: (retryCount, error) => null,
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        localStoreProvider.overrideWithValue(store),
        isTelevisionProvider.overrideWithValue(isTelevision),
      ],
      child: const IptvApp(),
    ),
  );
}

class IptvApp extends ConsumerWidget {
  const IptvApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasPlaylist = ref.watch(activePlaylistProvider) != null;
    // Bildschirm während der Wiedergabe nicht abschalten (Fernseher, Handy, Laptop).
    // Gestartete Live-Sender für „Weiterschauen“ merken.
    ref.listen(playerControllerProvider.select((s) => s.channel), (_, channel) {
      if (channel != null) ref.read(recentChannelsProvider.notifier).add(channel);
    });
    ref.listen(playerControllerProvider.select((s) => s.channel != null && !s.hasError), (_, playing) {
      WakelockPlus.toggle(enable: playing).ignore();
    });
    final isTelevision = ref.watch(isTelevisionProvider);
    return MaterialApp(
      title: 'IpFlix',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Fernseher: größere Darstellung, unabhängig von der gemeldeten Bildschirmdichte.
      builder: isTelevision ? (context, child) => TvScale(child: child ?? const SizedBox()) : null,
      home: hasPlaylist ? const HomeShell() : const AddPlaylistScreen(isOnboarding: true),
    );
  }
}
