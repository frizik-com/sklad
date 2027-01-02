import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'skin.dart';

/// «Жидкое стекло»: картинка на фоне и стёкла, которые преломляют её по краю.

/// Кромка простого (без преломления) стекла.
BorderSide get kGlassEdge => BorderSide(color: skin.edge);

/// Простое полупрозрачное стекло: для мелких строк внутри большого стекла
/// и как запасной вариант, если шейдер не загрузился.
BoxDecoration glassBox([double radius = 22]) => BoxDecoration(
      color: skin.boxFill,
      borderRadius: BorderRadius.circular(radius),
      border: Border.fromBorderSide(kGlassEdge),
    );

class GlassAssets {
  static ui.FragmentProgram? program;
  static ui.Image? sharp;
  static ui.Image? soft;
  static final _cache = <String, ui.Image>{};

  static bool get ready => program != null && sharp != null && soft != null;

  /// Загружает шейдер и фон темы.
  static Future<void> load(String wallpaper) async {
    try {
      final a = await _image('$wallpaper.jpg');
      final b = await _image('${wallpaper}_soft.jpg');
      program ??= await ui.FragmentProgram.fromAsset('shaders/glass.frag');
      sharp = a;
      soft = b;
    } catch (e) {
      sharp = soft = null;
      debugPrint('Стекло без преломления: $e');
    }
  }

  static Future<ui.Image> _image(String name) async {
    final known = _cache[name];
    if (known != null) return known;
    final data = await rootBundle.load(name);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return _cache[name] = (await codec.getNextFrame()).image;
  }
}

/// Отмечает, что мы уже внутри стекла.
class _InGlass extends InheritedWidget {
  const _InGlass({required super.child});

  @override
  bool updateShouldNotify(_InGlass old) => false;
}

/// Кусок стекла под содержимым.
class LiquidBox extends StatefulWidget {
  const LiquidBox({
    super.key,
    required this.child,
    this.radius = 24,
    this.bezel = 22,
    this.depth = 26,
    this.frost = 0.8,
    this.zoom = 1,
    this.bright = 1,
    this.tint,
    this.shadow = true,
    this.force = false,
  });

  final Widget child;
  final double radius;
  final double bezel;
  final double depth;
  final double frost;
  final double zoom;
  final double bright;
  /// Цвет стекла; если не задан, берётся из темы.
  final Color? tint;
  final bool shadow;

  /// Преломлять, даже если лежит на другом стекле (капля на панели).
  final bool force;

  @override
  State<LiquidBox> createState() => _LiquidBoxState();
}

class _LiquidBoxState extends State<LiquidBox> {
  static final _alive = <_LiquidBoxState>{};
  static bool _watching = false;

  /// После каждого кадра проверяем, не сдвинулось ли стекло по экрану:
  /// тогда его надо перерисовать, чтобы преломление не «прилипло».
  static void _watch() {
    if (_watching) return;
    _watching = true;
    SchedulerBinding.instance.addPersistentFrameCallback((_) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        for (final s in _alive) {
          s._check();
        }
      });
    });
  }

  final _moved = ValueNotifier<int>(0);
  ui.FragmentShader? _shader;
  ScrollPosition? _scroll;
  Offset? _painted;

  @override
  void initState() {
    super.initState();
    _shader = GlassAssets.program?.fragmentShader();
    _alive.add(this);
    _watch();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll = Scrollable.maybeOf(context)?.position;
  }

  @override
  void dispose() {
    _alive.remove(this);
    _shader?.dispose();
    _moved.dispose();
    super.dispose();
  }

  Offset? _where() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero);
  }

  void _check() {
    if (!mounted || _painted == null) return;
    final now = _where();
    if (now == null || (now - _painted!).distanceSquared < 0.25) return;
    _painted = now;
    _moved.value++;
  }

  @override
  Widget build(BuildContext context) {
    final nested = context.dependOnInheritedWidgetOfExactType<_InGlass>() != null;
    // в окнах и меню фон не виден, там преломлять нечего
    final popup = ModalRoute.of(context) is PopupRoute;
    final content = _InGlass(child: Material(type: MaterialType.transparency, child: widget.child));
    if (_shader == null || !GlassAssets.ready || popup || (nested && !widget.force)) {
      return DecoratedBox(decoration: glassBox(widget.radius), child: content);
    }
    return CustomPaint(
      painter: _GlassPainter(
        this,
        MediaQuery.sizeOf(context),
        MediaQuery.devicePixelRatioOf(context),
        Listenable.merge([_moved, _scroll]),
      ),
      child: content,
    );
  }
}

class _GlassPainter extends CustomPainter {
  _GlassPainter(this.state, this.screen, this.dpr, Listenable repaint) : super(repaint: repaint);

  final _LiquidBoxState state;
  final Size screen;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final w = state.widget;
    final origin = state._where() ?? Offset.zero;
    state._painted = origin;
    final sharp = GlassAssets.sharp!;
    final tint = w.tint ?? skin.glassTint;

    if (w.shadow) {
      canvas.drawRRect(
        RRect.fromRectAndRadius((Offset.zero & size).shift(const Offset(0, 5)), Radius.circular(w.radius)),
        Paint()
          ..color = skin.shadow
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
      );
    }

    final values = <double>[
      size.width, size.height,
      origin.dx, origin.dy,
      screen.width, screen.height,
      sharp.width.toDouble(), sharp.height.toDouble(),
      w.radius, w.bezel, w.depth, w.frost,
      tint.r, tint.g, tint.b, tint.a,
      w.zoom, w.bright, dpr,
    ];
    final shader = state._shader!;
    for (var i = 0; i < values.length; i++) {
      shader.setFloat(i, values[i]);
    }
    shader.setImageSampler(0, sharp, filterQuality: FilterQuality.low);
    shader.setImageSampler(1, GlassAssets.soft!, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_GlassPainter old) => true;
}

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
        child: LiquidBox(radius: 28, child: Padding(padding: padding, child: child)),
      );
}

/// Меню с каплей: она перелетает на выбранный пункт и тянется на лету.
/// В горизонтальном меню каплю можно тащить пальцем.
class LiquidTabs extends StatefulWidget {
  const LiquidTabs({
    super.key,
    required this.count,
    required this.selected,
    required this.onSelect,
    required this.itemBuilder,
    this.axis = Axis.horizontal,
    this.extent = 54,
  });

  final int count;

  /// Номер выбранного пункта или -1, если выбранного здесь нет.
  final int selected;
  final ValueChanged<int> onSelect;
  final Widget Function(int index) itemBuilder;
  final Axis axis;

  /// Высота панели (горизонтально) или одного пункта (вертикально).
  final double extent;

  @override
  State<LiquidTabs> createState() => _LiquidTabsState();
}

class _LiquidTabsState extends State<LiquidTabs> with SingleTickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(
    vsync: this,
    value: widget.selected < 0 ? 0 : widget.selected.toDouble(),
  );
  bool _drag = false;

  void _fly(int to) {
    const spring = SpringDescription(mass: 1, stiffness: 300, damping: 25);
    _pos.animateWith(SpringSimulation(spring, _pos.value, to.toDouble(), _pos.velocity));
  }

  @override
  void didUpdateWidget(LiquidTabs old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected && widget.selected >= 0) _fly(widget.selected);
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final across = widget.axis == Axis.horizontal;
    return SizedBox(
      height: across ? widget.extent : widget.extent * widget.count,
      child: LayoutBuilder(builder: (context, c) {
        final step = across ? c.maxWidth / widget.count : widget.extent;

        final items = <Widget>[
          for (var i = 0; i < widget.count; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == widget.selected,
                child: InkWell(
                  borderRadius: BorderRadius.circular(40),
                  onTap: () => widget.onSelect(i),
                  child: widget.itemBuilder(i),
                ),
              ),
            ),
        ];

        final stack = Stack(clipBehavior: Clip.none, children: [
          if (widget.selected >= 0)
            AnimatedBuilder(
              animation: _pos,
              builder: (context, _) {
                final speed = _drag ? 0.0 : _pos.velocity.abs();
                final stretch = (speed * 0.05).clamp(0.0, 0.4);
                final squeeze = (speed * 0.015).clamp(0.0, 0.14);
                final along = step * (1 + stretch);
                final start = _pos.value * step - (along - step) / 2;
                final side = (across ? widget.extent : c.maxWidth) * squeeze / 2;
                return Positioned(
                  left: across ? start : side,
                  right: across ? null : side,
                  top: across ? side : start + 2,
                  bottom: across ? side : null,
                  width: across ? along : null,
                  height: across ? null : along - 4,
                  child: IgnorePointer(
                    child: LiquidBox(
                      force: true,
                      radius: 40,
                      bezel: 18,
                      depth: 30,
                      frost: 0.1,
                      zoom: 1.15,
                      bright: skin.dropBright,
                      tint: skin.dropTint,
                      child: const SizedBox.expand(),
                    ),
                  ),
                );
              },
            ),
          Positioned.fill(
            child: across
                ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: items)
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items),
          ),
        ]);

        if (!across) return stack;
        return GestureDetector(
          onHorizontalDragStart: (_) => _drag = true,
          onHorizontalDragUpdate: (d) {
            _pos.value = (d.localPosition.dx / step - 0.5).clamp(0.0, widget.count - 1.0);
          },
          onHorizontalDragEnd: (_) {
            _drag = false;
            final to = _pos.value.round();
            _fly(to);
            widget.onSelect(to);
          },
          onHorizontalDragCancel: () {
            _drag = false;
            if (widget.selected >= 0) _fly(widget.selected);
          },
          child: stack,
        );
      }),
    );
  }
}

/// Фон экрана.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: skin.bg,
          image: DecorationImage(image: AssetImage('${skin.wallpaper}.jpg'), fit: BoxFit.cover),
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
