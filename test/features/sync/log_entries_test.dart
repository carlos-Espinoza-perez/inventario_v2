import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/sync/presentation/providers/log_entries_provider.dart';

void main() {
  test('parseLogText agrupa repeticiones y separa título y detalle', () {
    const text = '''Archivo: /data/app.log
[2026-12-07T10:48:00.000] [INFO ] Aplicación iniciada
[2026-12-07T10:50:00.000] [ERROR] No se pudo iniciar sesión | ERROR: Sin conexión
#0 main (file.dart:1)
[2026-12-07T10:50:30.000] [ERROR] No se pudo iniciar sesión | ERROR: Sin conexión
''';
    final logs = parseLogText(text);

    expect(logs.entries, hasLength(2));
    final error = logs.entries.first;
    expect(error.level, LogEntryLevel.error);
    expect(error.title, 'No se pudo iniciar sesión');
    expect(error.description, 'Sin conexión');
    expect(error.count, 2);
    expect(logs.total, 3);
    expect(logs.errors, 2);
    expect(logs.errorsOn(DateTime(2026, 12, 7)), 2);
    expect(logs.errorsOn(DateTime(2026, 12, 6)), 0);
    expect(logs.entries.last.title, 'Aplicación iniciada');
  });

  test('EsDate.hace y diaHora', () {
    final now = DateTime(2026, 12, 7, 12, 0);
    expect(EsDate.hace(now, now: now), 'hace un momento');
    expect(
      EsDate.hace(now.subtract(const Duration(minutes: 2)), now: now),
      'hace 2 min',
    );
    expect(
      EsDate.hace(now.subtract(const Duration(hours: 3)), now: now),
      'hace 3 h',
    );
    expect(
      EsDate.diaHora(DateTime(2026, 12, 7, 11, 4), now: now),
      'hoy, 11:04',
    );
    expect(
      EsDate.diaHora(DateTime(2026, 12, 6, 9, 0), now: now),
      'ayer, 09:00',
    );
    expect(EsDate.diaLargo(DateTime(2026, 12, 9)), 'miércoles 9 dic');
  });

  test('cleanLogTitle quita etiquetas y adornos', () {
    expect(
      cleanLogTitle('[AutoSync] === Push Inmediato Finalizado con Éxito ==='),
      'Push Inmediato Finalizado con Éxito',
    );
    expect(
      cleanLogTitle('[AutoSync] === SINCRONIZACIÓN COMPLETA FINALIZADA ==='),
      'Sincronización completa finalizada',
    );
    expect(
      cleanLogTitle('[Sync][Pull] 1 filas sincronizadas'),
      '1 filas sincronizadas',
    );
  });
}
