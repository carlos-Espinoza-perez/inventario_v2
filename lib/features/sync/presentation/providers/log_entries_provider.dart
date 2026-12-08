import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/services/app_logger.dart';

enum LogEntryLevel { error, warning, info }

/// Un evento del registro ya agrupado: mensajes iguales y seguidos se cuentan
/// como uno solo ("2 veces").
class LogEntry {
  LogEntry({
    required this.level,
    required this.time,
    required this.title,
    required this.description,
    required this.raw,
    this.count = 1,
  });

  final LogEntryLevel level;
  final DateTime? time;
  final String title;
  final String? description;
  final String raw;
  int count;

  bool get isError => level == LogEntryLevel.error;
}

class LogEntries {
  const LogEntries({required this.entries, required this.rawText});

  /// Más recientes primero.
  final List<LogEntry> entries;
  final String rawText;

  int get total => entries.fold(0, (a, e) => a + e.count);
  int get errors =>
      entries.where((e) => e.isError).fold(0, (a, e) => a + e.count);

  int errorsOn(DateTime day) => entries
      .where(
        (e) =>
            e.isError &&
            e.time != null &&
            e.time!.year == day.year &&
            e.time!.month == day.month &&
            e.time!.day == day.day,
      )
      .fold(0, (a, e) => a + e.count);
}

final _tagRe = RegExp(r'^(\[[^\]]+\]\s*)+');
final _decoRe = RegExp(r'^[=\-*\s]+|[=\-*\s]+$');

/// Quita etiquetas técnicas ("[AutoSync]") y adornos ("=== … ===") y pasa a
/// oración los mensajes escritos en mayúsculas.
String cleanLogTitle(String raw) {
  var t = raw.replaceFirst(_tagRe, '').replaceAll(_decoRe, '').trim();
  if (t.isEmpty) return raw.trim();
  final letters = t.replaceAll(RegExp(r'[^A-Za-zÁÉÍÓÚÑáéíóúñ]'), '');
  if (letters.length > 3 && letters == letters.toUpperCase()) {
    t = t[0] + t.substring(1).toLowerCase();
  }
  return t;
}

final _lineRe = RegExp(r'^\[([^\]]+)\]\s+\[(\w+)\s*\]\s?(.*)$');

/// Convierte el texto del registro (`[fecha] [NIVEL] mensaje | ERROR: …`)
/// en eventos legibles. Las líneas sin encabezado (trazas) se suman al
/// detalle técnico del evento anterior.
LogEntries parseLogText(String text) {
  final parsed = <LogEntry>[];
  for (final line in text.split('\n')) {
    if (line.trim().isEmpty) continue;
    final m = _lineRe.firstMatch(line);
    if (m == null) {
      if (parsed.isNotEmpty) {
        final last = parsed.removeLast();
        parsed.add(
          LogEntry(
            level: last.level,
            time: last.time,
            title: last.title,
            description: last.description,
            raw: '${last.raw}\n$line',
          ),
        );
      }
      continue;
    }
    final levelName = m.group(2)!.toUpperCase();
    final level = switch (levelName) {
      'ERROR' || 'CRITICAL' => LogEntryLevel.error,
      'WARN' || 'WARNING' => LogEntryLevel.warning,
      _ => LogEntryLevel.info,
    };
    final body = m.group(3)!.trim();
    final sep = body.indexOf(' | ERROR: ');
    final title = cleanLogTitle(sep >= 0 ? body.substring(0, sep) : body);
    final description = sep >= 0 ? body.substring(sep + 10) : null;
    parsed.add(
      LogEntry(
        level: level,
        time: DateTime.tryParse(m.group(1)!),
        title: title.isEmpty ? 'Evento sin mensaje' : title,
        description: description,
        raw: line,
      ),
    );
  }

  // Agrupa repeticiones consecutivas.
  final grouped = <LogEntry>[];
  for (final e in parsed) {
    final prev = grouped.isEmpty ? null : grouped.last;
    if (prev != null &&
        prev.level == e.level &&
        prev.title == e.title &&
        prev.description == e.description) {
      prev.count++;
      grouped[grouped.length - 1] = LogEntry(
        level: e.level,
        time: e.time ?? prev.time,
        title: e.title,
        description: e.description,
        raw: e.raw,
        count: prev.count,
      );
    } else {
      grouped.add(e);
    }
  }

  return LogEntries(entries: grouped.reversed.toList(), rawText: text);
}

final logEntriesProvider = FutureProvider.autoDispose<LogEntries>((ref) async {
  final text = await AppLogger().getLogs();
  return parseLogText(text);
});
