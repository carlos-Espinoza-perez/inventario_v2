import 'dart:async';

import 'package:speech_to_text/speech_to_text.dart';

/// STT nativo para el secretario.
///
/// El reconocedor de Android corta solo tras ~1-2 s de silencio, ignorando
/// el `pauseFor` pedido. Para respetar la pausa configurada, cuando el motor
/// nativo termina antes de tiempo se reabre en el acto y se acumula el
/// texto: la frase solo se cierra tras [pauseFor] sin palabras nuevas, al
/// tocar el micrófono o al llegar a `listenFor`.
class SecretaryTranscriber {
  final SpeechToText _stt = SpeechToText();
  bool _available = false;
  Completer<String?>? _completer;

  Timer? _silenceTimer;
  Timer? _deadlineTimer;
  Timer? _restartTimer;

  Duration _pauseFor = const Duration(milliseconds: 1800);
  DateTime _deadline = DateTime.now();

  /// Texto ya cerrado por sesiones nativas anteriores.
  String _committed = '';

  /// Texto de la sesión nativa en curso.
  String _current = '';

  /// Cada reapertura del motor nativo invalida los resultados tardíos de la
  /// anterior.
  int _session = 0;
  bool _forceStop = false;

  /// Espera inicial antes de rendirse si el usuario no dice nada.
  static const _initialWait = Duration(seconds: 8);

  /// Parciales en vivo para el HUD.
  void Function(String partial)? onPartialResult;

  /// El motor nativo ya está grabando (la primera vez en cada [listen]):
  /// recién desde aquí se captan las palabras.
  void Function()? onReady;
  bool _readyNotified = false;

  /// Nivel de sonido (0-1 aprox) para animar el micrófono.
  void Function(double level)? onSoundLevel;

  Future<bool> initialize() async {
    if (_available) return true;
    _available = await _stt.initialize();
    return _available;
  }

  bool get isListening => _stt.isListening;

  String get _joined => joinSegments(_committed, _current);

  /// Une dos tramos de dictado con un solo espacio.
  static String joinSegments(String a, String b) {
    final left = a.trim();
    final right = b.trim();
    if (left.isEmpty) return right;
    if (right.isEmpty) return left;
    return '$left $right';
  }

  /// Escucha hasta [pauseFor] de silencio tras la última palabra o
  /// [listenFor] máximo. Devuelve el texto final o null si no se reconoció
  /// nada.
  Future<String?> listen({
    Duration pauseFor = const Duration(milliseconds: 1800),
    Duration listenFor = const Duration(seconds: 30),
  }) async {
    if (!await initialize()) return null;

    _cancelTimers();
    _completer = Completer<String?>();
    _pauseFor = pauseFor;
    _committed = '';
    _current = '';
    _forceStop = false;
    _readyNotified = false;
    _deadline = DateTime.now().add(listenFor);

    // SpeechToText es compartido: reasignamos los listeners en cada escucha.
    _stt.statusListener = (status) {
      if (status == 'listening' && !_readyNotified && !_isDone) {
        _readyNotified = true;
        onReady?.call();
      }
      if (status == 'done' || status == 'notListening') _onNativeEnd();
    };
    _stt.errorListener = (_) => _onNativeEnd();

    _armSilence(pauseFor > _initialWait ? pauseFor : _initialWait);
    _deadlineTimer = Timer(listenFor, _finish);

    final future = _completer!.future;
    await _startNative();
    return future;
  }

  Future<void> _startNative() async {
    if (_isDone) return;
    final session = ++_session;
    final remaining = _deadline.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      _finish();
      return;
    }
    try {
      await _stt.listen(
        onResult: (result) {
          if (session != _session || _isDone) return;
          final words = result.recognizedWords;
          if (words.trim().isNotEmpty && words != _current) {
            _current = words;
            _armSilence(_pauseFor);
            onPartialResult?.call(_joined);
          }
        },
        onSoundLevelChange: (level) =>
            onSoundLevel?.call((level / 10).clamp(0.0, 1.0)),
        listenFor: remaining,
        // El nativo igual corta antes; le pedimos lo máximo posible.
        pauseFor: _pauseFor + const Duration(seconds: 2),
        localeId: 'es_ES',
        listenOptions: SpeechListenOptions(
          cancelOnError: false,
          partialResults: true,
          listenMode: ListenMode.dictation,
        ),
      );
    } catch (_) {
      _onNativeEnd();
    }
  }

  /// El motor nativo se cerró: tras una gracia corta (llega el resultado
  /// final), se guarda lo dicho y se reabre si la pausa aún no venció.
  void _onNativeEnd() {
    if (_isDone) return;
    _restartTimer?.cancel();
    _restartTimer = Timer(const Duration(milliseconds: 300), () {
      if (_isDone) return;
      _committed = _joined;
      _current = '';
      _session++; // ignora resultados tardíos de la sesión cerrada
      if (_forceStop) {
        _finish();
      } else if (!_stt.isListening) {
        _startNative();
      }
    });
  }

  void _armSilence(Duration wait) {
    _silenceTimer?.cancel();
    _silenceTimer = Timer(wait, _finish);
  }

  bool get _isDone => _completer?.isCompleted ?? true;

  /// Fuerza el cierre de la frase actual (tap en el micrófono).
  Future<void> stopListening() async {
    _forceStop = true;
    if (_stt.isListening) {
      await _stt.stop();
      // Si el nativo no avisa, cerramos igual tras la gracia.
      _onNativeEnd();
    } else {
      _finish();
    }
  }

  void _finish() {
    if (_isDone) return;
    final text = _joined.trim();
    _cancelTimers();
    _session++;
    if (_stt.isListening) _stt.stop();
    _completer!.complete(text.isNotEmpty ? text : null);
  }

  void _cancelTimers() {
    _silenceTimer?.cancel();
    _deadlineTimer?.cancel();
    _restartTimer?.cancel();
  }

  void cancel() {
    _cancelTimers();
    _session++;
    _stt.cancel();
    if (!_isDone) _completer!.complete(null);
  }

  void dispose() => cancel();
}
