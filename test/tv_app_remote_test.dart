import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iptv_player/main.dart';
import 'package:iptv_player/models/catalog.dart';
import 'package:iptv_player/models/category.dart';
import 'package:iptv_player/models/channel.dart';
import 'package:iptv_player/models/content_type.dart';
import 'package:iptv_player/models/playlist_credentials.dart';
import 'package:iptv_player/player/player_controller.dart';
import 'package:iptv_player/providers/app_providers.dart';
import 'package:iptv_player/services/local_store.dart';
import 'package:iptv_player/ui/effects.dart';
import 'package:iptv_player/ui/home/home_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_store_test.dart' show MemorySecureStore;
import 'tv_navigation_test.dart' show FakePlayerController;

/// Die ganze App wie auf einem Android-TV-Stick: nur Fernbedienungstasten, keine Maus.
void main() {
  const playlist = PlaylistCredentials(id: 'p', name: 'Test', kind: PlaylistKind.m3uUrl, m3uUrl: 'http://x/p.m3u');

  Catalog catalog(ContentType type) => Catalog(
    categories: [Category(id: 'c', name: 'Kategorie', type: type)],
    channels: [
      for (var i = 1; i <= 8; i++)
        Channel(id: '${type.name}$i', name: '${type.name} $i', streamUrl: 'http://x/$i', type: type, categoryId: 'c'),
    ],
  );

  Future<void> pumpTvApp(WidgetTester tester, {double dpr = 2}) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    Effects.reduced = true;
    addTearDown(() => Effects.reduced = false);
    // TV in 1080p: Fire TV meldet Dichte 2, günstige Boxen oft 1 oder 1,5.
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = await LocalStore.open(prefs, MemorySecureStore());
    await store.savePlaylists([playlist]);
    await store.saveActivePlaylistId(playlist.id);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          localStoreProvider.overrideWithValue(store),
          isTelevisionProvider.overrideWithValue(true),
          playerControllerProvider.overrideWith(FakePlayerController.new),
          networkBlockedProvider.overrideWithValue(false),
          vpnStatusProvider.overrideWith((ref) => const Stream.empty()),
          for (final type in ContentType.values) catalogProvider(type).overrideWith((ref) async => catalog(type)),
        ],
        child: const IptvApp(),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  String describeFocus() {
    final node = FocusManager.instance.primaryFocus;
    final context = node?.context;
    if (context == null) return 'nichts';
    final texts = <String>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is Text && w.data != null) texts.add(w.data!);
      e.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return '${node!.debugLabel ?? node.runtimeType} ${texts.take(2).join(' / ')}';
  }

  for (final dpr in [1.0, 1.5, 2.0]) {
    testWidgets('Fernseher mit Dichte $dpr: immer gleich große Oberfläche, alle Bereiche ohne Fehler', (tester) async {
      await pumpTvApp(tester, dpr: dpr);
      final shell = find.byType(HomeShell);
      expect(MediaQuery.sizeOf(tester.element(shell)).height, closeTo(500, 0.5));
      final container = ProviderScope.containerOf(tester.element(find.byType(IptvApp)));
      for (final section in AppSection.values) {
        container.read(sectionProvider.notifier).select(section);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        final e = tester.takeException();
        if (e is FlutterError) debugPrint(e.toStringDeep());
        expect(e, isNull, reason: section.name);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets('Fernbedienung: vom Inhalt nach links in die Leiste, OK wechselt den Bereich', (tester) async {
    await pumpTvApp(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(IptvApp)));
    final seen = <String>[describeFocus()];
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key, platform: 'android');
      await tester.pump(const Duration(milliseconds: 400));
      seen.add('${key.keyLabel}: ${describeFocus()} ${FocusManager.instance.primaryFocus?.rect}');
    }

    Future<void> toSidebarItem(String label) async {
      // Erst ganz nach oben, dann abwärts bis zum Eintrag.
      for (var i = 0; i < 10; i++) {
        await press(LogicalKeyboardKey.arrowUp);
      }
      for (var i = 0; i < 12 && !describeFocus().contains(label); i++) {
        await press(LogicalKeyboardKey.arrowDown);
      }
      expect(describeFocus(), contains(label), reason: seen.join('\n'));
    }

    Future<void> leftUntilSidebar() async {
      for (var i = 0; i < 6; i++) {
        await press(LogicalKeyboardKey.arrowLeft);
      }
    }

    // Startseite: in den Inhalt, eine Reihe tiefer, dann links zurück in die Leiste.
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowRight);
    await leftUntilSidebar();
    await toSidebarItem('Filme');
    await press(LogicalKeyboardKey.select);
    expect(container.read(sectionProvider), AppSection.movies);

    // Filme: rein, runter, wieder raus, Live TV wählen.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await leftUntilSidebar();
    await toSidebarItem('Live TV');
    await press(LogicalKeyboardKey.select);
    expect(container.read(sectionProvider), AppSection.live);

    // Live TV: ins Raster und zurück zur Leiste.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowRight);
    await leftUntilSidebar();
    await toSidebarItem('Serien');
    await press(LogicalKeyboardKey.enter);
    expect(container.read(sectionProvider), AppSection.series);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}
