import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/utils/money.dart';

void main() {
  test('formatea en córdobas con miles y 2 decimales', () {
    expect(Money.format(0), 'C\$ 0.00');
    expect(Money.format(1250), 'C\$ 1,250.00');
    expect(Money.format(14160.5), 'C\$ 14,160.50');
  });

  test('negativos llevan el signo antes del símbolo', () {
    expect(Money.format(-500), '-C\$ 500.00');
  });

  test('formato compacto usa C\$', () {
    expect(Money.compact(14200), startsWith('C\$ '));
    expect(Money.compact(14200), contains('K'));
  });
}
