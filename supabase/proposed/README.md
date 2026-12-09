# Cambios de base de datos propuestos (NO se aplican solos)

Esta carpeta NO es leída por `supabase db push`. Cada archivo requiere
probarse primero en un proyecto de staging porque cambia lo que la app puede
leer.

## usuario_credenciales_privadas.sql

Cierra el hallazgo "los hashes bcrypt de contraseña y los PIN offline son
legibles por todos los usuarios de la misma empresa" (auditoría pre-producción
v2, punto 2.3).

Qué hace: quita a `authenticated` el permiso de leer las columnas
`password_hash` y `pin_offline` de `usuario` y agrega la función
`mi_credencial_offline()` para que cada usuario lea solo la suya.

Por qué no se aplicó junto con la app: PostgREST falla con "permission denied"
si una consulta pide `select=*` sobre una tabla con columnas sin permiso.
Antes de aplicarlo hay que:

1. Cambiar en la app todos los `select('*')`/`select()` sobre `usuario`
   (sincronización, `syncSupabaseUserToLocal`, `staff_account_repository`)
   por listas de columnas sin las credenciales, y leer la propia con
   `rpc('mi_credencial_offline')`.
2. Publicar esa versión de la app y esperar a que los teléfonos se actualicen
   (los APK anteriores dejarían de sincronizar usuarios al aplicar el SQL).
3. Probar el flujo completo en staging: registro de empresa, alta de
   empleado, login online, login offline, cambio de contraseña.
4. Aplicar el SQL en producción.

Mientras tanto la app ya NO guarda en el teléfono el hash ni el PIN de los
demás usuarios (solo los del usuario con sesión), pero el servidor todavía los
entrega.
