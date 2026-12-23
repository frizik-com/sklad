import 'package:flutter/material.dart';

import 'data.dart';
import 'theme.dart';

// ---------------------------------------------------------------- сверка

class CheckPage extends StatefulWidget {
  const CheckPage({super.key, required this.store});
  final Store store;
  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  final _cash = TextEditingController();
  final Map<String, TextEditingController> _fact = {};
  bool _busy = false;

  Store get s => widget.store;

  @override
  void dispose() {
    _cash.dispose();
    for (final c in _fact.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() job, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    final m = ScaffoldMessenger.of(context);
    try {
      await job();
      m.showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text(errText(e))));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Сверка кассы и остатков')),
        body: ListenableBuilder(
          listenable: s,
          builder: (context, _) {
            final expected = s.cashTotal();
            final got = parseNum(_cash.text);
            final diff = got == null ? null : ((got - expected) * 100).roundToDouble() / 100;
            final list = s.active;
            final changed = [
              for (final p in list)
                if (parseNum(_fact[p.id]?.text ?? '') case final double f when f >= 0 && round3(f - p.stock) != 0) (p, round3(f - p.stock)),
            ];
            return ListView(padding: const EdgeInsets.all(12), children: [
              Panel(title: 'Касса', children: [
                Line('Должно быть', s.cashError == null ? fmtMoney(expected) : '—'),
                TextField(
                  controller: _cash,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Сколько на самом деле'),
                ),
                if (diff != null) ...[
                  const SizedBox(height: 8),
                  Text(diff == 0 ? '✅ Сходится' : (diff > 0 ? 'Лишние ${fmtMoney(diff)}' : 'Не хватает ${fmtMoney(-diff)}'),
                      style: TextStyle(fontSize: 18, color: diff == 0 ? kGreen : kRed)),
                  if (diff != 0 && s.cashError == null) ...[
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                                await s.addCash(diff > 0 ? 'in' : 'out', diff.abs(), 'Сверка кассы');
                                _cash.clear();
                              }, 'Расхождение записано'),
                      child: const Text('Записать расхождение'),
                    ),
                  ],
                ],
              ]),
              const SizedBox(height: 12),
              Panel(title: 'Остатки: впишите, сколько на полке', children: [
                for (final p in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(children: [
                      Expanded(child: Text('${p.name}\nв базе: ${fmtQty(p.stock)} ${p.unit}')),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          controller: _fact.putIfAbsent(p.id, TextEditingController.new),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(hintText: 'факт', isDense: true),
                        ),
                      ),
                    ]),
                  ),
                FilledButton(
                  onPressed: _busy || changed.isEmpty
                      ? null
                      : () => _run(() async {
                            for (final (p, d) in changed) {
                              await s.addMove(p: p, kind: 'adjust', delta: d, note: 'Сверка');
                              _fact[p.id]?.clear();
                            }
                          }, 'Остатки исправлены'),
                  child: Text('Исправить расхождения: ${changed.length}'),
                ),
              ]),
            ]);
          },
        ),
      );
}

// ---------------------------------------------------------------- журнал

class LogPage extends StatefulWidget {
  const LogPage({super.key, required this.store});
  final Store store;
  @override
  State<LogPage> createState() => _LogPageState();
}

class _LogPageState extends State<LogPage> {
  late Future<List<Map<String, dynamic>>> _rows = _load();

  Future<List<Map<String, dynamic>>> _load() => sb.from('audit_log').select().order('id', ascending: false).limit(200);

  String _title(Map<String, dynamic> r) {
    final d = (r['new_data'] ?? r['old_data']) as Map<String, dynamic>;
    final old = r['old_data'] as Map<String, dynamic>?;
    final add = r['action'] == 'INSERT';
    if (r['tbl'] == 'cash') return '${add ? 'Касса' : 'Удалена запись кассы'}: ${d['amount']} ${d['note']}';
    if (r['tbl'] == 'moves') {
      const kinds = {'in': 'Приход', 'out': 'Продажа', 'adjust': 'Пересчёт'};
      return '${add ? '' : 'Отмена: '}${kinds[d['kind']]} ${d['delta']} · ${d['product_name']}';
    }
    if (add) return 'Новый товар: ${d['name']}';
    if (old?['archived'] != d['archived']) return '${d['archived'] == true ? 'Удалён' : 'Возвращён'}: ${d['name']}';
    return 'Изменён: ${d['name']}';
  }

  Future<void> _undo(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Откатить действие?'),
        content: Text(_title(r)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Нет')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Откатить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final m = ScaffoldMessenger.of(context);
    try {
      await sb.rpc('rollback_log', params: {'log_id': r['id']});
      // поток операций удаления сам не уберёт из старой истории, поэтому перечитываем
      widget.store.reload();
      m.showSnackBar(const SnackBar(content: Text('Действие отменено')));
    } catch (e) {
      m.showSnackBar(SnackBar(content: Text(errText(e))));
    }
    if (mounted) {
      setState(() {
        _rows = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Журнал действий')),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _rows,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text('Журнал недоступен. Выполните supabase/log.sql.\n${errText(snap.error!)}'));
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            if (snap.data!.isEmpty) return const Center(child: Text('Пока пусто'));
            return ListView(padding: const EdgeInsets.all(12), children: [
              for (final r in snap.data!)
                Card(
                  child: ListTile(
                    title: Text(_title(r)),
                    subtitle: Builder(builder: (_) {
                      final t = DateTime.parse('${r['created_at']}').toLocal();
                      return Text('${'${r['who']}'.split('@').first} · ${dayLabel(t).toLowerCase()}, ${hhmm(t)}');
                    }),
                    trailing: r['undone'] == true
                        ? const Text('отменено', style: TextStyle(color: kMuted))
                        : TextButton(onPressed: () => _undo(r), child: const Text('Откатить')),
                  ),
                ),
            ]);
          },
        ),
      );
}
