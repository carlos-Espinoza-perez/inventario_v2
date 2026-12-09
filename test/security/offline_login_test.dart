import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/utils/offline_login_throttle.dart';
import 'package:inventario_v2/core/utils/password_hasher.dart';
import 'package:inventario_v2/features/auth/data/repositories/auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../integration/secretary_test_env.dart';

void main() {
  group('OfflineLoginThrottle', () {
    test('deja 4 fallos libres y luego pide esperar cada vez más', () {
      var now = DateTime(2026, 1, 1, 12);
      final t = OfflineLoginThrottle(clock: () => now);
      for (var i = 0; i < 4; i++) {
        expect(t.secondsToWait('a@b.c'), 0);
        t.recordFailure('a@b.c');
      }
      expect(t.secondsToWait('a@b.c'), 30);
      now = now.add(const Duration(seconds: 31));
      expect(t.secondsToWait('a@b.c'), 0);
      t.recordFailure('a@b.c');
      expect(t.secondsToWait('a@b.c'), 60);
    });

    test('el correo no distingue mayúsculas y el éxito reinicia', () {
      final t = OfflineLoginThrottle(clock: () => DateTime(2026));
      for (var i = 0; i < 4; i++) {
        t.recordFailure(' A@B.C ');
      }
      expect(t.secondsToWait('a@b.c'), greaterThan(0));
      t.recordSuccess('a@b.c');
      expect(t.secondsToWait('a@b.c'), 0);
    });
  });

  group('signInOffline', () {
    late SecretaryTestEnv env;
    late AuthRepository repo;
    const correo = 'test@laprueba.local';
    const clave = 'Clave-Segura-1';

    setUp(() async {
      env = SecretaryTestEnv();
      await env.setUp();
      await (env.db.update(
        env.db.usuarios,
      )..where((t) => t.id.equals(SecretaryTestEnv.usuarioId))).write(
        UsuariosCompanion(
          passwordHash: Value(PasswordHasher.hashPassword(clave)),
        ),
      );
      repo = AuthRepository(
        SupabaseClient('https://ejemplo.supabase.co', 'anon-key-de-prueba'),
        env.db,
      );
      AuthRepository.offlineThrottle.recordSuccess(correo);
    });

    tearDown(() => env.tearDown());

    test('entra con la contraseña correcta', () async {
      await repo.signInOffline(correo, clave);
    });

    test('rechaza a un usuario desactivado', () async {
      await (env.db.update(env.db.usuarios)
            ..where((t) => t.id.equals(SecretaryTestEnv.usuarioId)))
          .write(const UsuariosCompanion(estado: Value(false)));
      expect(
        () => repo.signInOffline(correo, clave),
        throwsA(isA<Exception>()),
      );
    });

    test('rechaza a un usuario eliminado', () async {
      await (env.db.update(env.db.usuarios)
            ..where((t) => t.id.equals(SecretaryTestEnv.usuarioId)))
          .write(UsuariosCompanion(fechaEliminacion: Value(DateTime.now())));
      expect(
        () => repo.signInOffline(correo, clave),
        throwsA(isA<Exception>()),
      );
    });

    test('bloquea tras repetir contraseñas incorrectas', () async {
      for (var i = 0; i < OfflineLoginThrottle.freeAttempts; i++) {
        await expectLater(
          repo.signInOffline(correo, 'mala'),
          throwsA(predicate((e) => '$e'.contains('incorrecta'))),
        );
      }
      await expectLater(
        repo.signInOffline(correo, clave),
        throwsA(predicate((e) => '$e'.contains('Demasiados intentos'))),
      );
    });
  });
}
