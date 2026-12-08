import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/report/presentation/reports_dashboard_screen.dart';
import 'package:inventario_v2/features/sales/presentation/sales_dashboard_screen.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';

final _now = DateTime.now();

final _sales = [
  SalesListItemDrift(id: '#A1', fullId: 'a1', client: 'Consumidor final', date: _now, total: 120, status: 'Pagado', itemsCount: 2),
  SalesListItemDrift(id: '#A2', fullId: 'a2', client: 'María López', date: _now, total: 80, status: 'Pendiente', itemsCount: 1),
  SalesListItemDrift(id: '#A3', fullId: 'a3', client: 'Pedro Ruiz', date: _now.subtract(const Duration(days: 1)), total: 50, status: 'Anulado', itemsCount: 1),
];

const _emptyDashboard = DashboardState(
  montoTotalInventario: 0,
  montoTotalFiados: 0,
  ventasEnCurso: 0,
  gananciasEsperadas: 0,
  ventasDelDia: 0,
  stockBajo: 0,
  cajaAbierta: null,
  productosMasVendidos: [],
  ultimasTransacciones: [],
);

void main() {
  Future<void> pump(WidgetTester tester, Widget screen, String path,
      {List<SalesListItemDrift>? sales,
      Size size = const Size(390, 844),
      double textScale = 1}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: path, routes: [
      GoRoute(path: path, builder: (_, _) => screen),
      for (final p in ['/pos', '/cash-register', '/cash-register-history', '/sales-detail/:id',
        '/reports/sales', '/reports/inventory', '/reports/financial', '/reports/receivables', '/reports/cash-history'])
        GoRoute(path: p, builder: (_, s) => Scaffold(body: Text('ruta ${s.uri}'))),
      if (path != '/reports') GoRoute(path: '/reports', builder: (_, _) => const Scaffold()),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        salesListProvider.overrideWith((_) async => sales ?? _sales),
        dashboardProvider.overrideWith((_) async => _emptyDashboard),
        currentBodegaProvider.overrideWith((_) async => null),
        todayStatsProvider.overrideWith((_) async =>
            const ReportDashboardStatsDrift(ventasHoy: 200, utilidadHoy: 64.5)),
      ],
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
        child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
      ),
    ));
    await tester.pumpAndSettle();
  }

  group('Ventas', () {
    testWidgets('muestra resumen de hoy, agrupa por día y abre caja si está cerrada', (tester) async {
      await pump(tester, const SalesDashboardScreen(), '/sales');
      expect(find.text('Abrir caja para vender'), findsOneWidget);
      expect(find.text('HOY'), findsOneWidget);
      expect(find.text('AYER'), findsOneWidget);
      // Vendido este mes: la anulada no cuenta (120 + 80).
      expect(
        (tester.widget(find.byKey(const Key('sales_mes'))) as Text).data,
        'C\$ 200.00',
      );
      await tester.tap(find.byKey(const Key('sales_nueva_venta')));
      await tester.pumpAndSettle();
      expect(find.text('ruta /cash-register'), findsOneWidget);
    });

    testWidgets('filtra por estado y por búsqueda', (tester) async {
      await pump(tester, const SalesDashboardScreen(), '/sales');
      await tester.ensureVisible(find.byKey(const Key('sales_filter_Pendiente')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sales_filter_Pendiente')));
      await tester.pumpAndSettle();
      expect(find.text('María López'), findsOneWidget);
      expect(find.text('Consumidor final'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('sales_filter_Todos')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('sales_filter_Todos')));
      await tester.enterText(find.byKey(const Key('sales_search')), 'pedro');
      await tester.pumpAndSettle();
      expect(find.text('Pedro Ruiz'), findsOneWidget);
      expect(find.text('María López'), findsNothing);
    });

    testWidgets('abre detalle de venta', (tester) async {
      await pump(tester, const SalesDashboardScreen(), '/sales');
      await tester.tap(find.byKey(const Key('sale_a1')));
      await tester.pumpAndSettle();
      expect(find.text('ruta /sales-detail/a1'), findsOneWidget);
    });

    testWidgets('estado vacío', (tester) async {
      await pump(tester, const SalesDashboardScreen(), '/sales', sales: const []);
      expect(find.text('Aún no hay ventas'), findsOneWidget);
    });

    testWidgets('accesibilidad y sin overflow a 320px / 200%', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const SalesDashboardScreen(), '/sales');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
      await pump(tester, const SalesDashboardScreen(), '/sales', size: const Size(320, 640), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('Reportes', () {
    testWidgets('muestra KPIs de hoy y navega a cada reporte', (tester) async {
      await pump(tester, const ReportsDashboardScreen(), '/reports');
      expect(find.text('C\$ 200.00'), findsOneWidget);
      expect(find.text('C\$ 64.50'), findsOneWidget);
      await tester.tap(find.byKey(const Key('report_finanzas')));
      await tester.pumpAndSettle();
      expect(find.text('ruta /reports/financial'), findsOneWidget);
    });

    testWidgets('accesibilidad y sin overflow a 320px / 200%', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, const ReportsDashboardScreen(), '/reports');
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
      await pump(tester, const ReportsDashboardScreen(), '/reports', size: const Size(320, 640), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
