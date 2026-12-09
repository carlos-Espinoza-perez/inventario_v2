import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/services/app_logger.dart';

void main() {
  group('AppLogger.redactSecrets', () {
    test('enmascara correos dejando inicial y dominio', () {
      expect(
        AppLogger.redactSecrets('Login de carlos.espinoza@gmail.com falló'),
        'Login de c***@gmail.com falló',
      );
    });

    test('quita JWT, Bearer y campos secretos', () {
      const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.firmaDePrueba123';
      expect(AppLogger.redactSecrets('t=$jwt'), 't=[jwt]');
      expect(
        AppLogger.redactSecrets('Authorization: Bearer abcdefgh12345678'),
        contains('[oculto]'),
      );
      final out = AppLogger.redactSecrets('{"password": "Secreta123", "n": 1}');
      expect(out, isNot(contains('Secreta123')));
      expect(out, contains('"n": 1'));
    });

    test('no toca texto normal', () {
      const t = 'Venta registrada: 3 ítems por C\$ 1,520.00';
      expect(AppLogger.redactSecrets(t), t);
    });
  });
}
