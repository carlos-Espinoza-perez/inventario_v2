# Endurecimiento de seguridad (rama `security/hardening`)

Solo Android. iOS queda fuera por ahora.

## Lo que ya hace esta rama
- Android: sin backup de datos (`allowBackup=false` + reglas), sin tráfico en claro, `targetSdk 36`, sin permisos Bluetooth, la compilación de release en CI falla si faltan las llaves de firma.
- CI (`release.yml`): sin imprimir `key.properties`, `.env` vacío en el APK, configuración por `--dart-define-from-file`, ofuscación + símbolos como artefacto, SHA-256 del APK en `version.json`.
- Sesión de Supabase en el Keystore (se migra sola desde SharedPreferences).
- Login sin conexión: solo usuarios activos y con límite de intentos (4 libres, luego 30 s, 1, 2, 4… hasta 15 min).
- La app ya no guarda el hash ni el PIN de los demás usuarios.
- Cierre de sesión resistente a falta de internet; borra el historial del asistente.
- Logs: sin logcat en release, correos/tokens/contraseñas enmascarados.
- Actualizador: solo APK de los releases de este repo por https, con SHA-256 obligatorio; se apaga con `--dart-define=UPDATER_ENABLED=false` (build de Play).
- Permisos: pantalla clara si se niega cámara/micrófono, con acceso a Ajustes.
- Perfil: política de privacidad (`https://www.cespinoza.dev/privacidad`, hay que publicarla) y solicitud de eliminación de cuenta.
- `openai-proxy` autenticado, con modelos permitidos, topes y cuota diaria.

## Pendiente de hacer a mano (fuera del código)
1. **Rotar** la `service_role` y la llave de OpenAI y la contraseña expuesta: los releases v1.0.0–v1.0.4 son públicos y las contienen.
2. Borrar los APK de esos releases y pasar el repositorio a privado (o limpiar el historial).
3. Aplicar en Supabase (en este orden, primero en staging):
   - `supabase/migrations/20261209000001_ai_quota.sql`
   - `supabase/migrations/20261209000002_account_deletion_requests.sql`
   - desplegar la función: `supabase functions deploy openai-proxy`
   - secretos opcionales: `OPENAI_ALLOWED_MODELS` (debe incluir el modelo que usa la app), `OPENAI_MAX_TOKENS_CAP`, `AI_DAILY_REQUEST_LIMIT`.
4. Publicar la página `/privacidad` en cespinoza.dev.
5. Revisar las políticas RLS reales (los usuarios no deben poder cambiar su propio `rol_id`) y, cuando la app esté actualizada en todos los teléfonos, aplicar `supabase/proposed/` (ver su README).
6. Secretos de GitHub para el release: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `OPENAI_MODEL` y las llaves de firma.

## Dependencias
Se actualizó `supabase_flutter` 2.12.4 → 2.16, `flutter_secure_storage` y `bcrypt` (parches).
No se tocó `camera` (la versión nueva trae una dependencia Android inexistente en Maven), ni `sqlite3_flutter_libs` (descontinuado; migrar a `sqlite3` con hooks es un cambio mayor aparte), ni `permission_handler` 11→13 ni otros saltos mayores.
