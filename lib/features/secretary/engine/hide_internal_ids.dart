/// Quita de un texto para el usuario los IDs internos (UUID) que el modelo
/// a veces copia de las herramientas, como "Carlos (ID: 6b48…)".
library;

final _uuid = RegExp(
  r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
);

// "(ID: uuid)", "(id uuid)", "[uuid]" y similares, con el espacio previo.
final _wrapped = RegExp(
  r'\s*[\(\[]\s*(?:ID|Id|id)?\s*[:#]?\s*' + _uuidSrc + r'\s*[\)\]]',
);

// "ID: uuid" o "id uuid" sueltos, sin paréntesis.
final _labeled = RegExp(r'\b(?:ID|Id|id)\s*[:#]?\s*' + _uuidSrc);

const _uuidSrc =
    r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}';

String hideInternalIds(String text) {
  if (!_uuid.hasMatch(text)) return text;
  return text
      .replaceAll(_wrapped, '')
      .replaceAll(_labeled, '')
      .replaceAll(_uuid, '')
      .replaceAllMapped(RegExp(r'[ \t]+([,.;:])'), (m) => m[1]!)
      .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
      .replaceAll(RegExp(r'[ \t]+$', multiLine: true), '');
}
