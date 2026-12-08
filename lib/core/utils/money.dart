import 'package:intl/intl.dart';

/// Formato único de montos de la app: córdobas (C$).
///
/// Usa separador de miles con coma y punto decimal, como en el resto de la
/// interfaz: `C$ 1,250.00`.
abstract final class Money {
  static const symbol = 'C\$ ';

  /// Formateador completo con 2 decimales.
  static final NumberFormat full = NumberFormat.currency(
    locale: 'en_US',
    symbol: symbol,
    decimalDigits: 2,
  );

  /// Formateador compacto para cifras grandes en espacios chicos (`C$ 14.2K`).
  static final NumberFormat compactFormat = NumberFormat.compactCurrency(
    locale: 'en_US',
    symbol: symbol,
  );

  static String format(num value) => full.format(value);

  static String compact(num value) => compactFormat.format(value);
}
