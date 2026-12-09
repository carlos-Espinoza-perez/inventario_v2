import 'package:flutter_tts/flutter_tts.dart';

import '../engine/hide_internal_ids.dart';

/// TTS del secretario. Igual al del assistant viejo pero con velocidad
/// configurable desde las preferencias (AiPreferences.ttsRate).
class SecretaryTts {
  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  double _rate = 1.0;

  void Function()? onSpeakComplete;

  Future<void> initialize() async {
    if (_initialized) return;
    await _tts.setLanguage('es-ES');
    await _applyRate();
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
    _tts.setCompletionHandler(() => onSpeakComplete?.call());
    _initialized = true;
  }

  /// [rate] en escala de preferencias: 1.0 = normal. El plugin usa ~0.5 como
  /// velocidad natural en Android, así que se mapea proporcionalmente.
  Future<void> setRate(double rate) async {
    _rate = rate.clamp(0.5, 2.0);
    if (_initialized) await _applyRate();
  }

  Future<void> _applyRate() => _tts.setSpeechRate(0.5 * _rate);

  Future<void> speak(String text) async {
    await initialize();
    await _tts.stop();
    await _tts.speak(_speakShort(toSpeakable(text)));
  }

  Future<void> stop() => _tts.stop();

  void dispose() {
    _tts.stop();
  }

  // Las respuestas largas se cortan en la última oración completa que
  // entra en el límite: el detalle queda en pantalla.
  String _speakShort(String text) {
    const maxChars = 320;
    if (text.length <= maxChars) return text;
    final head = text.substring(0, maxChars);
    final idx = [
      '. ',
      '! ',
      '? ',
    ].map(head.lastIndexOf).fold<int>(-1, (a, b) => a > b ? a : b);
    if (idx > 40) return head.substring(0, idx + 1);
    return '${head.substring(0, head.lastIndexOf(' '))}…';
  }
}

/// Convierte el markdown del chat en texto para leer en voz alta: sin
/// asteriscos, viñetas ni encabezados, y con montos en córdobas legibles.
String toSpeakable(String text) {
  var out = hideInternalIds(text);
  // Enlaces [texto](url) → texto.
  out = out.replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (m) => m[1]!);
  // Código, negritas, cursivas y tachados.
  out = out.replaceAll(RegExp(r'`+'), '');
  out = out.replaceAll(RegExp(r'\*+|__+|~~'), '');
  out = out.replaceAllMapped(
    RegExp(r'(^|\s)_(\S[^_]*\S|\S)_(?=\s|$|[.,;:!?])'),
    (m) => '${m[1]}${m[2]}',
  );
  // Montos: "C$ 2,301.50" → "2301 córdobas con 50 centavos".
  out = out.replaceAllMapped(RegExp(r'C\$\s?(\d[\d,]*)(?:\.(\d{1,2}))?'), (m) {
    final entero = m[1]!.replaceAll(',', '');
    final cent = int.tryParse((m[2] ?? '0').padRight(2, '0')) ?? 0;
    final unidad = entero == '1' ? 'córdoba' : 'córdobas';
    return cent == 0 ? '$entero $unidad' : '$entero $unidad con $cent centavos';
  });
  // Separadores de miles que el TTS en español lee como decimales.
  out = out.replaceAllMapped(RegExp(r'(\d),(?=\d{3}(\D|$))'), (m) => m[1]!);
  final lines = <String>[];
  for (var line in out.split('\n')) {
    line = line
        .replaceFirst(RegExp(r'^\s*#{1,6}\s*'), '')
        .replaceFirst(RegExp(r'^\s*>\s?'), '')
        .replaceFirst(RegExp(r'^\s*([-•+]|\d+[.)])\s+'), '')
        .replaceAll('|', ' ')
        .trim();
    if (line.isEmpty || RegExp(r'^[-=_\s]+$').hasMatch(line)) continue;
    // Cada línea se lee como una pausa.
    if (!RegExp(r'[.!?:;,]$').hasMatch(line)) line = '$line.';
    lines.add(line);
  }
  return lines.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}
