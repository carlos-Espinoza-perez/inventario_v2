import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/report/presentation/cash_flow_report_screen.dart';
import 'package:inventario_v2/features/report/presentation/financial_report_screen.dart';
import 'package:inventario_v2/features/report/presentation/inventory_report_screen.dart';
import 'package:inventario_v2/features/report/presentation/receivables_report_screen.dart';
import 'package:inventario_v2/features/report/presentation/sales_report_screen.dart';

final _now = DateTime.now();

final _sales = SalesReportModel(
  ventasPorDia: [100, 0, 250.5, 0, 0, 0, 0],
  totalSemana: 350.5,
  ventasPorCategoria: {'Ropa': 300, 'Calzado': 50.5},
  gananciaPorProducto: [
    {'nombre': 'Pantalón Levi', 'ganancia': 120.0},
  ],
);

final _inventory = InventoryReportModel(
  valorTotal: 15000,
  totalItems: 12,
  criticos: 1,
  medios: 2,
  saludables: 9,
  lowStock: [
    LowStockItem(
      nombre: 'Camisa azul',
      sku: 'CA-1',
      cantidadActual: 0,
      stockMinimo: 5,
    ),
    LowStockItem(
      nombre: 'Gorra negra',
      sku: 'GO-2',
      cantidadActual: 3,
      stockMinimo: 5,
    ),
  ],
);

final _clients = [
  ReceivableClientDrift(
    clientId: 'c1',
    name: 'María López',
    totalDebt: 80,
    lastPaymentDate: null,
    ventasCount: 1,
  ),
  ReceivableClientDrift(
    clientId: 'c2',
    name: 'Pedro Ruiz',
    totalDebt: 250,
    lastPaymentDate: _now,
    ventasCount: 2,
  ),
];

final _audits = [
  CashAuditDrift(
    sessionId: 's0',
    openedAt: _now,
    closedAt: null,
    totalVentas: 0,
    totalEfectivo: 0,
    diferencia: 0,
    estado: 'abierta',
  ),
  CashAuditDrift(
    sessionId: 's1',
    openedAt: _now.subtract(const Duration(days: 1)),
    closedAt: _now,
    totalVentas: 500,
    totalEfectivo: 500,
    diferencia: 0,
    estado: 'cerrada',
  ),
  CashAuditDrift(
    sessionId: 's2',
    openedAt: _now.subtract(const Duration(days: 2)),
    closedAt: _now,
    totalVentas: 300,
    totalEfectivo: 280,
    diferencia: -20,
    estado: 'cerrada',
  ),
];

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
    double textScale = 1,
    FinancialReportDrift financial = const FinancialReportDrift(
      ingresos: 1000,
      costoVenta: 600,
      gastosOperativos: 100,
    ),
    List<ReceivableClientDrift>? clients,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/r',
      routes: [
        GoRoute(path: '/r', builder: (_, _) => screen),
        for (final p in ['/sales', '/cash-register-detail/:id'])
          GoRoute(
            path: p,
            builder: (_, s) => Scaffold(body: Text('ruta ${s.uri}')),
          ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          salesReportProvider.overrideWith((_) async => _sales),
          inventoryReportProvider.overrideWith((_) async => _inventory),
          financialReportProvider.overrideWith((_) async => financial),
          receivablesProvider.overrideWith((_) async => clients ?? _clients),
          receivablesCollectedProvider.overrideWith((_) async => 0),
          cashAuditProvider.overrideWith((_) async => _audits),
          currentBodegaProvider.overrideWith((_) async => null),
        ],
        child: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final screens = <String, Widget>{
    'ventas': const SalesReportScreen(),
    'inventario': const InventoryReportScreen(),
    'finanzas': const FinancialReportScreen(),
    'por cobrar': const ReceivablesReportScreen(),
    'cierres': const CashFlowReportScreen(),
  };

  testWidgets('ventas: total, promedio y categorías en C\$', (tester) async {
    await pump(tester, const SalesReportScreen());
    expect(find.text('C\$ 350.50'), findsOneWidget);
    expect(
      find.text('2 días con ventas · promedio C\$ 175.25'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Pantalón Levi'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('C\$ 120.00'), findsOneWidget);
  });

  testWidgets('finanzas: estado de resultados cuadra', (tester) async {
    await pump(tester, const FinancialReportScreen());
    expect(find.text('Margen 30.0%'), findsOneWidget);
    expect(find.text('C\$ 400.00'), findsOneWidget); // ganancia bruta
    expect(find.text('C\$ 300.00'), findsNWidgets(2)); // neta: tarjeta + fila
  });

  testWidgets('finanzas: mes sin ventas muestra estado vacío', (tester) async {
    await pump(
      tester,
      const FinancialReportScreen(),
      financial: const FinancialReportDrift(
        ingresos: 0,
        costoVenta: 0,
        gastosOperativos: 0,
      ),
    );
    expect(find.text('Sin movimientos este mes'), findsOneWidget);
  });

  testWidgets('inventario: valor, salud y productos por reponer', (
    tester,
  ) async {
    await pump(tester, const InventoryReportScreen());
    expect(find.text('C\$ 15,000.00'), findsOneWidget);
    expect(
      find.text('2 productos'),
      findsOneWidget,
    ); // stock bajo = productos por reponer
    await tester.scrollUntilVisible(
      find.text('Gorra negra'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Agotado'), findsOneWidget);
    expect(find.text('3 und'), findsOneWidget);
  });

  testWidgets('por cobrar: total y clientes ordenados por saldo', (
    tester,
  ) async {
    await pump(tester, const ReceivablesReportScreen());
    expect(find.text('C\$ 330.00'), findsOneWidget);
    final pedro = tester.getTopLeft(find.text('Pedro Ruiz')).dy;
    final maria = tester.getTopLeft(find.text('María López')).dy;
    expect(pedro < maria, isTrue);
    await tester.tap(find.text('Pedro Ruiz'));
    await tester.pumpAndSettle();
    expect(find.text('ruta /sales'), findsOneWidget);
  });

  testWidgets('por cobrar: sin deudas', (tester) async {
    await pump(tester, const ReceivablesReportScreen(), clients: const []);
    expect(find.text('Sin cuentas pendientes'), findsOneWidget);
  });

  testWidgets('cierres: porcentaje cuadradas, faltante y detalle', (
    tester,
  ) async {
    await pump(tester, const CashFlowReportScreen());
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('1 de 2'), findsOneWidget);
    expect(find.text('-C\$ 20.00'), findsWidgets); // acumulada y fila
    await tester.scrollUntilVisible(
      find.byKey(const Key('cf_turno_s2')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Faltante C\$ 20.00'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cf_turno_s2')));
    await tester.pumpAndSettle();
    expect(find.text('ruta /cash-register-detail/s2'), findsOneWidget);
  });

  for (final e in screens.entries) {
    testWidgets('${e.key}: accesibilidad y sin overflow a 320px / 200%', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pump(tester, e.value);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
      await pump(tester, e.value, size: const Size(320, 640), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
