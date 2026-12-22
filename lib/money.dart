import 'package:flutter/material.dart';

import 'data.dart';
import 'theme.dart';
import 'ui.dart';

class MoneyPage extends StatefulWidget {
  const MoneyPage({super.key, required this.store});
  final Store store;
  @override
  State<MoneyPage> createState() => _MoneyPageState();
}

class _MoneyPageState extends State<MoneyPage> {
  int period = 2;
  DateTimeRange? custom;

  Store get s => widget.store;

  bool inPeriod(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (period == 0) return !d.isBefore(today);
    if (period == 1) return !d.isBefore(DateTime(now.year, now.month, now.day - 6));
    if (period == 2) return d.year == now.year && d.month == now.month;
    if (period == 4 && custom != null) {
      final end = custom!.end;
      return !d.isBefore(custom!.start) && d.isBefore(DateTime(end.year, end.month, end.day + 1));
    }
    return true;
  }

  Future<void> pick(int i) async {
    if (i == 4) {
      final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now());
      if (r == null || !mounted) return;
      custom = r;
    }
    setState(() => period = i);
  }

  Future<void> add(String kind, String title) async {
    final sum = TextEditingController(), note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: sum, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Сумма')),
          const SizedBox(height: 8),
          TextField(controller: note, decoration: const InputDecoration(labelText: 'Комментарий')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Сохранить')),
        ],
      ),
    );
    final v = parseNum(sum.text);
    if (ok != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (v == null || v <= 0) {
      messenger.showSnackBar(const SnackBar(content: Text('Не записано: введите сумму больше нуля')));
      return;
    }
    try {
      await s.addCash(kind, v, note.text.trim());
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Не записано: ${errText(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final sales = s.moves.where((m) => m.kind == 'out' && inPeriod(m.createdAt)).toList();
    final entries = s.cash.where((c) => inPeriod(c.createdAt)).toList();
    final revenue = s.revenue(sales);
    var bought = 0.0;
    var noCost = 0;
    for (final m in sales) {
      final cost = s.byId(m.productId)?.cost;
      if (cost == null) {
        noCost++;
      } else {
        bought += m.qty * cost;
      }
    }
    final expenses = entries.where((c) => c.kind == 'expense').toList();
    final spent = -expenses.fold(0.0, (a, c) => a + c.amount);
    const names = {'in': 'Внесение', 'out': 'Снятие', 'expense': 'Расход'};
    String label(CashEntry c) => c.note.isEmpty ? names[c.kind] ?? c.kind : c.note;

    // Движение денег: продажи и записи кассы вместе, новые сверху.
    final feed = <(DateTime, String, double)>[
      for (final m in sales) (m.createdAt, 'Продажа ${m.productName}', m.sum),
      for (final c in entries) (c.createdAt, label(c), c.amount),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    String money(double v) => '${v > 0 ? '+' : ''}${fmtMoney(v)}';

    Future<void> export() async {
      await saveFile(
        context,
        'money.csv',
        csv([
          ['Дата', 'Время', 'Операция', 'Сумма'],
          for (final e in feed) [dateStr(e.$1), hhmm(e.$1), e.$2, fmtQty(e.$3)],
        ]),
        'text/csv',
      );
    }

    final noCash = s.cashError != null;
    return ListView(padding: const EdgeInsets.all(12), children: [
      const PageTitle('🏦 Деньги'),
      if (noCash)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('Касса не загрузилась: ${s.cashError}. Если нет таблицы cash, выполните supabase/money.sql.', style: const TextStyle(color: kRed)),
        ),
      Pills(labels: const ['Сегодня', '7 дней', 'Месяц', 'Всё время', 'Свой период'], selected: period, onTap: pick),
      const SizedBox(height: 12),
      Grid(children: [
        StatCard('Выручка', fmtMoney(revenue), color: kAccent),
        StatCard('Закупка проданного', fmtMoney(-bought), color: kRed),
        StatCard('Расходы', fmtMoney(-spent), color: kRed),
        StatCard('Чистая прибыль', fmtMoney(revenue - bought - spent),
            color: kGreen, note: noCost == 0 ? null : 'нет закупки у $noCost продаж', noteColor: kAmber),
      ]),
      const SizedBox(height: 12),
      Panel(children: [
        Row(children: [
          const Expanded(child: Text('Наличные в кассе')),
          Text(noCash ? '—' : fmtMoney(s.cashTotal()), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: kAccent)),
        ]),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: kGreen), onPressed: () => add('in', 'Внести в кассу'), child: const Text('+ Внести'))),
        const SizedBox(width: 12),
        Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: kRed), onPressed: () => add('out', 'Снять из кассы'), child: const Text('− Снять'))),
      ]),
      const SizedBox(height: 12),
      Grid(wide: 2, narrow: 1, children: [
        Panel(title: 'Расходы', children: [
          for (final c in expenses) Line(label(c), fmtMoney(c.amount), sub: dateStr(c.createdAt)),
          SizedBox(width: double.infinity, child: FilledButton(onPressed: () => add('expense', 'Новый расход'), child: const Text('+ Добавить расход'))),
        ]),
        Panel(title: 'Движение денег', children: [
          if (feed.isEmpty) const Text('За этот период записей нет', style: TextStyle(color: kMuted)),
          for (final e in feed.take(30)) Line(e.$2, money(e.$3), color: e.$3 < 0 ? kRed : kGreen, sub: '${dateStr(e.$1)}, ${hhmm(e.$1)}'),
        ]),
      ]),
      const SizedBox(height: 12),
      OutlinedButton(onPressed: export, child: const Text('⭳ Выгрузить в Excel (CSV)')),
    ]);
  }
}
