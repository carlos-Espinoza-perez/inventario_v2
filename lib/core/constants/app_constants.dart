import 'package:flutter_dotenv/flutter_dotenv.dart';

class AppConstants {
  // Evitamos instanciar la clase
  AppConstants._();

  // Valores de --dart-define / --dart-define-from-file (builds de release).
  // `String.fromEnvironment` solo se resuelve con literales, por eso uno a uno.
  static const _defUrl = String.fromEnvironment('SUPABASE_URL');
  static const _defAnon = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const _defModel = String.fromEnvironment('OPENAI_MODEL');
  static const _defTemp = String.fromEnvironment('OPENAI_TEMPERATURE');
  static const _defMaxTokens = String.fromEnvironment('OPENAI_MAX_TOKENS');
  static const _defReact = String.fromEnvironment(
    'ASSISTANT_MAX_REACT_ITERATIONS',
  );
  static const _defHistory = String.fromEnvironment('ASSISTANT_HISTORY_TURNS');

  /// Actualizador interno por APK. Para el build de Google Play se compila
  /// con `--dart-define=UPDATER_ENABLED=false` (Play no permite instalar
  /// APKs fuera de la tienda).
  static const updaterEnabled = bool.fromEnvironment(
    'UPDATER_ENABLED',
    defaultValue: true,
  );

  /// Política de privacidad (la misma del sitio web).
  static const privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: 'https://www.cespinoza.dev/privacidad',
  );

  // dart-define tiene prioridad; el .env solo sirve en desarrollo local.
  static String _read(String defined, String key) => defined.isNotEmpty
      ? defined
      : (dotenv.isInitialized ? (dotenv.maybeGet(key) ?? '') : '');

  // Credenciales de Supabase
  static String get supabaseUrl {
    final v = _read(_defUrl, 'SUPABASE_URL');
    return v.isNotEmpty ? v : _throwMissingEnvVar('SUPABASE_URL');
  }

  static String get supabaseAnonKey {
    final v = _read(_defAnon, 'SUPABASE_ANON_KEY');
    return v.isNotEmpty ? v : _throwMissingEnvVar('SUPABASE_ANON_KEY');
  }

  // OpenAI — Secretario IA
  // La API key ya no viaja en la app: las llamadas pasan por la Edge Function
  // openai-proxy, que guarda la key como secreto del servidor.
  static String get openAiProxyUrl => '$supabaseUrl/functions/v1/openai-proxy';

  static String get openAiModel {
    final v = _read(_defModel, 'OPENAI_MODEL');
    return v.isNotEmpty ? v : 'gpt-4o-mini';
  }

  static double get openAiTemperature =>
      double.tryParse(_read(_defTemp, 'OPENAI_TEMPERATURE')) ?? 0.2;

  static int get openAiMaxTokens =>
      int.tryParse(_read(_defMaxTokens, 'OPENAI_MAX_TOKENS')) ?? 1024;

  static int get assistantMaxReactIterations =>
      int.tryParse(_read(_defReact, 'ASSISTANT_MAX_REACT_ITERATIONS')) ?? 6;

  static int get assistantHistoryTurns =>
      int.tryParse(_read(_defHistory, 'ASSISTANT_HISTORY_TURNS')) ?? 12;

  static String _throwMissingEnvVar(String key) {
    throw Exception(
      'Variable de entorno $key no encontrada. Usa un archivo .env '
      '(desarrollo) o --dart-define-from-file (release).',
    );
  }
}
