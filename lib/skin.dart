import 'package:flutter/material.dart';

/// Оформление: фон, цвета надписей и вид стекла.
class Skin {
  const Skin({
    required this.wallpaper,
    required this.brightness,
    required this.bg,
    required this.card,
    required this.field,
    required this.sheet,
    required this.key,
    required this.accent,
    required this.line,
    required this.edge,
    required this.primary,
    required this.onPrimary,
    required this.text,
    required this.opText,
    required this.green,
    required this.red,
    required this.amber,
    required this.blue,
    required this.muted,
    required this.barsPale,
    required this.glassTint,
    required this.dropTint,
    required this.dropBright,
    required this.boxFill,
    required this.shadow,
  });

  /// Имя картинки без расширения; размытая копия лежит рядом с «_soft».
  final String wallpaper;
  final Brightness brightness;
  final Color bg, card, field, sheet, key, accent, line, edge, primary, onPrimary, text, opText;
  final Color green, red, amber, blue, muted, barsPale;
  final Color glassTint, dropTint, boxFill, shadow;
  final double dropBright;
}

const Skin skin = Skin(
  wallpaper: 'assets/bg_dark',
  brightness: Brightness.dark,
  bg: Color(0xFF0C0C0F),
  card: Color(0x14FFFFFF),
  field: Color(0x18FFFFFF),
  sheet: Color(0xF21E1C23),
  key: Color(0x38E58AC4),
  accent: Color(0xFFE3B4D2),
  line: Color(0x29FFFFFF),
  edge: Color(0x29FFFFFF),
  primary: Color(0xB39C4A7E),
  onPrimary: Color(0xFFF4EEF2),
  text: Color(0xFFECEAF0),
  opText: Color(0xFFF0C4DF),
  green: Color(0xFFA9CCA0),
  red: Color(0xFFE09AA8),
  amber: Color(0xFFC9A66E),
  blue: Color(0xFF9FBCD9),
  muted: Color(0xFFAEAAB6),
  barsPale: Color(0xFF6A4A60),
  glassTint: Color(0x5926252B),
  dropTint: Color(0x59A85A8C),
  dropBright: 1.25,
  boxFill: Color(0x33101014),
  shadow: Color(0x59000000),
);
