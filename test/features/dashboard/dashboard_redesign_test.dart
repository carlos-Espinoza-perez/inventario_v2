import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/dashboard_models.dart';
import 'package:inventario_v2/core/db/models/sesion_activa_drift.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/widgets/bottom_app_bar_dashboard.dart';
import 'package:inventario_v2/features/dashboard/presentation/widgets/content_view_dashboard.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';

const _user = SessionUserDrift(
  serverId: 'u1',
  empresaId: 'e1',
  rolId: 'r1',
  nombreCompleto: 'Usuario Demo',
  correo: null,
  passwordHash: null,
  pinOffline: null,
  bodegaDefaultId: null,
  estado: true,
);

AuthorizationState _auth(Set<String> perms, {String role = 'vendedor'}) =>
    AuthorizationState(user: _user, role: role, permissions: perms);

final _state = DashboardState(
  montoTotalInventario: 14160,
  montoTotalFiados: 3710,
  ventasEnCurso: 7010,
  gananciasEsperadas: 2294.23,
  ventasDelDia: 0,
  stockBajo: 3,
  cajaAbierta: CajaSesione(
    id: 'cs1',
    cajaId: 'c1',
    usuarioAperturaId: 'u1',
    fechaApertura: DateTime(2026, 5, 31, 15, 32),
    montoInicial: 0,
    totalVentasSistema: 0,
    totalEfectivoReal: 0,
    diferencia: 0,
    estadoSesion: 'abierta',
    createdAt: DateTime(2026, 5, 31),
    updatedAt: DateTime(2026, 5, 31),
    syncStatus: 'synced',
  ),
  productosMasVendidos: const [
    DashboardTopProduct(productoId: 'p1', nombre: 'Pantalón Jingo', cantidadVendida: 10, totalVendido: 5750),
  ],
  ultimasTransacciones: [
    TransactionItemModel(title: 'Venta', subtitle: 'Consumidor final', amount: 3120, isIncome: true, date: DateTime(2026, 6, 29, 20, 4)),
  ],
);

void main() {
  Future<GoRouter> pump(WidgetTester tester, AuthorizationState auth, DashboardState state,
      {Size size = const Size(390, 844), double textScale = 1}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/dashboard',
          builder: (_, _) => Scaffold(
            body: SingleChildScrollView(child: ContentViewDashboard(state: state)),
            bottomNavigationBar: const BottomAppBarDashboard(location: '/dashboard'),
          ),
        ),
        for (final p in ['/pos', '/sales', '/warehouse', '/reports', '/reports/inventory', '/reports/sales',
          '/cash-register', '/secretary', '/barcode-scanner', '/batch-entry/:id', '/warehouse-transfer/:id'])
          GoRoute(path: p, builder: (_, s) => Scaffold(body: Text('ruta ${s.uri}'))),
      ],
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authorizationStateProvider.overrideWith((_) async => auth),
        currentBodegaProvider.overrideWith((_) async => null),
      ],
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
        child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  final admin = _auth({}, role: 'admin');

  testWidgets('Inicio muestra caja, KPIs, más vendidos y movimientos (M11)', (tester) async {
    await pump(tester, admin, _state);
    for (final t in ['Nueva venta', 'Escanear', 'Entrada', 'Traslado', 'Caja abierta', 'En curso',
      'Ventas del turno', 'Ganancia estimada', 'Ver caja', 'Ventas de hoy', 'Sin ventas aún', 'Por cobrar',
      'Inventario', 'Valor al costo', 'Stock bajo', '3 productos', 'Más vendidos', 'Pantalón Jingo',
      '10 unidades', 'Últimos movimientos']) {
      expect(find.text(t), findsWidgets, reason: t);
    }
    expect(find.text('Desde 31 may, 15:32'), findsOneWidget);
  });

  testWidgets('caja cerrada ofrece "Abrir caja"', (tester) async {
    await pump(tester, admin, const DashboardState());
    expect(find.text('Caja cerrada'), findsOneWidget);
    expect(find.text('Abrir caja'), findsOneWidget);
    expect(find.text('Aún no hay movimientos'), findsOneWidget);
  });

  testWidgets('"Nueva venta" abre el POS y "Ver caja" la caja', (tester) async {
    final router = await pump(tester, admin, _state);
    await tester.tap(find.byKey(const Key('qa_nueva_venta')));
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/pos');
    router.go('/dashboard');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Ver caja'));
    await tester.tap(find.text('Ver caja'));
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/cash-register');
  });

  testWidgets('sin bodega, Entrada lleva a elegir bodega', (tester) async {
    final router = await pump(tester, admin, _state);
    await tester.tap(find.byKey(const Key('qa_entrada')));
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/warehouse');
  });

  testWidgets('permisos: un rol solo de ventas no ve acciones ni pestañas de inventario', (tester) async {
    await pump(tester, _auth({PermissionCode.saleRead, PermissionCode.saleCreate}), _state);
    expect(find.byKey(const Key('qa_nueva_venta')), findsOneWidget);
    expect(find.byKey(const Key('qa_entrada')), findsNothing);
    expect(find.byKey(const Key('qa_traslado')), findsNothing);
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final labels = nav.destinations.map((d) => (d as NavigationDestination).label).toList();
    expect(labels, ['Inicio', 'Ventas', 'Asistente']);
  });

  testWidgets('barra inferior: 5 pestañas para admin y navega a Reportes', (tester) async {
    final router = await pump(tester, admin, _state);
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.destinations.length, 5);
    expect(nav.selectedIndex, 0);
    await tester.tap(find.text('Reportes'));
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/reports');
  });

  test('la pestaña activa se deduce de la ruta', () {
    const paths = ['/dashboard', '/warehouse', '/sales', '/reports', '/secretary'];
    expect(BottomAppBarDashboard.indexFor('/product-detail/9', paths), 1);
    expect(BottomAppBarDashboard.indexFor('/pos', paths), 2);
    expect(BottomAppBarDashboard.indexFor('/cash-register-detail/1', paths), 2);
    expect(BottomAppBarDashboard.indexFor('/reports/sales', paths), 3);
    expect(BottomAppBarDashboard.indexFor('/secretary/history', paths), 4);
    expect(BottomAppBarDashboard.indexFor('/profile', paths), 0);
  });

  testWidgets('accesibilidad: área táctil, etiquetas y contraste', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester, admin, _state);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets('sin desbordes en 320 px y con texto al 200 %', (tester) async {
    await pump(tester, admin, _state, size: const Size(320, 640));
    expect(tester.takeException(), isNull);
    await pump(tester, admin, _state, textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
