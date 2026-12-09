import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/features/secretary/engine/hide_internal_ids.dart';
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

  group('hideInternalIds', () {
    test('quita IDs entre paréntesis de la lista de clientes', () {
      const txt =
          '- **Carlos** (ID: 7ba0ecb0-37cb-4a7e-9632-1a3865d466e8)\n'
          '- **Carlos Espinoza** (ID:\n6b48588c-24ee-422e-8d7c-2d1210a932e7)';
      expect(hideInternalIds(txt), '- **Carlos**\n- **Carlos Espinoza**');
    });

    test('quita IDs sueltos y deja el resto igual', () {
      expect(
        hideInternalIds(
          'Producto id: 6b48588c-24ee-422e-8d7c-2d1210a932e7, precio C\$ 520.00.',
        ),
        'Producto, precio C\$ 520.00.',
      );
      expect(hideInternalIds('Sin códigos aquí.'), 'Sin códigos aquí.');
    });

    test('toSpeakable no lee IDs', () {
      expect(
        toSpeakable('Carlos (ID: 7ba0ecb0-37cb-4a7e-9632-1a3865d466e8)'),
        isNot(contains('7ba0')),
      );
    });
  });
}
