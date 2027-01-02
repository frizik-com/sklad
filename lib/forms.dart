import 'package:flutter/material.dart';

import 'common.dart';
import 'config.dart';
import 'data.dart';
import 'glass.dart';
import 'theme.dart';

// ---------------------------------------------------------------- вход

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _email.text.trim();
    if (email.isEmpty || _pass.text.isEmpty) {
      setState(() => _err = 'Введите почту и пароль.');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await sb.auth.signInWithPassword(email: email, password: _pass.text);
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = 'Не удалось войти: ${errText(e)}';
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Glass(
                margin: EdgeInsets.zero,
                padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(kShopName.isEmpty ? 'Учёт склада' : kShopName,
                      style: Theme.of(context).textTheme.headlineMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(labelText: 'Почта', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _pass,
                    obscureText: true,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _login(),
                    decoration: const InputDecoration(labelText: 'Пароль', border: OutlineInputBorder()),
                  ),
                  if (_err != null) ...[
                    const SizedBox(height: 12),
                    Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _login,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(_busy ? 'Входим…' : 'Войти'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Аккаунты для входа создаёт владелец в панели Supabase.',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- выбор товара

class ProductPickerPage extends StatefulWidget {
  const ProductPickerPage({super.key, required this.store});
  final Store store;

  @override
  State<ProductPickerPage> createState() => _ProductPickerPageState();
}

class _ProductPickerPageState extends State<ProductPickerPage> {
  final _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  void _submit(String v) {
    final p = widget.store.byCode(v);
    if (p != null) Navigator.of(context).pop(p);
  }

  Future<void> _scan() async {
    final code = await scanCode(context);
    if (code == null || !mounted) return;
    final p = widget.store.byCode(code);
    if (p != null) {
      Navigator.of(context).pop(p);
    } else {
      _q.text = code;
      setState(() {});
      snack(context, 'Штрихкод $code не найден');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Выберите товар')),
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final q = _q.text.trim().toLowerCase();
          final list = widget.store.active.where((p) {
            if (q.isEmpty) return true;
            return '${p.name} ${p.sku} ${p.barcodes.join(' ')}'.toLowerCase().contains(q);
          }).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _q,
                        autofocus: true,
                        textInputAction: TextInputAction.search,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: _submit,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.search),
                          hintText: 'Название, артикул или штрихкод',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    if (canScan) ...[
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Сканировать',
                        icon: const Icon(Icons.qr_code_scanner),
                        onPressed: _scan,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? const Center(child: Text('Ничего не найдено'))
                    : ListView.separated(
                        itemCount: list.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final p = list[i];
                          return ListTile(
                            title: Text(p.name),
                            trailing: Text('${fmtQty(p.stock)} ${p.unit}'),
                            onTap: () => Navigator.of(context).pop(p),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- приход, расход, пересчёт

class MoveFormPage extends StatefulWidget {
  const MoveFormPage({super.key, required this.store, required this.kind, this.product, this.initialPrice});
  final Store store;
  final String kind; // in, out, adjust
  final Product? product;
  final double? initialPrice; // сумма из калькулятора

  @override
  State<MoveFormPage> createState() => _MoveFormPageState();
}

class _MoveFormPageState extends State<MoveFormPage> {
  Product? _p;
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final _note = TextEditingController();
  bool _priceTouched = false;
  bool _busy = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _p = widget.product;
    final ip = widget.initialPrice;
    if (ip != null) {
      _qty.text = '1';
      _price.text = fmtQty(ip);
      _priceTouched = true;
    }
    _applyDefaults();
  }

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  void _applyDefaults() {
    final p = _p;
    if (p == null) return;
    if (widget.kind == 'adjust') _qty.text = fmtQty(p.stock);
    if (!_priceTouched) {
      double? v;
      if (widget.kind == 'in') v = p.cost;
      if (widget.kind == 'out') v = p.price;
      _price.text = v == null ? '' : fmtQty(v);
    }
  }

  String get _title {
    switch (widget.kind) {
      case 'in':
        return 'Приход товара';
      case 'out':
        return 'Расход товара';
      default:
        return 'Пересчёт остатка';
    }
  }

  Future<void> _pick() async {
    final p = await Navigator.of(context).push<Product>(
      MaterialPageRoute<Product>(builder: (_) => ProductPickerPage(store: widget.store)),
    );
    if (p != null && mounted) {
      setState(() {
        _p = p;
        _priceTouched = widget.initialPrice != null;
        _applyDefaults();
      });
    }
  }

  String get _info {
    final p0 = _p;
    final q = parseNum(_qty.text);
    if (p0 == null || q == null) return '';
    final p = widget.store.byId(p0.id) ?? p0;
    if (widget.kind == 'adjust') {
      final d = round3(q - p.stock);
      final sign = d > 0 ? '+' : (d < 0 ? '−' : '');
      return 'Было ${fmtQty(p.stock)} ${p.unit}, станет ${fmtQty(q)}. Разница: $sign${fmtQty(d.abs())}.';
    }
    final after = widget.kind == 'in' ? p.stock + q : p.stock - q;
    var t = 'После операции на складе: ${fmtQty(round3(after))} ${p.unit}.';
    final pr = parseNum(_price.text);
    if (pr != null) t += ' Сумма: ${fmtMoney(q * pr)}.';
    return t;
  }

  Future<void> _save() async {
    final p0 = _p;
    if (p0 == null) {
      setState(() => _err = 'Выберите товар.');
      return;
    }
    final p = widget.store.byId(p0.id) ?? p0;
    final q = parseNum(_qty.text);
    double delta;
    if (widget.kind == 'adjust') {
      if (q == null || q < 0) {
        setState(() => _err = 'Введите остаток числом. Ноль тоже можно.');
        return;
      }
      delta = round3(q - p.stock);
      if (delta == 0) {
        setState(() => _err = 'Остаток совпадает с тем, что записан. Менять нечего.');
        return;
      }
    } else {
      if (q == null || q <= 0) {
        setState(() => _err = 'Введите количество больше нуля.');
        return;
      }
      if (widget.kind == 'out' && q > p.stock + 1e-9) {
        setState(() => _err = 'На складе только ${fmtQty(p.stock)} ${p.unit}. Сначала запишите приход или сделайте пересчёт.');
        return;
      }
      delta = widget.kind == 'in' ? q : -q;
    }
    double? price;
    if (widget.kind != 'adjust' && _price.text.trim().isNotEmpty) {
      price = parseNum(_price.text);
      if (price == null) {
        setState(() => _err = 'Цену нужно ввести числом.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.store.addMove(p: p, kind: widget.kind, delta: delta, price: price, note: _note.text.trim());
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      final verb = widget.kind == 'in' ? 'Приход записан' : (widget.kind == 'out' ? 'Расход записан' : 'Остаток исправлен');
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$verb: ${p.name}, ${delta > 0 ? '+' : '−'}${fmtQty(delta.abs())} ${p.unit}')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = errText(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final adjust = widget.kind == 'adjust';
    final qtyLabel = widget.kind == 'in'
        ? 'Сколько пришло'
        : (widget.kind == 'out' ? 'Сколько продано или выдано' : 'Сколько на самом деле на полке');
    final priceLabel = widget.kind == 'in' ? 'Закупочная цена за единицу' : 'Цена продажи за единицу';
    final noteLabel = widget.kind == 'in' ? 'Поставщик или комментарий' : (widget.kind == 'out' ? 'Покупатель или комментарий' : 'Комментарий');
    final info = _info;
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (p == null)
            OutlinedButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.search),
              label: const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('Выбрать товар')),
            )
          else
            Card(
              child: ListTile(
                title: Text(p.name),
                subtitle: Text('На складе ${fmtQty((widget.store.byId(p.id) ?? p).stock)} ${p.unit}'),
                trailing: TextButton(onPressed: _pick, child: const Text('Сменить')),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _qty,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: qtyLabel, border: const OutlineInputBorder()),
          ),
          if (!adjust) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) {
                _priceTouched = true;
                setState(() {});
              },
              decoration: InputDecoration(labelText: priceLabel, border: const OutlineInputBorder()),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: InputDecoration(labelText: noteLabel, border: const OutlineInputBorder()),
          ),
          if (info.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(info),
            ),
          ],
          if (_err != null) ...[
            const SizedBox(height: 12),
            Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w500)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(_busy ? 'Сохраняю…' : (widget.kind == 'in' ? 'Записать приход' : (widget.kind == 'out' ? 'Записать расход' : 'Исправить остаток'))),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- карточка товара

class ProductFormPage extends StatelessWidget {
  const ProductFormPage({super.key, required this.store, this.preCode, this.dialog = false});
  final Store store;
  final String? preCode;
  final bool dialog;

  @override
  Widget build(BuildContext context) {
    final form = SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ProductForm(store: store, preCode: preCode),
    );
    if (!dialog) return Scaffold(appBar: AppBar(title: const Text('➕ Новый товар')), body: SafeArea(child: form));
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 12, 0),
            child: Row(children: [
              const Expanded(child: Text('➕ Новый товар', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
              IconButton(tooltip: 'Закрыть', onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ]),
          ),
          Flexible(child: form),
        ]),
      ),
    );
  }
}

/// Поля товара: для нового товара и для правки прямо в карточке.
class ProductForm extends StatefulWidget {
  const ProductForm({super.key, required this.store, this.product, this.preCode});
  final Store store;
  final Product? product;
  final String? preCode;

  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  late final TextEditingController _name;
  late final TextEditingController _cat;
  late final TextEditingController _sku;
  late final TextEditingController _unit;
  late final TextEditingController _price;
  late final TextEditingController _cost;
  late final TextEditingController _min;
  late final TextEditingController _start;
  late final TextEditingController _note;
  late final TextEditingController _codes;
  bool _busy = false;
  String? _err;

  Product? get _p => widget.product;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?.name ?? '');
    _cat = TextEditingController(text: p?.category ?? '');
    _sku = TextEditingController(text: p?.sku ?? '');
    _unit = TextEditingController(text: p?.unit ?? 'шт');
    _price = TextEditingController(text: p?.price == null ? '' : fmtQty(p!.price!));
    _cost = TextEditingController(text: p?.cost == null ? '' : fmtQty(p!.cost!));
    _min = TextEditingController(text: (p != null && p.minStock > 0) ? fmtQty(p.minStock) : '');
    _start = TextEditingController();
    _note = TextEditingController(text: p?.note ?? '');
    final codes = <String>[...(p?.barcodes ?? <String>[])];
    final pre = widget.preCode;
    if (pre != null && !codes.contains(pre)) codes.add(pre);
    _codes = TextEditingController(text: codes.join(', '));
  }

  /// Если товар изменили на другом устройстве, обновляет нетронутые поля,
  /// чтобы «Сохранить» не вернуло старые значения.
  @override
  void didUpdateWidget(ProductForm old) {
    super.didUpdateWidget(old);
    final a = old.product, b = widget.product;
    if (a == null || b == null) return;
    void sync(TextEditingController c, String Function(Product) text) {
      if (c.text == text(a) && text(a) != text(b)) c.text = text(b);
    }

    sync(_name, (p) => p.name);
    sync(_cat, (p) => p.category);
    sync(_sku, (p) => p.sku);
    sync(_unit, (p) => p.unit);
    sync(_price, (p) => p.price == null ? '' : fmtQty(p.price!));
    sync(_cost, (p) => p.cost == null ? '' : fmtQty(p.cost!));
    sync(_min, (p) => p.minStock > 0 ? fmtQty(p.minStock) : '');
    sync(_note, (p) => p.note);
    sync(_codes, (p) => p.barcodes.join(', '));
  }

  @override
  void dispose() {
    for (final c in [_name, _cat, _sku, _unit, _price, _cost, _min, _start, _note, _codes]) {
      c.dispose();
    }
    super.dispose();
  }

  void _addCode(String c) {
    final list = parseCodes(_codes.text);
    if (c.isNotEmpty && !list.contains(c)) list.add(c);
    setState(() => _codes.text = list.join(', '));
  }

  Future<void> _scan() async {
    final code = await scanCode(context);
    if (code != null && mounted) _addCode(code);
  }

  /// Число из поля: пусто даёт null; ошибку возвращает через [bad].
  double? _num(TextEditingController c, String label, List<String> bad) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    final v = parseNum(t);
    if (v == null || v < 0) {
      bad.add('$label: введите неотрицательное число.');
      return null;
    }
    return v;
  }

  Future<void> _save() async {
    final nm = _name.text.trim();
    if (nm.isEmpty) {
      setState(() => _err = 'Введите название товара.');
      return;
    }
    final bad = <String>[];
    final price = _num(_price, 'Цена продажи', bad);
    final cost = _num(_cost, 'Закупка', bad);
    final min = _num(_min, 'Предупреждение', bad);
    final start = _p == null ? _num(_start, 'Начальный остаток', bad) : null;
    if (bad.isNotEmpty) {
      setState(() => _err = bad.first);
      return;
    }
    final codes = parseCodes(_codes.text);
    for (final c in codes) {
      final o = widget.store.byCode(c);
      if (o != null && o.id != _p?.id) {
        setState(() => _err = 'Штрихкод $c уже записан у товара «${o.name}».');
        return;
      }
    }
    final unit = _unit.text.trim().isEmpty ? 'шт' : _unit.text.trim();
    final data = <String, dynamic>{
      'name': nm,
      'category': _cat.text.trim(),
      'sku': _sku.text.trim(),
      'unit': unit,
      'price': price,
      'cost': cost,
      'min_stock': min ?? 0,
      'note': _note.text.trim(),
      'barcodes': codes,
    };
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      await widget.store.saveProduct(id: _p?.id, data: data, startQty: start ?? 0);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final added = _p == null;
      if (added) {
        Navigator.of(context).pop();
      } else {
        setState(() => _busy = false);
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(added ? 'Товар добавлен: $nm' : 'Товар сохранён')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = errText(e);
          _busy = false;
        });
      }
    }
  }

  Future<void> _archive() async {
    final p = _p;
    if (p == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить товар из списка?'),
        content: const Text('История операций сохранится. Вернуть товар можно в меню «Убранные товары».'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.store.setArchived(p.id, true);
    } catch (e) {
      if (mounted) setState(() => _err = errText(e));
    }
  }

  Widget _field(TextEditingController c, String label, {bool number = false, String? hint, Widget? suffix}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: kMuted, fontSize: 13)),
          const SizedBox(height: 4),
          TextField(
            controller: c,
            keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
            decoration: InputDecoration(hintText: hint, suffixIcon: suffix, isDense: true),
          ),
        ]),
      );

  Widget _pair(Widget a, Widget b) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: a),
        const SizedBox(width: 10),
        Expanded(child: b),
      ]);

  @override
  Widget build(BuildContext context) {
    final cats = widget.store.active.map((p) => p.category).where((c) => c.isNotEmpty).toSet().toList()..sort();
    final isNew = _p == null;
    final save = FilledButton(
      onPressed: _busy ? null : _save,
      child: Text(_busy ? 'Сохраняю…' : (isNew ? '✅ Добавить товар' : '✅ Сохранить')),
    );
    final codeButtons = Row(mainAxisSize: MainAxisSize.min, children: [
      if (canScan) IconButton(tooltip: 'Сканировать', icon: const Icon(Icons.qr_code_scanner), onPressed: _scan),
      IconButton(
        tooltip: 'Создать свой штрихкод',
        icon: const Icon(Icons.auto_awesome),
        onPressed: () {
          final c = widget.store.genEan();
          if (c.isNotEmpty) _addCode(c);
        },
      ),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _field(_name, 'Название', hint: 'Например: XROS 0.8'),
      _field(
        _cat,
        'Категория',
        hint: 'Выберите или создайте',
        suffix: cats.isEmpty
            ? null
            : PopupMenuButton<String>(
                icon: const Icon(Icons.arrow_drop_down),
                onSelected: (c) => setState(() => _cat.text = c),
                itemBuilder: (_) => [for (final c in cats) PopupMenuItem(value: c, child: Text(c))],
              ),
      ),
      _pair(_field(_price, 'Цена, BYN', number: true), _field(_cost, 'Закупка, BYN', number: true)),
      if (isNew) _pair(_field(_start, 'Начальный остаток', number: true), _field(_sku, 'Артикул', hint: 'необязательно')) else _field(_sku, 'Артикул'),
      _field(_codes, 'Штрихкод', hint: 'отсканируйте', suffix: codeButtons),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        maintainState: true,
        title: const Text('Дополнительно', style: TextStyle(color: kMuted, fontSize: 13)),
        children: [
          _pair(_field(_unit, 'Единица'), _field(_min, 'Мало, если осталось', number: true)),
          _field(_note, 'Заметка'),
        ],
      ),
      if (_err != null)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_err!, style: const TextStyle(color: kRed))),
      if (isNew)
        _pair(OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Отмена')), save)
      else
        Row(children: [
          Expanded(child: save),
          const SizedBox(width: 10),
          OutlinedButton(onPressed: _archive, style: OutlinedButton.styleFrom(foregroundColor: kRed), child: const Text('🗑️ Удалить')),
        ]),
    ]);
  }
}

// ---------------------------------------------------------------- вставка списка

class ImportPage extends StatefulWidget {
  const ImportPage({super.key, required this.store});
  final Store store;

  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _Row {
  _Row(this.name, this.price, this.qty, this.cat, this.sku, this.codes);
  final String name;
  final double? price;
  final double qty;
  final String cat;
  final String sku;
  final List<String> codes;
}

class _ImportPageState extends State<ImportPage> {
  final _text = TextEditingController();
  bool _busy = false;
  String _status = '';
  String? _err;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<_Row> _parse() {
    final out = <_Row>[];
    final lines = _text.text.split(RegExp(r'\r?\n'));
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;
      final parts = (line.contains('\t') ? line.split('\t') : line.split(';')).map((s) => s.trim()).toList();
      final name = parts[0];
      if (name.isEmpty) continue;
      if (i == 0 && RegExp(r'^(назв|наимен|товар)', caseSensitive: false).hasMatch(name)) continue;
      String at(int k) => k < parts.length ? parts[k] : '';
      final price = parseNum(at(1));
      final qty = parseNum(at(2));
      out.add(_Row(name, price, (qty == null || qty < 0) ? 0 : qty, at(3), at(4), parseCodes(at(5))));
    }
    return out;
  }

  Future<void> _go() async {
    final rows = _parse();
    if (rows.isEmpty) return;
    setState(() {
      _busy = true;
      _err = null;
    });
    final have = widget.store.active.map((p) => p.name.trim().toLowerCase()).toSet();
    var added = 0;
    var skipped = 0;
    try {
      for (final r in rows) {
        if (have.contains(r.name.toLowerCase())) {
          skipped++;
          continue;
        }
        have.add(r.name.toLowerCase());
        final codes = r.codes.where((c) => widget.store.byCode(c) == null).toList();
        await widget.store.saveProduct(
          data: {
            'name': r.name,
            'category': r.cat,
            'sku': r.sku,
            'unit': 'шт',
            'price': r.price,
            'cost': null,
            'min_stock': 0,
            'note': '',
            'barcodes': codes,
          },
          startQty: r.qty,
        );
        added++;
        if (mounted) setState(() => _status = 'Добавлено $added из ${rows.length}…');
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text('Добавлено товаров: $added${skipped > 0 ? ', пропущено повторов: $skipped' : ''}')));
    } catch (e) {
      if (mounted) {
        setState(() {
          _err = 'Добавлено $added из ${rows.length}. ${errText(e)}';
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _parse().length;
    return Scaffold(
      appBar: AppBar(title: const Text('Вставить список товаров')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Одна строка на товар. Столбцы через точку с запятой или табуляцию (так копируется из Excel): '
            'название; цена; количество; категория; артикул; штрихкод. Нужно только название.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            minLines: 8,
            maxLines: 16,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Футболка белая M; 25; 10; Одежда; FT-001; 4810123456785\nКружка 300 мл; 8,5; 24; Посуда',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          if (_status.isNotEmpty) Text(_status) else if (n > 0) Text('Распознано товаров: $n'),
          if (_err != null) Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: (_busy || n == 0) ? null : _go,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(n == 0 ? 'Добавить' : 'Добавить $n'),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- убранные товары

class ArchivedPage extends StatelessWidget {
  const ArchivedPage({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Убранные товары')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final list = store.products.where((p) => p.archived).toList();
          if (list.isEmpty) return const Center(child: Text('Убранных товаров нет'));
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final p = list[i];
              return ListTile(
                title: Text(p.name),
                trailing: TextButton(
                  onPressed: () async {
                    try {
                      await store.setArchived(p.id, false);
                    } catch (e) {
                      if (context.mounted) snack(context, errText(e));
                    }
                  },
                  child: const Text('Вернуть'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
