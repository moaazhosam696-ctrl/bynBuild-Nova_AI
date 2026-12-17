import 'dart:ui';
import 'package:flutter/material.dart';

const kGlassRadius = 24.0;

bool _dark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color glassFill(Brightness b) => b == Brightness.dark ? const Color(0x14FFFFFF) : const Color(0x40FFFFFF);
Color glassBorder(Brightness b) => b == Brightness.dark ? const Color(0x2EFFFFFF) : const Color(0x59FFFFFF);

/// سطح زجاجي: تمويه للخلفية + تعبئة شفافة + حدّ رفيع.
class Glass extends StatelessWidget {
  final Widget child;
  final BorderRadiusGeometry radius;
  const Glass({super.key, required this.child, this.radius = const BorderRadius.all(Radius.circular(kGlassRadius))});

  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: glassFill(b),
            borderRadius: radius,
            border: Border.all(color: glassBorder(b)),
          ),
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    );
  }
}

/// خلفية هادئة متدرجة يظهر من خلالها تأثير الزجاج.
class GlassBackground extends StatelessWidget {
  final Widget child;
  const GlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = _dark(context);
    final base = dark ? const Color(0xFF121413) : const Color(0xFFE9E8E5);
    Widget spot(Alignment at, Color color) => Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: at,
                radius: 1.1,
                colors: [color.withAlpha(dark ? 55 : 70), color.withAlpha(0)],
              ),
            ),
          ),
        );
    return ColoredBox(
      color: base,
      child: Stack(children: [
        spot(const Alignment(-1, -0.8), cs.primary),
        spot(const Alignment(1.1, 0.3), cs.secondary),
        spot(const Alignment(-0.6, 1.1), cs.tertiary),
        Positioned.fill(child: child),
      ]),
    );
  }
}

/// يمنح كل صفحة خلفيتها حتى لا تتداخل الصفحات الشفافة أثناء الانتقال.
class GlassTransitions extends PageTransitionsBuilder {
  const GlassTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      const ZoomPageTransitionsBuilder()
          .buildTransitions<T>(route, context, animation, secondaryAnimation, GlassBackground(child: child));
}

Future<T?> glassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) =>
    showDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      barrierColor: const Color(0x1F000000),
      builder: (c) => BackdropFilter(filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14), child: builder(c)),
    );

Future<T?> glassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      useSafeArea: true,
      barrierColor: const Color(0x1F000000),
      builder: (c) => Glass(
        radius: const BorderRadius.vertical(top: Radius.circular(kGlassRadius)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: Theme.of(c).colorScheme.onSurfaceVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Flexible(child: builder(c)),
          ],
        ),
      ),
    );
