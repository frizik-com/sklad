

import 'package:barcode/barcode.dart';
import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';

import 'data.dart';
import 'scan_page.dart';

/// Камера есть для сканирования только на телефонах. На компьютере работает
/// USB-сканер: он вводит цифры в поле поиска.
bool get canScan =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;

void snack(BuildContext c, String msg) {
  ScaffoldMessenger.of(c)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

Future<String?> scanCode(BuildContext c) {
  return Navigator.of(c).push<String>(MaterialPageRoute<String>(builder: (_) => const ScanPage()));
}

Barcode barcodeFor(String c) {
  if (RegExp(r'^\d{13}$').hasMatch(c) && eanCheck(c.substring(0, 12)) == int.parse(c[12])) {
    return Barcode.ean13();
  }
  if (RegExp(r'^\d{8}$').hasMatch(c)) {
    return Barcode.ean8();
  }
  return Barcode.code128();
}

class BarcodeView extends StatelessWidget {
  const BarcodeView({super.key, required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: BarcodeWidget(
        barcode: barcodeFor(code),
        data: code,
        width: 260,
        height: 90,
        color: Colors.black,
        backgroundColor: Colors.white,
        errorBuilder: (context, error) => Text(code, style: const TextStyle(color: Colors.black)),
      ),
    );
  }
}

Widget stockPill(BuildContext context, Product p) {
  if (p.stock <= 0) {
    return _pill('Нет', Theme.of(context).colorScheme.error);
  }
  if (p.minStock > 0 && p.stock <= p.minStock) {
    return _pill('Мало', Colors.orange.shade800);
  }
  return const SizedBox.shrink();
}

Widget _pill(String text, Color color) {
  return Container(
    margin: const EdgeInsets.only(left: 8),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withOpacity(0.15),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
  );
}

String moveKindName(String kind) {
  switch (kind) {
    case 'in':
      return 'Приход';
    case 'out':
      return 'Расход';
    default:
      return 'Пересчёт';
  }
}
