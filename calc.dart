/// Счёт выражения вида «15+13×2». Сначала × и ÷, потом + и −.
double evalExpr(String expr) {
  final t = RegExp(r'\d*\.?\d+\.?|[+−×÷]').allMatches(expr).map((m) => m[0]!).toList();
  while (t.isNotEmpty && '+−×÷'.contains(t.last)) {
    t.removeLast();
  }
  var total = 0.0, term = 0.0, sign = 1.0;
  var op = '';
  for (final x in t) {
    if (x == '+' || x == '−') {
      total += sign * term;
      sign = x == '+' ? 1 : -1;
      op = '';
    } else if (x == '×' || x == '÷') {
      op = x;
    } else {
      final v = double.parse(x);
      if (op == '×') {
        term *= v;
      } else if (op == '÷') {
        term = v == 0 ? 0 : term / v;
      } else {
        term = v;
      }
    }
  }
  return ((total + sign * term) * 100).roundToDouble() / 100;
}

String showNum(double v) => v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
