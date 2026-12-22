import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'config.dart';
import 'data.dart';
import 'forms.dart';
import 'money.dart';
import 'theme.dart';
import 'ui.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final store = Store();
  int tab = 0;
  static const nav = [
    ('🏠', 'Главная'),
    ('📦', 'Склад'),
    ('🔁', 'Операции'),
    ('💰', 'Продажи'),
    ('🏦', 'Деньги'),
    ('🧮', 'Калькулятор'),
    ('📣', 'Прайс'),
  ];
  static const more = 7;
  static const phone = [0, 1, 3, 5, more];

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
  void select(int i) {
    setState(() => tab = i);
    if (i == 0 || i == 4) store.loadCash();
  }

  List<(String, VoidCallback)> get extra => [
        ('Вставить список товаров', () => go(ImportPage(store: store))),
        ('Убранные товары', () => go(ArchivedPage(store: store))),
        ('Выйти (${store.me})', () => sb.auth.signOut()),
      ];

  Widget morePage() => ListView(padding: const EdgeInsets.all(12), children: [
        const PageTitle('☰ Ещё'),
        for (final i in const [2, 4, 6])
          Card(
            child: ListTile(
              title: Text('${nav[i].$1} ${nav[i].$2}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              onTap: () => select(i),
            ),
          ),
        const SizedBox(height: 16),
        for (final e in extra) ListTile(title: Text(e.$1, style: const TextStyle(color: kMuted)), onTap: e.$2),
      ]);

  Widget sidebar() => Container(
        width: 200,
        color: kCard,
        padding: const EdgeInsets.all(10),
        child: ListView(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 8, 8, 20),
            child: Text('⚡ $kShopName', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          for (var i = 0; i < nav.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: tab == i ? kAccent : Colors.transparent,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => select(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Text('${nav[i].$1} ${nav[i].$2}', style: TextStyle(color: tab == i ? kBg : Colors.white)),
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: PopupMenuButton<VoidCallback>(
              tooltip: 'Меню',
              icon: const Icon(Icons.more_horiz, color: kMuted),
              onSelected: (f) => f(),
              itemBuilder: (_) => [for (final e in extra) PopupMenuItem(value: e.$2, child: Text(e.$1))],
            ),
          ),
        ]),
      );

  Widget bottomBar() {
    // Операции, деньги и прайс на телефоне открываются из «Ещё».
    final current = phone.contains(tab) ? tab : more;
    return Container(
      color: kCard,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(children: [
            for (final i in phone)
              Expanded(
                child: Material(
                  color: current == i ? kAccent : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => select(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(color: current == i ? kBg : Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(i == more ? '☰' : nav[i].$1, style: const TextStyle(fontSize: 16)),
                          Text(i == more ? 'Ещё' : (i == 5 ? 'Счёт' : nav[i].$2), maxLines: 1),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final body = Column(children: [
          if (store.error != null)
            Padding(padding: const EdgeInsets.all(8), child: Text('Нет связи с базой: ${store.error}', style: const TextStyle(color: kRed))),
          Expanded(
            child: !store.ready
                ? const Center(child: CircularProgressIndicator())
                : IndexedStack(index: tab, sizing: StackFit.expand, children: [
                    Dashboard(store: store),
                    StockTab(store: store),
                    MovesTab(store: store),
                    SalesTab(store: store),
                    MoneyPage(store: store),
                    CalcPage(store: store),
                    PriceTab(store: store),
                    morePage(),
                  ]),
          ),
        ]);
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: wide ? Row(children: [sidebar(), Expanded(child: body)]) : body,
          ),
          bottomNavigationBar: wide ? null : bottomBar(),
        );
      },
    );
  }
}

// ---------------------------------------------------------------- главная

class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.store});
  final Store store;

  Future<void> _backup(BuildContext context) async {
    final now = DateTime.now();
    final ok = await saveFile(context, 'sklad-${now.year}-${two(now.month)}-${two(now.day)}.json', store.backupJson(), 'application/json');
    if (!ok) return;
    try {
      await store.markBackup();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final sales = store.moves.where((m) => m.kind == 'out').toList();
    List<Move> on(int ago) {
      final d = DateTime(now.year, now.month, now.day - ago);
      return sales.where((m) => DateUtils.isSameDay(m.createdAt, d)).toList();
    }

    final t = on(0), y = on(1);
    StatCard stat(String label, double v, double before, Color color, {bool money = true}) {
      final d = before > 0 ? (v - before) / before * 100 : null;
      return StatCard(label, money ? fmtMoney(v) : fmtQty(v),
          color: color,
          note: d == null ? ' ' : '${d >= 0 ? '▲' : '▼'} ${d.abs().round()}% со вчера',
          noteColor: d != null && d < 0 ? kRed : kMuted);
    }

    final week = [for (var i = 6; i >= 0; i--) store.revenue(on(i))];
    final days = [for (var i = 6; i >= 0; i--) kWeekdays[DateTime(now.year, now.month, now.day - i).weekday - 1]];

    final top = <String, double>{};
    for (final m in sales.where((m) => now.difference(m.createdAt).inDays < 30)) {
      final name = store.byId(m.productId)?.name ?? m.productName;
      top[name] = (top[name] ?? 0) + m.qty;
    }
    final best = (top.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(3).toList();

    final low = store.active.where((p) => p.stock <= (p.minStock > 0 ? p.minStock : 1)).take(4).toList();

    // Давно не продавались: есть на складе, но 14 дней и дольше без продаж.
    final stale = <(Product, int)>[];
    for (final p in store.active.where((p) => p.stock > 0)) {
      DateTime? last;
      for (final m in store.moves) {
        if (m.productId != p.id) continue;
        if (m.kind == 'out') {
          last = m.createdAt;
          break;
        }
        last = m.createdAt; // самая ранняя запись, если продаж не было
      }
      final age = last == null ? 0 : today.difference(DateUtils.dateOnly(last)).inDays;
      if (age >= 14) stale.add((p, age));
    }
    stale.sort((a, b) => b.$2.compareTo(a.$2));

    Widget empty(String s) => Text(s, style: const TextStyle(color: kMuted));
    final chart = Panel(title: 'Выручка за 7 дней, $kCurrency', children: [Bars(values: week, labels: days, height: 160)]);
    final topPanel = Panel(title: 'Топ-3 товара за 30 дней', children: [
      for (var i = 0; i < best.length; i++) Line('${i + 1}. ${best[i].key}', '${fmtQty(best[i].value)} шт'),
      if (best.isEmpty) empty('Продаж пока нет'),
    ]);
    final backup = store.lastBackup;

    return ListView(padding: const EdgeInsets.all(12), children: [
      const PageTitle('Сегодня'),
      Grid(children: [
        stat('Выручка', store.revenue(t), store.revenue(y), kAccent),
        stat('Чистая прибыль', store.grossProfit(t), store.grossProfit(y), kGreen),
        stat('Продаж', t.length.toDouble(), y.length.toDouble(), kBlue, money: false),
        if (store.cashError == null)
          stat('Денег всего', store.cashTotal(), store.cashTotal(before: today), kGreen)
        else
          const StatCard('Денег всего', '—', note: 'касса недоступна'),
      ]),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 700
            ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 2, child: chart),
                const SizedBox(width: 12),
                Expanded(child: topPanel),
              ])
            : Column(children: [chart, const SizedBox(height: 12), topPanel]),
      ),
      const SizedBox(height: 12),
      Grid(wide: 3, narrow: 1, children: [
        Panel(title: 'Последние продажи', children: [
          for (final m in sales.take(3))
            Line(m.productName, '+${fmtMoney(m.sum)}', color: kGreen, sub: '${dateStr(m.createdAt)}, ${hhmm(m.createdAt)}'),
          if (sales.isEmpty) empty('Продаж пока нет'),
        ]),
        Panel(title: 'Заканчивается', children: [
          for (final p in low) Line(p.name, '${fmtQty(p.stock)} ${p.unit}', color: kAmber),
          if (low.isEmpty) empty('Всего достаточно'),
        ]),
        Panel(title: 'Давно не продавались', children: [
          for (final e in stale.take(3)) Line(e.$1.name, '${e.$2} дн.'),
          if (stale.isEmpty) empty('Таких нет'),
        ]),
      ]),
      const SizedBox(height: 12),
      Panel(children: [
        Row(children: [
          Expanded(
            child: Text(backup == null
                ? '💾 Копий ещё не было'
                : '💾 Последняя копия: ${dayLabel(backup).toLowerCase()}, ${hhmm(backup)}'),
          ),
          FilledButton(onPressed: () => _backup(context), child: const Text('Сделать сейчас')),
        ]),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- калькулятор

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
  final history = <String>[];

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
        if (op.isNotEmpty && (!fresh || k == '=')) {
          final b = value;
          final result = show(apply());
          history.insert(0, '${show(acc)} $op ${show(b)} = $result');
          if (history.length > 4) history.removeLast();
          input = result;
        }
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

  void setValue(double v) => setState(() {
        input = show(v);
        fresh = false;
        paid = null;
      });

  Widget key(String label, VoidCallback onTap, {Color color = kKey, double height = 52}) => Padding(
        padding: const EdgeInsets.all(3),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: color == kKey ? Colors.white : kBg,
            minimumSize: Size(0, height),
            fixedSize: Size.fromHeight(height),
            padding: EdgeInsets.zero,
          ),
          onPressed: onTap,
          child: Text(label, style: const TextStyle(fontSize: 18)),
        ),
      );

  Widget row(List<Widget> keys) => Row(children: [for (final k in keys) Expanded(child: k)]);

  static const rows = [
    ['C', '⌫', '%', '÷'],
    ['7', '8', '9', '×'],
    ['4', '5', '6', '−'],
    ['1', '2', '3', '+'],
    ['00', '0', '.', '='],
  ];

  Widget display() => Align(
        alignment: Alignment.centerRight,
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(input, style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w700))),
      );

  Widget keypad(double height) => Column(children: [
        for (final r in rows)
          row([for (final k in r) key(k, () => press(k), color: '÷×−+='.contains(k) ? kAccent : kKey, height: height)]),
      ]);

  List<Widget> prices() => [for (final p in const [15.0, 20.0, 25.0]) key(show(p), () => setValue(p), height: 44)];
  List<Widget> discounts() => [for (final d in const [5, 10]) key('−$d%', () => setValue(value * (100 - d) / 100), height: 44)];

  List<Widget> payment() => [
        const Padding(padding: EdgeInsets.all(4), child: Text('Покупатель дал')),
        row([for (final m in const [20.0, 50.0, 100.0]) key(show(m), () => setState(() => paid = m), height: 44)]),
        Padding(
          padding: const EdgeInsets.all(6),
          child: Text(
            paid == null ? 'Сдача: —' : (paid! < value ? 'Не хватает ${fmtMoney(value - paid!)}' : 'Сдача: ${fmtMoney(paid! - value)}'),
            style: const TextStyle(fontSize: 19),
          ),
        ),
        row([
          key('✅ Оформить продажу', () {
            Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => MoveFormPage(store: widget.store, kind: 'out', initialPrice: value > 0 ? value : null),
            ));
          }, color: kGreen),
        ]),
      ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 640) {
        final h = ((c.maxHeight - 160) / 5).clamp(52.0, 110.0);
        return Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: SingleChildScrollView(child: Column(children: [display(), keypad(h)]))),
            const SizedBox(width: 12),
            SizedBox(
              width: 260,
              child: ListView(children: [
                const Padding(padding: EdgeInsets.all(4), child: Text('Цены')),
                row(prices()),
                const Padding(padding: EdgeInsets.all(4), child: Text('Скидка')),
                row(discounts()),
                ...payment(),
                const Padding(padding: EdgeInsets.all(4), child: Text('История')),
                for (final h in history) Line(h, ''),
              ]),
            ),
          ]),
        );
      }
      return ListView(padding: const EdgeInsets.all(10), children: [
        const PageTitle('🧮 Калькулятор'),
        Panel(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), children: [display()]),
        const SizedBox(height: 6),
        row([...prices(), ...discounts()]),
        keypad(48),
        ...payment(),
      ]);
    });
  }
}
