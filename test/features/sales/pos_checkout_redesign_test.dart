import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/data/repositories/inventario_repository.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/warehouse_inventory_provider.dart';
import 'package:inventario_v2/features/sales/domain/use_cases/registrar_venta_use_case.dart';
import 'package:inventario_v2/features/sales/presentation/checkout_screen.dart';
import 'package:inventario_v2/features/sales/presentation/pos_screen.dart';

Bodega _bodega(String id, String nombre) => Bodega(
      id: id,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      syncStatus: 'synced',
      empresaId: 'e1',
      nombre: nombre,
      esPuntoVenta: true,
      estado: true,
    );

DashboardState _dash({required bool caja}) => DashboardState(
      montoTotalInventario: 0,
      montoTotalFiados: 0,
      ventasEnCurso: 0,
      gananciasEsperadas: 0,
      ventasDelDia: 0,
      stockBajo: 0,
      cajaAbierta: caja
          ? CajaSesione(
              id: 'cs1',
              cajaId: 'c1',
              usuarioAperturaId: 'u1',
              fechaApertura: DateTime(2026, 5, 31),
              montoInicial: 0,
              totalVentasSistema: 0,
              totalEfectivoReal: 0,
              diferencia: 0,
              estadoSesion: 'abierta',
              createdAt: DateTime(2026, 5, 31),
              updatedAt: DateTime(2026, 5, 31),
              syncStatus: 'synced',
            )
          : null,
      productosMasVendidos: const [],
      ultimasTransacciones: const [],
    );

final _inventory = <InventarioDTO>[
  InventarioDTO(productoId: 'p1', varianteId: 'v1', nombre: 'Camisa Apolo', sku: 'CA-L', talla: 'L',
      categoria: 'Ropa', stock: 5, precio: 380, costo: 200),
  InventarioDTO(productoId: 'p1', varianteId: 'v2', nombre: 'Camisa Apolo', sku: 'CA-S', talla: 'S',
      categoria: 'Ropa', stock: 3, precio: 400, costo: 200),
  InventarioDTO(productoId: 'p2', varianteId: 'v3', nombre: 'Pantalón Levi', sku: 'PL-S', talla: 'S',
      categoria: 'Ropa', stock: 2, precio: 520, costo: 380),
];

class _FakeRegistrarVenta implements RegistrarVentaUseCase {
  int calls = 0;
  @override
  Future<void> ejecutar({
    required List<Map<String, dynamic>> cartItems,
    required String nombreCliente,
    required String saleType,
    required double total,
    required double depositAmount,
    String? bodegaId,
    String? cajaSesionId,
  }) async {
    calls++;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
  final router = GoRouter(initialLocation: '/home', routes: [
    GoRoute(path: '/home', builder: (_, _) => const Scaffold(body: Text('home')), routes: [
      GoRoute(path: 'screen', builder: (_, _) => screen),
    ]),
  ]);
  await tester.pumpWidget(ProviderScope(
    overrides: overrides,
    child: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
      child: MaterialApp.router(theme: AppTheme.lightTheme, routerConfig: router),
    ),
  ));
  router.push('/home/screen');
  await tester.pumpAndSettle();
}

Future<void> _a11y(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

void main() {
  group('Punto de venta', () {
    final b1 = _bodega('b1', 'Pueblo nuevo');
    final b2 = _bodega('b2', 'San Juan');

    List<Override> posOverrides({bool caja = true, Bodega? selected}) => [
          dashboardProvider.overrideWith((_) async => _dash(caja: caja)),
          bodegaListProvider.overrideWith((_) => Stream.value([b1, b2])),
          if (selected != null) selectedBodegaProvider.overrideWith((_) => selected),
          warehouseInventoryProvider.overrideWith((_, _) => Stream.value(_inventory)),
        ];

    testWidgets('con caja cerrada invita a abrirla', (tester) async {
      await _pump(tester, const PosScreen(), overrides: posOverrides(caja: false));
      expect(find.text('La caja está cerrada'), findsOneWidget);
      expect(find.text('Abrir caja'), findsOneWidget);
    });

    testWidgets('pregunta la bodega cuando hay varias', (tester) async {
      await _pump(tester, const PosScreen(), overrides: posOverrides());
      expect(find.text('¿Desde qué bodega vas a vender?'), findsOneWidget);
      await tester.tap(find.text('San Juan'));
      await tester.pumpAndSettle();
      expect(find.text('Vendiendo desde San Juan'), findsOneWidget);
    });

    testWidgets('agrupa variantes por producto y filtra por SKU', (tester) async {
      await _pump(tester, const PosScreen(), overrides: posOverrides(selected: b1));
      expect(find.text('Camisa Apolo'), findsOneWidget);
      expect(find.text('C\$ 380.00'), findsOneWidget); // precio mínimo
      expect(find.text('8 uds'), findsOneWidget); // stock sumado
      await tester.enterText(find.byKey(const Key('pos_search')), 'pl-s');
      await tester.pumpAndSettle();
      expect(find.text('Pantalón Levi'), findsOneWidget);
      expect(find.text('Camisa Apolo'), findsNothing);
      expect(find.byKey(const Key('pos_cobrar')), findsNothing); // carrito vacío
    });

    testWidgets('lo agotado va al final y se marca', (tester) async {
      final inv = [
        InventarioDTO(productoId: 'p0', varianteId: 'v0', nombre: 'Agotado A', sku: 'AA',
            talla: 'M', categoria: 'Ropa', stock: 0, precio: 0, costo: 0),
        ..._inventory,
      ];
      await _pump(tester, const PosScreen(), overrides: [
        ...posOverrides(selected: b1),
        warehouseInventoryProvider.overrideWith((_, _) => Stream.value(inv)),
      ]);
      expect(find.text('Agotado'), findsOneWidget);
      final yAgotado = tester.getTopLeft(find.text('Agotado A')).dy;
      final yLevi = tester.getTopLeft(find.text('Pantalón Levi')).dy;
      expect(yAgotado, greaterThan(yLevi));
    });

    testWidgets('accesibilidad y sin overflow a 320px / 200%', (tester) async {
      final h = tester.ensureSemantics();
      await _pump(tester, const PosScreen(), overrides: posOverrides(selected: b1));
      await _a11y(tester);
      h.dispose();
      await _pump(tester, const PosScreen(),
          overrides: posOverrides(selected: b1), size: const Size(320, 640), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });

  group('Cobro', () {
    final cart = [
      {'id': 'p1', 'variantId': 'v1', 'sku': 'CA-L', 'name': 'Camisa Apolo', 'size': 'L', 'color': null,
        'price': 380.0, 'qty': 2, 'stock': 5.0},
      {'id': 'p2', 'variantId': 'v3', 'sku': 'PL-S', 'name': 'Pantalón Levi', 'size': 'General', 'color': null,
        'price': 520.0, 'qty': 1, 'stock': 2.0},
    ];
    Widget screen() => CheckoutScreen(cartItems: cart, subtotal: 1280, tax: 0, total: 1280);

    testWidgets('contado muestra total y botón con el monto', (tester) async {
      await _pump(tester, screen());
      expect(find.text('Productos (3)'), findsOneWidget);
      expect(find.text('C\$ 760.00'), findsOneWidget); // 2 × 380
      expect(find.text('Cobrar C\$ 1,280.00'), findsOneWidget);
    });

    testWidgets('fiado calcula saldo pendiente con abono', (tester) async {
      await _pump(tester, screen());
      await tester.tap(find.text('Fiado'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('checkout_abono')), '280');
      await tester.pumpAndSettle();
      expect(find.text('Saldo pendiente'), findsOneWidget);
      expect(find.text('C\$ 1,000.00'), findsOneWidget);
      expect(find.text('Registrar fiado'), findsOneWidget);
    });

    testWidgets('doble toque registra la venta una sola vez', (tester) async {
      final fake = _FakeRegistrarVenta();
      await _pump(tester, screen(),
          overrides: [registrarVentaUseCaseProvider.overrideWithValue(fake)]);
      final btn = find.byKey(const Key('checkout_confirmar'));
      await tester.tap(btn);
      await tester.tap(btn, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(fake.calls, 1);
      expect(find.text('Venta registrada'), findsOneWidget);
      await tester.tap(find.byKey(const Key('checkout_listo')));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('accesibilidad y sin overflow a 320px / 200%', (tester) async {
      final h = tester.ensureSemantics();
      await _pump(tester, screen());
      await _a11y(tester);
      h.dispose();
      await _pump(tester, screen(), size: const Size(320, 640), textScale: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
