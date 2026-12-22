import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'data.dart';
import 'forms.dart';
import 'money.dart';
import 'ui.dart';

const kCard = Color(0xFF211E2B), kField = Color(0xFF322D45), kAccent = Color(0xFFC9B6F0);
const kGreen = Color(0xFFA9CCA0), kRed = Color(0xFFD6A0AE);

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final store = Store();
  int tab = 0;
  static const nav = [
    (Icons.home_outlined, 'Главная'),
    (Icons.inventory_2_outlined, 'Склад'),
    (Icons.swap_vert, 'Операции'),
    (Icons.payments_outlined, 'Продажи'),
    (Icons.calculate_outlined, 'Калькулятор'),
    (Icons.campaign_outlined, 'Прайс'),
    (Icons.account_balance_outlined, 'Деньги'),
  ];
  static const phone = [0, 1, 3, 4, 7]; // 7 = «Ещё»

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

  void go(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final pages = IndexedStack(index: tab, children: [
          Dashboard(store: store),
          StockTab(store: store),
          MovesTab(store: store),
          SalesTab(store: store),
          CalcPage(store: store),
          PriceTab(store: store),
          tab == 6 ? MoneyPage(store: store) : const SizedBox(),
          ListView(padding: const EdgeInsets.all(16), children: [
            for (final i in const [2, 6, 5])
              Card(child: ListTile(leading: Icon(nav[i].$1), title: Text(nav[i].$2), onTap: () => setState(() => tab = i))),
          ]),
        ]);
        final body = Column(children: [
          if (store.error != null) Text('Нет связи с базой: ${store.error}', style: const TextStyle(color: kRed)),
          Expanded(child: pages),
          if (tab == 1 && store.ready)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(child: FilledButton.tonal(onPressed: () => go(MoveFormPage(store: store, kind: 'in')), child: const Text('Приход'))),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(onPressed: () => go(MoveFormPage(store: store, kind: 'out')), child: const Text('Расход'))),
              ]),
            ),
        ]);
        final selected = phone.indexOf(tab);
        return Scaffold(
          appBar: AppBar(
            title: Text(kShopName.isEmpty ? 'Учёт склада' : kShopName),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'import') go(ImportPage(store: store));
                  if (v == 'archived') go(ArchivedPage(store: store));
                  if (v == 'logout') sb.auth.signOut();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'import', child: Text('Вставить список товаров')),
                  const PopupMenuItem(value: 'archived', child: Text('Убранные товары')),
                  PopupMenuItem(value: 'logout', child: Text('Выйти (${store.me})')),
                ],
              ),
            ],
          ),
          body: wide
              ? Row(children: [
                  SizedBox(
                    width: 220,
                    child: Material(
                    color: kCard,
                    child: ListView(padding: const EdgeInsets.all(12), children: [
                      for (var i = 0; i < nav.length; i++)
                        ListTile(
                          leading: Icon(nav[i].$1),
                          title: Text(nav[i].$2),
                          selected: tab == i,
                          selectedTileColor: kAccent,
                          selectedColor: const Color(0xFF17151E),
                          shape: const StadiumBorder(),
                          onTap: () => setState(() => tab = i),
                        ),
                    ]),
                  )),
                  Expanded(child: body),
                ])
              : body,
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
                  selectedIndex: selected < 0 ? 4 : selected,
                  onDestinationSelected: (i) => setState(() => tab = phone[i]),
                  destinations: [
                    for (final i in phone)
                      i == 7
                          ? const NavigationDestination(icon: Icon(Icons.menu), label: 'Ещё')
                          : NavigationDestination(icon: Icon(nav[i].$1), label: i == 4 ? 'Счёт' : nav[i].$2),
                  ],
                ),
        );
      },
    );
  }
}

Widget _box(String title, List<Widget> children, double width) => Container(
      width: width,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        ...children,
      ]),
    );

Widget _line(String a, String b, [Color? c]) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Expanded(child: Text(a)),
        Text(b, style: TextStyle(fontWeight: FontWeight.w700, color: c)),
      ]),
    );

class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final sales = store.moves.where((m) => m.kind == 'out').toList();
    List<Move> on(int ago) {
      final d = DateTime(now.year, now.month, now.day - ago);
      return sales.where((m) => DateUtils.isSameDay(m.createdAt, d)).toList();
    }

    double sum(List<Move> l) => l.fold(0.0, (s, m) => s + m.qty * (m.price ?? 0));
    final today = on(0);
    var profit = 0.0;
    var noCost = 0;
    for (final m in today) {
      final cost = store.byId(m.productId)?.cost;
      if (cost == null || m.price == null) {
        noCost++;
      } else {
        profit += m.qty * (m.price! - cost);
      }
    }
    final week = [for (var i = 6; i >= 0; i--) sum(on(i))];
    final maxDay = week.fold(1.0, (a, b) => b > a ? b : a);
    final top = <String, double>{};
    for (final m in sales.where((m) => now.difference(m.createdAt).inDays < 30)) {
      top[m.productName] = (top[m.productName] ?? 0) + m.qty;
    }
    final best = top.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final low = store.active.where((p) => p.stock <= (p.minStock > 0 ? p.minStock : 1)).take(5);

    return LayoutBuilder(builder: (context, c) {
      final full = c.maxWidth - 32;
      final half = full > 600 ? (full - 12) / 2 : full;
      final quarter = full > 600 ? (full - 36) / 4 : (full - 12) / 2;
      Widget stat(String t, String v, Color color) =>
          _box(t, [FittedBox(child: Text(v, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: color)))], quarter);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Wrap(spacing: 12, runSpacing: 12, children: [
          stat('Выручка сегодня', fmtMoney(sum(today)), kAccent),
          stat('Прибыль сегодня', fmtMoney(profit), kGreen),
          stat('Продаж', '${today.length}', kAccent),
          stat('Товара по ценам', fmtMoney(store.active.fold(0.0, (s, p) => s + p.stock * (p.price ?? 0))), kGreen),
          if (noCost > 0) Text('Без закупочной цены, не вошли в прибыль: $noCost', style: const TextStyle(color: kRed)),
          _box('Выручка за 7 дней', [
            SizedBox(
              height: 120,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Text(fmtQty(week[i]), style: const TextStyle(fontSize: 11)),
                      Container(
                        height: 80 * week[i] / maxDay + 2,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: i == 6 ? kAccent : kField, borderRadius: BorderRadius.circular(8)),
                      ),
                    ]),
                  ),
              ]),
            ),
          ], full),
          _box('Топ-3 за 30 дней', [for (final e in best.take(3)) _line(e.key, '${fmtQty(e.value)} шт')], half),
          _box('Последние продажи', [for (final m in sales.take(3)) _line('${m.productName}, ${hhmm(m.createdAt)}', '+${fmtMoney(sum([m]))}', kGreen)], half),
          _box('Заканчивается', [for (final p in low) _line(p.name, '${fmtQty(p.stock)} ${p.unit}', kRed)], half),
        ]),
      );
    });
  }
}

class CalcPage extends StatefulWidget {
  const CalcPage({super.key, required this.store});
  final Store store;
  @override
  State<CalcPage> createState() => _CalcPageState();
}

class _CalcPageState extends State<CalcPage> {
  String input = '0';
  String op = '';
  double acc = 0;
  double? paid;
  bool fresh = true;

  double get value => double.tryParse(input) ?? 0;
  String show(double v) => v.isFinite ? v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '') : '0';

  double apply() => switch (op) {
        '+' => acc + value,
        '−' => acc - value,
        '×' => acc * value,
        '÷' => value == 0 ? 0 : acc / value,
        _ => value,
      };

  void press(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      paid = null;
      if (k == 'C') {
        input = '0';
        op = '';
        acc = 0;
        fresh = true;
      } else if (k == '⌫') {
        input = input.length > 1 ? input.substring(0, input.length - 1) : '0';
      } else if (k == '%') {
        input = show(op == '+' || op == '−' ? acc * value / 100 : value / 100);
      } else if (const ['+', '−', '×', '÷', '='].contains(k)) {
        if (!fresh || k == '=') input = show(apply());
        acc = value;
        op = k == '=' ? '' : k;
        fresh = true;
      } else {
        if (fresh) input = '0';
        fresh = false;
        if (k == '.') {
          if (!input.contains('.')) input += '.';
        } else {
          input = input == '0' ? (k == '00' ? '0' : k) : input + k;
        }
      }
    });
  }

  Widget key(String label, VoidCallback onTap, [Color color = kField]) => Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: color,
              foregroundColor: color == kField ? Colors.white : const Color(0xFF17151E),
              minimumSize: const Size(0, 52),
              padding: EdgeInsets.zero,
            ),
            onPressed: onTap,
            child: Text(label, style: const TextStyle(fontSize: 20)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['C', '⌫', '%', '÷'],
      ['7', '8', '9', '×'],
      ['4', '5', '6', '−'],
      ['1', '2', '3', '+'],
      ['00', '0', '.', '='],
    ];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Text(input, textAlign: TextAlign.right, style: const TextStyle(fontSize: 52)),
          Row(children: [
            for (final p in const ['15', '20', '25'])
              key(p, () => setState(() {
                    input = p;
                    fresh = false;
                    paid = null;
                  })),
            for (final d in const [5, 10])
              key('−$d%', () => setState(() {
                    input = show(value * (100 - d) / 100);
                    fresh = false;
                    paid = null;
                  })),
          ]),
          for (final r in rows)
            Row(children: [for (final k in r) key(k, () => press(k), '÷×−+='.contains(k) ? kAccent : kField)]),
          const Padding(padding: EdgeInsets.all(4), child: Text('Покупатель дал')),
          Row(children: [for (final m in const [20.0, 50.0, 100.0]) key(show(m), () => setState(() => paid = m))]),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              paid == null ? 'Сдача: —' : (paid! < value ? 'Не хватает ${fmtMoney(value - paid!)}' : 'Сдача: ${fmtMoney(paid! - value)}'),
              style: const TextStyle(fontSize: 20),
            ),
          ),
          Row(children: [
            key('Оформить продажу', () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MoveFormPage(store: widget.store, kind: 'out'))), kGreen),
          ]),
        ]),
      ),
    );
  }
}
