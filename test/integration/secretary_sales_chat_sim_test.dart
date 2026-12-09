import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/features/secretary/data/llm/function_schemas.dart';
import 'package:inventario_v2/features/secretary/data/llm/secretary_llm_client.dart';
import 'package:inventario_v2/features/secretary/data/llm/secretary_llm_models.dart';
import 'package:inventario_v2/features/secretary/data/tools/tool_executor.dart';
import 'package:inventario_v2/features/secretary/drafts/draft_tools.dart';
import 'package:inventario_v2/features/secretary/engine/secretary_engine.dart';
import 'package:inventario_v2/features/secretary/engine/system_prompt_builder.dart';
import 'package:inventario_v2/features/secretary/presentation/providers/draft_provider.dart';

import 'secretary_test_env.dart';

/// Simulación de conversaciones de venta por mensajes contra el LLM REAL
/// (vía openai-proxy). Imprime cada conversación y la tabla final del
/// borrador para revisarlas a ojo. Tiene costo (centavos) y necesita red:
///   $env:SECRETARY_LLM_TESTS='1'; flutter test test/integration/secretary_sales_chat_sim_test.dart
void main() {
  final envFile = File('.env');
  final habilitado =
      envFile.existsSync() &&
      Platform.environment['SECRETARY_LLM_TESTS'] == '1';
  final skip = habilitado
      ? null
      : 'Simulación con LLM real: correr con SECRETARY_LLM_TESTS=1.';

  late SecretaryTestEnv env;

  setUp(() async {
    dotenv.testLoad(
      fileInput: envFile.existsSync()
          ? envFile.readAsStringSync()
          : 'SUPABASE_URL=x\nSUPABASE_ANON_KEY=x',
    );
    env = SecretaryTestEnv();
    await env.setUp();
    HttpOverrides.global = null;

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
    await producto('p-levi', 'Pantalón Levi', 520);
    await producto('p-jingo', 'Pantalón Jingo', 600);
    await producto('p-jingo-rojo', 'Pantalón Jingo rojo', 650);
    await producto('c-apolo', 'Camisa Apolo', 380);
    await producto('c-polo', 'camisa polo', 250);

    await env.db
        .into(env.db.clientes)
        .insert(
          ClientesCompanion.insert(
            id: 'cli-carlos',
            empresaId: SecretaryTestEnv.empresaId,
            nombre: 'Carlos Espinoza',
          ),
        );
    // Como en el teléfono real: varios clientes llamados Carlos.
    for (final (id, nombre) in [
      ('cli-c1', 'Carlos'),
      ('cli-c2', 'Carlos Iván'),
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
  });

  tearDown(() => env.tearDown());

  Future<void> escenario(String titulo, List<String> mensajes) async {
    final session = await env.db.secretaryDao.createSession(title: titulo);
    final handler = DraftToolHandler(
      engine: env.container.read(draftEngineProvider),
      db: env.db,
      sessionId: session.id,
      context: env.context,
    );
    final engine = SecretaryEngine(
      llm: SecretaryLlmClient(),
      toolExecutor: env.container.read(toolExecutorProvider),
    );
    final historial = <SecMessage>[];
    final out = StringBuffer('\n════ $titulo ════\n');

    for (final texto in mensajes) {
      await env.db.secretaryDao.appendMessage(
        sessionId: session.id,
        role: 'user',
        content: texto,
      );
      historial.add(SecMessage.user(texto));
      TurnCompleted? completed;
      await for (final event in engine.runTurn(
        messages: [
          SecMessage.system(
            // Igual que la app: cada turno lleva la tabla real del borrador.
            SystemPromptBuilder().build(
              context: env.context,
              activeDraftSummary: await handler.activeDraftSummary(),
            ),
          ),
          ...historial,
        ],
        tools: [...secretaryReadOnlyTools, ...secretaryDraftTools],
        context: env.context,
        localToolHandler: handler.handle,
      )) {
        if (event is TurnCompleted) completed = event;
      }
      final r = completed!.content;
      await env.db.secretaryDao.appendMessage(
        sessionId: session.id,
        role: 'assistant',
        content: r,
        contentType: handler.lastDraftId != null ? 'draft_card' : 'text',
        draftId: handler.lastDraftId,
      );
      historial.add(SecMessage.assistant(r));
      out
        ..writeln('\n👤 $texto')
        ..writeln('🤖 $r')
        ..writeln(
          '   [tools: ${completed.toolCallsLog.map((c) => c['tool']).join(', ')}]',
        );
    }

    final draft = await env.db.secretaryDao.getActiveDraftForSession(
      session.id,
    );
    out.writeln('\n── Tabla final ──');
    if (draft == null) {
      out.writeln('(sin borrador activo)');
    } else {
      out.writeln('Meta: ${draft.metaJson}');
      for (final i in await env.db.secretaryDao.getDraftItems(draft.id)) {
        out.writeln(
          '  ${i.quantity.toStringAsFixed(0)} × ${i.resolvedName ?? i.proposedName}'
          '  C\$ ${i.unitPrice ?? "—"}  [${i.status}]',
        );
      }
    }
    // ignore: avoid_print
    print(out);
  }

  const t = Timeout(Duration(minutes: 5));

  test(
    'A. Marca clara de entrada',
    () => escenario('A. Marca clara', ['Vendí dos pantalones Levi a Ronald']),
    skip: skip,
    timeout: t,
  );

  test(
    'B. Marca clara y luego corrección de cantidad',
    () => escenario('B. Corrección de cantidad', [
      'Vendí dos pantalones Levi a Ronald',
      'mejor fueron tres',
    ]),
    skip: skip,
    timeout: t,
  );

  test(
    'C. Crédito a cliente con nombre mal dicho',
    () => escenario('C. Fiado a "Carlos Espinosa"', [
      'Le vendí una camisa polo a Carlos Espinosa al crédito',
    ]),
    skip: skip,
    timeout: t,
  );

  test(
    'D. Agregar más cosas durante la conversación',
    () => escenario('D. Agregar y "otro más"', [
      'Vendí un pantalón Levi',
      'agrégale también dos camisas Apolo',
      'ponle otro pantalón Levi más',
    ]),
    skip: skip,
    timeout: t,
  );

  test(
    'E. Ambigüedad por marca con variante',
    () => escenario('E. Jingo vs Jingo rojo', [
      'Vendí tres pantalones Jingo',
      'el rojo',
    ]),
    skip: skip,
    timeout: t,
  );

  test(
    'F. Solo el tipo y respuesta parcial',
    () => escenario('F. Respuesta parcial', [
      'Registra una venta de dos pantalones y una camisa',
      'los pantalones Levi',
      'la camisa polo',
    ]),
    skip: skip,
    timeout: t,
  );

  test(
    'G. Quitar un ítem y pedir el total',
    () => escenario('G. Quitar y total', [
      'Vendí un pantalón Levi y dos camisas Apolo',
      'quita las camisas',
      '¿cuánto va el total?',
    ]),
    skip: skip,
    timeout: t,
  );

  test(
    'H. Conversación real: varios Carlos, dos pantalones, fiado',
    () => escenario('H. Carlos ambiguo + fiado', [
      'registro 90 para Carlos le vendí dos pantalones Jingle',
      'fue a Carlos y le vendí un pantalón Levi, bueno fueron dos y fueron fiados',
      'Carlos Espinoza',
    ]),
    skip: skip,
    timeout: t,
  );
}
