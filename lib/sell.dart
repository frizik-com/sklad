import 'package:flutter/material.dart';

import 'config.dart';
import 'data.dart';
import 'glass.dart';
import 'theme.dart';

/// Продажа нескольких позиций за один раз.
class SellPage extends StatefulWidget {
  const SellPage({super.key, required this.store});
  final Store store;
  @override
  State<SellPage> createState() => _SellPageState();
}

class _SellPageState extends State<SellPage> {
  final Map<String, int> _cart = {};
  String _q = '';
  String? _cat; // null: список категорий, пусто: товары без категории
  final _qText = TextEditingController();
  final _discountText = TextEditingController();
  final _paidText = TextEditingController();
  bool _busy = false;

  Store get s => widget.store;

  /// Скидка суммой на весь чек.
  double get _discount => parseNum(_discountText.text) ?? 0;
  double? get _paid => parseNum(_paidText.text);

  @override
  void dispose() {
    _discountText.dispose();
    _paidText.dispose();
    _qText.dispose();
    super.dispose();
  }

  /// Сумма каждой позиции в копейках после скидки. Скидка делится
  /// пропорционально стоимости, итог сходится до копейки.
  Map<String, int> _lineSums(List<Product> items) {
    int gross(Product p) => ((p.price ?? 0) * 100).round() * _cart[p.id]!;
    final all = items.fold(0, (sum, p) => sum + gross(p));
    final net = all - (_discount * 100).round().clamp(0, all);
    final res = <String, int>{};
    var seen = 0, given = 0;
    for (final p in items) {
      seen += gross(p);
      final upTo = all == 0 ? 0 : (net * seen / all).round();
      res[p.id] = upTo - given;
      given = upTo;
    }
    return res;
  }

  /// Записи о продаже одной позиции. Если сумма не делится на количество
  /// поровну, часть штук записывается на копейку дороже.
  List<Map<String, Object>> _moves(Product p, int sum) {
    final qty = _cart[p.id]!;
    final unit = sum ~/ qty, extra = sum % qty;
    final full = ((p.price ?? 0) * 100).round();
    return [
      for (final (n, kop) in [(qty - extra, unit), (extra, unit + 1)])
        if (n > 0)
          {
            'product_id': p.id,
            'product_name': p.name,
            'kind': 'out',
            'qty': n,
            'delta': -n,
            'price': kop / 100,
            // скидку храним в комментарии, чтобы показать в «Итоге дня»
            'note': full * n > kop * n ? 'Скидка ${((full - kop) * n / 100).toStringAsFixed(2)} $kCurrency' : '',
            'created_by': s.me,
          },
    ];
  }

  void _change(Product p, int d) => setState(() {
        final n = (_cart[p.id] ?? 0) + d;
        if (n > p.stock) return;
        if (n <= 0) {
          _cart.remove(p.id);
        } else {
          _cart[p.id] = n;
        }
        _paidText.clear();
      });

  Future<void> _sell(List<Product> items) async {
    setState(() => _busy = true);
    final m = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      // одним запросом: запишется либо всё, либо ничего
      final sums = _lineSums(items);
      await sb.from('moves').insert([
        for (final p in items) ..._moves(p, sums[p.id]!),
      ]);
      m.showSnackBar(const SnackBar(content: Text('Продажа записана')));
      nav.pop();
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text(errText(e))));
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Открыть категорию (null возвращает к списку категорий).
  void _openCat(String? cat) => setState(() {
        _cat = cat;
        _q = '';
        _qText.clear();
      });

  String _catName(String c) => c.isEmpty ? 'Без категории' : c;

  Widget _list() {
    final all = s.active;
    final inStock = all.where((p) => p.stock >= 1).toList();
    // все категории склада, даже если товар в них закончился
    final cats = all.map((p) => p.category).where((c) => c.isNotEmpty).toSet().toList()..sort();
    if (inStock.any((p) => p.category.isEmpty)) cats.add('');
    final cat = cats.contains(_cat) ? _cat : null;
    final q = _q.toLowerCase();
    // поиск из списка категорий идёт по всем товарам, внутри категории только по ней
    final showCats = cat == null && q.isEmpty;
    final list = inStock
        .where((p) => cat == null || p.category == cat)
        .where((p) => p.name.toLowerCase().contains(q) || p.barcodes.toString().contains(q))
        .toList();
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _qText,
          onChanged: (v) => setState(() => _q = v.trim()),
          decoration: const InputDecoration(hintText: 'Поиск товара'),
        ),
      ),
      if (cat != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _openCat(null),
              icon: const Icon(Icons.arrow_back),
              label: Text('Все категории · ${_catName(cat)}'),
            ),
          ),
        ),
      Expanded(
        // свой ключ у каждого списка, чтобы категория открывалась с начала
        child: ListView(key: ValueKey('$showCats $cat'), padding: const EdgeInsets.symmetric(horizontal: 12), children: [
          if (showCats)
            for (final c in cats)
              Card(
                child: ListTile(
                  onTap: () => _openCat(c),
                  title: Text(_catName(c)),
                  subtitle: Text('товаров в наличии: ${inStock.where((p) => p.category == c).length}'),
                  trailing: Icon(Icons.chevron_right, color: kAccent),
                ),
              )
          else
            for (final p in list) _item(p),
          if (showCats ? cats.isEmpty : list.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Нет товаров в наличии'))),
        ]),
      ),
    ]);
  }

  Widget _item(Product p) => Card(
        child: ListTile(
          onTap: () => _change(p, 1),
          title: Text(p.name),
          // при поиске показываем, из какой категории товар
          subtitle: Text('${_q.isEmpty ? '' : '${_catName(p.category)} · '}${fmtMoney(p.price ?? 0)} · осталось ${fmtQty(p.stock)}'),
          trailing: _cart[p.id] == null
              ? Icon(Icons.add_circle_outline, color: kAccent)
              : Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(onPressed: () => _change(p, -1), icon: const Icon(Icons.remove_circle_outline)),
                  Text('${_cart[p.id]}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  IconButton(onPressed: () => _change(p, 1), icon: const Icon(Icons.add_circle_outline)),
                ]),
        ),
      );

  /// Поле для ручного ввода и быстрые кнопки рядом.
  Widget _field(TextEditingController c, String label, List<int> quick) => Row(children: [
        Expanded(
          child: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: label, isDense: true),
          ),
        ),
        for (final v in quick)
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(40, 40), padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: () => setState(() => c.text = '$v'),
            child: Text('$v'),
          ),
      ]);

  Widget _check(bool wide) {
    final items = s.active.where((p) => _cart.containsKey(p.id)).toList();
    final sums = _lineSums(items);
    final total = sums.values.fold(0, (a, b) => a + b) / 100;
    final lines = [
      for (final p in items) Line('${p.name} × ${_cart[p.id]}', fmtMoney(sums[p.id]! / 100)),
    ];
    return Glass(
      padding: const EdgeInsets.all(12),
      child: Column(mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (wide) const Text('Чек', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        if (wide) Expanded(child: ListView(children: lines)),
        if (!wide) ConstrainedBox(constraints: const BoxConstraints(maxHeight: 130), child: ListView(shrinkWrap: true, children: lines)),
        const SizedBox(height: 6),
        _field(_discountText, 'Скидка, $kCurrency', const [0, 5, 10]),
        const SizedBox(height: 8),
        _field(_paidText, 'Покупатель дал, $kCurrency', const [20, 50, 100]),
        const SizedBox(height: 6),
        if (_paid case final double paid) Text(paid < total ? 'Не хватает ${fmtMoney(total - paid)}' : 'Сдача: ${fmtMoney(paid - total)}', style: const TextStyle(fontSize: 18)),
        Text('Итого: ${fmtMoney(total)}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        FilledButton(
          onPressed: _busy || items.isEmpty ? null : () => _sell(items),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text('Продать · позиций: ${items.length}'),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _cat == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _openCat(null);
        },
        child: Scaffold(
        appBar: AppBar(title: const Text('🛒 Новая продажа')),
        body: SafeArea(
          child: ListenableBuilder(
            listenable: s,
            builder: (context, _) => LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 760
                  ? Row(children: [Expanded(child: _list()), SizedBox(width: 360, child: _check(true))])
                  : Column(children: [Expanded(child: _list()), Flexible(child: SingleChildScrollView(child: _check(false)))]),
            ),
          ),
        ),
      ),
      );
}
