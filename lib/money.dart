import 'package:flutter/material.dart';

import 'data.dart';

class MoneyPage extends StatefulWidget {
  const MoneyPage({super.key, required this.store});
  final Store store;
  @override
  State<MoneyPage> createState() => _MoneyPageState();
}

class _MoneyPageState extends State<MoneyPage> {
  List<Map<String, dynamic>> sales = [], cash = [];
  bool loading = true;
  String? error;
  int period = 2;
  DateTimeRange? custom;

  @override
  void initState() {
    super.initState();
    load();
  }

  // Supabase отдаёт не больше 1000 строк за раз, поэтому читаем частями.
  Future<List<Map<String, dynamic>>> all(String table, String cols) async {
    final out = <Map<String, dynamic>>[];
    while (true) {
      var q = sb.from(table).select(cols);
      if (table == 'moves') q = q.eq('kind', 'out');
      final part = await q.order('created_at', ascending: false).order('id').range(out.length, out.length + 999);
      out.addAll(part);
      if (part.length < 1000) return out;
    }
  }

  Future<void> load() async {
    try {
      final s = await all('moves', 'product_id,product_name,qty,price,created_at');
      if (mounted) setState(() => sales = s);
      final c = await all('cash', '*');
      if (mounted) setState(() {
        cash = c;
        error = null;
      });
    } catch (e) {
      if (mounted) setState(() => error = errText(e));
    }
    if (mounted) setState(() => loading = false);
  }

  double n(dynamic v) => double.tryParse('$v') ?? 0;
  DateTime date(Map m) => DateTime.parse('${m['created_at']}').toLocal();

  bool inPeriod(Map m) {
    final d = date(m), now = DateTime.now();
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
    if (ok != true || v == null || v <= 0) return;
    try {
      await sb.from('cash').insert({'kind': kind, 'amount': kind == 'in' ? v : -v, 'note': note.text.trim(), 'created_by': widget.store.me});
      await load();
    } catch (e) {
      if (mounted) setState(() => error = errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    var revenue = 0.0, bought = 0.0, spent = 0.0, total = 0.0;
    var noCost = 0;
    for (final m in sales) {
      final money = n(m['qty']) * n(m['price']);
      total += money;
      if (!inPeriod(m)) continue;
      revenue += money;
      final cost = widget.store.byId('${m['product_id']}')?.cost;
      if (cost == null) {
        noCost++;
      } else {
        bought += n(m['qty']) * cost;
      }
    }
    for (final m in cash) {
      total += n(m['amount']);
      if (m['kind'] == 'expense' && inPeriod(m)) spent -= n(m['amount']);
    }
    Widget row(String a, String b) => Card(child: ListTile(title: Text(a), trailing: Text(b, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))));
    const names = {'in': 'Внесение', 'out': 'Снятие', 'expense': 'Расход'};

    return ListView(padding: const EdgeInsets.all(16), children: [
      if (error != null) Text('Ошибка: $error. Если нет таблицы cash, выполните supabase/money.sql.'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (i, label) in const ['Сегодня', '7 дней', 'Месяц', 'Всё', 'Свой'].indexed)
          ChoiceChip(
            label: Text(label),
            selected: period == i,
            onSelected: (_) async {
              if (i == 4) {
                final r = await showDateRangePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime.now());
                if (r == null || !mounted) return;
                custom = r;
              }
              setState(() => period = i);
            },
          ),
      ]),
      row('Выручка', fmtMoney(revenue)),
      row('Закупка проданного', fmtMoney(-bought)),
      row('Расходы', fmtMoney(-spent)),
      row(noCost == 0 ? 'Чистая прибыль' : 'Прибыль (у $noCost продаж нет закупки)', fmtMoney(revenue - bought - spent)),
      row('Наличные в кассе', fmtMoney(total)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton(onPressed: () => add('in', 'Внести в кассу'), child: const Text('+ Внести')),
        FilledButton.tonal(onPressed: () => add('out', 'Снять из кассы'), child: const Text('− Снять')),
        FilledButton.tonal(onPressed: () => add('expense', 'Новый расход'), child: const Text('+ Добавить расход')),
      ]),
      const SizedBox(height: 12),
      for (final m in cash.where(inPeriod))
        row('${names[m['kind']]} ${m['note']}\n${dateStr(date(m))}', fmtMoney(n(m['amount']))),
    ]);
  }
}
