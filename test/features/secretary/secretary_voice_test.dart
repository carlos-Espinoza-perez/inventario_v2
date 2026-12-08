import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/features/secretary/voice/secretary_transcriber.dart';
import 'package:inventario_v2/features/secretary/voice/secretary_tts.dart';

void main() {
  group('toSpeakable', () {
    test('quita negritas, viñetas y encabezados', () {
      const md = '## Stock\n\n- **Camisa Apolo**: 8 unidades\n- *Gorra*: 2';
      expect(toSpeakable(md), 'Stock. Camisa Apolo: 8 unidades. Gorra: 2.');
    });

    test('lee montos en córdobas sin separador de miles', () {
      expect(toSpeakable('Saldo: **C\$ 3,379.00**'), 'Saldo: 3379 córdobas.');
      expect(
        toSpeakable('Pagó C\$ 2,301.50 hoy'),
        'Pagó 2301 córdobas con 50 centavos hoy.',
      );
      expect(toSpeakable('Abono de C\$1'), 'Abono de 1 córdoba.');
    });

    test('no toca guiones bajos dentro de palabras ni números sueltos', () {
      expect(toSpeakable('codigo_barra 12,5'), 'codigo_barra 12,5.');
      expect(toSpeakable('Vendiste 1,250 piezas'), 'Vendiste 1250 piezas.');
    });
  });

  test('joinSegments une tramos con un espacio', () {
    expect(SecretaryTranscriber.joinSegments('', 'hola'), 'hola');
    expect(
      SecretaryTranscriber.joinSegments('quiero ver ', ' el stock'),
      'quiero ver el stock',
    );
    expect(SecretaryTranscriber.joinSegments('hola', ''), 'hola');
  });
}
