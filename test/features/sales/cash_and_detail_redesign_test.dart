import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/cash_models.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/sales/presentation/cash_register_detail_screen.dart';
import 'package:inventario_v2/features/sales/presentation/cash_register_history_screen.dart';
import 'package:inventario_v2/features/sales/presentation/cash_register_screen.dart';
import 'package:inventario_v2/features/sales/presentation/sale_detail_screen.dart';

final _t = DateTime(2026, 6, 29, 9, 0);

CajaSesione _sesion({
  String id = 'cs1',
  String estado = 'cerrada',
  double diferencia = 0,
  double real = 1500,
}) =>
    CajaSesione(
      id: id,
      cajaId: 'c1',
      usuarioAperturaId: 'u1',
      fechaApertura: _t,
      fechaCierre: estado == 'abierta' ? null : _t.add(const Duration(hours: 9)),
      montoInicial: 500,
      totalVentasSistema: 1200,
      totalEfectivoReal: real,
      diferencia: diferencia,
      estadoSesion: estado,
      createdAt: _t,
      updatedAt: _t,
      syncStatus: 'synced',
    );

DashboardState _dash(CajaSesione? caja) => DashboardState(
      montoTotalInventario: 0,
      montoTotalFiados: 0,
      ventasEnCurso: 0,
      gananciasEsperadas: 400,
      ventasDelDia: 0,
      stockBajo: 0,
      cajaAbierta: caja,
      productosMasVendidos: const [],
      ultimasTransacciones: const [],
    );

CajaMovimientosExtra _gasto(String id, String motivo, double monto) => CajaMovimientosExtra(
      id: id,
      createdAt: _t.add(const Duration(hours: 2)),
      updatedAt: _t,
      syncStatus: 'synced',
      cajaSesionId: 'cs1',
      tipo: 'gasto',
      motivo: motivo,
      monto: monto,
      estado: true,
    );

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  List<Override> overrides = const [],
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final router = GoRouter(initialLocation: '/s', routes: [
    GoRoute(path: '/s', builder: (_, _) => screen),
    for (final p in ['/cash-register-history', '/sales-detail/:id'])
      GoRoute(path: p, builder: (_, s) => Scaffold(body: Text('ruta ${s.uri}'))),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
      child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _a11yAndOverflow(
  WidgetTester tester,
  Widget screen,
  List<Override> overrides,
) async {
  final h = tester.ensureSemantics();
  await _pump(tester, screen, overrides: overrides);
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
  h.dispose();
  await _pump(tester, screen,
      overrides: overrides, size: const Size(320, 640), textScale: 2);
  expect(tester.takeException(), isNull);
}

void main() {
  group('Caja', () {
    List<Override> abierta() => [
          dashboardProvider.overrideWith((_) async => _dash(_sesion(estado: 'abierta'))),
          gastosActivosProvider.overrideWith((_, _) async => [_gasto('g1', 'Almuerzo', 100)]),
          ventasEfectivoProvider.overrideWith((_, _) async => 900),
          ventasCreditoProvider.overrideWith((_, _) async => 300),
          costoVentasProvider.overrideWith((_, _) async => 700),
        ];

    testWidgets('cerrada ofrece abrir y ver cortes', (tester) async {
      await _pump(tester, const CashRegisterScreen(),
          overrides: [dashboardProvider.overrideWith((_) async => _dash(null))]);
      expect(find.text('La caja está cerrada'), findsOneWidget);
      expect(find.byKey(const Key('cash_abrir')), findsOneWidget);
      expect(find.byKey(const Key('cash_corte')), findsNothing);
    });

    testWidgets('abierta calcula efectivo esperado = inicial + ventas − gastos', (tester) async {
      await _pump(tester, const CashRegisterScreen(), overrides: abierta());
      expect(find.text('C\$ 1,300.00'), findsOneWidget); // 500 + 900 − 100
      await tester.scrollUntilVisible(find.text('Almuerzo'), 200,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Almuerzo'), findsOneWidget);
      expect(find.text('C\$ 300.00'), findsNWidgets(2)); // ganancia neta 400 − 100 y fiado 300
      expect(find.byKey(const Key('cash_corte')), findsOneWidget);
    });

    testWidgets('gasto sin monto válido no se guarda', (tester) async {
      await _pump(tester, const CashRegisterScreen(), overrides: abierta());
      await tester.enterText(find.byKey(const Key('cash_gasto_motivo')), 'Taxi');
      await tester.scrollUntilVisible(find.byKey(const Key('cash_gasto_guardar')), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cash_gasto_guardar')));
      await tester.pump();
      expect(find.text('Ingresa un monto valido'), findsOneWidget);
    });

    testWidgets('accesibilidad y 200% (abierta)', (tester) async {
      await _a11yAndOverflow(tester, const CashRegisterScreen(), abierta());
    });
  });

  group('Detalle de venta', () {
    SaleDetailDrift fiado({double pagado = 200}) => SaleDetailDrift(
          venta: Venta(
            id: 'abcdef1234567890',
            createdAt: _t,
            updatedAt: _t,
            syncStatus: 'synced',
            empresaId: 'e1',
            clienteId: 'cl1',
            usuarioId: 'u1',
            cajaSesionId: 'cs1',
            tipoVenta: 'credito',
            estadoPago: 'pendiente',
            totalVenta: 1000,
            totalPagado: pagado,
            saldoPendiente: 1000 - pagado,
            fechaVenta: _t,
            estado: true,
          ),
          cliente: Cliente(
            id: 'cl1',
            createdAt: _t,
            updatedAt: _t,
            syncStatus: 'synced',
            empresaId: 'e1',
            nombre: 'María López',
            montoCreditoMaximo: 0,
            saldoDeudorActual: 0,
            estado: true,
          ),
          items: const [
            SaleDetailItemDrift(detalleId: 'd1', productoId: 'p1', productoVarianteId: 'v1',
                nombre: 'Camisa Apolo', sku: 'CA-L', talla: 'L', color: null, cantidad: 2,
                precioUnitario: 500, descuento: 0, subtotal: 1000, costoHistoricoCompra: 200),
          ],
          pagos: [
            if (pagado > 0)
              SalePaymentDrift(id: 'pg1', fecha: _t, monto: pagado, metodoPago: 'efectivo', referencia: null),
          ],
        );

    testWidgets('fiado muestra total de línea, saldo y botón de abono', (tester) async {
      await _pump(tester, const SaleDetailScreen(saleId: 'abcdef1234567890'),
          overrides: [saleDetailProvider.overrideWith((_, _) async => fiado())]);
      expect(find.text('Total de la venta'), findsOneWidget);
      expect(find.text('Pendiente de pago'), findsOneWidget);
      expect(find.text('María López'), findsOneWidget);
      expect(find.text('2 × C\$ 500.00'), findsOneWidget);
      expect(find.text('SKU CA-L'), findsOneWidget);
      expect(find.text('Saldo C\$ 800.00'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('sale_bar_saldo'))).data,
        'C\$ 800.00',
      );
      expect(find.byKey(const Key('sale_abonar')), findsOneWidget);
    });

    testWidgets('abono mayor al saldo muestra error en el campo', (tester) async {
      await _pump(tester, const SaleDetailScreen(saleId: 'abcdef1234567890'),
          overrides: [saleDetailProvider.overrideWith((_, _) async => fiado())]);
      await tester.tap(find.byKey(const Key('sale_abonar')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('abono_monto')), '900');
      await tester.tap(find.byKey(const Key('abono_guardar')));
      await tester.pumpAndSettle();
      expect(find.textContaining('hasta C\$ 800.00'), findsOneWidget);
      await tester.tap(find.byKey(const Key('abono_todo')));
      await tester.pump();
      expect(find.text('800.00'), findsOneWidget);
      expect(find.text('Guardar abono · C\$ 800.00'), findsOneWidget);
      // Nuevo saldo con abono completo queda en cero.
      expect(
        find.descendant(
          of: find.byKey(const Key('abono_nuevo_saldo')),
          matching: find.text('C\$ 0.00'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('pagada no muestra botón de abono', (tester) async {
      await _pump(tester, const SaleDetailScreen(saleId: 'abcdef1234567890'),
          overrides: [saleDetailProvider.overrideWith((_, _) async => fiado(pagado: 1000))]);
      expect(find.text('Pagada'), findsOneWidget);
      expect(find.byKey(const Key('sale_abonar')), findsNothing);
    });

    testWidgets('accesibilidad y 200%', (tester) async {
      await _a11yAndOverflow(tester, const SaleDetailScreen(saleId: 'abcdef1234567890'),
          [saleDetailProvider.overrideWith((_, _) async => fiado())]);
    });
  });

  group('Cortes', () {
    final extra = <Override>[
      cajaUsuariosProvider.overrideWith((_) async => {'u1': 'Carlos'}),
      currentBodegaProvider.overrideWith((_) async => null),
    ];
    final sesiones = [
      _sesion(id: 'a', estado: 'abierta'),
      _sesion(id: 'b'),
      _sesion(id: 'c', diferencia: -50, real: 1450),
      _sesion(id: 'd', diferencia: 20, real: 1520),
    ];

    testWidgets('historial marca cuadrada, faltante y sobrante', (tester) async {
      await _pump(tester, const CashRegisterHistoryScreen(),
          overrides: [historialCajasProvider.overrideWith((_) async => sesiones), ...extra]);
      expect(find.text('En curso'), findsOneWidget);
      expect(find.text('Cuadrado'), findsOneWidget);
      expect(find.text('EN CURSO'), findsOneWidget);
      expect(find.text('Turno abierto'), findsOneWidget);
      expect(find.text('C\$ 1,450.00 contado'), findsOneWidget);
      expect(find.textContaining('Carlos'), findsWidgets);
      expect(find.text('Faltante C\$ 50.00'), findsOneWidget);
      expect(find.text('Sobrante C\$ 20.00'), findsOneWidget);
    });

    CashSessionDetailDrift detalle() => CashSessionDetailDrift(
          sesion: _sesion(diferencia: -50, real: 1450),
          cajeroNombre: 'Carlos',
          ventasEfectivo: 1100,
          ventasCreditoPendiente: 300,
          gastosTotales: 100,
          gananciaEstimada: 350,
          efectivoEsperado: 1500,
          movimientos: [
            CashExtraMovementView(id: 'm1', tipo: 'gasto', motivo: 'Almuerzo', monto: 100,
                fecha: _t, referenciaVentaId: null, usuarioRegistroId: null, syncStatus: 'synced'),
          ],
          ventas: [
            SalesListItemDrift(id: '#V1', fullId: 'v1', client: 'Consumidor final', date: _t,
                total: 1100, status: 'Pagado', itemsCount: 2),
          ],
        );

    testWidgets('detalle cuadra esperado contra contado', (tester) async {
      await _pump(tester, const CashRegisterDetailScreen(sessionId: 'cs1'),
          overrides: [cashRegisterDetailProvider.overrideWith((_, _) async => detalle()), ...extra]);
      expect(find.text('Faltante C\$ 50.00'), findsOneWidget);
      expect(find.text('C\$ 1,500.00'), findsOneWidget); // esperado
      expect(find.text('-C\$ 50.00'), findsOneWidget); // diferencia
      expect(find.text('Responsable'), findsOneWidget);
      expect(find.text('9 h 0 min'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Consumidor final'), 200);
      await tester.tap(find.text('Consumidor final'));
      await tester.pumpAndSettle();
      expect(find.text('ruta /sales-detail/v1'), findsOneWidget);
    });

    testWidgets('accesibilidad y 200% (historial)', (tester) async {
      await _a11yAndOverflow(tester, const CashRegisterHistoryScreen(),
          [historialCajasProvider.overrideWith((_) async => sesiones), ...extra]);
    });

    testWidgets('accesibilidad y 200% (detalle)', (tester) async {
      await _a11yAndOverflow(tester, const CashRegisterDetailScreen(sessionId: 'cs1'),
          [cashRegisterDetailProvider.overrideWith((_, _) async => detalle()), ...extra]);
    });
  });
}
