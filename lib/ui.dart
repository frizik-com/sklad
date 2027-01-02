import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'common.dart';
import 'config.dart';
import 'data.dart';
import 'forms.dart';
import 'picture.dart';
import 'glass.dart';
import 'theme.dart';

class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12, top: 4),
        child: Text(text, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      );
}

void showProduct(BuildContext context, Store store, String id) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductPage(store: store, id: id)));
}

void newProduct(BuildContext context, Store store, [String? code]) {
  if (MediaQuery.sizeOf(context).width >= 900) {
    showDialog<void>(context: context, builder: (_) => ProductFormPage(store: store, preCode: code, dialog: true));
  } else {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductFormPage(store: store, preCode: code)));
  }
}

/// Отмена операции с подтверждением.
Future<void> undoMove(BuildContext context, Store store, Move move) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Отменить операцию?'),
      content: const Text('Остаток товара пересчитается.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Нет')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Отменить операцию')),
      ],
    ),
  );
  if (ok != true) return;
  try {
    await store.deleteMove(move.id);
    if (context.mounted) snack(context, 'Операция отменена, остаток пересчитан');
  } catch (e) {
    if (context.mounted) snack(context, errText(e));
  }
}

String kindTitle(String kind) => kind == 'out' ? 'Продажа' : moveKindName(kind);
Color kindColor(String kind) => kind == 'in' ? kGreen : (kind == 'out' ? kRed : kAccent);
String signed(Move m, String unit) => m.kind == 'adjust' && m.delta == 0
    ? '0 $unit'
    : '${m.delta > 0 ? '+' : '−'}${fmtQty(m.delta.abs())} $unit';

Color stockColor(Product p) =>
    p.stock <= 0 ? kRed : (p.stock <= (p.minStock > 0 ? p.minStock : 1) ? kAmber : kGreen);

// ---------------------------------------------------------------- склад

/// Особая «категория»: всё, что закончилось.
const kGone = '#gone';

class StockTab extends StatefulWidget {
  const StockTab({super.key, required this.store});
  final Store store;

  @override
  State<StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<StockTab> {
  final _q = TextEditingController();
  String _cat = '';
  String? _selected;
  bool _two = false;

  Store get s => widget.store;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _open(String id) {
    if (_two) {
      setState(() => _selected = id);
    } else {
      showProduct(context, s, id);
    }
  }

  void _submit(String v) {
    final p = s.byCode(v);
    if (p != null) {
      _q.clear();
      setState(() {});
      _open(p.id);
    } else if (RegExp(r'^\d{8,}$').hasMatch(v.trim())) {
      snack(context, 'Такого штрихкода пока нет. Запишите его в карточку товара.');
    }
  }

  Future<void> _scan() async {
    final code = await scanCode(context);
    if (code == null || !mounted) return;
    final p = s.byCode(code);
    if (p != null) {
      _open(p.id);
      return;
    }
    final add = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Штрихкод не найден'),
        content: Text(code),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Добавить товар')),
        ],
      ),
    );
    if (add == true && mounted) newProduct(context, s, code);
  }

  Widget _tile(Product p) {
    final on = _two && p.id == _selected;
    final meta = [if (p.category.isNotEmpty) p.category, if (p.price != null) fmtMoney(p.price!)].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LiquidBox(
        radius: 18,
        bezel: 16,
        depth: 20,
        child: Material(
        color: on ? kKey : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: on ? const BorderSide(color: kAccent, width: 1.5) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(p.id),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              ProductIcon(p.name, p.category),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (meta.isNotEmpty) Text(meta, style: const TextStyle(fontSize: 12, color: kMuted)),
                ]),
              ),
              const SizedBox(width: 8),
              Text('${fmtQty(p.stock)} ${p.unit}', style: TextStyle(fontWeight: FontWeight.w700, color: stockColor(p))),
            ]),
          ),
        ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = s.active;
    final cats = all.map((p) => p.category).where((c) => c.isNotEmpty).toSet().toList()..sort();
    if (_cat.isNotEmpty && _cat != kGone && !cats.contains(_cat)) _cat = '';
    final q = _q.text.trim().toLowerCase();
    final list = all.where((p) {
      if (_cat == kGone && p.stock > 0) return false;
      if (_cat.isNotEmpty && _cat != kGone && (p.category != _cat || p.stock <= 0)) return false;
      // в «Все» проданное не показываем, но поиск его находит
      if (q.isEmpty) return _cat == kGone || p.stock > 0;
      return '${p.name} ${p.sku} ${p.category} ${p.barcodes.join(' ')}'.toLowerCase().contains(q);
    }).toList();

    final keys = ['', ...cats, kGone];
    String catName(String k) => k.isEmpty ? 'Все' : (k == kGone ? 'Нет в наличии' : k);
    int count(String k) => all.where((p) => k == kGone ? p.stock <= 0 : p.stock > 0 && (k.isEmpty || p.category == k)).length;
    Widget catList(void Function(String) pick) => ListView(padding: const EdgeInsets.all(8), children: [
          for (final k in keys)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: _cat == k ? kPrimary : kCard,
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => pick(k),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    child: Row(children: [
                      Expanded(child: Text(catName(k), style: TextStyle(color: k == kGone && _cat != k ? kRed : Colors.white))),
                      Text('${count(k)}', style: TextStyle(color: _cat == k ? kOnPrimary : kMuted)),
                    ]),
                  ),
                ),
              ),
            ),
        ]);

    return LayoutBuilder(builder: (context, c) {
      _two = c.maxWidth >= 760;
      final column = c.maxWidth >= 960;
      if (_two && !list.any((p) => p.id == _selected) && (_selected == null || s.byId(_selected!)?.archived != false)) {
        _selected = list.isEmpty ? null : list.first.id;
      }

      final left = Column(children: [
        if (!_two) const Padding(padding: EdgeInsets.fromLTRB(12, 0, 12, 0), child: Align(alignment: Alignment.centerLeft, child: PageTitle('📦 Склад'))),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _q,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: _submit,
                decoration: const InputDecoration(hintText: 'Поиск товара', fillColor: kField),
              ),
            ),
            if (canScan) ...[
              const SizedBox(width: 8),
              IconButton.filledTonal(tooltip: 'Сканировать камерой', icon: const Icon(Icons.qr_code_scanner), onPressed: _scan),
            ],
            if (_two) ...[
              const SizedBox(width: 8),
              FilledButton(onPressed: () => newProduct(context, s), child: const Text('+ Новый')),
            ],
          ]),
        ),
        if (!column)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (ctx) => catList((k) {
                    Navigator.pop(ctx);
                    setState(() => _cat = k);
                  }),
                ),
                child: Text('Категория: ${catName(_cat)} ▾'),
              ),
            ),
          ),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(all.isEmpty ? 'Склад пока пуст. Добавьте первый товар.' : 'Ничего не найдено'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: list.length,
                  itemBuilder: (context, i) => _tile(list[i]),
                ),
        ),
        if (!_two)
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(width: double.infinity, child: FilledButton(onPressed: () => newProduct(context, s), child: const Text('+ Новый товар'))),
          ),
      ]);

      if (!_two) return left;
      final p = _selected == null ? null : s.byId(_selected!);
      return Row(children: [
        if (column) SizedBox(width: 180, child: catList((k) => setState(() => _cat = k))),
        Expanded(child: left),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 12, 12),
            child: LiquidBox(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: p == null || p.archived
                    ? const Center(child: Text('Выберите товар'))
                    : ProductDetail(key: ValueKey(p.id), store: s, product: p),
              ),
            ),
          ),
        ),
      ]);
    });
  }
}

/// Карточка товара на телефоне.
class ProductPage extends StatelessWidget {
  const ProductPage({super.key, required this.store, required this.id});
  final Store store;
  final String id;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.byId(id);
        if (p == null || p.archived) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.of(context).pop();
          });
          return const Scaffold();
        }
        return Scaffold(
          appBar: AppBar(title: Text(p.name)),
          body: ProductDetail(store: store, product: p),
        );
      },
    );
  }
}

/// Фото-плитка, быстрые «−» и «+», поля товара и история.
class ProductDetail extends StatefulWidget {
  const ProductDetail({super.key, required this.store, required this.product});
  final Store store;
  final Product product;

  @override
  State<ProductDetail> createState() => _ProductDetailState();
}

class _ProductDetailState extends State<ProductDetail> {
  bool _busy = false;

  /// Одна кнопка = одна штука: «−» продажа по цене товара, «+» приход.
  Future<void> _quick(int delta) async {
    if (_busy) return;
    final p = widget.product;
    final store = widget.store;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await store.addMove(p: p, kind: delta > 0 ? 'in' : 'out', delta: delta.toDouble(), price: delta > 0 ? p.cost : p.price);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(delta > 0 ? 'Приход +1: ${p.name}' : 'Продажа 1: ${p.name}. Отменить можно в «Операциях».')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errText(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _move(String kind) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => MoveFormPage(store: widget.store, kind: kind, product: widget.product),
    ));
  }

  Widget _round(String label, Color color, VoidCallback? onTap) => FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: kBg,
          shape: const CircleBorder(),
          minimumSize: const Size(52, 52),
          padding: EdgeInsets.zero,
        ),
        child: Text(label, style: const TextStyle(fontSize: 26)),
      );

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final hist = widget.store.moves.where((m) => m.productId == p.id).take(10).toList();
    final e = productEmoji(p.name, p.category);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 96,
          height: 96,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [emojiColor(e), kAmber]),
          ),
          child: Text(e, style: const TextStyle(fontSize: 40)),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            Text([p.category, if (p.price != null) fmtMoney(p.price!)].where((t) => t.isNotEmpty).join(' · '),
                style: const TextStyle(color: kMuted)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(5),
              decoration: glassBox(40),
              child: Row(children: [
                _round('−', kRed, _busy || p.stock < 1 ? null : () => _quick(-1)),
                Expanded(
                  child: Column(children: [
                    Text(fmtQty(p.stock), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                    Text('${p.unit} на складе', style: const TextStyle(fontSize: 11, color: kMuted)),
                  ]),
                ),
                _round('+', kGreen, _busy ? null : () => _quick(1)),
              ]),
            ),
          ]),
        ),
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        OutlinedButton(onPressed: () => _move('in'), child: const Text('Приход партии')),
        OutlinedButton(onPressed: () => _move('out'), child: const Text('Продажа партии')),
        OutlinedButton(onPressed: () => _move('adjust'), child: const Text('Пересчёт')),
      ]),
      const SizedBox(height: 16),
      ProductForm(store: widget.store, product: p),
      for (final c in p.barcodes) ...[const SizedBox(height: 8), BarcodeView(code: c)],
      const SizedBox(height: 16),
      const Text('История товара', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      if (hist.isEmpty) const Text('Операций пока нет.', style: TextStyle(color: kMuted)),
      for (final m in hist)
        Line('${kindTitle(m.kind)} · ${dayLabel(m.createdAt).toLowerCase()}, ${hhmm(m.createdAt)}', signed(m, p.unit), color: kindColor(m.kind)),
    ]);
  }
}

// ---------------------------------------------------------------- операции

class MovesTab extends StatefulWidget {
  const MovesTab({super.key, required this.store});
  final Store store;

  @override
  State<MovesTab> createState() => _MovesTabState();
}

class _MovesTabState extends State<MovesTab> {
  static const kinds = ['all', 'in', 'out', 'adjust'];
  final _q = TextEditingController();
  int _kind = 0;
  DateTimeRange? _range;
  String _who = '';
  String? _selected;
  int _limit = 100;

  Store get s => widget.store;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  String _name(Move m) => s.byId(m.productId)?.name ?? (m.productName.isEmpty ? 'Удалённый товар' : m.productName);
  String _unit(Move m) => s.byId(m.productId)?.unit ?? 'шт';
  String _short(String email) => email.split('@').first;

  List<Move> _filtered() {
    final q = _q.text.trim().toLowerCase();
    final byCode = s.byCode(_q.text)?.id;
    return s.moves.where((m) {
      if (_kind != 0 && m.kind != kinds[_kind]) return false;
      if (_who.isNotEmpty && m.createdBy != _who) return false;
      final r = _range;
      if (r != null) {
        final d = DateUtils.dateOnly(m.createdAt);
        if (d.isBefore(r.start) || d.isAfter(r.end)) return false;
      }
      return q.isEmpty || m.productId == byCode || _name(m).toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _pickDate() async {
    final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDateRange: _range);
    if (mounted) setState(() => _range = r);
  }

  Future<void> _export(List<Move> list) async {
    await saveFile(
      context,
      'operations.csv',
      csv([
        ['Дата', 'Время', 'Тип', 'Товар', 'Изменение', 'Цена', 'Сумма', 'Сотрудник', 'Комментарий'],
        for (final m in list)
          [
            dateStr(m.createdAt), hhmm(m.createdAt), kindTitle(m.kind), _name(m), fmtQty(m.delta),
            m.price == null ? '' : fmtQty(m.price!), m.price == null || m.kind == 'adjust' ? '' : fmtQty(m.sum),
            _short(m.createdBy), m.note,
          ],
      ]),
      'text/csv',
    );
  }

  Widget _tile(Move m, bool two) {
    final on = two && m.id == _selected;
    final color = kindColor(m.kind);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LiquidBox(
        radius: 16,
        bezel: 16,
        depth: 20,
        child: Material(
        color: on ? kKey : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: on ? const BorderSide(color: kAccent, width: 1.5) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: two ? () => setState(() => _selected = m.id) : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: color,
                foregroundColor: kBg,
                child: Text(m.kind == 'in' ? '↓' : (m.kind == 'out' ? '↑' : '↻'), style: const TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_name(m)),
                  Text('${kindTitle(m.kind)} · ${hhmm(m.createdAt)}', style: const TextStyle(fontSize: 12, color: kMuted)),
                ]),
              ),
              Text(signed(m, _unit(m)), style: TextStyle(fontWeight: FontWeight.w700, color: color)),
              if (!two) ...[
                const SizedBox(width: 6),
                IconButton.filledTonal(tooltip: 'Отменить операцию', icon: const Icon(Icons.undo, size: 18), onPressed: () => undoMove(context, s, m)),
              ],
            ]),
          ),
        ),
        ),
      ),
    );
  }

  Widget _details(Move m) {
    final p = s.byId(m.productId);
    // Остаток после операции = текущий минус всё, что случилось позже.
    String? change;
    if (p != null) {
      var after = p.stock;
      for (final x in s.moves) {
        if (x.id == m.id) break;
        if (x.productId == p.id) after -= x.delta;
      }
      change = '${fmtQty(round3(after - m.delta))} → ${fmtQty(round3(after))} ${p.unit}';
    }
    Widget kv(String k, String v) => Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0xFF2E2A3A)))),
          child: Row(children: [
            Text(k, style: const TextStyle(color: kMuted)),
            const SizedBox(width: 8),
            Expanded(child: Text(v, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w700))),
          ]),
        );
    return Panel(children: [
      Text(_name(m), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      kv('Тип', kindTitle(m.kind)),
      kv('Количество', '${fmtQty(m.qty)} ${_unit(m)}'),
      if (m.price != null && m.kind != 'adjust') kv('Сумма', fmtMoney(m.sum)),
      if (change != null) kv('Остаток', change),
      kv('Сотрудник', _short(m.createdBy)),
      if (m.note.isNotEmpty) kv('Комментарий', m.note),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: () => undoMove(context, s, m),
          style: OutlinedButton.styleFrom(foregroundColor: kRed),
          child: const Text('↶ Отменить операцию'),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered();
    final people = s.moves.map((m) => m.createdBy).where((e) => e.isNotEmpty).toSet().toList()..sort();
    final income = list.where((m) => m.kind == 'in').fold(0.0, (a, m) => a + m.qty);
    final outcome = list.where((m) => m.kind == 'out').fold(0.0, (a, m) => a + m.qty);
    final now = DateTime.now();
    final days = [for (var i = 5; i >= 0; i--) DateTime(now.year, now.month, now.day - i)];
    final chart = Panel(title: 'Операции по дням', children: [
      Bars(
        values: [for (final d in days) s.moves.where((m) => DateUtils.isSameDay(m.createdAt, d)).length.toDouble()],
        labels: [for (final d in days) kWeekdays[d.weekday - 1]],
        highlightLast: false,
        height: 120,
      ),
    ]);
    final r = _range;

    return LayoutBuilder(builder: (context, c) {
      final two = c.maxWidth >= 760;
      final rows = <Widget>[];
      var last = '';
      for (final m in list.take(_limit)) {
        final label = dayLabel(m.createdAt);
        if (label != last) {
          last = label;
          rows.add(Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(label.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w700)),
          ));
        }
        rows.add(_tile(m, two));
      }
      if (list.isEmpty) rows.add(const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Операций нет'))));
      if (list.length > _limit) {
        rows.add(TextButton(onPressed: () => setState(() => _limit += 100), child: const Text('Показать ещё')));
      }

      final selected = list.where((m) => m.id == _selected).firstOrNull ?? list.firstOrNull;
      if (two) _selected = selected?.id;

      final search = TextField(
        controller: _q,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(hintText: 'Поиск по товару', fillColor: kField),
      );
      final filters = <Widget>[
        OutlinedButton(
          onPressed: _pickDate,
          child: Text(r == null ? 'Дата: все ▾' : '${dayMonth(r.start)} – ${dayMonth(r.end)} ▾'),
        ),
        if (r != null) IconButton(tooltip: 'Все даты', onPressed: () => setState(() => _range = null), icon: const Icon(Icons.close)),
        PopupMenuButton<String>(
          onSelected: (v) => setState(() => _who = v),
          itemBuilder: (_) => [
            const PopupMenuItem(value: '', child: Text('Все сотрудники')),
            for (final e in people) PopupMenuItem(value: e, child: Text(_short(e))),
          ],
          child: Padding(padding: const EdgeInsets.all(12), child: Text('Сотрудник: ${_who.isEmpty ? 'все' : _short(_who)} ▾')),
        ),
        OutlinedButton(onPressed: () => _export(list), child: const Text('⭳ Экспорт')),
      ];

      final main = [
        Align(alignment: Alignment.centerLeft, child: Pills(labels: const ['Все', 'Приход', 'Расход', 'Пересчёт'], selected: _kind, onTap: (i) => setState(() => _kind = i))),
        const SizedBox(height: 10),
        ...rows,
      ];

      return ListView(padding: const EdgeInsets.all(12), children: [
        if (!two) const PageTitle('🔁 Операции'),
        if (two)
          Row(children: [Expanded(child: search), const SizedBox(width: 8), ...filters])
        else ...[
          search,
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: filters),
        ],
        const SizedBox(height: 12),
        if (two) ...[
          Grid(children: [
            StatCard('Приход', '+${fmtQty(income)} шт', color: kGreen),
            StatCard('Расход', '−${fmtQty(outcome)} шт', color: kRed),
            StatCard('Сумма продаж', fmtMoney(s.revenue(list)), color: kAccent),
            StatCard('Операций', '${list.length}'),
          ]),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(flex: 2, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: main)),
            const SizedBox(width: 12),
            Expanded(child: Column(children: [if (selected != null) ...[_details(selected), const SizedBox(height: 12)], chart])),
          ]),
        ] else
          ...main,
      ]);
    });
  }
}

String dayMonth(DateTime d) => '${two(d.day)}.${two(d.month)}';

// ---------------------------------------------------------------- продажи

class SalesTab extends StatefulWidget {
  const SalesTab({super.key, required this.store});
  final Store store;

  @override
  State<SalesTab> createState() => _SalesTabState();
}

class _SalesTabState extends State<SalesTab> {
  int _period = 1; // 0 сегодня, 1 — 7 дней, 2 — 30 дней, 3 — всё

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final now = DateTime.now();
    final days = const [1, 7, 30, 0][_period];
    DateTime back(int n) => DateTime(now.year, now.month, now.day - n);
    final from = days == 0 ? null : back(days - 1);
    final prevFrom = days == 0 ? null : back(days * 2 - 1);

    final all = s.moves.where((m) => m.kind == 'out').toList();
    final sales = all.where((m) => from == null || !m.createdAt.isBefore(from)).toList();
    final prev = from == null ? <Move>[] : all.where((m) => !m.createdAt.isBefore(prevFrom!) && m.createdAt.isBefore(from)).toList();

    final revenue = s.revenue(sales), profit = s.grossProfit(sales);
    final avg = sales.isEmpty ? 0.0 : revenue / sales.length;
    final prevAvg = prev.isEmpty ? 0.0 : s.revenue(prev) / prev.length;
    StatCard stat(String label, double v, double before, Color color) {
      final d = before > 0 ? (v - before) / before * 100 : null;
      return StatCard(label, fmtMoney(v),
          color: color,
          note: d == null ? ' ' : '${d >= 0 ? '▲' : '▼'} ${d.abs().round()}% к прошлому периоду',
          noteColor: d != null && d < 0 ? kRed : kGreen);
    }

    final byCat = <String, double>{};
    final byProduct = <String, (String, double, double)>{};
    for (final m in sales) {
      final p = s.byId(m.productId);
      final cat = (p?.category ?? '').isEmpty ? 'Прочее' : p!.category;
      byCat[cat] = (byCat[cat] ?? 0) + m.sum;
      final old = byProduct[m.productId] ?? (p?.name ?? m.productName, 0.0, 0.0);
      byProduct[m.productId] = (old.$1, old.$2 + m.qty, old.$3 + m.sum);
    }
    final cats = byCat.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = byProduct.values.toList()..sort((a, b) => b.$2.compareTo(a.$2));
    const colors = [kAccent, kAmber, kTeal, kRed, kBlue, kGreen];
    const empty = Text('За этот период продаж нет', style: TextStyle(color: kMuted));

    final donut = Panel(title: 'Продажи по категориям', children: [
      if (cats.isEmpty)
        empty
      else
        Wrap(spacing: 20, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 120,
            height: 120,
            child: CustomPaint(painter: _Donut([for (var i = 0; i < cats.length; i++) (cats[i].value, colors[i % colors.length])])),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < cats.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '● ', style: TextStyle(color: colors[i % colors.length])),
                  TextSpan(text: '${cats[i].key} — ${(cats[i].value / revenue * 100).round()}%'),
                ])),
              ),
          ]),
        ]),
    ]);
    // отдельное сравнение расходников XROS, в штуках
    double sold(String key) => sales.fold(0.0, (a, m) => _isXros(s.byId(m.productId)?.name ?? m.productName, key) ? a + m.qty : a);
    final x4 = sold('0.4'), x6 = sold('0.6');
    final xros = Panel(title: 'XROS 0.4 и 0.6', children: [
      if (x4 + x6 == 0)
        empty
      else
        Wrap(spacing: 20, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 120, height: 120, child: CustomPaint(painter: _Donut([(x4, kAccent), (x6, kAmber)]))),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('● XROS 0.4 — ${fmtQty(x4)} шт', style: const TextStyle(color: kAccent)),
            const SizedBox(height: 6),
            Text('● XROS 0.6 — ${fmtQty(x6)} шт', style: const TextStyle(color: kAmber)),
          ]),
        ]),
    ]);
    final topPanel = Panel(title: 'Топ товаров', children: [
      if (top.isEmpty) empty,
      for (var i = 0; i < top.length && i < 5; i++) Line('${i + 1}. ${top[i].$1}', '${fmtQty(top[i].$2)} шт · ${fmtMoney(top[i].$3)}'),
    ]);

    return ListView(padding: const EdgeInsets.all(12), children: [
      const PageTitle('💰 Продажи'),
      Pills(labels: const ['Сегодня', '7 дней', '30 дней', 'Всё'], selected: _period, onTap: (i) => setState(() => _period = i)),
      const SizedBox(height: 12),
      Grid(wide: 4, children: [
        stat('Выручка', revenue, s.revenue(prev), Colors.white),
        stat('Чистая прибыль', profit, s.grossProfit(prev), kGreen),
        stat('Средний чек', avg, prevAvg, Colors.white),
        StatCard('Продано штук', fmtQty(sales.fold(0.0, (a, m) => a + m.qty)), color: Colors.white, note: ' ', noteColor: kGreen),
      ]),
      const SizedBox(height: 12),
      // две диаграммы всегда рядом, даже на телефоне
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: donut),
        const SizedBox(width: 10),
        Expanded(child: xros),
      ]),
      const SizedBox(height: 12),
      const SalesPicture(),
      const SizedBox(height: 12),
      topPanel,
      const SizedBox(height: 12),
      Panel(title: 'Последние продажи', children: [
        if (sales.isEmpty) empty,
        for (final m in sales.take(10))
          Line(m.productName, '+${fmtMoney(m.sum)}', color: kGreen, sub: '${dateStr(m.createdAt)}, ${hhmm(m.createdAt)}'),
      ]),
    ]);
  }
}

bool _isXros(String name, String ohm) => name.toUpperCase().contains('XROS') && name.replaceAll(',', '.').contains(ohm);

class _Donut extends CustomPainter {
  _Donut(this.parts);
  final List<(double, Color)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold(0.0, (a, p) => a + p.$1);
    if (total <= 0) return;
    final rect = (Offset.zero & size).deflate(16);
    var start = -1.5707963;
    for (final p in parts) {
      final sweep = p.$1 / total * 6.2831853;
      canvas.drawArc(rect, start, sweep, false, Paint()
        ..color = p.$2
        ..style = PaintingStyle.stroke
        ..strokeWidth = 32);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut old) => true;
}

// ---------------------------------------------------------------- прайс

class PriceTab extends StatefulWidget {
  const PriceTab({super.key, required this.store});
  final Store store;

  @override
  State<PriceTab> createState() => _PriceTabState();
}

class _PriceTabState extends State<PriceTab> {
  bool _prices = true;
  bool _qty = false;
  bool _group = true;
  String _style = 'Яркий';
  final _title = TextEditingController();
  final _footer = TextEditingController();
  final Set<String> _excluded = <String>{};

  static const marks = {'Яркий': '✨', 'Простой': '▪️', 'Строгий': '—', 'Неон': '💜', 'Рамки': '▤', 'Зимний': '❄️', 'Пошлый': '💋', 'Макс Корж': '🎤', 'Сломанный': '💔', 'Заигрывающий': '😏'};

  @override
  void dispose() {
    _title.dispose();
    _footer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final inStock = s.active.where((p) => p.stock > 0).toList();
    final text = buildPriceText(s,
        prices: _prices, qty: _qty, group: _group, title: _title.text, footer: _footer.text, excluded: _excluded, style: _style);
    final n = inStock.where((p) => !_excluded.contains(p.id)).length;

    Widget toggle(String label, bool v, ValueChanged<bool> f) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: kCard,
            borderRadius: BorderRadius.circular(12),
            child: SwitchListTile(title: Text(label), value: v, onChanged: (x) => setState(() => f(x))),
          ),
        );

    final settings = <Widget>[
      TextField(controller: _title, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Заголовок', fillColor: kField)),
      const SizedBox(height: 8),
      toggle('Показывать цены', _prices, (v) => _prices = v),
      toggle('Показывать количество', _qty, (v) => _qty = v),
      toggle('По категориям', _group, (v) => _group = v),
      TextField(controller: _footer, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'Приписка внизу', fillColor: kField)),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Товары в списке: $n из ${inStock.length}'),
        children: [
          Row(children: [
            TextButton(onPressed: () => setState(_excluded.clear), child: const Text('Выбрать все')),
            TextButton(onPressed: () => setState(() => _excluded.addAll(inStock.map((p) => p.id))), child: const Text('Снять все')),
          ]),
          for (final p in inStock)
            CheckboxListTile(
              dense: true,
              title: Text(p.name),
              value: !_excluded.contains(p.id),
              onChanged: (v) => setState(() => v == true ? _excluded.remove(p.id) : _excluded.add(p.id)),
            ),
        ],
      ),
      const Text('Шаблон', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Grid(wide: 3, narrow: 3, children: [
        for (final k in priceStyles) pill('${marks[k]} $k', _style == k, () => setState(() => _style = k)),
      ]),
    ];

    final preview = <Widget>[
      Panel(children: [ConstrainedBox(constraints: const BoxConstraints(minHeight: 200), child: SelectableText(text, style: const TextStyle(height: 1.6)))]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: FilledButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) snack(context, 'Скопировано. Теперь вставьте в чат.');
            },
            child: const Text('Скопировать прайс'),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(tooltip: 'Отправить', onPressed: () => Share.share(text), icon: const Icon(Icons.share)),
      ]),
    ];

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 680) {
        return ListView(padding: const EdgeInsets.all(12), children: [
          const PageTitle('📣 $kShopName · прайс'),
          ...settings,
          const SizedBox(height: 12),
          ...preview,
        ]);
      }
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: c.maxWidth * 0.4, child: ListView(padding: const EdgeInsets.all(12), children: settings)),
        Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(0, 12, 12, 12), children: preview)),
      ]);
    });
  }
}
