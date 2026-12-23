import 'dart:convert';

import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/features/secretary/domain/models/assistant_operational_context.dart';

import '../data/llm/secretary_llm_models.dart';
import 'draft_engine.dart';
import 'product_mention.dart';

/// Schemas de las herramientas de borrador expuestas al LLM.
/// El borrador NUNCA se ejecuta por tool: la confirmación es siempre un
/// tap/"sí" explícito del usuario en la tarjeta (Req-15).
const List<SecToolDef> secretaryDraftTools = [
  SecToolDef(
    toolId: 'draft.create',
    description:
        'Crea un borrador (tabla temporal) para acumular ítems dictados. '
        'Tipos: "entrada" (ingreso de stock) o "venta". Úsala cuando el '
        'usuario quiera registrar una entrada de productos o una venta.',
    parameters: {
      'type': 'object',
      'properties': {
        'tipo': {
          'type': 'string',
          'enum': ['entrada', 'venta'],
        },
        'bodegaId': {
          'type': 'string',
          'description': 'Bodega destino/origen. Omitir para usar la activa.',
        },
        'clienteNombre': {
          'type': 'string',
          'description':
              'Solo ventas: nombre del cliente (obligatorio si es fiado).',
        },
        'saleType': {
          'type': 'string',
          'enum': ['Contado', 'Fiado'],
          'description': 'Solo ventas. Default: Contado.',
        },
        'descripcion': {
          'type': 'string',
          'description': 'Solo entradas: referencia del movimiento.',
        },
      },
      'required': ['tipo'],
    },
  ),
  SecToolDef(
    toolId: 'draft.addItems',
    description:
        'Agrega SOLO los ítems nuevos al borrador activo (nunca reenvíes los '
        'que ya están; para cambiar cantidad o precio usa draft__updateItem). '
        'Cada ítem se resuelve contra el '
        'catálogo: si es ambiguo o no se encuentra queda en revisión sin '
        'frenar el flujo. Devuelve el estado de cada ítem con su itemId.',
    parameters: {
      'type': 'object',
      'properties': {
        'draftId': {
          'type': 'string',
          'description': 'Omitir para usar el borrador activo de la sesión.',
        },
        'items': {
          'type': 'array',
          'items': {
            'type': 'object',
            'properties': {
              'nombre': {
                'type': 'string',
                'description':
                    'El producto tal como lo dijo el usuario ("pantalones", '
                    '"pantalones Levi"). No lo completes ni elijas marca.',
              },
              'cantidad': {'type': 'number'},
              'costoUnitario': {
                'type': 'number',
                'description': 'Costo de compra (entradas).',
              },
              'precioUnitario': {
                'type': 'number',
                'description': 'Precio de venta.',
              },
            },
            'required': ['nombre', 'cantidad'],
          },
        },
      },
      'required': ['items'],
    },
  ),
  SecToolDef(
    toolId: 'draft.updateItem',
    description:
        'Corrige un ítem del borrador (cantidad, costo, precio) o resuelve '
        'una ambigüedad asignando el productoId elegido por el usuario.',
    parameters: {
      'type': 'object',
      'properties': {
        'itemId': {'type': 'string'},
        'nombre': {
          'type': 'string',
          'description':
              'Nombre del ítem, si no tienes su itemId (ver BORRADOR ACTIVO).',
        },
        'cantidad': {'type': 'number'},
        'costoUnitario': {'type': 'number'},
        'precioUnitario': {'type': 'number'},
        'productoId': {
          'type': 'string',
          'description': 'Id del producto elegido entre los candidatos.',
        },
      },
    },
  ),
  SecToolDef(
    toolId: 'draft.removeItem',
    description: 'Elimina un ítem del borrador.',
    parameters: {
      'type': 'object',
      'properties': {
        'itemId': {'type': 'string'},
        'nombre': {
          'type': 'string',
          'description':
              'Nombre del ítem, si no tienes su itemId (ver BORRADOR ACTIVO).',
        },
      },
    },
  ),
  SecToolDef(
    toolId: 'draft.setHeader',
    description:
        'Actualiza datos generales del borrador: bodega, cliente, tipo de '
        'venta (Contado/Fiado) o descripción.',
    parameters: {
      'type': 'object',
      'properties': {
        'draftId': {'type': 'string'},
        'bodegaId': {'type': 'string'},
        'clienteNombre': {'type': 'string'},
        'saleType': {
          'type': 'string',
          'enum': ['Contado', 'Fiado'],
        },
        'descripcion': {'type': 'string'},
      },
    },
  ),
  SecToolDef(
    toolId: 'draft.getState',
    description:
        'Devuelve el estado completo del borrador activo: ítems con sus '
        'itemId, estados, totales y errores de validación pendientes.',
    parameters: {
      'type': 'object',
      'properties': {
        'draftId': {'type': 'string'},
      },
    },
  ),
];

/// Ejecuta las tools `draft.*` dentro del turno. Las demás tools se delegan
/// al ToolExecutor del registry (devuelve null si el toolId no es de draft).
class DraftToolHandler {
  final DraftEngine _engine;
  final AppDatabase _db;
  final String sessionId;
  final AssistantOperationalContext context;

  /// Bodega preferida en AiPreferences (fallback antes de la activa).
  final String? defaultBodegaId;

  /// Último borrador tocado en el turno (para adjuntar la tarjeta al mensaje).
  String? lastDraftId;

  DraftToolHandler({
    required DraftEngine engine,
    required AppDatabase db,
    required this.sessionId,
    required this.context,
    this.defaultBodegaId,
  }) : _engine = engine,
       _db = db;

  Future<Map<String, dynamic>?> handle(
    String toolId,
    Map<String, dynamic> rawParams,
  ) async {
    if (!toolId.startsWith('draft.')) return null;
    // El modelo a veces escribe mal una clave ("itemId:" en vez de
    // "itemId"): se limpian signos y espacios para no perder el dato.
    final params = <String, dynamic>{
      for (final e in rawParams.entries)
        e.key.replaceAll(RegExp(r'[^A-Za-z0-9_]'), ''): e.value,
    };
    try {
      return switch (toolId) {
        'draft.create' => await _create(params),
        'draft.addItems' => await _addItems(params),
        'draft.updateItem' => await _updateItem(params),
        'draft.removeItem' => await _removeItem(params),
        'draft.setHeader' => await _setHeader(params),
        'draft.getState' => await _getState(params),
        _ => {'status': 'error', 'error': 'Tool "$toolId" no registrada.'},
      };
    } catch (e) {
      return {'status': 'error', 'error': e.toString()};
    }
  }

  Future<String?> _resolveDraftId(Map<String, dynamic> params) async {
    final explicit = params['draftId'] as String?;
    if (explicit != null && explicit.isNotEmpty) return explicit;
    if (lastDraftId != null) return lastDraftId;
    final active = await _db.secretaryDao.getActiveDraftForSession(sessionId);
    return active?.id;
  }

  /// Nombre de cliente listo para guardar + avisos para el asistente. Un
  /// nombre mal dicho ("Carlos Espinosa") se cambia por el real ("Carlos
  /// Espinoza") para no crear un cliente duplicado al confirmar la venta.
  Future<
    ({String? name, String? pending, List<String> options, List<String> avisos})
  >
  _canonicalClient(String? raw) async {
    final name = raw?.trim() ?? '';
    if (name.isEmpty) {
      return (
        name: null,
        pending: null,
        options: const <String>[],
        avisos: const <String>[],
      );
    }
    final r = await _engine.resolveClientName(name, context);
    if (r.name != null) {
      return (
        name: r.name,
        pending: null,
        options: const <String>[],
        avisos: const <String>[],
      );
    }
    if (r.options.isNotEmpty) {
      return (
        name: null,
        pending: name,
        options: r.options,
        avisos: [
          '¿Cuál cliente es "$name"? Opciones: ${r.options.join(', ')}. '
              'El borrador queda SIN cliente hasta que el usuario elija: '
              'pregúntale y luego usa draft__setHeader con el nombre elegido. '
              'NO digas que ya quedó a nombre de nadie.',
        ],
      );
    }
    return (
      name: name,
      pending: null,
      options: const <String>[],
      avisos: [
        'No hay ningún cliente llamado "$name"; al confirmar se crearía '
            'como cliente nuevo. Avísale al usuario y confirma el nombre.',
      ],
    );
  }

  /// Aplica cliente y tipo de venta a un borrador (nuevo o ya abierto) y
  /// devuelve la tabla real con avisos, para que el asistente cuente lo que
  /// de verdad quedó guardado.
  Future<Map<String, dynamic>> _applyHeader(
    String draftId,
    Map<String, dynamic> params, {
    String? bodegaId,
  }) async {
    final cliente = await _canonicalClient(params['clienteNombre'] as String?);
    await _engine.setHeader(
      draftId,
      bodegaId: bodegaId,
      clienteNombre: cliente.name,
      clientePendiente: cliente.pending,
      clienteOpciones: cliente.options,
      saleType: params['saleType'] as String?,
      descripcion: params['descripcion'] as String?,
    );
    lastDraftId = draftId;
    final state = await _getState({'draftId': draftId});
    if (cliente.avisos.isEmpty) return state;
    final data = Map<String, dynamic>.from(state['data'] as Map);
    data['avisos'] = cliente.avisos;
    return {...state, 'data': data};
  }

  Future<Map<String, dynamic>> _create(Map<String, dynamic> params) async {
    final tipo = params['tipo'] as String? ?? '';
    if (!_engine.supportsType(tipo)) {
      return {'status': 'error', 'error': 'Tipo de borrador inválido: $tipo'};
    }
    final bodegaId =
        (params['bodegaId'] as String?) ??
        defaultBodegaId ??
        context.selectedWarehouseId;
    if (bodegaId != null && !context.canAccessWarehouse(bodegaId)) {
      return {'status': 'error', 'error': 'No tenés acceso a esa bodega.'};
    }
    // Una corrección ("los pantalones fueron tres") no debe abrir un
    // borrador nuevo con todo repetido: si ya hay uno abierto del mismo
    // tipo en esta conversación, se sigue con ese.
    final open = await _db.secretaryDao.getActiveDraftForSession(sessionId);
    if (open != null && open.draftType == tipo) {
      final state = await _applyHeader(open.id, params);
      return {
        ...state,
        'reutilizado': true,
        'nota':
            'Ya hay un borrador abierto de este tipo y se sigue con ese. '
            'NO vuelvas a agregar lo que ya está en items: para cambiar '
            'cantidad o precio usa draft__updateItem; agrega con '
            'draft__addItems solo productos nuevos.',
      };
    }
    final draft = await _engine.createDraft(
      draftType: tipo,
      sessionId: sessionId,
      bodegaId: bodegaId,
      saleType: params['saleType'] as String?,
      descripcion: params['descripcion'] as String?,
    );
    final state = await _applyHeader(draft.id, params);
    return {
      ...state,
      'nota':
          'Borrador creado. El usuario ve la tabla en pantalla y debe '
          'confirmar manualmente para ejecutar.',
    };
  }

  Future<Map<String, dynamic>> _addItems(Map<String, dynamic> params) async {
    final draftId = await _resolveDraftId(params);
    if (draftId == null) {
      return {
        'status': 'error',
        'error': 'No hay borrador activo. Usa draft__create primero.',
      };
    }
    lastDraftId = draftId;

    final rawList = (params['items'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => RawDraftItem.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    if (rawList.isEmpty) {
      return {'status': 'error', 'error': 'Lista de ítems vacía.'};
    }

    final duplicados = <String>[];
    final corregidos = <String>[];
    await _engine.addItems(
      draftId: draftId,
      rawItems: rawList,
      context: context,
      skipDuplicates: true,
      duplicatesOut: duplicados,
      userText: await _userTextForDraft(draftId),
      updatedOut: corregidos,
    );

    // Se devuelve el borrador completo: el modelo ve el resultado real
    // (incluido lo que se unió o corrigió) y no lo vuelve a mandar.
    final items = await _db.secretaryDao.getDraftItems(draftId);
    final porRevisar = items.where((i) => i.status != 'ready').toList();
    return {
      'status': 'success',
      'data': {
        'draftId': draftId,
        'items': [for (final i in items) _itemToMap(i)],
        if (duplicados.isNotEmpty) 'omitidosYaEstaban': duplicados,
        if (corregidos.isNotEmpty) 'corregidos': corregidos,
        if (porRevisar.isNotEmpty)
          'preguntarAlUsuario': [
            for (final i in porRevisar)
              i.candidatesJson != null
                  ? '¿Cuál ${i.proposedName.toLowerCase()} fue? Opciones: '
                        '${(jsonDecode(i.candidatesJson!) as List).map((c) => (c as Map)['nombre']).join(', ')}.'
                  : 'No encontré "${i.proposedName}" en el catálogo: '
                        'pregunta cómo se llama.',
          ],
        'nota':
            'Esta es la tabla completa. No reenvíes lo que ya está. Si hay '
            'preguntarAlUsuario, haz esas preguntas tal cual y espera la '
            'respuesta; luego usa draft__updateItem con el productoId '
            'elegido.',
      },
    };
  }

  /// Lo que el usuario dijo para este borrador: sus mensajes desde que se
  /// cerró la tarjeta de otro borrador (descartado o ejecutado). Así un
  /// "Levi" de una venta anterior no elige producto en la nueva. Se usa el
  /// orden de la conversación, no las horas, que no distinguen mensajes
  /// pegados.
  Future<String> _userTextForDraft(String draftId) async {
    final messages = await _db.secretaryDao.getLastMessages(
      sessionId,
      limit: 60,
    );
    var start = 0;
    for (var i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      if (m.role != 'user' && m.draftId != null && m.draftId != draftId) {
        start = i + 1;
        break;
      }
    }
    return [
      for (final m in messages.skip(start))
        if (m.role == 'user') m.content,
    ].join('\n');
  }

  /// Ubica el ítem por itemId o, si el modelo no lo conoce, por nombre.
  /// Antes un itemId inventado no hacía nada y el asistente decía que sí
  /// había cambiado la cantidad o quitado el producto.
  Future<({SecretaryDraftItem? item, Map<String, dynamic>? error})> _findItem(
    Map<String, dynamic> params,
  ) async {
    final draftId = await _resolveDraftId(params);
    if (draftId == null) {
      return (
        item: null,
        error: {'status': 'error', 'error': 'No hay borrador activo.'},
      );
    }
    lastDraftId = draftId;
    final items = await _db.secretaryDao.getDraftItems(draftId);
    final itemId = params['itemId'] as String? ?? '';
    var found = items.where((i) => i.id == itemId).firstOrNull;
    if (found == null) {
      final nombre = ProductMention.normalize(
        (params['nombre'] as String?) ?? '',
      );
      if (nombre.isNotEmpty) {
        final byName = items.where((i) {
          final n = ProductMention.normalize(i.resolvedName ?? i.proposedName);
          return n.contains(nombre) || nombre.contains(n);
        }).toList();
        if (byName.length == 1) found = byName.first;
      }
    }
    if (found == null) {
      return (
        item: null,
        error: {
          'status': 'error',
          'error':
              'No encontré ese ítem en el borrador. No se cambió nada. '
              'Ítems actuales: ${items.map((i) => '${i.resolvedName ?? i.proposedName} '
                  '(itemId ${i.id})').join('; ')}.',
        },
      );
    }
    return (item: found, error: null);
  }

  Future<Map<String, dynamic>> _updateItem(Map<String, dynamic> params) async {
    final f = await _findItem(params);
    if (f.error != null) return f.error!;
    await _engine.updateItem(
      f.item!.id,
      cantidad: (params['cantidad'] as num?)?.toDouble(),
      costoUnitario: (params['costoUnitario'] as num?)?.toDouble(),
      precioUnitario: (params['precioUnitario'] as num?)?.toDouble(),
      productoId: params['productoId'] as String?,
      resolvedName: null,
    );
    // Se devuelve la tabla real para que el asistente cuente lo que quedó.
    return _getState({'draftId': f.item!.draftId});
  }

  Future<Map<String, dynamic>> _removeItem(Map<String, dynamic> params) async {
    final f = await _findItem(params);
    if (f.error != null) return f.error!;
    await _engine.removeItem(f.item!.id);
    return _getState({'draftId': f.item!.draftId});
  }

  Future<Map<String, dynamic>> _setHeader(Map<String, dynamic> params) async {
    final draftId = await _resolveDraftId(params);
    if (draftId == null) {
      return {'status': 'error', 'error': 'No hay borrador activo.'};
    }
    lastDraftId = draftId;
    final bodegaId = params['bodegaId'] as String?;
    if (bodegaId != null && !context.canAccessWarehouse(bodegaId)) {
      return {'status': 'error', 'error': 'No tenés acceso a esa bodega.'};
    }
    return _applyHeader(draftId, params, bodegaId: bodegaId);
  }

  /// Texto para el prompt con el borrador abierto de la conversación. Las
  /// herramientas no recuerdan turnos anteriores: sin esto el modelo no sabe
  /// qué hay en la tabla ni los itemId, e inventa.
  Future<String?> activeDraftSummary() async {
    final draft = await _db.secretaryDao.getActiveDraftForSession(sessionId);
    if (draft == null) return null;
    final items = await _db.secretaryDao.getDraftItems(draft.id);
    final meta = draft.metaJson != null
        ? Map<String, dynamic>.from(jsonDecode(draft.metaJson!))
        : const <String, dynamic>{};
    final b = StringBuffer(
      'BORRADOR ACTIVO (${draft.draftType}, draftId ${draft.id}'
      '${meta['clienteNombre'] != null ? ', cliente ${meta['clienteNombre']}' : ''}'
      '${meta['saleType'] != null ? ', ${meta['saleType']}' : ''}'
      '${meta['clientePendiente'] != null ? ', CLIENTE SIN ELEGIR: "${meta['clientePendiente']}" es ambiguo (${(meta['clienteOpciones'] as List?)?.join(', ')})' : ''}'
      '${meta['clienteNombre'] == null && meta['clientePendiente'] == null ? ', SIN CLIENTE' : ''}):\n',
    );
    if (items.isEmpty) b.writeln('  (tabla vacía)');
    for (final i in items) {
      final precio = i.unitPrice ?? i.unitCost;
      b.write(
        '  - itemId ${i.id}: ${i.quantity.toStringAsFixed(0)} × '
        '${i.resolvedName ?? i.proposedName}'
        '${precio != null ? ' a C\$ ${precio.toStringAsFixed(2)}' : ''}'
        ' [${i.status != 'ready'
            ? 'POR REVISAR'
            : (precio == null || precio <= 0)
            ? 'FALTA PRECIO'
            : 'listo'}]',
      );
      if (i.candidatesJson != null) {
        final c = (jsonDecode(i.candidatesJson!) as List)
            .map((e) => '${(e as Map)['nombre']} (productoId ${e['id']})')
            .join(' | ');
        b.write(' opciones: $c');
      }
      b.writeln();
    }
    return b.toString();
  }

  Future<Map<String, dynamic>> _getState(Map<String, dynamic> params) async {
    final draftId = await _resolveDraftId(params);
    if (draftId == null) {
      return {'status': 'error', 'error': 'No hay borrador activo.'};
    }
    lastDraftId = draftId;
    final draft = await _db.secretaryDao.getDraftById(draftId);
    if (draft == null) {
      return {'status': 'error', 'error': 'El borrador no existe.'};
    }
    final items = await _db.secretaryDao.getDraftItems(draftId);
    final errores = await _engine.validate(draftId);
    return {
      'status': 'success',
      'data': {
        'draftId': draft.id,
        'tipo': draft.draftType,
        'estado': draft.status,
        'bodegaId': draft.bodegaId,
        'meta': draft.metaJson != null ? jsonDecode(draft.metaJson!) : null,
        'items': [for (final i in items) _itemToMap(i)],
        'total': items.fold<double>(
          0,
          (sum, i) => sum + i.quantity * (i.unitPrice ?? i.unitCost ?? 0),
        ),
        'erroresValidacion': errores,
      },
    };
  }

  Map<String, dynamic> _itemToMap(SecretaryDraftItem i) => {
    'itemId': i.id,
    'nombrePropuesto': i.proposedName,
    'nombreResuelto': i.resolvedName,
    'productoId': i.productId,
    'cantidad': i.quantity,
    'costoUnitario': i.unitCost,
    'precioUnitario': i.unitPrice,
    'estado': i.status,
    if (i.candidatesJson != null) 'candidatos': jsonDecode(i.candidatesJson!),
  };
}
