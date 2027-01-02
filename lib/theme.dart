import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'data.dart';
import 'glass.dart';
import 'skin.dart';

// цвета берутся из выбранной темы
Color get kBg => skin.bg;
Color get kCard => skin.card;
Color get kField => skin.field;
Color get kSheet => skin.sheet;
Color get kKey => skin.key;
Color get kAccent => skin.accent;
Color get kLine => skin.line;
Color get kPrimary => skin.primary;
Color get kOnPrimary => skin.onPrimary;
Color get kOpText => skin.opText;
Color get kGreen => skin.green;
Color get kRed => skin.red;
Color get kAmber => skin.amber;
Color get kBlue => skin.blue;
Color get kMuted => skin.muted;
const kTeal = Color(0xFF3C6E6A);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kAccent, brightness: skin.brightness).copyWith(
    onSurface: skin.text,
    primary: kPrimary,
    onPrimary: kOnPrimary,
    secondaryContainer: kKey,
    surface: kBg,
    surfaceContainerLow: kSheet,
    surfaceContainer: kSheet,
    surfaceContainerHigh: kSheet,
    surfaceContainerHighest: kKey,
    error: kRed,
  );
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(18));
  OutlineInputBorder border(Color c) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: c));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {for (final t in TargetPlatform.values) t: const GlassPageTransitions()},
    ),
    dialogTheme: DialogThemeData(backgroundColor: kSheet, shape: round.copyWith(side: kGlassEdge)),
    popupMenuTheme: PopupMenuThemeData(color: kSheet, shape: round.copyWith(side: kGlassEdge)),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: kSheet),
    appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, surfaceTintColor: Colors.transparent, scrolledUnderElevation: 0),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: kAccent)),
    cardTheme: CardThemeData(color: kCard, elevation: 0, shape: round.copyWith(side: kGlassEdge)),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: const StadiumBorder(), side: kGlassEdge, minimumSize: const Size(64, 48))),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: round,
        minimumSize: const Size(64, 48),
        foregroundColor: skin.text,
        side: BorderSide(color: kLine),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kField,
      border: border(kLine),
      enabledBorder: border(kLine),
      focusedBorder: border(kAccent),
      floatingLabelStyle: TextStyle(color: kAccent),
    ),
    chipTheme: ChipThemeData(shape: round, selectedColor: kKey),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Карточка с необязательным заголовком.
class Panel extends StatelessWidget {
  const Panel({super.key, this.title, required this.children, this.padding = const EdgeInsets.all(16)});
  final String? title;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: LiquidBox(
          child: Padding(
            padding: padding,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) ...[
                Text(title!, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
              ],
              ...children,
            ]),
          ),
        ),
      );
}

/// Крупная цифра с подписью.
class StatCard extends StatelessWidget {
  const StatCard(this.label, this.value, {super.key, this.color, this.note, this.noteColor});
  final String label;
  final String value;
  final Color? color;
  final String? note;
  final Color? noteColor;

  @override
  Widget build(BuildContext context) => Panel(children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: kMuted)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700, color: color ?? skin.text)),
        ),
        if (note != null) Text(note!, style: TextStyle(fontSize: 12, color: noteColor ?? kMuted)),
      ]);
}

/// Равные колонки: [wide] в ряд на широком экране, [narrow] на телефоне.
class Grid extends StatelessWidget {
  const Grid({super.key, required this.children, this.wide = 4, this.narrow = 2, this.breakAt = 640});
  final List<Widget> children;
  final int wide;
  final int narrow;
  final double breakAt;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final n = c.maxWidth >= breakAt ? wide : narrow;
        final w = ((c.maxWidth - 12 * (n - 1)) / n).floorToDouble();
        return Wrap(spacing: 12, runSpacing: 12, children: [for (final ch in children) SizedBox(width: w, child: ch)]);
      });
}

/// Строка «название — значение» на тёмной подложке.
class Line extends StatelessWidget {
  const Line(this.left, this.right, {super.key, this.color, this.sub});
  final String left;
  final String right;
  final Color? color;
  final String? sub;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: glassBox(16),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(left),
              if (sub != null) Text(sub!, style: TextStyle(fontSize: 12, color: kMuted)),
            ]),
          ),
          const SizedBox(width: 8),
          Text(right, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
        ]),
      );
}

/// Ряд кнопок-переключателей (фильтры, периоды).
class Pills extends StatelessWidget {
  const Pills({super.key, required this.labels, required this.selected, required this.onTap});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (var i = 0; i < labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: pill(labels[i], i == selected, () => onTap(i)),
            ),
        ]),
      );
}

Widget pill(String label, bool on, VoidCallback onTap) => OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: on ? kPrimary : Colors.transparent,
        foregroundColor: on ? kOnPrimary : skin.text,
        side: BorderSide(color: on ? kPrimary : kLine),
      ),
      child: Text(label),
    );

/// Столбики по дням.
class Bars extends StatelessWidget {
  const Bars({super.key, required this.values, required this.labels, this.showValues = true, this.highlightLast = true, this.height = 150});
  final List<double> values;
  final List<String> labels;
  final bool showValues;
  final bool highlightLast;
  final double height;

  @override
  Widget build(BuildContext context) {
    final top = values.fold(0.0, (a, b) => b > a ? b : a);
    return SizedBox(
      height: height,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < values.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (showValues) FittedBox(child: Text(fmtQty(values[i].roundToDouble()), style: TextStyle(fontSize: 11, color: kMuted))),
                const SizedBox(height: 3),
                Container(
                  height: top <= 0 ? 3 : (height - 46) * values[i] / top + 3,
                  decoration: BoxDecoration(
                    color: !highlightLast || i == values.length - 1 ? kAccent : skin.barsPale,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(height: 4),
                Text(labels[i], style: TextStyle(fontSize: 11, color: kMuted)),
              ]),
            ),
          ),
      ]),
    );
  }
}

const kWeekdays = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

/// Значок товара по названию и категории.
String productEmoji(String name, String category) {
  final t = '$name $category'.toLowerCase();
  const map = {
    'киви': '🥝', 'арбуз': '🍉', 'лимон': '🍋', 'клубник': '🍓', 'вишн': '🍒', 'виноград': '🍇',
    'манго': '🥭', 'персик': '🍑', 'банан': '🍌', 'яблок': '🍏', 'ананас': '🍍', 'мят': '🌿',
    'ягод': '🫐', 'черник': '🫐', 'малин': '🍓', 'расходник': '🔧', 'железо': '🔧', 'жидк': '💧',
  };
  for (final e in map.entries) {
    if (t.contains(e.key)) return e.value;
  }
  return '📦';
}

Color emojiColor(String emoji) => switch (emoji) {
      '🔧' || '💧' => kTeal,
      '🥝' || '🍏' || '🌿' => const Color(0xFF76946A),
      '🫐' || '🍇' => const Color(0xFF6E79B0),
      '🍉' || '🍓' || '🍒' || '🍑' => const Color(0xFFA87486),
      '🍋' || '🥭' || '🍌' || '🍍' => kAmber,
      _ => kKey,
    };

class ProductIcon extends StatelessWidget {
  const ProductIcon(this.name, this.category, {super.key, this.size = 36});
  final String name;
  final String category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final e = productEmoji(name, category);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: emojiColor(e), borderRadius: BorderRadius.circular(size / 4)),
      child: Text(e, style: TextStyle(fontSize: size / 2)),
    );
  }
}

String csv(List<List<Object?>> rows) {
  String cell(Object? v) {
    var s = v == null ? '' : '$v';
    // Чтобы Excel не принял текст за формулу.
    if (v is String && RegExp(r'^[=+@-]').hasMatch(s)) s = "'$s";
    return '"${s.replaceAll('"', '""')}"';
  }

  return '\uFEFF${rows.map((r) => r.map(cell).join(';')).join('\r\n')}';
}

/// Отдаёт файл: на телефоне через «Поделиться», в браузере скачивает.
Future<bool> saveFile(BuildContext context, String name, String content, String mime) async {
  try {
    final r = await Share.shareXFiles(
      [XFile.fromData(utf8.encode(content), mimeType: mime, name: name)],
      fileNameOverrides: [name],
    );
    return r.status != ShareResultStatus.dismissed;
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Не удалось сохранить файл: $e')));
    }
    return false;
  }
}
