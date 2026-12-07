/// Formatos de fecha en espaÃ±ol sin depender de `initializeDateFormatting`.
class EsDate {
  EsDate._();

  static const _dias = ['lunes', 'martes', 'miÃ©rcoles', 'jueves', 'viernes', 'sÃ¡bado', 'domingo'];
  static const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  static String _pad(int n) => n.toString().padLeft(2, '0');

  /// "domingo 31 may"
  static String diaLargo(DateTime d) => '${_dias[d.weekday - 1]} ${d.day} ${_meses[d.month - 1]}';

  /// "31 may"
  static String corta(DateTime d) => '${d.day} ${_meses[d.month - 1]}';

  /// "31 may, 15:32"
  static String cortaHora(DateTime d) => '${corta(d)}, ${_pad(d.hour)}:${_pad(d.minute)}';

  /// "31 may 2026"
  static String completa(DateTime d) => '${corta(d)} ${d.year}';

  /// "15:32"
  static String hora(DateTime d) => '${_pad(d.hour)}:${_pad(d.minute)}';
}
