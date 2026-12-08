import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/auth/presentation/screens/access_denied_screen.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/producto_provider.dart';
import 'package:inventario_v2/features/inventory/presentation/screens/category_tree_screen.dart';
import 'package:inventario_v2/features/secretary/presentation/providers/chat_sessions_provider.dart';
import 'package:inventario_v2/features/secretary/presentation/screens/chat_sessions_screen.dart';

final _now = DateTime(2026, 12, 7, 10, 30);

Categoria _cat(String id, String nombre, {String? padre}) => Categoria(
  id: id,
  createdAt: _now,
  updatedAt: _now,
  syncStatus: 'synced',
  empresaId: 'e1',
  nombre: nombre,
  categoriaPadreId: padre,
  especificacionJson: null,
  usuarioRegistroId: null,
  estado: true,
  fechaEliminacion: null,
);

final _categorias = [
  _cat('c1', 'Ropa'),
  _cat('c2', 'Camisas', padre: 'c1'),
  _cat('c3', 'Calzado'),
];

final _sessions = [
  ChatSession(
    id: 's1',
    createdAt: _now,
    updatedAt: _now,
    syncStatus: 'synced',
    empresaId: 'e1',
    usuarioId: 'u1',
    title: 'Stock de camisas azules en bodega central',
    summary: null,
    status: 'active',
    lastMessageAt: _now,
    messageCount: 6,
    metadataJson: null,
  ),
];

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final router = GoRouter(
      initialLocation: '/r',
      routes: [
        GoRoute(path: '/r', builder: (_, _) => screen),
        GoRoute(
          path: '/dashboard',
          builder: (_, _) => const Scaffold(body: Text('inicio')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          listCategoriasAllProvider.overrideWith(
            (_) => Stream.value(_categorias),
          ),
          listaProductosProvider.overrideWith((_) => Stream.value(const [])),
          chatSessionsProvider.overrideWith((_) => Stream.value(_sessions)),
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

  testWidgets('acceso denegado vuelve al inicio', (tester) async {
    await pump(tester, const AccessDeniedScreen());
    expect(find.text('Acceso restringido'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ad_volver')));
    await tester.pumpAndSettle();
    expect(find.text('inicio'), findsOneWidget);
  });

  testWidgets('árbol de categorías: KPIs y subcategorías', (tester) async {
    await pump(tester, const CategoryTreeScreen());
    expect(find.byKey(const ValueKey('ct_kpi_categorias')), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // 2 categorías principales
    expect(find.text('3 en total'), findsOneWidget);
    await tester.tap(find.text('Ropa'));
    await tester.pumpAndSettle();
    expect(find.text('Camisas'), findsOneWidget);
  });

  testWidgets('conversaciones: lista y botón nueva', (tester) async {
    await pump(tester, const ChatSessionsScreen());
    expect(find.byKey(const ValueKey('cs_sesion_s1')), findsOneWidget);
    expect(find.textContaining('6 mensajes'), findsOneWidget);
    expect(find.byKey(const ValueKey('cs_nueva')), findsOneWidget);
  });

  final screens = <String, Widget>{
    'acceso denegado': const AccessDeniedScreen(),
    'árbol de categorías': const CategoryTreeScreen(),
    'conversaciones': const ChatSessionsScreen(),
  };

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
