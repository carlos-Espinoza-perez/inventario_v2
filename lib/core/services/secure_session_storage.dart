import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Guarda la sesión de Supabase (access y refresh token) en el almacén
/// seguro de Android (Keystore) en lugar de SharedPreferences, donde queda en
/// texto plano.
///
/// Al abrir la app por primera vez con esta versión, si la sesión estaba en
/// SharedPreferences se mueve aquí y se borra de allá, así nadie tiene que
/// volver a iniciar sesión.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({
    required this.persistSessionKey,
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? const FlutterSecureStorage();

  /// Misma clave que usaba supabase_flutter: `sb-<proyecto>-auth-token`.
  final String persistSessionKey;
  final FlutterSecureStorage _storage;

  /// Clave que supabase_flutter calcula a partir de la URL del proyecto.
  static String keyForUrl(String supabaseUrl) =>
      'sb-${Uri.parse(supabaseUrl).host.split('.').first}-auth-token';

  @override
  Future<void> initialize() async {
    WidgetsFlutterBinding.ensureInitialized();
    await _migrateLegacy();
  }

  Future<void> _migrateLegacy() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(persistSessionKey);
      if (legacy == null) return;
      final current = await _storage.read(key: persistSessionKey);
      if (current == null) {
        await _storage.write(key: persistSessionKey, value: legacy);
      }
      await prefs.remove(persistSessionKey);
    } catch (_) {
      // Si la migración falla, el usuario solo vuelve a iniciar sesión.
    }
  }

  @override
  Future<bool> hasAccessToken() async =>
      (await _storage.read(key: persistSessionKey)) != null;

  @override
  Future<String?> accessToken() => _storage.read(key: persistSessionKey);

  @override
  Future<void> removePersistedSession() =>
      _storage.delete(key: persistSessionKey);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: persistSessionKey, value: persistSessionString);
}
