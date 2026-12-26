import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'calc.dart';
import 'config.dart';
import 'data.dart';
import 'extra.dart';
import 'forms.dart';
import 'money.dart';
import 'sell.dart';
import 'glass.dart';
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
  final Map<int, Widget> _pages = {};

  Widget _page(int i) => switch (i) {
        0 => Dashboard(store: store),
        1 => StockTab(store: store),
        2 => MovesTab(store: store),
        3 => SalesTab(store: store),
        4 => MoneyPage(store: store),
        5 => CalcPage(store: store),
        6 => PriceTab(store: store),
        _ => morePage(),
      };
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
        ('Сверка кассы и остатков', () => go(CheckPage(store: store))),
        ('Журнал действий', () => go(LogPage(store: store))),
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

  Widget sellButton() => FilledButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SellPage(store: store))),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
        child: const Text('🛒 Продать', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      );

  Widget sidebar() => Glass(
        width: 200,
        padding: const EdgeInsets.all(10),
        child: ListView(children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 8, 8, 20),
            child: Text('⚡ $kShopName', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          Padding(padding: const EdgeInsets.only(bottom: 12), child: sellButton()),
          for (var i = 0; i < nav.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: tab == i ? kPrimary : Colors.transparent,
                shape: const StadiumBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => select(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Text('${nav[i].$1} ${nav[i].$2}', style: const TextStyle(color: Colors.white)),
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
    return SafeArea(
      top: false,
      child: Glass(
        margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Row(children: [
            for (final i in phone)
              Expanded(
                child: Material(
                  color: current == i ? kPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => select(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: DefaultTextStyle.merge(
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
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
                    // перерисовываем только открытую вкладку, остальные не трогаем
                    for (var i = 0; i < 8; i++) i == tab ? (_pages[i] = _page(i)) : (_pages[i] ?? const SizedBox()),
                  ]),
          ),
        ]);
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: wide ? Row(children: [sidebar(), Expanded(child: body)]) : body,
          ),
          bottomNavigationBar: wide
              ? null
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  // на Главной, Складе и Продажах
                  if (const [0, 1, 3].contains(tab)) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 8), child: sellButton()),
                  bottomBar(),
                ]),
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
    // один проход по истории: операции идут от новых к старым
    final lastSale = <String, DateTime>{};
    final firstMove = <String, DateTime>{};
    for (final m in store.moves) {
      if (m.kind == 'out') lastSale.putIfAbsent(m.productId, () => m.createdAt);
      firstMove[m.productId] = m.createdAt; // в конце останется самая ранняя запись
    }
    for (final p in store.active.where((p) => p.stock > 0)) {
      final last = lastSale[p.id] ?? firstMove[p.id];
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
  String expr = '';
  double? paid;
  bool done = false; // на экране готовый итог
  final history = <String>[];

  double get value => evalExpr(expr);
  bool get _opLast => expr.isNotEmpty && '+−×÷'.contains(expr[expr.length - 1]);
  String get _last => RegExp(r'[\d.]*$').firstMatch(expr)![0]!;

  void _remember(String line) {
    history.insert(0, line);
    if (history.length > 6) history.removeLast();
  }

  void press(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      paid = null;
      if (k == 'C') {
        expr = '';
      } else if (k == '⌫') {
        if (expr.isNotEmpty) expr = expr.substring(0, expr.length - 1);
      } else if (k == '=') {
        if (RegExp(r'[+−×÷]').hasMatch(expr) && !_opLast) {
          _remember('$expr = ${showNum(value)}');
          expr = showNum(value);
          done = true;
        }
        return;
      } else if ('+−×÷'.contains(k)) {
        if (_opLast) expr = expr.substring(0, expr.length - 1);
        if (expr.isNotEmpty) expr += k;
      } else if (k == '%') {
        final n = _last;
        final v = double.tryParse(n);
        if (v != null) {
          final head = expr.substring(0, expr.length - n.length);
          final part = head.endsWith('+') || head.endsWith('−') ? evalExpr(head) * v / 100 : v / 100;
          expr = head + showNum(part);
        }
      } else {
        if (done) expr = '';
        final n = _last;
        if (k == '.') {
          if (!n.contains('.')) expr += n.isEmpty ? '0.' : '.';
        } else if (n == '0') {
          if (k != '0' && k != '00') expr = expr.substring(0, expr.length - 1) + k;
        } else {
          expr += n.isEmpty && k == '00' ? '0' : k;
        }
      }
      done = false;
    });
  }

  /// Кнопка цены добавляет товар к сумме.
  void addPrice(int p) => setState(() {
        if (done) expr = '';
        if (expr.isNotEmpty && !_opLast) expr += '+';
        expr += '$p';
        done = false;
        paid = null;
      });

  /// Скидка на всю сумму.
  void discount(int d) {
    if (value <= 0) return;
    setState(() {
      final result = showNum(value * (100 - d) / 100);
      _remember('${showNum(value)} −$d% = $result');
      expr = result;
      done = true;
      paid = null;
    });
  }

  Widget key(String label, VoidCallback onTap,
          {Color color = kCard, Color text = const Color(0xFFD9D6E0), Color? line, double height = 56}) =>
      Padding(
        padding: const EdgeInsets.all(4),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: color,
            foregroundColor: text,
            side: line == null ? null : BorderSide(color: line),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            minimumSize: Size(0, height),
            fixedSize: Size.fromHeight(height),
            padding: EdgeInsets.zero,
          ),
          onPressed: onTap,
          child: Text(label, style: TextStyle(fontSize: height > 50 ? 22 : 17, fontWeight: FontWeight.w600)),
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

  Widget display() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: const Color(0x669D8AC7)),
          gradient: const LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0x2BFFFFFF), Color(0x0DFFFFFF)]),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(expr.isEmpty ? ' ' : expr, textAlign: TextAlign.right, style: const TextStyle(fontSize: 19, color: kMuted)),
          SizedBox(
            height: 96,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text('${showNum(value)} $kCurrency', style: const TextStyle(fontSize: 76, fontWeight: FontWeight.w800, color: kOnPrimary)),
            ),
          ),
        ]),
      );

  Widget keypad() => Column(children: [
        for (final r in rows)
          row([
            for (final k in r)
              key(k, () => press(k),
                  color: k == '=' ? kPrimary : ('÷×−+'.contains(k) ? kKey : (const ['C', '⌫', '%'].contains(k) ? kField : kCard)),
                  text: '÷×−+'.contains(k) ? kOpText : (const ['C', '⌫', '%'].contains(k) ? kAccent : kOnPrimary)),
          ]),
      ]);

  List<Widget> extras() => [
        row([
          for (final p in const [12, 13, 15, 20, 25])
            key('$p', () => addPrice(p), color: Colors.transparent, text: kAccent, line: const Color(0x889D8AC7), height: 44),
        ]),
        row([for (final d in const [5, 10]) key('Скидка −$d%', () => discount(d), color: kField, text: kAccent, height: 40)]),
      ];

  List<Widget> payment() => [
        const Padding(padding: EdgeInsets.all(4), child: Text('Покупатель дал')),
        row([for (final m in const [20.0, 50.0, 100.0]) key(showNum(m), () => setState(() => paid = m), height: 46)]),
        Padding(
          padding: const EdgeInsets.all(6),
          child: Text(
            paid == null ? 'Сдача: —' : (paid! < value ? 'Не хватает ${fmtMoney(value - paid!)}' : 'Сдача: ${fmtMoney(paid! - value)}'),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
          ),
        ),
        row([
          key('✅ Оформить продажу', () {
            Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => MoveFormPage(store: widget.store, kind: 'out', initialPrice: value > 0 ? value : null),
            ));
          }, color: kPrimary, text: kOnPrimary),
        ]),
      ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final main = [display(), const SizedBox(height: 6), ...extras(), keypad()];
      if (c.maxWidth < 700) {
        return ListView(padding: const EdgeInsets.all(10), children: [const PageTitle('🧮 Калькулятор'), ...main, ...payment()]);
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 420, child: Column(children: main)),
          const SizedBox(width: 16),
          SizedBox(
            width: 260,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ...payment(),
              const Padding(padding: EdgeInsets.all(4), child: Text('История')),
              for (final h in history) Line(h, ''),
            ]),
          ),
        ]),
      );
    });
  }
}
