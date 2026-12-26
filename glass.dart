import 'package:flutter/material.dart';

/// «Стекло»: цветной фон, на котором видны полупрозрачные поверхности.

/// Светлая кромка стекла.
const kGlassEdge = BorderSide(color: Color(0x2EFFFFFF));

/// Блик: сверху слева светлее, к низу прозрачнее.
const kGlassShine = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0x26FFFFFF), Color(0x0DFFFFFF), Color(0x14FFFFFF)],
);

BoxDecoration glassBox([double radius = 22]) => BoxDecoration(
      gradient: kGlassShine,
      borderRadius: BorderRadius.circular(radius),
      border: Border.fromBorderSide(kGlassEdge),
    );

/// Стеклянная панель (боковое меню, нижнее меню, чек).
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.width, this.padding = EdgeInsets.zero, this.margin = const EdgeInsets.all(8)});
  final Widget child;
  final double? width;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Container(
        width: width,
        margin: margin,
        decoration: glassBox(26),
        clipBehavior: Clip.antiAlias,
        // чтобы нажатия на кнопках внутри подсвечивались
        child: Material(type: MaterialType.transparency, child: Padding(padding: padding, child: child)),
      );
}

/// Фон с мягкими цветными пятнами.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;

  static Widget _spot(Alignment center, Color color) => Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(center: center, radius: 0.9, colors: [color, color.withAlpha(0)]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        const ColoredBox(color: Color(0xFF0F0D1A)),
        _spot(const Alignment(-0.9, -0.9), const Color(0xAA5B3FB0)),
        _spot(const Alignment(1.0, -0.3), const Color(0x881F6F9E)),
        _spot(const Alignment(-0.2, 1.1), const Color(0x88963C74)),
        child,
      ]);
}

/// Каждый экран получает свой фон, поэтому при переходах экраны не просвечивают.
class GlassPageTransitions extends PageTransitionsBuilder {
  const GlassPageTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: GlassBackground(child: child),
      );
}
