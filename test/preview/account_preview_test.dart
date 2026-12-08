// Renderiza pantallas de Cuenta/Admin a PNG para compararlas con el Figma.
// Solo corre con PREVIEW_OUT=<carpeta> en el entorno:
//   PREVIEW_OUT=build/preview flutter test test/preview
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/auth_admin_models.dart';
import 'package:inventario_v2/core/db/models/sesion_activa_drift.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/features/auth/presentation/screens/admin_hub_screen.dart';
import 'package:inventario_v2/features/auth/presentation/screens/role_management_screen.dart';
import 'package:inventario_v2/features/auth/presentation/screens/staff_management_screen.dart';
import 'package:inventario_v2/features/auth/presentation/screens/user_profile_screen.dart';
import 'package:inventario_v2/features/dashboard/presentation/widgets/top_app_bar_dashboard.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/sync/presentation/providers/log_entries_provider.dart';
import 'package:inventario_v2/features/sync/presentation/providers/sync_status_provider.dart';
import 'package:inventario_v2/features/sync/presentation/screens/log_viewer_screen.dart';
import 'package:inventario_v2/features/sync/presentation/screens/sync_status_screen.dart';

final _out = Platform.environment['PREVIEW_OUT'];
final _now = DateTime.now();

Usuario _user(String id, String nombre, String rol, {bool invited = false}) =>
    Usuario(
      id: id,
      createdAt: _now,
      updatedAt: _now,
      syncStatus: 'synced',
      empresaId: 'e1',
      rolId: rol,
      nombreCompleto: nombre,
      correo: '${nombre.split(' ').first.toLowerCase()}@empresa.com',
      passwordHash: invited ? null : 'x',
      estado: true,
    );

Role _role(String id, String nombre, {bool admin = false}) => Role(
  id: id,
  createdAt: _now,
  updatedAt: _now,
  syncStatus: 'synced',
  empresaId: 'e1',
  nombre: nombre,
  userAdmin: admin,
  estado: true,
);

Bodega _bodega(String id, String nombre) => Bodega(
  id: id,
  createdAt: _now,
  updatedAt: _now,
  syncStatus: 'synced',
  empresaId: 'e1',
  nombre: nombre,
  esPuntoVenta: true,
  estado: true,
);

AccesosRolData _acc(String rol, String code) => AccesosRolData(
  id: '$rol-$code',
  createdAt: _now,
  updatedAt: _now,
  syncStatus: 'synced',
  rolId: rol,
  codigoAcceso: code,
  estado: true,
);

final _staff = StaffAdminDataDrift(
  users: [_user('u1', 'Carlos Espinoza', 'r1')],
  roles: [_role('r1', 'Administrador', admin: true), _role('r2', 'Vendedor')],
  warehouses: [
    _bodega('b1', 'Pueblo Nuevo'),
    _bodega('b2', 'San Juan de Limay'),
  ],
  assignments: [
    BodegasUsuario(
      id: 'a1',
      createdAt: _now,
      updatedAt: _now,
      syncStatus: 'synced',
      usuarioId: 'u1',
      bodegaId: 'b1',
      estado: true,
    ),
  ],
);

final _roles = RoleManagementDataDrift(
  roles: _staff.roles,
  accesses: [
    for (final c in [
      'sale.read',
      'sale.create',
      'sale.update',
      'sale.delete',
      'product.read',
      'product.update',
      'warehouse.read',
      'category.read',
      'dashboard.read',
    ])
      _acc('r2', c),
  ],
);

const _sessionUser = SessionUserDrift(
  serverId: 'u1',
  empresaId: 'e1',
  rolId: 'r1',
  nombreCompleto: 'Carlos Espinoza',
  correo: 'correo@empresa.com',
  passwordHash: 'x',
  pinOffline: null,
  bodegaDefaultId: 'b1',
  estado: true,
);

class _FakeAuth extends AuthController {
  @override
  FutureOr<void> build() {}

  @override
  SessionUserDrift? get usuarioActual => _sessionUser;
}

class _FakeSync extends AutoSync {
  @override
  Future<SyncState> build() async =>
      SyncState(lastSync: _now.subtract(const Duration(minutes: 2)));
}

class _FakeReport extends SyncStatusReport {
  @override
  Future<List<TableSyncStats>> build() async => const [
    TableSyncStats(
      tableName: 'empresas',
      displayName: 'Empresas',
      total: 1,
      synced: 1,
      pending: 0,
      errors: 0,
    ),
    TableSyncStats(
      tableName: 'roles',
      displayName: 'Roles',
      total: 2,
      synced: 2,
      pending: 0,
      errors: 0,
    ),
    TableSyncStats(
      tableName: 'accesos_rol',
      displayName: 'Permisos de rol',
      total: 38,
      synced: 38,
      pending: 0,
      errors: 0,
    ),
    TableSyncStats(
      tableName: 'usuarios',
      displayName: 'Usuarios',
      total: 1,
      synced: 1,
      pending: 0,
      errors: 0,
    ),
    TableSyncStats(
      tableName: 'bodegas',
      displayName: 'Bodegas',
      total: 2,
      synced: 2,
      pending: 0,
      errors: 0,
    ),
  ];
}

String _ts(int h, int m) =>
    DateTime(_now.year, _now.month, _now.day, h, m).toIso8601String();

final _logText =
    '''
[${_ts(10, 47)}] [INFO ] Registro iniciado
[${_ts(10, 48)}] [INFO ] Aplicación iniciada
[${_ts(10, 50)}] [ERROR] No se pudo iniciar sesión | ERROR: No hay datos guardados para este usuario. Conéctate a internet para el primer inicio.
[${_ts(10, 50)}] [ERROR] No se pudo iniciar sesión | ERROR: No hay datos guardados para este usuario. Conéctate a internet para el primer inicio.
''';

Future<void> _loadFonts() async {
  final root =
      '${Platform.environment['FLUTTER_ROOT'] ?? 'C:/Users/cpesp/dev/flutter'}/bin/cache/artifacts/material_fonts';
  Future<ByteData> f(String n) async =>
      ByteData.sublistView(await File('$root/$n').readAsBytes());
  for (final family in ['Roboto', 'FlutterTest']) {
    final loader = FontLoader(family);
    for (final n in [
      'roboto-regular.ttf',
      'roboto-medium.ttf',
      'roboto-bold.ttf',
      'roboto-light.ttf',
    ]) {
      loader.addFont(f(n));
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(f('materialicons-regular.otf'));
  await icons.load();
}

void main() {
  final screens = <String, Widget Function()>{
    'a90_perfil': () => const UserProfileScreen(),
    'a91_sync': () => const SyncStatusScreen(),
    'a92_registro': () => const LogViewerScreen(),
    'a94_admin': () => const AdminHubScreen(),
    'a95_personal': () => const StaffManagementScreen(),
    'a98_roles': () => const RoleManagementScreen(),
  };

  setUpAll(() async {
    if (_out != null) await _loadFonts();
  });

  for (final entry in screens.entries) {
    testWidgets('preview ${entry.key}', skip: _out == null, (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final boundary = GlobalKey();

      final router = GoRouter(
        initialLocation: '/r',
        routes: [
          GoRoute(
            path: '/r',
            builder: (_, _) => Scaffold(
              appBar: const TopAppBarDashboard(location: '/r'),
              body: entry.value(),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuth.new),
              autoSyncProvider.overrideWith(_FakeSync.new),
              syncStatusReportProvider.overrideWith(_FakeReport.new),
              authorizationStateProvider.overrideWith(
                (_) async => const AuthorizationState(
                  user: _sessionUser,
                  role: 'admin',
                  permissions: {'*'},
                ),
              ),
              adminHubDataProvider.overrideWith((_) async => _staff),
              staffAdminDataProvider.overrideWith((_) async => _staff),
              roleManagementDataProvider.overrideWith((_) async => _roles),
              currentBodegaProvider.overrideWith(
                (_) async => _staff.warehouses.first,
              ),
              logEntriesProvider.overrideWith(
                (_) async => parseLogText(_logText),
              ),
            ],
            child: MaterialApp.router(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              routerConfig: router,
            ),
          ),
        ),
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      await tester.runAsync(() async {
        final ro =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await ro.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final file = File('$_out/${entry.key}.png');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes!.buffer.asUint8List());
      });
    });
  }
}
