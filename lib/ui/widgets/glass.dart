import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/category.dart';
import '../../models/content_type.dart';
import '../../models/language.dart';
import '../../providers/app_providers.dart';
import '../effects.dart';
import '../theme.dart';
import 'tv_focus.dart';

/// Milchglas-Fläche: weichgezeichneter Hintergrund mit halbtransparenter Tönung.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 0,
    this.blur = 28,
    this.tint = const Color(0x990E1117),
    this.border = true,
    this.padding,
  });

  final Widget child;
  final double radius;
  final double blur;
  final Color tint;
  final bool border;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    if (Effects.reduced) {
      // Ohne Weichzeichner: fast deckende Tönung, damit Text darüber lesbar bleibt.
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: tint.withValues(alpha: tint.a < 0.92 ? 0.92 : tint.a),
          borderRadius: BorderRadius.circular(radius),
          border: border ? Border.all(color: Colors.white.withValues(alpha: 0.08)) : null,
        ),
        child: child,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: tint,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.06),
                Colors.white.withValues(alpha: 0.0),
              ],
            ),
            borderRadius: BorderRadius.circular(radius),
            border: border ? Border.all(color: Colors.white.withValues(alpha: 0.11)) : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Kompakter Länder-/Sprachfilter mit Flagge: „🇩🇪 Deutsch ▾“.
class LanguageFilterButton extends ConsumerWidget {
  const LanguageFilterButton({super.key, this.compact = false});

  /// Nur Flagge (für die schmale Kopfzeile auf dem Handy).
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = Language.byCode(ref.watch(languageFilterProvider));
    final available = ref.watch(availableLanguagesProvider);
    final notifier = ref.read(languageFilterProvider.notifier);
    // Die Schnellwahl zeigt immer Deutsch, English, Türkçe, Shqip, dazu was die Playlist sonst enthält.
    final quick = {
      for (final code in ['de', 'en', 'tr', 'sq']) ?Language.byCode(code),
      ...available,
    }.toList();

    return PopupMenuButton<String>(
      tooltip: 'Sprache / Land',
      position: PopupMenuPosition.under,
      color: AppColors.surfaceHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (code) => notifier.select(code == 'all' ? null : code),
      itemBuilder: (context) => [
        _item('all', '🌍', 'Alle Sprachen', selected == null),
        const PopupMenuDivider(),
        for (final language in quick)
          _item(
            language.code,
            language.flag,
            language.label,
            selected?.code == language.code,
            dimmed: !available.contains(language),
          ),
      ],
      child: compact
          ? Padding(
              padding: const EdgeInsets.all(10),
              child: Text(selected?.flag ?? '🌍', style: const TextStyle(fontSize: 20)),
            )
          : Glass(
              radius: 12,
              tint: const Color(0x14FFFFFF),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Text(selected?.flag ?? '🌍', style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      selected?.label ?? 'Alle Sprachen',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                  ),
                  const Icon(Icons.expand_more_rounded, size: 18, color: AppColors.textSecondary),
                ],
              ),
            ),
    );
  }

  static PopupMenuItem<String> _item(String value, String flag, String label, bool checked, {bool dimmed = false}) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Text(flag, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: checked ? FontWeight.w700 : FontWeight.w400,
                color: dimmed ? AppColors.textSecondary : null,
              ),
            ),
          ),
          if (checked) const Icon(Icons.check_rounded, size: 18, color: AppColors.accent),
        ],
      ),
    );
  }
}

/// Waagerechte Glas-Chips für Kategorien unter dem Banner (Filme, Serien).
class CategoryPills extends ConsumerWidget {
  const CategoryPills({super.key, required this.type, required this.horizontalPadding, this.leadingInset = 0});

  final ContentType type;
  final double horizontalPadding;
  final double leadingInset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(filteredCategoriesProvider(type));
    final selected = ref.watch(selectedCategoryProvider(type));
    final notifier = ref.read(selectedCategoryProvider(type).notifier);
    if (categories.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        padding: EdgeInsets.only(left: leadingInset + horizontalPadding, right: horizontalPadding),
        itemCount: categories.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final Category? category = i == 0 ? null : categories[i - 1];
          return GlassPill(
            label: category?.name ?? 'Alle',
            selected: category == selected,
            onTap: () => notifier.select(category),
          );
        },
      ),
    );
  }
}

class GlassPill extends StatefulWidget {
  const GlassPill({super.key, required this.label, required this.selected, required this.onTap, this.icon});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  State<GlassPill> createState() => _GlassPillState();
}

class _GlassPillState extends State<GlassPill> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final lit = _hovered || _focused;
    return TvFocus(
      onActivate: widget.onTap,
      onFocusChange: (v) => setState(() => _focused = v),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 17),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: widget.selected
                  ? Colors.white
                  : lit
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.065),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _focused
                    ? Colors.white
                    : widget.selected
                    ? Colors.white
                    : Colors.white.withValues(alpha: lit ? 0.24 : 0.11),
                width: _focused ? 2 : 1,
              ),
              boxShadow: [
                if (widget.selected)
                  BoxShadow(color: Colors.white.withValues(alpha: 0.18), blurRadius: 16, offset: const Offset(0, 4)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: 16, color: widget.selected ? AppColors.background : AppColors.textPrimary),
                  const SizedBox(width: 6),
                ],
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                    color: widget.selected ? AppColors.background : AppColors.textPrimary,
                    letterSpacing: -0.1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Einheitliche Abschnitts-Überschrift mit feinem Akzentbalken und optionaler Aktion.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    required this.padding,
    this.count,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final EdgeInsetsGeometry padding;
  final int? count;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Container(
            width: 3.5,
            height: 18,
            decoration: BoxDecoration(gradient: AppGradients.accentPill, borderRadius: BorderRadius.circular(4)),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.07),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              ),
              onPressed: onAction,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(actionLabel!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 2),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Fügt jeder waagerechten Reihe auf Desktop/MacBook beim Überfahren sanfte
/// Milchglas-Pfeiltasten zum komfortablen Blättern per Maus/Trackpad hinzu.
class HoverScrollRow extends StatefulWidget {
  const HoverScrollRow({
    super.key,
    required this.height,
    required this.builder,
    this.leftInset = 0,
  });

  final double height;
  final double leftInset;
  final Widget Function(BuildContext context, ScrollController controller) builder;

  @override
  State<HoverScrollRow> createState() => _HoverScrollRowState();
}

class _HoverScrollRowState extends State<HoverScrollRow> {
  final _controller = ScrollController();
  bool _hovered = false;
  bool _canLeft = false;
  bool _canRight = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_syncEdges);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncEdges());
  }

  @override
  void dispose() {
    _controller.removeListener(_syncEdges);
    _controller.dispose();
    super.dispose();
  }

  void _syncEdges() {
    if (!mounted || !_controller.hasClients) return;
    final pos = _controller.position;
    final left = pos.pixels > 8;
    final right = pos.pixels < pos.maxScrollExtent - 8;
    if (left != _canLeft || right != _canRight) {
      setState(() {
        _canLeft = left;
        _canRight = right;
      });
    }
  }

  void _scrollBy(double fraction) {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final step = (pos.viewportDimension * fraction).clamp(240.0, 900.0);
    final target = (pos.pixels + step).clamp(0.0, pos.maxScrollExtent);
    _controller.animateTo(target, duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) {
        _syncEdges();
        setState(() => _hovered = true);
      },
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            widget.builder(context, _controller),
            if (_hovered && _canLeft)
              Positioned(
                left: widget.leftInset + 10,
                top: 0,
                bottom: 34,
                child: Center(
                  child: _ScrollArrowButton(icon: Icons.chevron_left_rounded, onTap: () => _scrollBy(-0.78)),
                ),
              ),
            if (_hovered && _canRight)
              Positioned(
                right: 12,
                top: 0,
                bottom: 34,
                child: Center(
                  child: _ScrollArrowButton(icon: Icons.chevron_right_rounded, onTap: () => _scrollBy(0.78)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScrollArrowButton extends StatefulWidget {
  const _ScrollArrowButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  State<_ScrollArrowButton> createState() => _ScrollArrowButtonState();
}

class _ScrollArrowButtonState extends State<_ScrollArrowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return ExcludeFocus(
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _hovered ? 1.1 : 1,
            duration: const Duration(milliseconds: 140),
            child: Glass(
              radius: 999,
              blur: 18,
              tint: _hovered ? const Color(0xEE182032) : const Color(0xCC090D16),
              padding: const EdgeInsets.all(9),
              child: Icon(widget.icon, size: 24, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

/// Passendes Symbol zu einem Kategorienamen (Sport, Nachrichten, Kinder …).
IconData iconForCategory(String name) {
  final n = name.toLowerCase();
  bool has(List<String> words) => words.any(n.contains);
  if (has(['sport', 'fußball', 'fussball', 'football', 'bundesliga', 'dazn', 'sky sport', 'spor'])) {
    return Icons.sports_soccer_rounded;
  }
  if (has(['news', 'nachricht', 'haber', 'info'])) return Icons.newspaper_rounded;
  if (has(['kids', 'kinder', 'cocuk', 'çocuk', 'cartoon', 'anim', 'family', 'familie'])) {
    return Icons.child_care_rounded;
  }
  if (has(['music', 'musik', 'müzik', 'muzik', 'radio'])) return Icons.music_note_rounded;
  if (has(['doku', 'docu', 'belgesel', 'natur', 'nature', 'wissen', 'education'])) return Icons.public_rounded;
  if (has(['film', 'movie', 'kino', 'cinema', 'sinema'])) return Icons.movie_rounded;
  if (has(['serie', 'series', 'dizi'])) return Icons.video_library_rounded;
  if (has(['4k', 'uhd', 'hevc'])) return Icons.four_k_rounded;
  if (has(['religi', 'islam', 'dini', 'church'])) return Icons.mosque_rounded;
  if (has(['shop', 'teleshop'])) return Icons.shopping_bag_rounded;
  if (has(['adult', 'xxx', '18+'])) return Icons.lock_rounded;
  if (has(['regional', 'lokal', 'local', 'dritte'])) return Icons.location_on_rounded;
  return Icons.live_tv_rounded;
}
