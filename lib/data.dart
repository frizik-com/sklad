import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'theme.dart';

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
    if (e.code == '42501') return 'Нет доступа к таблице в базе.';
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

  double get sum => qty * (price ?? 0);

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

class CashEntry {
  CashEntry(this.kind, this.amount, this.note, this.createdAt);
  final String kind; // in, out, expense
  final double amount;
  final String note;
  final DateTime createdAt;

  factory CashEntry.fromMap(Map<String, dynamic> m) => CashEntry(
        '${m['kind']}',
        _d(m['amount']),
        (m['note'] ?? '').toString(),
        DateTime.tryParse('${m['created_at']}')?.toLocal() ?? DateTime.now(),
      );
}

/// Хранит данные склада и обновляется сам, когда меняется база.
class Store extends ChangeNotifier {
  List<Product> products = [];
  List<Move> moves = [];
  final Map<String, Move> _all = {};
  bool _historyLoaded = false;
  List<CashEntry> cash = [];
  String? cashError;
  bool productsReady = false;
  bool movesReady = false;
  String? error;
  StreamSubscription<dynamic>? _ps;
  StreamSubscription<dynamic>? _ms;

  bool get ready => productsReady && movesReady;

  List<Product> get active => products.where((p) => !p.archived).toList();

  // указатель «id → товар», строится заново только когда список товаров сменился
  List<Product>? _indexed;
  Map<String, Product> _index = const {};

  Product? byId(String id) {
    if (!identical(_indexed, products)) {
      _indexed = products;
      _index = {for (final p in products) p.id: p};
    }
    return _index[id];
  }

  Product? byCode(String code) {
    final c = code.trim();
    if (c.isEmpty) return null;
    for (final p in products) {
      if (!p.archived && p.barcodes.contains(c)) return p;
    }
    return null;
  }

  /// Перечитывает всё заново (после отката из журнала).
  void reload() {
    _all.clear();
    _historyLoaded = false;
    start();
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
      _merge(rows.map((r) => Move.fromMap(r)).toList());
      if (rows.length >= 300 && !_historyLoaded) _loadHistory();
      movesReady = true;
      error = null;
      notifyListeners();
    }, onError: (Object e) {
      _fail(e);
    });
    loadCash();
  }

  /// Свежие 300 операций приходят потоком, остальная история догружается один раз.
  void _merge(List<Move> head) {
    if (head.length < 300) {
      _all.clear();
    } else {
      final ids = head.map((m) => m.id).toSet();
      final oldest = head.last.createdAt;
      _all.removeWhere((id, m) => m.createdAt.isAfter(oldest) && !ids.contains(id));
    }
    for (final m in head) {
      _all[m.id] = m;
    }
    _sort();
  }

  void _sort() {
    moves = _all.values.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  // Supabase отдаёт не больше 1000 строк за раз, поэтому читаем частями.
  Future<List<Map<String, dynamic>>> _readAll(String table) async {
    final out = <Map<String, dynamic>>[];
    while (true) {
      final part = await sb.from(table).select().order('created_at', ascending: false).order('id').range(out.length, out.length + 999);
      out.addAll(part);
      if (part.length < 1000) return out;
    }
  }

  Future<void> _loadHistory() async {
    _historyLoaded = true;
    try {
      for (final r in await _readAll('moves')) {
        final m = Move.fromMap(r);
        _all.putIfAbsent(m.id, () => m);
      }
      _sort();
      notifyListeners();
    } catch (e) {
      _historyLoaded = false;
      error = errText(e);
      notifyListeners();
    }
  }

  Future<void> loadCash() async {
    try {
      cash = (await _readAll('cash')).map((r) => CashEntry.fromMap(r)).toList();
      cashError = null;
    } catch (e) {
      cashError = errText(e);
    }
    notifyListeners();
  }

  Future<void> addCash(String kind, double amount, String note) async {
    await sb.from('cash').insert({'kind': kind, 'amount': kind == 'in' ? amount : -amount, 'note': note, 'created_by': me});
    await loadCash();
  }

  /// Выручка по списку операций (только расход).
  double revenue(Iterable<Move> list) => list.fold(0.0, (s, m) => m.kind == 'out' ? s + m.sum : s);

  /// Прибыль по закупочной цене; товары без закупки не считаются.
  double grossProfit(Iterable<Move> list) {
    var p = 0.0;
    for (final m in list) {
      final cost = byId(m.productId)?.cost;
      if (m.kind == 'out' && cost != null) p += m.sum - m.qty * cost;
    }
    return p;
  }

  /// Наличные в кассе: все продажи плюс внесения, минус снятия и расходы.
  double cashTotal({DateTime? before}) {
    bool ok(DateTime d) => before == null || d.isBefore(before);
    return revenue(moves.where((m) => ok(m.createdAt))) + cash.where((c) => ok(c.createdAt)).fold(0.0, (s, c) => s + c.amount);
  }

  DateTime? get lastBackup => DateTime.tryParse('${sb.auth.currentUser?.userMetadata?['last_backup']}')?.toLocal();

  Future<void> markBackup() async {
    await sb.auth.updateUser(UserAttributes(data: {'last_backup': DateTime.now().toUtc().toIso8601String()}));
    notifyListeners();
  }

  String backupJson() => jsonEncode({
        'created': DateTime.now().toUtc().toIso8601String(),
        'products': [
          for (final p in products)
            {
              'id': p.id, 'name': p.name, 'category': p.category, 'sku': p.sku, 'unit': p.unit,
              'price': p.price, 'cost': p.cost, 'min_stock': p.minStock, 'note': p.note,
              'barcodes': p.barcodes, 'archived': p.archived, 'stock': p.stock,
            }
        ],
        'moves': [
          for (final m in moves)
            {
              'id': m.id, 'product_id': m.productId, 'product_name': m.productName, 'kind': m.kind,
              'qty': m.qty, 'delta': m.delta, 'price': m.price, 'note': m.note,
              'created_by': m.createdBy, 'created_at': m.createdAt.toUtc().toIso8601String(),
            }
        ],
        'cash': [
          for (final c in cash)
            {'kind': c.kind, 'amount': c.amount, 'note': c.note, 'created_at': c.createdAt.toUtc().toIso8601String()}
        ],
      });

  DateTime? _retried;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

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
    _disposed = true;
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
    _all.remove(id);
    _sort();
    notifyListeners();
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

/// Шаблоны прайса.
const priceStyles = <String>['Яркий', 'Простой', 'Строгий', 'Неон', 'Рамки', 'Зимний', 'Пошлый', 'Макс Корж', 'Сломанный', 'Заигрывающий'];

/// Зачёркивает буквы специальными знаками — работает и в мессенджерах.
String broken(String t) => t.runes.map((r) => r == 32 ? ' ' : '${String.fromCharCode(r)}\u0336').join();

/// Текст со списком товара в наличии, который отправляют покупателям.
String buildPriceText(
  Store s, {
  required bool prices,
  required bool qty,
  required bool group,
  required String title,
  required String footer,
  required Set<String> excluded,
  required String style,
}) {
  final items = s.active.where((p) => p.stock > 0 && !excluded.contains(p.id)).toList();
  final head = title.trim().isNotEmpty ? title.trim() : (kShopName.isNotEmpty ? kShopName : 'Товар в наличии');
  final date = dateStr(DateTime.now());
  final lines = <String>[
    ...switch (style) {
      'Яркий' => ['✨ $head ✨', 'Актуально на $date'],
      'Неон' => ['💜 ${head.toUpperCase()} 💜', '⚡ в наличии ⚡'],
      'Зимний' => ['❄️ $head ❄️', '🎄 Новогодний прайс 🎄'],
      'Рамки' => [head],
      'Пошлый' => ['🔥💋 $head 💋🔥', 'Горячее в наличии 😈'],
      'Макс Корж' => ['🎤 ${head.toUpperCase()} 🏙️', 'свои на районе · $date'],
      'Сломанный' => [broken(head.toUpperCase()), '▓▒░ $date ░▒▓'],
      'Заигрывающий' => ['😏 $head 😏', 'Ну что, угостить себя? 💘'],
      _ => [head, 'Актуально на $date'],
    },
    '',
  ];
  if (items.isEmpty) return '${lines.join('\n')}Сейчас ничего нет в наличии.';

  void block(String? name, List<Product> list) {
    if (name != null) {
      final upper = name.toUpperCase();
      lines.add(switch (style) {
        'Яркий' => '${productEmoji('', name)} $upper',
        'Неон' => '🔥 $upper 🔥',
        'Зимний' => '🎁 $upper',
        'Рамки' => '┌ $upper',
        'Пошлый' => '🍑 $upper',
        'Макс Корж' => '▌$upper',
        'Сломанный' => broken(upper),
        'Заигрывающий' => '💘 $upper',
        _ => upper,
      });
    }
    for (var i = 0; i < list.length; i++) {
      final p = list[i];
      final mark = switch (style) {
        'Яркий' => '▪️ ',
        'Простой' => '• ',
        'Неон' => '➤ ',
        'Рамки' => i == list.length - 1 ? '└ ' : '├ ',
        'Зимний' => '✦ ',
        'Пошлый' => '💋 ',
        'Макс Корж' => '→ ',
        'Сломанный' => '▚ ',
        'Заигрывающий' => '😉 ',
        _ => '— ',
      };
      final bits = <String>[
        if (prices && p.price != null) fmtMoney(p.price!),
        if (qty) '${fmtQty(p.stock)} ${p.unit}',
      ].join(', ');
      lines.add('$mark${p.name}${bits.isEmpty ? '' : '${style == 'Неон' ? ' ··· ' : ' — '}$bits'}');
    }
    lines.add('');
  }

  if (group && items.any((p) => p.category.isNotEmpty)) {
    final groups = <String, List<Product>>{};
    for (final p in items) {
      groups.putIfAbsent(p.category.isEmpty ? 'Прочее' : p.category, () => <Product>[]).add(p);
    }
    for (final k in groups.keys.toList()..sort()) {
      block(k, groups[k]!);
    }
  } else {
    block(null, items);
  }
  final tail = footer.trim().isNotEmpty
      ? footer.trim()
      : switch (style) { 'Неон' => '📩 Пишите в ЛС', 'Зимний' => '⛄ С наступающим!', 'Пошлый' => '😈 Пиши, не стесняйся', 'Макс Корж' => '✌️ Залетай', 'Сломанный' => '✖ пиши в лс ✖', 'Заигрывающий' => '💌 Напиши мне первым', _ => '' };
  lines.add(tail);
  return lines.join('\n').trim();
}
