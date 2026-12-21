import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'common.dart';
import 'config.dart';
import 'data.dart';
import 'forms.dart';

void showProduct(BuildContext context, Store store, String id) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ProductSheet(store: store, id: id),
  );
}

// ---------------------------------------------------------------- главный экран

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final Store store = Store();
  int tab = 0;

  @override
  void initState() {
    super.initState();
    store.start();
  }

  @override
  void dispose() {
    store.dispose();
    super.dispose();
  }

  void _openMove(String kind) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoveFormPage(store: store, kind: kind)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final showBar = (tab == 0 || tab == 1) && store.ready && store.active.isNotEmpty;
        return Scaffold(
          appBar: AppBar(
            title: Text(kShopName.isEmpty ? 'Учёт склада' : kShopName),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'import') {
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ImportPage(store: store)));
                  } else if (v == 'archived') {
                    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ArchivedPage(store: store)));
                  } else if (v == 'logout') {
                    sb.auth.signOut();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'import', child: Text('Вставить список товаров')),
                  const PopupMenuItem(value: 'archived', child: Text('Убранные товары')),
                  PopupMenuItem(value: 'logout', child: Text('Выйти (${store.me})')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              if (store.error != null)
                Container(
                  width: double.infinity,
                  color: Theme.of(context).colorScheme.errorContainer,
                  padding: const EdgeInsets.all(8),
                  child: Text('Нет связи с базой: ${store.error}'),
                ),
              Expanded(
                child: IndexedStack(
                  index: tab,
                  children: [
                    StockTab(store: store),
                    MovesTab(store: store),
                    SalesTab(store: store),
                    PriceTab(store: store),
                  ],
                ),
              ),
              if (showBar)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: () => _openMove('in'),
                            child: const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('Приход')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => _openMove('out'),
                            child: const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('Расход')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Склад'),
              NavigationDestination(icon: Icon(Icons.swap_vert), label: 'Операции'),
              NavigationDestination(icon: Icon(Icons.bar_chart_rounded), label: 'Продажи'),
              NavigationDestination(icon: Icon(Icons.send_outlined), label: 'Прайс'),
            ],
          ),
        );
      },
    );
  }
}

Widget _stat(BuildContext context, String label, String value, Color? color, {int flex = 1}) {
  final cs = Theme.of(context).colorScheme;
  return Expanded(
    flex: flex,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------- вкладка «Склад»

class StockTab extends StatefulWidget {
  const StockTab({super.key, required this.store});
  final Store store;

  @override
  State<StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<StockTab> {
  final _q = TextEditingController();
  String _cat = '';
  bool _onlyIn = false;

  Store get s => widget.store;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _submit(String v) {
    final p = s.byCode(v);
    if (p != null) {
      _q.clear();
      setState(() {});
      showProduct(context, s, p.id);
    } else if (RegExp(r'^\d{8,}$').hasMatch(v.trim()) && s.ready) {
      snack(context, 'Такого штрихкода пока нет. Запишите его в карточку товара.');
    }
  }

  Future<void> _scan() async {
    final code = await scanCode(context);
    if (code == null || !mounted) return;
    final p = s.byCode(code);
    if (p != null) {
      showProduct(context, s, p.id);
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
    if (add == true && mounted) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductFormPage(store: s, preCode: code)));
    }
  }

  void _newProduct() {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ProductFormPage(store: s)));
  }

  @override
  Widget build(BuildContext context) {
    final all = s.active;
    final cats = all.map((p) => p.category).where((c) => c.isNotEmpty).toSet().toList()..sort();
    if (_cat.isNotEmpty && !cats.contains(_cat)) _cat = '';
    final q = _q.text.trim().toLowerCase();
    final list = all.where((p) {
      if (_cat.isNotEmpty && p.category != _cat) return false;
      if (_onlyIn && p.stock <= 0) return false;
      if (q.isEmpty) return true;
      return '${p.name} ${p.sku} ${p.category} ${p.barcodes.join(' ')}'.toLowerCase().contains(q);
    }).toList();

    var have = 0;
    var none = 0;
    var value = 0.0;
    for (final p in all) {
      if (p.stock > 0) {
        have++;
        value += p.stock * (p.price ?? 0);
      } else {
        none++;
      }
    }

    Widget body;
    if (!s.ready) {
      body = const Center(child: CircularProgressIndicator());
    } else if (all.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.inventory_2_outlined, size: 56, color: Theme.of(context).colorScheme.outline),
              const SizedBox(height: 12),
              Text('Склад пока пуст', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              const Text(
                'Добавьте товары по одному или вставьте список из таблицы. Всё, что запишете вы или напарник, сразу появится на всех устройствах.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _newProduct, child: const Text('Добавить товар')),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ImportPage(store: s))),
                child: const Text('Вставить список'),
              ),
            ],
          ),
        ),
      );
    } else if (list.isEmpty) {
      body = const Center(child: Text('Ничего не найдено'));
    } else {
      body = ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final p = list[i];
          final cs = Theme.of(context).colorScheme;
          final low = p.stock > 0 && p.minStock > 0 && p.stock <= p.minStock;
          final accent = p.stock <= 0 ? cs.error : (low ? Colors.orange.shade800 : Colors.green.shade600);
          final meta = <String>[
            if (p.category.isNotEmpty) p.category,
            if (p.sku.isNotEmpty) p.sku,
            if (p.price != null) fmtMoney(p.price!),
          ].join(' · ');
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => showProduct(context, s, p.id),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 5, color: accent),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      p.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    if (meta.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(meta, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(fmtQty(p.stock), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: accent)),
                                  Text(p.unit, style: Theme.of(context).textTheme.bodySmall),
                                  if (p.stock <= 0 || low) Padding(padding: const EdgeInsets.only(top: 4), child: stockPill(context, p)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _q,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _submit,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Название, артикул или штрихкод',
                    filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(14)), borderSide: BorderSide.none),
                    contentPadding: EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              if (canScan) ...[
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Сканировать камерой',
                  icon: const Icon(Icons.qr_code_scanner),
                  onPressed: _scan,
                ),
              ],
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Новый товар',
                icon: const Icon(Icons.add),
                onPressed: _newProduct,
              ),
            ],
          ),
        ),
        SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  avatar: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('В наличии'),
                  selected: _onlyIn,
                  onSelected: (v) => setState(() => _onlyIn = v),
                ),
              ),
              if (cats.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: const Text('Все категории'), selected: _cat.isEmpty, onSelected: (_) => setState(() => _cat = '')),
                ),
              for (final c in cats)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(label: Text(c), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
                ),
            ],
          ),
        ),
        if (s.ready && all.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
            child: Row(
              children: [
                _stat(context, 'В наличии', '$have из ${all.length}', Colors.green.shade600),
                const SizedBox(width: 8),
                _stat(context, 'Нет', '$none', none > 0 ? Theme.of(context).colorScheme.error : null),
                const SizedBox(width: 8),
                _stat(context, 'Остатки по цене', fmtMoney(value), null, flex: 2),
              ],
            ),
          ),
        Expanded(child: body),
      ],
    );
  }
}

// ---------------------------------------------------------------- карточка товара (снизу)

class ProductSheet extends StatelessWidget {
  const ProductSheet({super.key, required this.store, required this.id});
  final Store store;
  final String id;

  void _move(BuildContext context, String kind, Product p) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoveFormPage(store: store, kind: kind, product: p)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final p = store.byId(id);
        if (p == null || p.archived) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && Navigator.of(context).canPop()) Navigator.of(context).pop();
          });
          return const SizedBox(height: 120);
        }
        final hist = store.moves.where((m) => m.productId == p.id).take(12).toList();
        final sub = [if (p.category.isNotEmpty) p.category, if (p.sku.isNotEmpty) p.sku].join(' · ');
        Widget kv(String k, String v) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 150, child: Text(k, style: Theme.of(context).textTheme.bodySmall)),
                  Expanded(child: Text(v)),
                ],
              ),
            );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          shrinkWrap: true,
          children: [
            Text(p.name, style: Theme.of(context).textTheme.titleLarge),
            if (sub.isNotEmpty) Text(sub, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(fmtQty(p.stock), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700)),
                const SizedBox(width: 8),
                Text(p.unit),
                stockPill(context, p),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: FilledButton.tonal(onPressed: () => _move(context, 'in', p), child: const Text('Приход'))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(onPressed: () => _move(context, 'out', p), child: const Text('Расход'))),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton(onPressed: () => _move(context, 'adjust', p), child: const Text('Пересчёт'))),
              ],
            ),
            const SizedBox(height: 12),
            if (p.price != null) kv('Цена продажи', fmtMoney(p.price!)),
            if (p.cost != null) kv('Закупка', fmtMoney(p.cost!)),
            if (p.minStock > 0) kv('Мало, если осталось', '${fmtQty(p.minStock)} ${p.unit} и меньше'),
            if (p.note.isNotEmpty) kv('Заметка', p.note),
            for (final c in p.barcodes) ...[
              const SizedBox(height: 8),
              BarcodeView(code: c),
            ],
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => ProductFormPage(store: store, product: p)),
                ),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Изменить'),
              ),
            ),
            const Divider(),
            Text('Последние операции', style: Theme.of(context).textTheme.titleSmall),
            if (hist.isEmpty)
              const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('По этому товару операций пока нет.'))
            else
              for (final m in hist) MoveTile(store: store, move: m, showName: false),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------- операции

class MoveTile extends StatelessWidget {
  const MoveTile({super.key, required this.store, required this.move, required this.showName});
  final Store store;
  final Move move;
  final bool showName;

  Future<void> _undo(BuildContext context) async {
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

  @override
  Widget build(BuildContext context) {
    final m = move;
    final p = store.byId(m.productId);
    final unit = p?.unit ?? 'шт';
    final sign = m.delta > 0 ? '+' : (m.delta < 0 ? '−' : '±');
    final color = m.kind == 'in'
        ? Colors.green.shade600
        : (m.kind == 'out' ? Theme.of(context).colorScheme.primary : Colors.orange.shade800);
    final who = m.createdBy.contains('@') ? m.createdBy.split('@').first : m.createdBy;
    final name = p?.name ?? (m.productName.isEmpty ? 'Удалённый товар' : m.productName);
    final icon = m.kind == 'in' ? Icons.arrow_downward : (m.kind == 'out' ? Icons.arrow_upward : Icons.tune);
    final bits = <String>[
      moveKindName(m.kind),
      hhmm(m.createdAt),
      if (m.price != null && m.kind != 'adjust') '${fmtMoney(m.price!)} за $unit',
      if (who.isNotEmpty) who,
      if (m.note.isNotEmpty) m.note,
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 20,
        backgroundColor: color.withOpacity(0.14),
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$sign${fmtQty(m.delta.abs())} $unit', style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            if (showName) TextSpan(text: '   $name'),
          ],
        ),
      ),
      subtitle: Text(bits.join(' · ')),
      trailing: IconButton(
        tooltip: 'Отменить операцию',
        icon: const Icon(Icons.undo),
        onPressed: () => _undo(context),
      ),
    );
  }
}

class MovesTab extends StatefulWidget {
  const MovesTab({super.key, required this.store});
  final Store store;

  @override
  State<MovesTab> createState() => _MovesTabState();
}

class _MovesTabState extends State<MovesTab> {
  String _kind = 'all';

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (!s.ready) return const Center(child: CircularProgressIndicator());
    final list = s.moves.where((m) => _kind == 'all' || m.kind == _kind).toList();
    final children = <Widget>[];
    String last = '';
    for (final m in list) {
      final label = dayLabel(m.createdAt);
      if (label != last) {
        last = label;
        children.add(Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(label.toUpperCase(), style: Theme.of(context).textTheme.labelMedium),
        ));
      }
      children.add(MoveTile(store: s, move: m, showName: true));
    }
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final k in const ['all', 'in', 'out', 'adjust'])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(k == 'all' ? 'Все' : moveKindName(k)),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? Center(child: Text(s.moves.isEmpty ? 'Операций пока нет. Приход и расход появятся здесь.' : 'Таких операций нет'))
              : ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    ...children,
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('Показаны последние 300 операций.', textAlign: TextAlign.center),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- вкладка «Продажи»

class SalesTab extends StatefulWidget {
  const SalesTab({super.key, required this.store});
  final Store store;

  @override
  State<SalesTab> createState() => _SalesTabState();
}

class _SalesTabState extends State<SalesTab> {
  // 0 = Сегодня, 1 = 7 дней, 2 = 30 дней, 3 = Всё время
  int _period = 1;

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (!s.ready) return const Center(child: CircularProgressIndicator());

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final DateTime? from = switch (_period) {
      0 => today,
      1 => today.subtract(const Duration(days: 6)),
      2 => today.subtract(const Duration(days: 29)),
      _ => null,
    };

    final sales = s.moves.where((m) {
      if (m.kind != 'out') return false;
      if (from == null) return true;
      return !m.createdAt.isBefore(from);
    }).toList();

    var revenue = 0.0;
    var profit = 0.0;
    var hasCostData = false;
    var totalUnits = 0.0;

    final byDay = <DateTime, double>{};
    final byProduct = <String, _ProductSales>{};

    if (_period == 1 || _period == 2) {
      final daysCount = _period == 1 ? 7 : 30;
      for (var i = daysCount - 1; i >= 0; i--) {
        byDay[today.subtract(Duration(days: i))] = 0.0;
      }
    }

    for (final m in sales) {
      final p = s.byId(m.productId);
      final unitPrice = m.price ?? p?.price ?? 0.0;
      final sum = m.qty * unitPrice;
      revenue += sum;
      totalUnits += m.qty;

      final unitCost = p?.cost;
      if (unitCost != null) {
        hasCostData = true;
        profit += m.qty * (unitPrice - unitCost);
      }

      final dayKey = DateTime(m.createdAt.year, m.createdAt.month, m.createdAt.day);
      byDay[dayKey] = (byDay[dayKey] ?? 0.0) + sum;

      final name = p?.name ?? (m.productName.isEmpty ? 'Удалённый товар' : m.productName);
      final unit = p?.unit ?? 'шт';
      final item = byProduct.putIfAbsent(m.productId, () => _ProductSales(name: name, unit: unit));
      item.qty += m.qty;
      item.sum += sum;
    }

    final sortedDays = byDay.keys.toList()..sort();
    final maxDayVal = byDay.values.fold<double>(0.0, math.max);

    final topProducts = byProduct.values.toList()..sort((a, b) => b.sum.compareTo(a.sum));
    final cs = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final entry in const [
                (0, 'Сегодня'),
                (1, '7 дней'),
                (2, '30 дней'),
                (3, 'Всё время'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(entry.$2),
                    selected: _period == entry.$1,
                    onSelected: (_) => setState(() => _period = entry.$1),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _stat(context, 'Сумма продаж', fmtMoney(revenue), cs.primary, flex: 2),
            const SizedBox(width: 8),
            _stat(context, 'Продаж', '${sales.length} (${fmtQty(totalUnits)})', null),
          ],
        ),
        if (hasCostData) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              _stat(
                context,
                'Прибыль (по закупке)',
                fmtMoney(profit),
                profit >= 0 ? Colors.green.shade600 : cs.error,
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('График продаж', style: Theme.of(context).textTheme.titleSmall),
                  if (maxDayVal > 0)
                    Text(
                      'Пик: ${fmtMoney(maxDayVal)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (sortedDays.isEmpty || maxDayVal <= 0)
                const SizedBox(
                  height: 120,
                  child: Center(child: Text('За выбранный период продаж пока нет')),
                )
              else
                SizedBox(
                  height: 150,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final d in sortedDays)
                          _BarColumn(
                            date: d,
                            value: byDay[d] ?? 0.0,
                            maxValue: maxDayVal,
                            isToday: d == today,
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text('Топ товаров за период', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        if (topProducts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Проданных товаров за этот период нет.'),
          )
        else
          for (final item in topProducts.take(15))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            'Продано: ${fmtQty(item.qty)} ${item.unit}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      fmtMoney(item.sum),
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: cs.primary),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _ProductSales {
  _ProductSales({required this.name, required this.unit});
  final String name;
  final String unit;
  double qty = 0;
  double sum = 0;
}

class _BarColumn extends StatelessWidget {
  const _BarColumn({
    required this.date,
    required this.value,
    required this.maxValue,
    required this.isToday,
  });

  final DateTime date;
  final double value;
  final double maxValue;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final ratio = maxValue > 0 ? (value / maxValue).clamp(0.0, 1.0) : 0.0;
    final barHeight = value > 0 ? math.max(6.0, 96.0 * ratio) : 3.0;
    final label = '${two(date.day)}.${two(date.month)}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: SizedBox(
        width: 42,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (value > 0)
              Text(
                value >= 1000 ? '${(value / 1000).toStringAsFixed(1)}к' : value.toStringAsFixed(0),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant),
              ),
            const SizedBox(height: 4),
            Container(
              width: 24,
              height: barHeight,
              decoration: BoxDecoration(
                color: value <= 0
                    ? cs.outlineVariant.withOpacity(0.4)
                    : (isToday ? cs.primary : cs.primary.withOpacity(0.65)),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
                color: isToday ? cs.primary : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- для покупателей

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
  final _title = TextEditingController();
  final _footer = TextEditingController();
  final Set<String> _excluded = <String>{};

  @override
  void dispose() {
    _title.dispose();
    _footer.dispose();
    super.dispose();
  }

  String _text() => buildPriceText(
        widget.store,
        prices: _prices,
        qty: _qty,
        group: _group,
        title: _title.text,
        footer: _footer.text,
        excluded: _excluded,
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (!s.ready) return const Center(child: CircularProgressIndicator());
    final inStock = s.active.where((p) => p.stock > 0).toList();
    final text = _text();
    final n = inStock.where((p) => !_excluded.contains(p.id)).length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _title,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Заголовок', hintText: 'Товар в наличии', border: OutlineInputBorder()),
        ),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Показывать цены'), value: _prices, onChanged: (v) => setState(() => _prices = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Показывать количество'), value: _qty, onChanged: (v) => setState(() => _qty = v)),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Разбить по категориям'), value: _group, onChanged: (v) => setState(() => _group = v)),
        TextField(
          controller: _footer,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Приписка внизу', border: OutlineInputBorder()),
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Товары в списке: $n из ${inStock.length}'),
          children: [
            Row(
              children: [
                TextButton(onPressed: () => setState(_excluded.clear), child: const Text('Выбрать все')),
                TextButton(onPressed: () => setState(() => _excluded.addAll(inStock.map((p) => p.id))), child: const Text('Снять все')),
              ],
            ),
            for (final p in inStock)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                secondary: Text('${fmtQty(p.stock)} ${p.unit}'),
                value: !_excluded.contains(p.id),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    _excluded.remove(p.id);
                  } else {
                    _excluded.add(p.id);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: SelectableText(text),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (context.mounted) snack(context, 'Скопировано. Теперь вставьте в чат.');
                },
                icon: const Icon(Icons.copy),
                label: const Text('Скопировать'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Share.share(text),
                icon: const Icon(Icons.share),
                label: const Text('Отправить'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text('Список собирается из текущих остатков каждый раз заново.', style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
