import 'package:flutter/widgets.dart';

/// Vergrößert die ganze Oberfläche auf dem Fernseher gleichmäßig.
///
/// TV-Sticks melden sehr unterschiedliche Bildschirmdichten (Fire TV meist 2,0,
/// günstige Android-Boxen oft 1,0–1,5). Dann ist die Laptop-Oberfläche auf dem
/// Fernseher je nach Gerät winzig. Deshalb wird hier immer auf dieselbe logische
/// Höhe [logicalHeight] umgerechnet: Aus 3 m Abstand wirkt die App so wie am Laptop.
/// Gezeichnet wird trotzdem in voller Auflösung (Text bleibt scharf).
class TvScale extends StatelessWidget {
  const TvScale({super.key, required this.child, this.logicalHeight = 500});

  final Widget child;
  final double logicalHeight;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.isEmpty) return child;
    final scale = mq.size.height / logicalHeight;
    if ((scale - 1).abs() < 0.01) return child;
    final size = mq.size / scale;
    EdgeInsets s(EdgeInsets e) => e / scale;
    return FittedBox(
      fit: BoxFit.fill,
      alignment: Alignment.topLeft,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: mq.copyWith(
            size: size,
            devicePixelRatio: mq.devicePixelRatio * scale,
            padding: s(mq.padding),
            viewPadding: s(mq.viewPadding),
            viewInsets: s(mq.viewInsets),
            systemGestureInsets: s(mq.systemGestureInsets),
          ),
          child: child,
        ),
      ),
    );
  }
}
