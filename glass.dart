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
        // чтобы нажатия на кнопках внутри подсвечивались
        child: Material(type: MaterialType.transparency, child: Padding(padding: padding, child: child)),
      );
}

/// Цветной фон. Один слой, чтобы не тормозило на телефоне.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF33265F), Color(0xFF14121F), Color(0xFF17324A), Color(0xFF3A1D33)],
            stops: [0, 0.4, 0.7, 1],
          ),
        ),
        child: child,
      );
}

/// Каждый экран получает свой фон, поэтому при переходах экраны не просвечивают.
/// Без анимации затухания: она заметно тормозит в браузере.
class GlassPageTransitions extends PageTransitionsBuilder {
  const GlassPageTransitions();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      GlassBackground(child: child);
}
