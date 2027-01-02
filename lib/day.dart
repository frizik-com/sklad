import 'package:flutter/material.dart';

import 'data.dart';
import 'extra.dart';
import 'theme.dart';
import 'ui.dart';

/// Итог дня: выручка, касса, кто продавал и всё проданное.
class DayPage extends StatefulWidget {
  const DayPage({super.key, required this.store});
  final Store store;
  @override
  State<DayPage> createState() => _DayPageState();
}

class _DayPageState extends State<DayPage> {
  int back = 0; // сколько дней назад

  Store get s => widget.store;

  /// Скидка, записанная в комментарии к продаже.
  double _discountOf(Move m) =>
      double.tryParse(RegExp(r'^Скидка (\d+(\.\d+)?)').firstMatch(m.note)?[1] ?? '') ?? 0;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - back);
    final end = DateTime(start.year, start.month, start.day + 1);
    bool today(DateTime d) => !d.isBefore(start) && d.isBefore(end);

    final sales = s.moves.where((m) => m.kind == 'out' && today(m.createdAt)).toList();
    final revenue = s.revenue(sales);
    // все позиции одного чека записываются в одно и то же время
    final checks = sales.map((m) => m.createdAt).toSet().length;
    final count = sales.fold(0.0, (a, m) => a + m.qty);
    final discount = sales.fold(0.0, (a, m) => a + _discountOf(m));

    final items = <String, (double, double)>{};
    final people = <String, (Set<DateTime>, double)>{};
    for (final m in sales) {
      final (q, sum) = items[m.productName] ?? (0.0, 0.0);
      items[m.productName] = (q + m.qty, sum + m.sum);
      final who = m.createdBy.isEmpty ? 'Не указан' : m.createdBy.split('@').first;
      final (times, total) = people[who] ?? (<DateTime>{}, 0.0);
      people[who] = (times..add(m.createdAt), total + m.sum);
    }

    final cash = s.cash.where((c) => today(c.createdAt));
    final added = cash.where((c) => c.amount > 0).fold(0.0, (a, c) => a + c.amount);
    final taken = cash.where((c) => c.amount < 0).fold(0.0, (a, c) => a + c.amount);
    final noCash = s.cashError != null;

    return ListView(padding: const EdgeInsets.all(12), children: [
      const PageTitle('📅 Итог дня'),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        IconButton(onPressed: () => setState(() => back++), icon: const Icon(Icons.chevron_left)),
        Text(back == 0 ? 'Сегодня, ${dateStr(start)}' : dateStr(start)),
        IconButton(onPressed: back == 0 ? null : () => setState(() => back--), icon: const Icon(Icons.chevron_right)),
      ]),
      const SizedBox(height: 8),
      StatCard('Выручка', fmtMoney(revenue),
          color: kAccent,
          note: 'продаж: $checks · товаров: ${fmtQty(count)}${discount > 0 ? ' · скидки ${fmtMoney(discount)}' : ''}'),
      const SizedBox(height: 12),
      Panel(title: 'Касса', children: [
        if (noCash)
          Text('Касса не загрузилась: ${s.cashError}', style: TextStyle(color: kRed))
        else ...[
          Line('Было на начало дня', fmtMoney(s.cashTotal(before: start))),
          Line('Продажи', fmtMoney(revenue)),
          if (added > 0) Line('Внесли', fmtMoney(added)),
          if (taken < 0) Line('Забрали', fmtMoney(taken)),
          Line('Должно быть', fmtMoney(s.cashTotal(before: end)), color: kAccent),
        ],
      ]),
      const SizedBox(height: 12),
      Panel(title: 'Кто продавал', children: [
        if (people.isEmpty) Text('Продаж не было', style: TextStyle(color: kMuted)),
        for (final e in people.entries) Line(e.key, fmtMoney(e.value.$2), sub: 'продаж: ${e.value.$1.length}'),
      ]),
      const SizedBox(height: 12),
      Panel(title: 'Что продали', children: [
        if (items.isEmpty) Text('Продаж не было', style: TextStyle(color: kMuted)),
        for (final e in items.entries) Line(e.key, '${fmtQty(e.value.$1)} шт · ${fmtMoney(e.value.$2)}'),
      ]),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CheckPage(store: s))),
        child: const Text('Пересчитать кассу'),
      ),
    ]);
  }
}
