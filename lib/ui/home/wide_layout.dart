import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/app_providers.dart';
import '../browse/browse_view.dart';
import '../downloads/downloads_view.dart';
import '../settings/settings_page.dart';
import '../widgets/section_content.dart';
import '../live/live_workspace.dart';
import 'home_view.dart';
import 'sidebar.dart';
import 'sidebar_edge.dart';

/// macOS / iPad quer / Fernseher.
///
/// Live TV: Glas-Seitenleiste (mit Kategorien) | Kachel-Raster + Player.
/// Startseite, Filme, Serien: Inhalte laufen randlos unter der schwebenden
/// Glas-Seitenleiste hindurch, wie bei Apple TV.
class WideLayout extends ConsumerWidget {
  const WideLayout({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final section = ref.watch(sectionProvider);
    // Außer bei Live TV ist die Seitenleiste eingeklappt und klappt nur über dem Inhalt auf.
    const inset = GlassSidebar.collapsedWidth;

    void select(AppSection next) => ref.read(sectionProvider.notifier).select(next);

    final body = section == AppSection.live
        ? const Row(
            children: [
              GlassSidebar(),
              Expanded(child: SidebarEdge(child: LiveWorkspace())),
            ],
          )
        : Stack(
            children: [
              Positioned.fill(
                child: SidebarEdge(
                  child: switch (section) {
                    AppSection.home => const HomeView(leftInset: inset),
                    AppSection.favorites => const Padding(
                      padding: EdgeInsets.only(left: inset),
                      child: SafeArea(left: false, child: FavoritesView()),
                    ),
                    AppSection.downloads => const Padding(
                      padding: EdgeInsets.only(left: inset),
                      child: SafeArea(left: false, child: DownloadsView()),
                    ),
                    _ => BrowseView(key: ValueKey(section), type: section.contentType!, leftInset: inset),
                  },
                ),
              ),
              const Positioned(left: 0, top: 0, bottom: 0, child: GlassSidebar(collapsible: true)),
            ],
          );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.digit1, meta: true): () => select(AppSection.home),
        const SingleActivator(LogicalKeyboardKey.digit2, meta: true): () => select(AppSection.live),
        const SingleActivator(LogicalKeyboardKey.digit3, meta: true): () => select(AppSection.movies),
        const SingleActivator(LogicalKeyboardKey.digit4, meta: true): () => select(AppSection.series),
        const SingleActivator(LogicalKeyboardKey.digit5, meta: true): () => select(AppSection.favorites),
        const SingleActivator(LogicalKeyboardKey.digit6, meta: true): () => select(AppSection.downloads),
        const SingleActivator(LogicalKeyboardKey.comma, meta: true): () =>
            Navigator.of(context).push(SettingsPage.route()),
        const SingleActivator(LogicalKeyboardKey.keyR, meta: true): () {
          refreshActivePlaylist(ref);
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Playlist wird aktualisiert …'),
              duration: Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
            ),
          );
        },
      },
      child: Scaffold(body: body),
    );
  }
}
