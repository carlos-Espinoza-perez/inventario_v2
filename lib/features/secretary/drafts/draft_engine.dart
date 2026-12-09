import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/features/secretary/data/entity_resolver.dart';
import 'package:inventario_v2/features/secretary/domain/models/assistant_operational_context.dart';
import 'package:uuid/uuid.dart';

import 'adapters/draft_type_adapter.dart';
import 'product_mention.dart';

/// Ítem crudo tal como llega del dictado o del LLM.
class RawDraftItem {
  final String nombre;
  final double cantidad;
  final double? costoUnitario;
  final double? precioUnitario;

  const RawDraftItem({
    required this.nombre,
    required this.cantidad,
    this.costoUnitario,
    this.precioUnitario,
  });

  factory RawDraftItem.fromJson(Map<String, dynamic> j) => RawDraftItem(
    nombre: j['nombre']?.toString() ?? '',
    cantidad: (j['cantidad'] as num?)?.toDouble() ?? 0,
    costoUnitario: (j['costoUnitario'] as num?)?.toDouble(),
    precioUnitario: (j['precioUnitario'] as num?)?.toDouble(),
  );
}

/// Motor genérico de borradores: crea/edita tablas temporales y delega la
/// validación y ejecución en el adapter del tipo (entrada, venta, ...).
class DraftEngine {
  final AppDatabase _db;
  final EntityResolver _resolver;
  final Map<String, DraftTypeAdapter> _adapters;

  DraftEngine({
    required AppDatabase db,
    required EntityResolver resolver,
    required List<DraftTypeAdapter> adapters,
  }) : _db = db,
       _resolver = resolver,
       _adapters = {for (final a in adapters) a.type: a};

  bool supportsType(String draftType) => _adapters.containsKey(draftType);

  DraftTypeAdapter _adapterFor(String draftType) {
    final adapter = _adapters[draftType];
    if (adapter == null) {
      throw ArgumentError('Tipo de borrador no soportado: $draftType');
    }
    return adapter;
  }

  Future<SecretaryDraft> createDraft({
    required String draftType,
    String? sessionId,
    String? bodegaId,
    String? clienteNombre,
    String? saleType,
    String? descripcion,
  }) {
    _adapterFor(draftType);
    final meta = <String, dynamic>{
      if (clienteNombre != null) 'clienteNombre': clienteNombre,
      if (saleType != null) 'saleType': saleType,
      if (descripcion != null) 'descripcion': descripcion,
    };
    return _db.secretaryDao.createDraft(
      draftType: draftType,
      sessionId: sessionId,
      bodegaId: bodegaId,
      metaJson: meta.isEmpty ? null : jsonEncode(meta),
    );
  }

  /// Agrega ítems resolviendo cada producto contra el catálogo local.
  /// Ambiguos o no encontrados quedan en `needs_review` sin frenar el flujo.
  Future<List<SecretaryDraftItem>> addItems({
    required String draftId,
    required List<RawDraftItem> rawItems,
    required AssistantOperationalContext context,

    /// Si es true, un ítem que ya está en el borrador con el mismo producto,
    /// cantidad y precio no se vuelve a insertar (el modelo a veces reenvía
    /// todo el carrito al agregar algo nuevo). Sus nombres van a
    /// [duplicatesOut].
    bool skipDuplicates = false,
    List<String>? duplicatesOut,

    /// Lo que el usuario dijo para armar este borrador. Si viene, un
    /// producto solo se elige cuando el usuario lo nombró ("pantalones
    /// Levi"); si solo dijo el tipo ("tres pantalones") la línea queda por
    /// revisar con todos los de ese tipo, en vez de que el modelo adivine o
    /// agregue uno por cada parecido.
    String? userText,

    /// Líneas existentes que se corrigieron en lugar de duplicarse.
    List<String>? updatedOut,
  }) async {
    final draft = await _db.secretaryDao.getDraftById(draftId);
    if (draft == null) throw StateError('Borrador $draftId no existe.');
    final adapter = _adapterFor(draft.draftType);
    final existing = skipDuplicates
        ? [...await _db.secretaryDao.getDraftItems(draftId)]
        : <SecretaryDraftItem>[];
    List<Producto>? catalog;
    Future<List<Producto>> loadCatalog() async => catalog ??= [
      for (final c in await _db.inventoryDao.getCatalogItems(
        empresaId: context.empresaId,
      ))
        c.producto,
    ];

    final inserted = <SecretaryDraftItem>[];
    for (final raw in rawItems) {
      if (raw.nombre.trim().isEmpty || raw.cantidad <= 0) continue;

      final resolution = await _resolver.resolveProduct(
        raw.nombre,
        empresaId: context.empresaId,
      );

      Producto? selected = resolution.isResolved ? resolution.selected : null;
      List<Producto> candidates = resolution.isAmbiguous
          ? resolution.candidates
          : const [];
      String proposedName = raw.nombre;

      if (userText != null && userText.trim().isNotEmpty) {
        final reference =
            selected?.nombre ??
            (candidates.isNotEmpty ? candidates.first.nombre : raw.nombre);
        final head = ProductMention.head(reference);
        if (head.isNotEmpty) {
          final siblings = (await loadCatalog())
              .where((p) => ProductMention.head(p.nombre) == head)
              .toList();
          final pool = siblings.length > 1 ? siblings : candidates;
          final pick = ProductMention.pick([
            for (final p in pool) p.nombre,
          ], userText);
          if (pick.chosen != null) {
            selected = pool[pick.chosen!];
            candidates = const [];
          } else if (pick.options.isNotEmpty) {
            selected = null;
            candidates = [for (final i in pick.options) pool[i]];
          } else if (pool.length > 1) {
            // Solo dijo el tipo: una línea por revisar con todas las
            // opciones, sin precio ni producto inventados.
            selected = null;
            candidates = pool;
            proposedName = reference.split(' ').first;
          }
        }
      }

      String status;
      String? productId;
      String? resolvedName;
      String? candidatesJson;
      double? unitCost = raw.costoUnitario;
      double? unitPrice = raw.precioUnitario;

      if (selected != null) {
        final producto = selected;
        status = 'ready';
        productId = producto.id;
        resolvedName = producto.nombre;
        if (unitPrice != null && unitPrice <= 0) unitPrice = null;
        unitCost ??= adapter.defaultUnitCost(producto);
        unitPrice ??= adapter.defaultUnitPrice(producto);

        if (skipDuplicates) {
          final same = existing
              .where((e) => e.productId == producto.id)
              .firstOrNull;
          // Una línea por revisar del mismo tipo que tenía este producto
          // entre sus opciones: el usuario aclaró cuál era.
          final pending = same == null
              ? existing.where((e) {
                  if (e.status == 'ready' || e.candidatesJson == null) {
                    return false;
                  }
                  final ids = (jsonDecode(e.candidatesJson!) as List).map(
                    (c) => (c as Map)['id'],
                  );
                  return ids.contains(producto.id);
                }).firstOrNull
              : null;
          final target = same ?? pending;
          if (target != null) {
            final unchanged =
                same != null &&
                same.quantity == raw.cantidad &&
                (raw.precioUnitario == null || same.unitPrice == unitPrice) &&
                (raw.costoUnitario == null || same.unitCost == unitCost);
            if (unchanged) {
              duplicatesOut?.add(producto.nombre);
              continue;
            }
            // Reenviar un producto que ya está = corregirlo, no duplicarlo.
            await updateItem(
              target.id,
              cantidad: raw.cantidad,
              precioUnitario: raw.precioUnitario != null ? unitPrice : null,
              costoUnitario: raw.costoUnitario != null ? unitCost : null,
              productoId: same == null ? producto.id : null,
            );
            updatedOut?.add(producto.nombre);
            final refreshed = await _db.secretaryDao.getDraftItems(draftId);
            existing
              ..clear()
              ..addAll(refreshed);
            continue;
          }
        }
      } else {
        status = 'needs_review';
        unitPrice = null;
        unitCost = raw.costoUnitario;
        if (candidates.isNotEmpty) {
          candidatesJson = jsonEncode([
            for (final c in candidates.take(6))
              {
                'id': c.id,
                'nombre': c.nombre,
                'precioBase': c.precioBase,
                'ultimoCosto': c.ultimoCosto,
                'ultimoPrecioVenta': c.ultimoPrecioVenta,
              },
          ]);
        }
        if (skipDuplicates && candidates.isNotEmpty) {
          // Ya hay una línea por revisar del mismo tipo (el modelo mandó
          // "Pantalón Jingo" y luego "Pantalón Levi" por la misma frase):
          // se usa esa en vez de abrir otra.
          final head = ProductMention.head(candidates.first.nombre);
          final pending = existing
              .where(
                (e) =>
                    e.status != 'ready' &&
                    e.candidatesJson != null &&
                    ProductMention.head(e.proposedName) == head,
              )
              .firstOrNull;
          if (pending != null) {
            if (pending.quantity == raw.cantidad) {
              duplicatesOut?.add(pending.proposedName);
            } else {
              await updateItem(pending.id, cantidad: raw.cantidad);
              updatedOut?.add(pending.proposedName);
              final refreshed = await _db.secretaryDao.getDraftItems(draftId);
              existing
                ..clear()
                ..addAll(refreshed);
            }
            continue;
          }
        }
      }

      final item = await _db.secretaryDao.insertDraftItem(
        SecretaryDraftItemsCompanion.insert(
          id: const Uuid().v4(),
          draftId: draftId,
          productId: Value(productId),
          proposedName: proposedName,
          resolvedName: Value(resolvedName),
          quantity: raw.cantidad,
          unitCost: Value(unitCost),
          unitPrice: Value(unitPrice),
          status: Value(status),
          candidatesJson: Value(candidatesJson),
        ),
      );
      inserted.add(item);
      existing.add(item);
    }
    return inserted;
  }

  Future<void> updateItem(
    String itemId, {
    double? cantidad,
    double? costoUnitario,
    double? precioUnitario,
    String? productoId,
    String? resolvedName,
  }) async {
    var nombreResuelto = resolvedName;

    // Al resolver una ambigüedad eligiendo producto, la fila hereda los
    // defaults de costo/precio del producto (igual que en addItems); si no,
    // quedaría sin precio y el borrador no validaría.
    if (productoId != null) {
      final producto =
          await (_db.select(_db.productos)
                ..where((t) => t.id.equals(productoId))
                ..limit(1))
              .getSingleOrNull();
      if (producto != null) {
        nombreResuelto ??= producto.nombre;
        final item =
            await (_db.select(_db.secretaryDraftItems)
                  ..where((t) => t.id.equals(itemId))
                  ..limit(1))
                .getSingleOrNull();
        final draft = item != null
            ? await _db.secretaryDao.getDraftById(item.draftId)
            : null;
        if (item != null && draft != null) {
          final adapter = _adapterFor(draft.draftType);
          costoUnitario ??= item.unitCost ?? adapter.defaultUnitCost(producto);
          precioUnitario ??=
              item.unitPrice ?? adapter.defaultUnitPrice(producto);
        }
      }
    }

    return _db.secretaryDao.updateDraftItem(
      itemId,
      SecretaryDraftItemsCompanion(
        quantity: cantidad != null ? Value(cantidad) : const Value.absent(),
        unitCost: costoUnitario != null
            ? Value(costoUnitario)
            : const Value.absent(),
        unitPrice: precioUnitario != null
            ? Value(precioUnitario)
            : const Value.absent(),
        productId: productoId != null
            ? Value(productoId)
            : const Value.absent(),
        resolvedName: nombreResuelto != null
            ? Value(nombreResuelto)
            : const Value.absent(),
        // Si se asigna producto, la fila queda lista.
        status: productoId != null
            ? const Value('ready')
            : const Value.absent(),
        candidatesJson: productoId != null
            ? const Value(null)
            : const Value.absent(),
      ),
    );
  }

  Future<void> removeItem(String itemId) =>
      _db.secretaryDao.removeDraftItem(itemId);

  Future<void> setHeader(
    String draftId, {
    String? bodegaId,
    String? clienteNombre,
    String? saleType,
    String? descripcion,
    String? clientePendiente,
    List<String>? clienteOpciones,
  }) async {
    final draft = await _db.secretaryDao.getDraftById(draftId);
    if (draft == null) throw StateError('Borrador $draftId no existe.');

    final meta = draft.metaJson != null
        ? Map<String, dynamic>.from(jsonDecode(draft.metaJson!))
        : <String, dynamic>{};
    if (clienteNombre != null) {
      meta['clienteNombre'] = clienteNombre;
      meta.remove('clientePendiente');
      meta.remove('clienteOpciones');
    }
    if (clientePendiente != null) {
      // El nombre dicho calza con varios clientes: no se adivina.
      meta['clientePendiente'] = clientePendiente;
      meta['clienteOpciones'] = clienteOpciones ?? const <String>[];
    }
    if (saleType != null) meta['saleType'] = saleType;
    if (descripcion != null) meta['descripcion'] = descripcion;

    await _db.secretaryDao.updateDraft(
      draftId,
      SecretaryDraftsCompanion(
        bodegaId: bodegaId != null ? Value(bodegaId) : const Value.absent(),
        metaJson: Value(meta.isEmpty ? null : jsonEncode(meta)),
      ),
    );
  }

  /// Busca el cliente por nombre (tolera errores de dictado: "Espinosa" ↔
  /// "Espinoza"). Si hay uno solo devuelve su nombre real; si hay varios,
  /// las opciones; si no hay, nada (sería un cliente nuevo).
  Future<({String? name, List<String> options})> resolveClientName(
    String query,
    AssistantOperationalContext context,
  ) async {
    final r = await _resolver.resolveClient(
      query,
      empresaId: context.empresaId,
    );
    if (r.isResolved) {
      return (name: r.selected!.nombre, options: const <String>[]);
    }
    if (r.isAmbiguous) {
      return (
        name: null,
        options: <String>[for (final c in r.candidates) c.nombre],
      );
    }
    return (name: null, options: const <String>[]);
  }

  Future<void> discard(String draftId) {
    return _db.secretaryDao.updateDraft(
      draftId,
      const SecretaryDraftsCompanion(status: Value('discarded')),
    );
  }

  /// Errores de validación previos a ejecutar (lista vacía = listo).
  Future<List<String>> validate(String draftId) async {
    final draft = await _db.secretaryDao.getDraftById(draftId);
    if (draft == null) return ['El borrador no existe.'];
    final items = await _db.secretaryDao.getDraftItems(draftId);

    final errors = <String>[];
    if (items.isEmpty) errors.add('El borrador no tiene ítems.');
    final pendientes = items
        .where((i) => i.status != 'ready' || i.productId == null)
        .length;
    if (pendientes > 0) {
      errors.add('$pendientes ítem(s) pendientes de revisar/resolver.');
    }
    if (items.any((i) => i.quantity <= 0)) {
      errors.add('Hay ítems con cantidad inválida.');
    }
    errors.addAll(_adapterFor(draft.draftType).validate(draft, items));
    return errors;
  }

  /// Ejecuta la transacción real. Requiere confirmación previa del usuario
  /// (la UI solo llama esto desde el botón Confirmar).
  Future<String> execute(
    String draftId,
    AssistantOperationalContext context,
  ) async {
    final errors = await validate(draftId);
    if (errors.isNotEmpty) {
      throw StateError(errors.join(' '));
    }
    final draft = (await _db.secretaryDao.getDraftById(draftId))!;
    final items = await _db.secretaryDao.getDraftItems(draftId);

    final resultRef = await _adapterFor(
      draft.draftType,
    ).execute(draft, items, context);

    await _db.secretaryDao.updateDraft(
      draftId,
      SecretaryDraftsCompanion(
        status: const Value('executed'),
        resultRefId: Value(resultRef),
      ),
    );
    return resultRef;
  }
}
