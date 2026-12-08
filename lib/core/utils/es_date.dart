/// Formatos de fecha en español sin depender de `initializeDateFormatting`.
class EsDate {
  EsDate._();

  static const _dias = [
    'lunes',
    'martes',
    'miércoles',
    'jueves',
    'viernes',
    'sábado',
    'domingo',
  ];
  static const _meses = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  static String _pad(int n) => n.toString().padLeft(2, '0');

  /// "domingo 31 may"
  static String diaLargo(DateTime d) =>
      '${_dias[d.weekday - 1]} ${d.day} ${_meses[d.month - 1]}';

  /// "31 may"
  static String corta(DateTime d) => '${d.day} ${_meses[d.month - 1]}';

  /// "31 may, 15:32"
  static String cortaHora(DateTime d) =>
      '${corta(d)}, ${_pad(d.hour)}:${_pad(d.minute)}';

  /// "31 may 2026"
  static String completa(DateTime d) => '${corta(d)} ${d.year}';

  /// "15:32"
  static String hora(DateTime d) => '${_pad(d.hour)}:${_pad(d.minute)}';

  /// "hoy, 15:32" · "ayer, 15:32" · "31 may, 15:32"
  static String diaHora(DateTime d, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final hoy = DateTime(n.year, n.month, n.day);
    final dia = DateTime(d.year, d.month, d.day);
    final diff = hoy.difference(dia).inDays;
    if (diff == 0) return 'hoy, ${hora(d)}';
    if (diff == 1) return 'ayer, ${hora(d)}';
    return cortaHora(d);
  }

  /// "hace un momento" · "hace 2 min" · "hace 3 h" · "hace 2 días" · "31 may"
  static String hace(DateTime d, {DateTime? now}) {
    final diff = (now ?? DateTime.now()).difference(d);
    if (diff.inMinutes < 1) return 'hace un momento';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'hace ${diff.inHours} h';
    if (diff.inDays < 7) {
      return diff.inDays == 1 ? 'hace 1 día' : 'hace ${diff.inDays} días';
    }
    return corta(d);
  }
}
