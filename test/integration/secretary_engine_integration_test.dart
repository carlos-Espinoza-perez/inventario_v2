import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/exceptions/dao_exceptions.dart';
import 'package:inventario_v2/features/secretary/data/entity_resolver.dart';
import 'package:inventario_v2/features/secretary/data/tools/tool_executor.dart';
import 'package:inventario_v2/features/secretary/data/tools/tool_result.dart';
import 'package:inventario_v2/features/secretary/domain/models/assistant_operational_context.dart';
import 'package:inventario_v2/features/secretary/drafts/draft_engine.dart';
import 'package:inventario_v2/features/secretary/drafts/draft_tools.dart';
import 'package:inventario_v2/features/secretary/presentation/providers/draft_provider.dart';

import 'secretary_test_env.dart';

/// Integración del motor del Secretario IA contra la base de datos real
/// (Drift en memoria, negocio sembrado). Sin red ni LLM: valida resolución
/// de productos, tools de consulta, borradores y transacciones completas.
void main() {
  late SecretaryTestEnv env;

  setUp(() async {
    env = SecretaryTestEnv();
    await env.setUp();
  });

  tearDown(() => env.tearDown());

  group('A. EntityResolver (catálogo real)', () {
    test('nombre exacto resuelve el producto', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveProduct(
        'Pantalon Jeans',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isResolved, isTrue);
      expect(result.selected!.id, SecretaryTestEnv.prodPantalonId);
    });

    test('"gorra" es ambiguo entre roja y azul', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveProduct(
        'gorra',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isAmbiguous, isTrue);
      expect(result.candidates.length, greaterThanOrEqualTo(2));
    });

    test('plural coloquial "pantalones" resuelve el único pantalón', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveProduct(
        'pantalones',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isResolved, isTrue);
      expect(result.selected!.id, SecretaryTestEnv.prodPantalonId);
    });

    test('plural "gorras" mantiene la ambigüedad (roja y azul)', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveProduct(
        'gorras',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isAmbiguous, isTrue);
      expect(result.candidates.length, greaterThanOrEqualTo(2));
    });

    test('plural con atributo "gorras rojas" resuelve la Gorra Roja', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveProduct(
        'gorras rojas',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isResolved, isTrue);
      expect(result.selected!.id, SecretaryTestEnv.prodGorraRojaId);
    });

    test('producto inexistente devuelve notFound', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveProduct(
        'taladro industrial xyz',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isNotFound, isTrue);
    });

    test('cliente por nombre parcial resuelve', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveClient(
        'Maria',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isResolved, isTrue);
      expect(result.selected!.id, SecretaryTestEnv.clienteMariaId);
    });

    test('cliente con error de ortografía resuelve (Lopes → Lopez)', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveClient(
        'maría lopes',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isResolved, isTrue);
      expect(result.selected!.id, SecretaryTestEnv.clienteMariaId);
    });

    test('cliente inexistente sigue sin resolver', () async {
      final resolver = EntityResolver(env.db);
      final result = await resolver.resolveClient(
        'Ramiro Gutierrez',
        empresaId: SecretaryTestEnv.empresaId,
      );
      expect(result.isNotFound, isTrue);
    });
  });

  group('B. Tools de consulta (mismas que usa el LLM)', () {
    ToolExecutor executor() => env.container.read(toolExecutorProvider);

    test('stock de un producto en la bodega activa', () async {
      final result = await executor().execute(
        toolId: 'inventory.getStockPorBodega',
        params: {'productoId': SecretaryTestEnv.prodGorraRojaId},
        operationalContext: env.context,
      );
      expect(result.isSuccess, isTrue, reason: result.errorMessage ?? '');
      expect(result.toContext().toString(), contains('50'));
    });

    test('listado de stock omite productos en cero', () async {
      final result = await executor().execute(
        toolId: 'inventory.getStockPorBodega',
        params: {},
        operationalContext: env.context,
      );
      expect(result.isSuccess, isTrue);
      final texto = result.toContext().toString();
      expect(texto, contains('Gorra Roja'));
      expect(texto, isNot(contains('Camisa Blanca'))); // stock 0
    });

    test('precio del producto', () async {
      final result = await executor().execute(
        toolId: 'inventory.getPrecioProducto',
        params: {'productoId': SecretaryTestEnv.prodGorraRojaId},
        operationalContext: env.context,
      );
      expect(result.isSuccess, isTrue);
      expect(result.toContext().toString(), contains('8'));
    });

    test('ventas del día suman las 3 ventas sembradas', () async {
      final result = await executor().execute(
        toolId: 'sales.getVentasDelDia',
        params: {},
        operationalContext: env.context,
      );
      expect(result.isSuccess, isTrue);
      expect(
        (result.data as Map)['totalVentas'],
        SecretaryTestEnv.totalVentasHoy,
      );
    });

    test('estado de caja: abierta con la sesión sembrada', () async {
      final result = await executor().execute(
        toolId: 'sales.getEstadoCaja',
        params: {},
        operationalContext: env.context,
      );
      expect(result.isSuccess, isTrue);
      final data = result.data as Map;
      expect(data['cajaAbierta'], isTrue);
      expect(data['sesionId'], SecretaryTestEnv.cajaSesionId);
    });

    test('bodega fuera del alcance del usuario se bloquea', () async {
      final contextoRestringido = AssistantOperationalContext(
        empresaId: SecretaryTestEnv.empresaId,
        usuarioId: SecretaryTestEnv.usuarioId,
        rolId: SecretaryTestEnv.rolId,
        permisos: const [],
        selectedWarehouseId: SecretaryTestEnv.bodegaCentralId,
        allowedWarehouses: const [
          AssistantWarehouse(
            id: SecretaryTestEnv.bodegaCentralId,
            nombre: 'Bodega Central',
          ),
        ],
      );
      final result = await executor().execute(
        toolId: 'inventory.getStockPorBodega',
        params: {
          'productoId': SecretaryTestEnv.prodZapatoId,
          'bodegaId': SecretaryTestEnv.bodegaSurId, // no permitida
        },
        operationalContext: contextoRestringido,
      );
      expect(result.status, ToolResultStatus.error);
      expect(result.errorMessage, contains('acceso'));
    });

    test('sin bodega seleccionada pide aclaración en vez de fallar', () async {
      final sinBodega = AssistantOperationalContext(
        empresaId: SecretaryTestEnv.empresaId,
        usuarioId: SecretaryTestEnv.usuarioId,
        rolId: SecretaryTestEnv.rolId,
        permisos: const [],
        allowedWarehouses: const [
          AssistantWarehouse(
            id: SecretaryTestEnv.bodegaCentralId,
            nombre: 'Bodega Central',
          ),
        ],
      );
      final result = await executor().execute(
        toolId: 'inventory.getStockPorBodega',
        params: {'productoId': SecretaryTestEnv.prodGorraRojaId},
        operationalContext: sinBodega,
      );
      expect(result.needsUserInput, isTrue);
    });
  });

  group('C. Ingreso de productos (borrador → movimiento real)', () {
    DraftEngine engine() => env.container.read(draftEngineProvider);

    test('flujo completo: dictado mixto, corrección y ejecución', () async {
      final draft = await engine().createDraft(
        draftType: 'entrada',
        bodegaId: SecretaryTestEnv.bodegaCentralId,
        descripcion: 'Compra al proveedor',
      );

      // 3 ítems: resuelto con costo, ambiguo, desconocido.
      final items = await engine().addItems(
        draftId: draft.id,
        rawItems: const [
          RawDraftItem(
            nombre: 'Pantalon Jeans',
            cantidad: 12,
            costoUnitario: 10,
          ),
          RawDraftItem(nombre: 'gorra', cantidad: 5),
          RawDraftItem(nombre: 'producto fantasma', cantidad: 3),
        ],
        context: env.context,
      );

      expect(items[0].status, 'ready');
      expect(items[0].unitCost, 10);
      expect(items[1].status, 'needs_review');
      expect(items[1].candidatesJson, isNotNull);
      expect(items[2].status, 'needs_review');

      // No se puede ejecutar con pendientes.
      expect(await engine().validate(draft.id), isNotEmpty);

      // El usuario resuelve la gorra (elige la roja) y quita el fantasma.
      await engine().updateItem(
        items[1].id,
        productoId: SecretaryTestEnv.prodGorraRojaId,
        resolvedName: 'Gorra Roja',
      );
      await engine().removeItem(items[2].id);
      expect(await engine().validate(draft.id), isEmpty);

      final stockPantalonAntes = await env.stockDe(
        SecretaryTestEnv.prodPantalonId,
        SecretaryTestEnv.bodegaCentralId,
      );

      await engine().execute(draft.id, env.context);

      // El movimiento existe y el stock subió exactamente lo dictado.
      final movimientos = await env.db.select(env.db.movimientos).get();
      expect(movimientos, hasLength(1));
      expect(
        await env.stockDe(
          SecretaryTestEnv.prodPantalonId,
          SecretaryTestEnv.bodegaCentralId,
        ),
        stockPantalonAntes + 12,
      );
      expect(
        await env.stockDe(
          SecretaryTestEnv.prodGorraRojaId,
          SecretaryTestEnv.bodegaCentralId,
        ),
        55, // 50 + 5
      );

      final actualizado = await env.db.secretaryDao.getDraftById(draft.id);
      expect(actualizado!.status, 'executed');
    });

    test('reenviar el carrito no duplica ítems ya agregados', () async {
      final draft = await engine().createDraft(
        draftType: 'entrada',
        bodegaId: SecretaryTestEnv.bodegaCentralId,
      );
      await engine().addItems(
        draftId: draft.id,
        rawItems: const [RawDraftItem(nombre: 'Gorra Azul', cantidad: 1)],
        context: env.context,
        skipDuplicates: true,
      );
      final duplicados = <String>[];
      await engine().addItems(
        draftId: draft.id,
        rawItems: const [
          RawDraftItem(nombre: 'Gorra Azul', cantidad: 1),
          RawDraftItem(nombre: 'Camisa Blanca', cantidad: 2),
        ],
        context: env.context,
        skipDuplicates: true,
        duplicatesOut: duplicados,
      );
      final items = await env.db.secretaryDao.getDraftItems(draft.id);
      expect(items, hasLength(2));
      expect(duplicados, hasLength(1));
    });

    test('entrada sin bodega no valida', () async {
      final draft = await engine().createDraft(draftType: 'entrada');
      await engine().addItems(
        draftId: draft.id,
        rawItems: const [RawDraftItem(nombre: 'Camisa Blanca', cantidad: 4)],
        context: env.context,
      );
      final errores = await env.container
          .read(draftEngineProvider)
          .validate(draft.id);
      expect(errores.join(' '), contains('bodega'));
    });

    test('descartar borrador no toca inventario', () async {
      final draft = await engine().createDraft(
        draftType: 'entrada',
        bodegaId: SecretaryTestEnv.bodegaCentralId,
      );
      await engine().addItems(
        draftId: draft.id,
        rawItems: const [RawDraftItem(nombre: 'Gorra Azul', cantidad: 99)],
        context: env.context,
      );
      await engine().discard(draft.id);

      expect(
        await env.stockDe(
          SecretaryTestEnv.prodGorraAzulId,
          SecretaryTestEnv.bodegaCentralId,
        ),
        30,
      );
      final actualizado = await env.db.secretaryDao.getDraftById(draft.id);
      expect(actualizado!.status, 'discarded');
    });
  });

  group('D. Ventas (borrador → venta real con caja)', () {
    DraftEngine engine() => env.container.read(draftEngineProvider);

    test('venta contado descuenta stock, crea venta y pago', () async {
      final draft = await engine().createDraft(
        draftType: 'venta',
        bodegaId: SecretaryTestEnv.bodegaCentralId,
        clienteNombre: 'Juan Perez',
        saleType: 'Contado',
      );
      await engine().addItems(
        draftId: draft.id,
        rawItems: const [
          RawDraftItem(nombre: 'Gorra Roja', cantidad: 2), // precio default 8
          RawDraftItem(
            nombre: 'Pantalon Jeans',
            cantidad: 1,
            precioUnitario: 24,
          ),
        ],
        context: env.context,
      );
      expect(await engine().validate(draft.id), isEmpty);

      final ventasAntes = (await env.db.select(env.db.ventas).get()).length;
      await engine().execute(draft.id, env.context);

      final ventas = await env.db.select(env.db.ventas).get();
      expect(ventas.length, ventasAntes + 1);
      final venta = ventas.last;
      expect(venta.totalVenta, 2 * 8 + 24);
      expect(venta.saldoPendiente, 0);

      expect(
        await env.stockDe(
          SecretaryTestEnv.prodGorraRojaId,
          SecretaryTestEnv.bodegaCentralId,
        ),
        48, // 50 - 2
      );
      final pagos = await (env.db.select(
        env.db.pagosVentas,
      )..where((t) => t.ventaId.equals(venta.id))).get();
      expect(pagos.single.montoPagado, 40);
    });

    test('fiado sin nombre de cliente no valida', () async {
      final draft = await engine().createDraft(
        draftType: 'venta',
        bodegaId: SecretaryTestEnv.bodegaCentralId,
        saleType: 'Fiado',
      );
      await engine().addItems(
        draftId: draft.id,
        rawItems: const [RawDraftItem(nombre: 'Gorra Roja', cantidad: 1)],
        context: env.context,
      );
      final errores = await env.container
          .read(draftEngineProvider)
          .validate(draft.id);
      expect(errores.join(' '), contains('cliente'));
    });

    test('venta con caja cerrada falla y no toca stock', () async {
      await (env.db.update(env.db.cajaSesiones)
            ..where((t) => t.id.equals(SecretaryTestEnv.cajaSesionId)))
          .write(const CajaSesionesCompanion(estadoSesion: Value('cerrada')));

      final draft = await engine().createDraft(
        draftType: 'venta',
        bodegaId: SecretaryTestEnv.bodegaCentralId,
        saleType: 'Contado',
      );
      await engine().addItems(
        draftId: draft.id,
        rawItems: const [RawDraftItem(nombre: 'Gorra Azul', cantidad: 1)],
        context: env.context,
      );

      final contextoSinCaja = AssistantOperationalContext(
        empresaId: SecretaryTestEnv.empresaId,
        usuarioId: SecretaryTestEnv.usuarioId,
        rolId: SecretaryTestEnv.rolId,
        permisos: const [],
        selectedWarehouseId: SecretaryTestEnv.bodegaCentralId,
        allowedWarehouses: env.context.allowedWarehouses,
        cajaSesionAbierta: false,
      );
      await expectLater(
        engine().execute(draft.id, contextoSinCaja),
        throwsA(isA<CajaSesionNoActivaException>()),
      );
      expect(
        await env.stockDe(
          SecretaryTestEnv.prodGorraAzulId,
          SecretaryTestEnv.bodegaCentralId,
        ),
        30,
      );
    });
  });

  group('E. Tools draft.* (la superficie que usa el LLM)', () {
    late String sessionId;
    late DraftToolHandler handler;

    setUp(() async {
      final session = await env.db.secretaryDao.createSession(
        title: 'Test dictado',
      );
      sessionId = session.id;
      handler = DraftToolHandler(
        engine: env.container.read(draftEngineProvider),
        db: env.db,
        sessionId: sessionId,
        context: env.context,
      );
    });

    test('create sin bodega usa la activa; addItems reporta estados', () async {
      final creado = await handler.handle('draft.create', {'tipo': 'entrada'});
      expect(creado!['status'], 'success');
      expect(
        (creado['data'] as Map)['bodegaId'],
        SecretaryTestEnv.bodegaCentralId,
      );

      final agregado = await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Zapato Deportivo', 'cantidad': 4, 'costoUnitario': 18},
          {'nombre': 'gorra', 'cantidad': 2},
        ],
      });
      final items = ((agregado!['data'] as Map)['items'] as List).cast<Map>();
      expect(items[0]['estado'], 'ready');
      expect(items[1]['estado'], 'needs_review');
      expect(items[1]['candidatos'], isNotEmpty);
    });

    test('getState devuelve totales y errores de validación', () async {
      await handler.handle('draft.create', {'tipo': 'entrada'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Camisa Blanca', 'cantidad': 10, 'costoUnitario': 5},
        ],
      });
      final estado = await handler.handle('draft.getState', {});
      final data = estado!['data'] as Map;
      expect(data['tipo'], 'entrada');
      expect(data['erroresValidacion'], isEmpty);
      expect((data['items'] as List), hasLength(1));
    });

    test('una corrección no abre un segundo borrador', () async {
      final primero = await handler.handle('draft.create', {'tipo': 'entrada'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Camisa Blanca', 'cantidad': 1, 'costoUnitario': 5},
        ],
      });
      final segundo = await handler.handle('draft.create', {'tipo': 'entrada'});
      expect(segundo!['reutilizado'], isTrue);
      expect(
        (segundo['data'] as Map)['draftId'],
        (primero!['data'] as Map)['draftId'],
      );
      expect(((segundo['data'] as Map)['items'] as List), hasLength(1));
    });

    test('bodega no permitida se rechaza desde la tool', () async {
      final res = await handler.handle('draft.create', {
        'tipo': 'entrada',
        'bodegaId': 'bodega-ajena-999',
      });
      expect(res!['status'], 'error');
    });

    test('tools no-draft devuelven null (las maneja el registry)', () async {
      expect(await handler.handle('inventory.getStockPorBodega', {}), isNull);
    });
  });

  group('F. Persistencia del chat (sesiones, mensajes, prefs)', () {
    test('mensajes con seq incremental y metadatos de sesión', () async {
      final session = await env.db.secretaryDao.createSession(
        title: 'Charla test',
      );
      await env.db.secretaryDao.appendMessage(
        sessionId: session.id,
        role: 'user',
        content: 'hola',
      );
      await env.db.secretaryDao.appendMessage(
        sessionId: session.id,
        role: 'assistant',
        content: 'Hola, ¿en qué ayudo?',
      );

      final mensajes = await env.db.secretaryDao.getLastMessages(
        session.id,
        limit: 10,
      );
      expect(mensajes.map((m) => m.seq), [1, 2]);

      final actualizada = await env.db.secretaryDao.getSessionById(session.id);
      expect(actualizada!.messageCount, 2);
    });

    test('preferencias: una sola fila por usuario', () async {
      final a = await env.db.secretaryDao.getOrCreatePreferences();
      final b = await env.db.secretaryDao.getOrCreatePreferences();
      expect(a.id, b.id);
      expect(a.empresaId, SecretaryTestEnv.empresaId);
      expect(a.confirmBeforeExecute, isTrue); // default seguro
    });

    test('memorias activas rankeadas y soft-delete', () async {
      await env.db.secretaryDao.upsertMemory(
        AiMemoriesCompanion.insert(
          id: 'mem-1',
          empresaId: SecretaryTestEnv.empresaId,
          usuarioId: SecretaryTestEnv.usuarioId,
          category: 'preference',
          content: 'Siempre trabaja en Bodega Central',
        ),
      );
      var memorias = await env.db.secretaryDao.getActiveMemories(
        empresaId: SecretaryTestEnv.empresaId,
        usuarioId: SecretaryTestEnv.usuarioId,
      );
      expect(memorias, hasLength(1));

      await env.db.secretaryDao.deactivateMemory('mem-1');
      memorias = await env.db.secretaryDao.getActiveMemories(
        empresaId: SecretaryTestEnv.empresaId,
        usuarioId: SecretaryTestEnv.usuarioId,
      );
      expect(memorias, isEmpty);
    });
  });

  group('G. Simulación de ventas reales (llamadas que hizo el modelo)', () {
    late String sessionId;
    late DraftToolHandler handler;

    Future<void> producto(String id, String nombre, double precio) => env.db
        .into(env.db.productos)
        .insert(
          ProductosCompanion.insert(
            id: id,
            empresaId: SecretaryTestEnv.empresaId,
            categoriaId: const Value(SecretaryTestEnv.catRopaId),
            nombre: nombre,
            precioBase: Value(precio),
            ultimoPrecioVenta: Value(precio),
          ),
        );

    // El usuario habla: el mensaje queda guardado antes de las tools,
    // igual que en la app.
    Future<void> dice(String texto) => env.db.secretaryDao.appendMessage(
      sessionId: sessionId,
      role: 'user',
      content: texto,
    );

    Future<List<SecretaryDraftItem>> items() async {
      final draft = await env.db.secretaryDao.getActiveDraftForSession(
        sessionId,
      );
      return env.db.secretaryDao.getDraftItems(draft!.id);
    }

    setUp(() async {
      // Catálogo como el de la tienda: varios pantalones y camisas.
      await producto('p-levi', 'Pantalón Levi', 520);
      await producto('p-jingo', 'Pantalón Jingo', 600);
      await producto('p-jingo-rojo', 'Pantalón Jingo rojo', 650);
      await producto('c-apolo', 'Camisa Apolo', 380);
      await producto('c-polo', 'camisa polo', 0);
      final session = await env.db.secretaryDao.createSession(
        title: 'Venta simulada',
      );
      sessionId = session.id;
      handler = DraftToolHandler(
        engine: env.container.read(draftEngineProvider),
        db: env.db,
        sessionId: sessionId,
        context: env.context,
      );
    });

    test('"tres pantalones y dos camisas" sin marca: 2 líneas que '
        'preguntan, no una por cada parecido', () async {
      await dice(
        'quiero registrar una venta para Carlos le vendí tres pantalones '
        'y dos camisas',
      );
      await handler.handle('draft.create', {
        'tipo': 'venta',
        'clienteNombre': 'Carlos',
      });
      // Exactamente lo que mandó el modelo en el teléfono.
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Jingo', 'cantidad': 3, 'precioUnitario': 600},
          {'nombre': 'Pantalón Levi', 'cantidad': 3, 'precioUnitario': 520},
        ],
      });
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Camisa Apolo', 'cantidad': 2, 'precioUnitario': 380},
        ],
      });
      final res = await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'camisa polo', 'cantidad': 2, 'precioUnitario': 0},
        ],
      });

      final lineas = await items();
      expect(lineas, hasLength(2));
      expect(lineas.every((i) => i.status == 'needs_review'), isTrue);
      expect(lineas.map((i) => i.quantity), [3, 2]);
      expect(lineas.every((i) => i.unitPrice == null), isTrue);
      final preguntas = ((res!['data'] as Map)['preguntarAlUsuario'] as List)
          .join(' ');
      expect(preguntas, contains('Pantalón Levi'));
      expect(preguntas, contains('Camisa Apolo'));
      expect(preguntas, contains('camisa polo'));
    });

    test('el usuario aclara "los Levi": la línea se resuelve, no se '
        'agrega otra', () async {
      await dice('le vendí tres pantalones');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'pantalones', 'cantidad': 3},
        ],
      });
      await dice('fueron los Levi');
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Levi', 'cantidad': 3},
        ],
      });
      final lineas = await items();
      expect(lineas, hasLength(1));
      expect(lineas.single.productId, 'p-levi');
      expect(lineas.single.status, 'ready');
      expect(lineas.single.unitPrice, 520);
    });

    test('"pantalones Levy" (error de dictado) elige Levi directo', () async {
      await dice('vendí dos pantalones Levy a Ronald');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'pantalones Levi', 'cantidad': 2},
        ],
      });
      final lineas = await items();
      expect(lineas.single.productId, 'p-levi');
      expect(lineas.single.quantity, 2);
    });

    test('"camisa polo" no se confunde con "Camisa Apolo"', () async {
      await dice('vendí una camisa polo');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Camisa Apolo', 'cantidad': 1},
          {'nombre': 'camisa polo', 'cantidad': 1},
        ],
      });
      final lineas = await items();
      expect(lineas, hasLength(1));
      expect(lineas.single.productId, 'c-polo');
    });

    test('corrección "fueron tres" con todo reenviado: corrige, no '
        'duplica', () async {
      await dice('vendí un pantalón Levi y dos camisas Apolo');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Levi', 'cantidad': 1, 'precioUnitario': 520},
          {'nombre': 'Camisa Apolo', 'cantidad': 2, 'precioUnitario': 380},
        ],
      });
      await dice('pantalones Levi fueron tres');
      // El modelo vuelve a crear y reenvía todo (caso del teléfono).
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Levi', 'cantidad': 3, 'precioUnitario': 520},
          {'nombre': 'Camisa Apolo', 'cantidad': 2, 'precioUnitario': 380},
        ],
      });
      final lineas = await items();
      expect(lineas, hasLength(2));
      final levi = lineas.firstWhere((i) => i.productId == 'p-levi');
      expect(levi.quantity, 3);
      final apolo = lineas.firstWhere((i) => i.productId == 'c-apolo');
      expect(apolo.quantity, 2);
    });

    test('un "Levi" de una venta anterior no elige producto en la '
        'nueva', () async {
      await dice('vendí un pantalón Levi');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Levi', 'cantidad': 1},
        ],
      });
      final primera = await env.db.secretaryDao.getActiveDraftForSession(
        sessionId,
      );
      await env.container.read(draftEngineProvider).discard(primera!.id);
      // Como en la app: la tarjeta del primer borrador quedó en el chat.
      await env.db.secretaryDao.appendMessage(
        sessionId: sessionId,
        role: 'assistant',
        content: 'Borrador listo.',
        contentType: 'draft_card',
        draftId: primera.id,
      );
      handler.lastDraftId = null;

      await Future<void>.delayed(const Duration(milliseconds: 5));
      await dice('otra venta: dos pantalones');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Levi', 'cantidad': 2},
        ],
      });
      final lineas = await items();
      expect(lineas.single.status, 'needs_review');
    });

    test('"Jingo" y luego "el rojo": gana el más específico', () async {
      await dice('vendí tres pantalones Jingo');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Jingo', 'cantidad': 3},
        ],
      });
      // Solo "Jingo": hay Jingo y Jingo rojo, se pregunta.
      expect((await items()).single.status, 'needs_review');

      await dice('el rojo');
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Jingo rojo', 'cantidad': 3},
        ],
      });
      final lineas = await items();
      expect(lineas, hasLength(1));
      expect(lineas.single.productId, 'p-jingo-rojo');
      expect(lineas.single.unitPrice, 650);
    });

    test('un itemId inventado se rechaza con error y no cambia nada', () async {
      await dice('vendí dos pantalones Levi');
      await handler.handle('draft.create', {'tipo': 'venta'});
      await handler.handle('draft.addItems', {
        'items': [
          {'nombre': 'Pantalón Levi', 'cantidad': 2},
        ],
      });
      final malo = await handler.handle('draft.updateItem', {
        'itemId': 'id-inventado',
        'cantidad': 3,
      });
      expect(malo!['status'], 'error');
      expect((await items()).single.quantity, 2);

      // Por nombre sí se puede, y devuelve la tabla real.
      final bueno = await handler.handle('draft.updateItem', {
        'nombre': 'Levi',
        'cantidad': 3,
      });
      expect(bueno!['status'], 'success');
      expect((await items()).single.quantity, 3);

      final quitado = await handler.handle('draft.removeItem', {
        'nombre': 'Levi',
      });
      expect(((quitado!['data'] as Map)['items'] as List), isEmpty);
    });

    test('cliente mal dicho se guarda con el nombre real', () async {
      await env.db
          .into(env.db.clientes)
          .insert(
            ClientesCompanion.insert(
              id: 'cli-carlos',
              empresaId: SecretaryTestEnv.empresaId,
              nombre: 'Carlos Espinoza',
            ),
          );
      await dice('venta a crédito para Carlos Espinosa');
      final res = await handler.handle('draft.create', {
        'tipo': 'venta',
        'clienteNombre': 'Carlos Espinosa',
        'saleType': 'Fiado',
      });
      final draft = await env.db.secretaryDao.getActiveDraftForSession(
        sessionId,
      );
      expect(draft!.metaJson, contains('Carlos Espinoza'));
      expect((res!['data'] as Map).containsKey('avisos'), isFalse);

      // Cliente que no existe: se avisa que sería nuevo.
      final nuevo = await handler.handle('draft.setHeader', {
        'clienteNombre': 'Zacarías Inventado',
      });
      expect(
        ((nuevo!['data'] as Map)['avisos'] as List).single,
        contains('nuevo'),
      );
    });

    test(
      'varios "Carlos" + reenvío con fiado: no queda al contado sin cliente',
      () async {
        for (final (id, nombre) in [
          ('c1', 'Carlos'),
          ('c2', 'Carlos Iván'),
          ('c3', 'Carlos Espinoza'),
        ]) {
          await env.db
              .into(env.db.clientes)
              .insert(
                ClientesCompanion.insert(
                  id: id,
                  empresaId: SecretaryTestEnv.empresaId,
                  nombre: nombre,
                ),
              );
        }
        await dice('para Carlos le vendí dos pantalones');
        final r1 = await handler.handle('draft.create', {
          'tipo': 'venta',
          'clienteNombre': 'Carlos',
          'saleType': 'Contado',
        });
        expect(r1.toString(), contains('avisos'));

        // Segundo mensaje: reutiliza el borrador pero DEBE aplicar "fiado".
        await dice('fue a Carlos, fiado');
        await handler.handle('draft.create', {
          'tipo': 'venta',
          'clienteNombre': 'Carlos',
          'saleType': 'Fiado',
        });
        final draft = await env.db.secretaryDao.getActiveDraftForSession(
          sessionId,
        );
        expect(draft!.metaJson, contains('Fiado'));
        expect(draft.metaJson, contains('clientePendiente'));
        final errores = await env.container
            .read(draftEngineProvider)
            .validate(draft.id);
        expect(errores.join(' '), contains('elegir el cliente'));

        // El usuario elige: se completa y el pendiente desaparece.
        await handler.handle('draft.setHeader', {
          'clienteNombre': 'Carlos Espinoza',
        });
        final listo = await env.db.secretaryDao.getDraftById(draft.id);
        expect(listo!.metaJson, contains('"clienteNombre":"Carlos Espinoza"'));
        expect(listo.metaJson, isNot(contains('clientePendiente')));
      },
    );
  });
}
