/// Frena los intentos de contraseña sin conexión: tras unos cuantos fallos
/// seguidos de un mismo correo, hay que esperar cada vez más. Sin esto, quien
/// tiene el teléfono podría probar contraseñas sin límite contra el hash
/// guardado.
class OfflineLoginThrottle {
  OfflineLoginThrottle({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// Fallos permitidos antes de empezar a esperar.
  static const freeAttempts = 4;

  final Map<String, _Attempts> _byEmail = {};

  /// Segundos que faltan para poder intentar de nuevo (0 = ya se puede).
  int secondsToWait(String email) {
    final a = _byEmail[_key(email)];
    if (a == null || a.failures < freeAttempts) return 0;
    final wait = _waitFor(a.failures);
    final left = wait - _clock().difference(a.last).inSeconds;
    return left > 0 ? left : 0;
  }

  void recordFailure(String email) {
    final a = _byEmail.putIfAbsent(_key(email), () => _Attempts());
    a.failures++;
    a.last = _clock();
  }

  void recordSuccess(String email) => _byEmail.remove(_key(email));

  // 30 s, 1 min, 2 min, 4 min… con tope de 15 min.
  int _waitFor(int failures) {
    final steps = failures - freeAttempts;
    final secs = 30 * (1 << steps.clamp(0, 5));
    return secs > 900 ? 900 : secs;
  }

  String _key(String email) => email.trim().toLowerCase();
}

class _Attempts {
  int failures = 0;
  DateTime last = DateTime.fromMillisecondsSinceEpoch(0);
}
