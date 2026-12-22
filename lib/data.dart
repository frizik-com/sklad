import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

SupabaseClient get sb => Supabase.instance.client;

double _d(dynamic v) {
  if (v is num) return v.toDouble();
  return double.tryParse('$v') ?? 0;
}

double? _dn(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse('$v');
}

String _trimZeros(double v, int digits) {
  var s = v.toStringAsFixed(digits);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
  }
  return s.replaceAll('.', ',');
}

String fmtQty(double v) => _trimZeros(v, 3);

String fmtMoney(double v) => '${_trimZeros(v, 2)} $kCurrency';

double? parseNum(String s) {
  final t = s.trim().replaceAll(' ', '').replaceAll('\u00a0', '').replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

double round3(double v) => (v * 1000).roundToDouble() / 1000;

List<String> parseCodes(String s) {
  final out = <String>[];
  for (final part in s.split(RegExp(r'[\s,;]+'))) {
    final c = part.trim();
    if (c.isNotEmpty && !out.contains(c)) out.add(c);
  }
  return out;
}

String errText(Object e) {
  if (e is PostgrestException) {
    if (e.code == '42501') return 'Нет прав на запись. Войдите заново.';
    return e.message;
  }
  if (e is AuthException) return e.message;
  return e.toString();
}

String two(int n) => n.toString().padLeft(2, '0');
String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String dateStr(DateTime d) => '${two(d.day)}.${two(d.month)}.${d.year}';

String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Сегодня';
  if (diff == 1) return 'Вчера';
  return dateStr(d);
}

int eanCheck(String d12) {
  var sum = 0;
  for (var i = 0; i < 12; i++) {
    sum += int.parse(d12[i]) * (i.isOdd ? 3 : 1);
  }
  return (10 - sum % 10) % 10;
}

class Product {
  Product({
    required this.id,
    required this.name,
    required this.category,
    required this.sku,
    required this.unit,
    required this.price,
    required this.cost,
    required this.minStock,
    required this.note,
    required this.barcodes,
    required this.archived,
    required this.stock,
  });

  final String id;
  final String name;
  final String category;
  final String sku;
  final String unit;
  final double? price;
  final double? cost;
  final double minStock;
  final String note;
  final List<String> barcodes;
  final bool archived;
  final double stock;

  factory Product.fromMap(Map<String, dynamic> m) {
    final raw = m['barcodes'];
    final codes = <String>[];
    if (raw is List) {
      for (final e in raw) {
        codes.add(e.toString());
      }
    }
    return Product(
      id: m['id'].toString(),
      name: (m['name'] ?? '').toString(),
      category: (m['category'] ?? '').toString(),
      sku: (m['sku'] ?? '').toString(),
      unit: (m['unit'] ?? 'шт').toString(),
      price: _dn(m['price']),
      cost: _dn(m['cost']),
      minStock: _d(m['min_stock']),
      note: (m['note'] ?? '').toString(),
      barcodes: codes,
      archived: m['archived'] == true,
      stock: _d(m['stock']),
    );
  }
}

class Move {
  Move({
    required this.id,
    required this.productId,
    required this.productName,
    required this.kind,
    required this.qty,
    required this.delta,
    required this.price,
    required this.note,
    required this.createdBy,
    required this.createdAt,
  });

  final String id;
  final String productId;
  final String productName;
  final String kind;
  final double qty;
  final double delta;
  final double? price;
  final String note;
  final String createdBy;
  final DateTime createdAt;

  factory Move.fromMap(Map<String, dynamic> m) {
    return Move(
      id: m['id'].toString(),
      productId: m['product_id'].toString(),
      productName: (m['product_name'] ?? '').toString(),
      kind: (m['kind'] ?? '').toString(),
      qty: _d(m['qty']),
      delta: _d(m['delta']),
      price: _dn(m['price']),
      note: (m['note'] ?? '').toString(),
      createdBy: (m['created_by'] ?? '').toString(),
      createdAt: DateTime.tryParse((m['created_at'] ?? '').toString())?.toLocal() ?? DateTime.now(),
    );
  }
}

/// Хранит данные склада и обновляется сам, когда меняется база.
class Store extends ChangeNotifier {
  List<Product> products = [];
  List<Move> moves = [];
  bool productsReady = false;
  bool movesReady = false;
  String? error;
  StreamSubscription<dynamic>? _ps;
  StreamSubscription<dynamic>? _ms;

  bool get ready => productsReady && movesReady;

  List<Product> get active => products.where((p) => !p.archived).toList();

  Product? byId(String id) {
    for (final p in products) {
      if (p.id == id) return p;
    }
    return null;
  }

  Product? byCode(String code) {
    final c = code.trim();
    if (c.isEmpty) return null;
    for (final p in products) {
      if (!p.archived && p.barcodes.contains(c)) return p;
    }
    return null;
  }

  void start() {
    stop();
    _ps = sb.from('products').stream(primaryKey: ['id']).order('name').listen((rows) {
      products = rows.map((r) => Product.fromMap(r)).toList();
      productsReady = true;
      error = null;
      notifyListeners();
    }, onError: (Object e) {
      _fail(e);
    });
    _ms = sb
        .from('moves')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(300)
        .listen((rows) {
      moves = rows.map((r) => Move.fromMap(r)).toList();
      movesReady = true;
      error = null;
      notifyListeners();
    }, onError: (Object e) {
      _fail(e);
    });
  }

  DateTime? _retried;

  /// Если ключ входа устарел, обновляет его и подключается заново.
  Future<void> _fail(Object e) async {
    final text = errText(e);
    final expired = text.contains('JWT') || text.contains('expired');
    final now = DateTime.now();
    if (expired && (_retried == null || now.difference(_retried!).inSeconds > 30)) {
      _retried = now;
      try {
        await sb.auth.refreshSession();
        start();
        return;
      } catch (_) {}
    }
    error = text;
    notifyListeners();
  }

  void stop() {
    _ps?.cancel();
    _ms?.cancel();
    _ps = null;
    _ms = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  String get me => sb.auth.currentUser?.email ?? '';

  Future<void> addMove({
    required Product p,
    required String kind,
    required double delta,
    double? price,
    String note = '',
  }) async {
    await sb.from('moves').insert({
      'product_id': p.id,
      'product_name': p.name,
      'kind': kind,
      'qty': delta.abs(),
      'delta': delta,
      'price': price,
      'note': note,
      'created_by': me,
    });
  }

  Future<void> deleteMove(String id) async {
    await sb.from('moves').delete().eq('id', id);
  }

  /// Создаёт или обновляет товар. При создании может сразу записать начальный остаток.
  Future<String> saveProduct({String? id, required Map<String, dynamic> data, double startQty = 0}) async {
    if (id != null) {
      await sb.from('products').update(data).eq('id', id);
      return id;
    }
    final row = await sb.from('products').insert(data).select().single();
    final newId = row['id'].toString();
    if (startQty > 0) {
      await sb.from('moves').insert({
        'product_id': newId,
        'product_name': (data['name'] ?? '').toString(),
        'kind': 'in',
        'qty': startQty,
        'delta': startQty,
        'price': data['cost'],
        'note': 'Начальный остаток',
        'created_by': me,
      });
    }
    return newId;
  }

  Future<void> setArchived(String id, bool value) async {
    await sb.from('products').update({'archived': value}).eq('id', id);
  }

  /// Новый внутренний штрихкод EAN-13 с префиксом 2.
  String genEan() {
    final r = Random();
    for (var n = 0; n < 50; n++) {
      var d = '2';
      while (d.length < 12) {
        d += r.nextInt(10).toString();
      }
      final c = d + eanCheck(d).toString();
      if (byCode(c) == null) return c;
    }
    return '';
  }
}

/// Шаблоны: значок заголовка, значок категории, маркер строки.
const priceStyles = <String, (String, String, String)>{
  'Яркий': ('✨ ', '🔥 ', '▫️ '),
  'Простой': ('', '', '• '),
  'Строгий': ('', '', '— '),
  'Неон': ('💜 ', '⚡ ', '➤ '),
  'Рамки': ('', '┌ ', '├ '),
  'Зимний': ('❄️ ', '🎁 ', '✦ '),
};

/// Текст со списком товара в наличии, который отправляют покупателям.
String buildPriceText(
  Store s, {
  required bool prices,
  required bool qty,
  required bool group,
  required String title,
  required String footer,
  required Set<String> excluded,
  String style = 'Простой',
}) {
  final look = priceStyles[style]!;
  final now = DateTime.now();
  final items = s.active.where((p) => p.stock > 0 && !excluded.contains(p.id)).toList();
  final head = title.trim().isNotEmpty ? title.trim() : (kShopName.isNotEmpty ? kShopName : 'Товар в наличии');
  final title2 = '${look.$1}$head${look.$1.isEmpty ? '' : ' ${look.$1.trim()}'}';
  final stamp = 'Актуально на ${dateStr(now)}, ${hhmm(now)}';
  if (items.isEmpty) return '$head\n$stamp\n\nСейчас ничего нет в наличии.';

  String line(Product p) {
    final bits = <String>[];
    if (prices && p.price != null) bits.add(fmtMoney(p.price!));
    if (qty) bits.add('${fmtQty(p.stock)} ${p.unit}');
    return '${look.$3}${p.name}${bits.isEmpty ? '' : ' — ${bits.join(', ')}'}';
  }

  final lines = <String>[title2, stamp, ''];
  if (group) {
    final groups = <String, List<Product>>{};
    for (final p in items) {
      groups.putIfAbsent(p.category, () => <Product>[]).add(p);
    }
    final keys = groups.keys.toList();
    keys.sort((a, b) {
      if (a.isEmpty) return 1;
      if (b.isEmpty) return -1;
      return a.compareTo(b);
    });
    if (keys.length == 1 && keys.first.isEmpty) {
      lines.addAll(items.map(line));
    } else {
      for (final k in keys) {
        lines.add('${look.$2}${k.isEmpty ? 'Прочее' : k}');
        lines.addAll(groups[k]!.map(line));
        lines.add('');
      }
    }
  } else {
    lines.addAll(items.map(line));
  }
  if (footer.trim().isNotEmpty) {
    lines.add('');
    lines.add(footer.trim());
  }
  return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}
