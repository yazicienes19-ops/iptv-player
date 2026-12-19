import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/channel.dart';
import '../../models/channel_name.dart';
import '../../models/content_type.dart';
import '../../providers/app_providers.dart';
import '../../providers/imdb_providers.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'browse_view.dart';
import '../widgets/channel_views.dart';
import '../widgets/media_image.dart';
import '../widgets/tv_focus.dart';

/// Hochformat-Poster für Filme und Serien, vergrößert sich beim Überfahren.
class PosterCard extends ConsumerStatefulWidget {
  const PosterCard({super.key, required this.channel, required this.queue, this.width = 140, this.onTap});

  static const aspectRatio = 2 / 3;
  static const radius = 12.0;

  final Channel channel;
  final List<Channel> queue;
  final double width;

  /// Ersetzt das Standardverhalten (Detailseite öffnen).
  final VoidCallback? onTap;

  @override
  ConsumerState<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends ConsumerState<PosterCard> {
  bool _hovered = false;
  bool _focused = false;
  Timer? _prefetch;

  @override
  void dispose() {
    _prefetch?.cancel();
    super.dispose();
  }

  /// Wer kurz auf einem Poster verweilt, will es meist öffnen: Details und TMDB schon laden,
  /// damit die Detailseite beim Klick fertig ist. Die Ergebnisse bleiben im Speicher.
  void _startPrefetch() {
    final channel = widget.channel;
    if (channel.type == ContentType.live || channel.isSeparator) return;
    _prefetch?.cancel();
    _prefetch = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      ref.read(mediaDetailsProvider(channel).future).ignore();
      ref.read(tmdbTitleProvider(channel).future).ignore();
    });
  }

  /// Maus darüber oder per Fernbedienung/Tastatur fokussiert.
  bool get _lit => _hovered || _focused;

  @override
  Widget build(BuildContext context) => TvFocus(
    onActivate: widget.onTap ?? () => openChannel(context, ref, widget.channel, widget.queue),
    onFocusChange: (v) {
      setState(() => _focused = v);
      if (v) _startPrefetch();
    },
    child: _buildTile(context),
  );

  Widget _buildTile(BuildContext context) {
    final channel = widget.channel;
    final isFavorite = ref.watch(favoritesProvider.select((f) => f.contains(channel)));
    final name = channel.display;
    final imdb = ref.watch(imdbCatalogProvider).value?.match(channel);
    // M3U-Serien: Staffeln stammen aus der Zusammenfassung beim Einlesen.
    final seasons = channel.isPlayable
        ? null
        : ref.watch(catalogProvider(ContentType.series).select((c) => c.value?.seriesSeasons[channel.id]));
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) {
        setState(() => _hovered = true);
        _startPrefetch();
      },
      onExit: (_) {
        _prefetch?.cancel();
        setState(() => _hovered = false);
      },
      child: GestureDetector(
        onTap: widget.onTap ?? () => openChannel(context, ref, channel, widget.queue),
        child: SizedBox(
          width: widget.width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedScale(
                scale: _lit ? 1.045 : 1,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  // Feine Lichtkante; bei Fokus (Fernbedienung) kräftig weiß.
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(PosterCard.radius),
                    border: Border.all(
                      color: _focused ? Colors.white : Colors.white.withValues(alpha: _lit ? 0.34 : 0.09),
                      width: _focused ? 2.5 : 1,
                    ),
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(PosterCard.radius),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: _lit ? 0.65 : 0.25),
                        blurRadius: _lit ? 28 : 12,
                        offset: Offset(0, _lit ? 14 : 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(PosterCard.radius),
                    child: AspectRatio(
                      aspectRatio: PosterCard.aspectRatio,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          MediaImage(
                            url: channel.logo,
                            cacheWidth: (widget.width * dpr * 1.15).round(),
                            placeholder: TitlePlaceholder(
                              title: channel.display.title,
                              year: channel.display.year,
                              isSeries: channel.type == ContentType.series,
                            ),
                          ),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.center,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Color(0x8007090E)],
                              ),
                            ),
                          ),
                          if (isFavorite)
                            const Positioned(
                              top: 8,
                              right: 8,
                              child: DecoratedBox(
                                decoration: BoxDecoration(color: Color(0xD907090E), shape: BoxShape.circle),
                                child: Padding(
                                  padding: EdgeInsets.all(5),
                                  child: Icon(Icons.check_rounded, color: Colors.white, size: 14),
                                ),
                              ),
                            ),
                          if (imdb != null)
                            Positioned(
                              top: 8,
                              left: 8,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: AppColors.gold,
                                  borderRadius: BorderRadius.circular(5),
                                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                  child: Text(
                                    'IMDb ${imdb.rating.toStringAsFixed(1)}',
                                    style: const TextStyle(
                                      color: Color(0xFF101218),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (seasons != null && seasons.isNotEmpty)
                            Positioned(
                              left: 6,
                              right: 6,
                              bottom: 6,
                              child: Align(
                                alignment: Alignment.bottomLeft,
                                child: Glass(
                                  radius: 6,
                                  blur: 12,
                                  tint: const Color(0xAA07090E),
                                  border: false,
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                  child: Text(
                                    seasonSummary(seasons),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, height: 1.2),
                                  ),
                                ),
                              ),
                            )
                          else if (name.qualities.isNotEmpty)
                            Positioned(
                              left: 8,
                              bottom: 8,
                              child: QualityBadge(tag: name.qualities.first),
                            ),
                          if (_lit)
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.94),
                                  shape: BoxShape.circle,
                                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 12)],
                                ),
                                child: const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: Icon(Icons.play_arrow_rounded, size: 18, color: AppColors.background),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _lit ? FontWeight.w700 : FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (name.year != null)
                    Text(
                      ' ${name.year}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
