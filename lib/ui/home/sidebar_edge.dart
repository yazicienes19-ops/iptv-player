import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Fernbedienung: „Links“ am linken Rand des Inhalts führt in die Seitenleiste.
///
/// Flutter sucht links vom fokussierten Element nach dem nächsten Ziel. Die
/// eingeklappte Seitenleiste ist intern breiter, als sie aussieht. Deshalb sprang
/// der Fokus vom ersten Poster einer Reihe in eine andere Reihe, und die Leiste
/// war per Fernbedienung nicht mehr erreichbar. Diese Regel prüft selbst, ob es
/// in derselben Zeile weiter links noch etwas im Inhalt gibt; wenn nicht, geht der
/// Fokus in die Leiste (zum Eintrag, der dem Element senkrecht am nächsten liegt).
class SidebarEdge extends StatefulWidget {
  const SidebarEdge({super.key, required this.child});

  final Widget child;

  @override
  State<SidebarEdge> createState() => _SidebarEdgeState();
}

class _SidebarEdgeState extends State<SidebarEdge> {
  final _node = FocusNode(debugLabel: 'Inhalt', skipTraversal: true, canRequestFocus: false);

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final focused = FocusManager.instance.primaryFocus;
    if (focused == null || focused == node) return KeyEventResult.ignored;

    // Suchfeld: Hoch/Runter würden nur den Cursor bewegen, und man käme mit der
    // Fernbedienung nie wieder heraus. Links/Rechts verlassen das Feld am Textrand.
    final field = focused.context?.findAncestorStateOfType<EditableTextState>();
    if (field != null) {
      final value = field.textEditingValue;
      final atStart = value.text.isEmpty || value.selection.start <= 0;
      final atEnd = value.text.isEmpty || value.selection.end >= value.text.length;
      final direction = switch (key) {
        LogicalKeyboardKey.arrowUp => TraversalDirection.up,
        LogicalKeyboardKey.arrowDown => TraversalDirection.down,
        LogicalKeyboardKey.arrowRight when atEnd => TraversalDirection.right,
        LogicalKeyboardKey.arrowLeft when atStart => TraversalDirection.left,
        _ => null,
      };
      if (direction == null) return KeyEventResult.ignored;
      if (direction != TraversalDirection.left) {
        focused.focusInDirection(direction);
        return KeyEventResult.handled;
      }
    }

    if (key != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    final target = sidebarTargetFor(focused, node);
    if (target == null) {
      if (field == null) return KeyEventResult.ignored;
      focused.focusInDirection(TraversalDirection.left);
      return KeyEventResult.handled;
    }
    target.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(focusNode: _node, onKeyEvent: _onKey, child: widget.child);
}

/// Ziel in der Seitenleiste, falls [focused] im [content] keinen linken Nachbarn
/// in derselben Zeile hat; sonst null (dann übernimmt Flutter die Navigation).
/// Alles Fokussierbare außerhalb des Inhalts gehört zur Leiste; deren Einträge sind
/// eingeklappt breiter angelegt als sichtbar, daher zählt nur der senkrechte Abstand.
@visibleForTesting
FocusNode? sidebarTargetFor(FocusNode focused, FocusNode content) {
  final rect = focused.rect;
  final inContent = content.traversalDescendants.toSet();
  bool sameLine(Rect r) => r.bottom > rect.top + 1 && r.top < rect.bottom - 1;
  ScrollableState? row(FocusNode n) {
    final context = n.context;
    return context == null ? null : Scrollable.maybeOf(context, axis: Axis.horizontal);
  }

  // In einer waagerechten Reihe zählt nur die Reihe selbst (auch Poster links
  // außerhalb des Bildes); sonst sichtbare Elemente in derselben Zeile.
  final focusedRow = row(focused);
  final hasLeftNeighbour = inContent.any((n) {
    if (n == focused || !n.canRequestFocus || n.rect.center.dx > rect.left) return false;
    if (focusedRow != null) return row(n) == focusedRow;
    return n.rect.center.dx >= 0 && sameLine(n.rect);
  });
  if (hasLeftNeighbour) return null;
  final scope = focused.nearestScope;
  if (scope == null) return null;
  final outside = scope.traversalDescendants.where((n) => !inContent.contains(n) && n.canRequestFocus);
  FocusNode? best;
  var bestDistance = double.infinity;
  for (final n in outside) {
    final distance = (n.rect.center.dy - rect.center.dy).abs();
    if (distance < bestDistance) {
      best = n;
      bestDistance = distance;
    }
  }
  return best;
}
