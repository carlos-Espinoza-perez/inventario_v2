import 'package:drift/drift.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/inventory_requests.dart';
import 'package:inventario_v2/core/db/models/product_catalog_models.dart';
import 'package:inventario_v2/core/db/models/producto_stock_drift.dart';
import 'package:inventario_v2/core/utils/fuzzy_search.dart';

class InventarioRepository {
  final AppDatabase _db;

  InventarioRepository(this._db);

  Future<List<ProductCatalogItemDrift>> searchCatalogItems(
    String query,
    String bodegaId,
  ) async {
    final queryTrimmed = query.trim();
    if (queryTrimmed.isEmpty) {
      return _db.inventoryDao.getCatalogItems(bodegaId: bodegaId, limit: 15);
    }

    // Pre-filtrado SQL: máximo 100 candidatos con LIKE, evita cargar miles en RAM
    final sqlCandidates = await _db.inventoryDao.getCatalogItems(
      bodegaId: bodegaId,
      query: queryTrimmed,
      limit: 100,
    );
    if (sqlCandidates.isEmpty) return [];

    final queryWords = queryTrimmed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final filtered = sqlCandidates.where((item) {
      final targetText =
          '${item.producto.nombre} ${item.producto.codigoPersonalizado ?? ''}';
      return queryWords.every(
        (qWord) => FuzzySearch.isMatch(qWord, targetText),
      );
    }).toList();

    return filtered.take(15).toList();
  }

  Future<List<Inventario>> getInventariosByProductId(String productId) async {
    final variants = await _db.inventoryDao.getVariantesByProductoId(productId);
    if (variants.isEmpty) return [];
    return (_db.select(_db.inventarios)..where(
          (tbl) => tbl.productoVarianteId.isIn(
            variants.map((variant) => variant.id).toList(),
          ),
        ))
        .get();
  }

  Future<Inventario?> getStockByProductAndBodega(
    String productId,
    String bodegaId,
    String? productVariantId,
  ) {
    return (_db.select(_db.inventarios)
          ..where(
            (tbl) => productVariantId != null
                ? tbl.productoVarianteId.equals(productVariantId)
                : tbl.productoVarianteId.isInQuery(
                    _db.selectOnly(_db.productoVariantes)
                      ..addColumns([_db.productoVariantes.id])
                      ..where(
                        _db.productoVariantes.productoId.equals(productId),
                      ),
                  ),
          )
          ..where((tbl) => tbl.bodegaId.equals(bodegaId))
          ..limit(1))
        .getSingleOrNull();
  }

  Future<InventoryProductLookup?> buscarProductoPorCodigoONombre(
    String query,
  ) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return null;

    final variantes =
        await (_db.select(_db.productoVariantes)
              ..where((tbl) => tbl.sku.equals(normalized))
              ..limit(1))
            .getSingleOrNull();

    if (variantes != null) {
      final producto = await _db.inventoryDao.getProductoById(
        variantes.productoId,
      );
      if (producto != null) {
        return InventoryProductLookup(
          productId: producto.id,
          productVariantId: variantes.id,
          nombre: producto.nombre,
          categoriaId: producto.categoriaId,
          codigo: producto.codigoPersonalizado,
          sku: variantes.sku,
          talla: variantes.talla,
          color: variantes.color,
          ultimoCosto: producto.ultimoCosto,
          precioBase: (variantes.precioEspecifico ?? 0) > 0
              ? variantes.precioEspecifico!
              : (producto.precioBase ?? 0) > 0
              ? producto.precioBase!
              : producto.ultimoPrecioVenta,
        );
      }
    }

    final producto = await _db.inventoryDao.searchProductoByCodeOrName(
      normalized,
    );
    if (producto == null) return null;

    final variante =
        await (_db.select(_db.productoVariantes)
              ..where((tbl) => tbl.productoId.equals(producto.id))
              ..orderBy([(tbl) => OrderingTerm.asc(tbl.sku)])
              ..limit(1))
            .getSingleOrNull();

    return InventoryProductLookup(
      productId: producto.id,
      productVariantId: variante?.id,
      nombre: producto.nombre,
      categoriaId: producto.categoriaId,
      codigo: producto.codigoPersonalizado,
      sku: variante?.sku,
      talla: variante?.talla,
      color: variante?.color,
      ultimoCosto: variante?.costoEspecifico ?? producto.ultimoCosto,
      precioBase: (variante?.precioEspecifico ?? 0) > 0
          ? variante!.precioEspecifico!
          : (producto.precioBase ?? 0) > 0
          ? producto.precioBase!
          : producto.ultimoPrecioVenta,
    );
  }

  Future<List<Producto>> buscarProductosPorSimilitud(String query) async {
    final queryTrimmed = query.trim();
    if (queryTrimmed.isEmpty) {
      return _db.inventoryDao.searchProductosList('');
    }

    // Pre-filtrado SQL con LIKE: máximo 100 candidatos antes del fuzzy
    final sqlCandidates = await _db.inventoryDao.searchProductosListExpanded(
      queryTrimmed,
      limit: 100,
    );
    if (sqlCandidates.isEmpty) return [];

    final queryWords = queryTrimmed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final filtered = sqlCandidates.where((producto) {
      final targetText =
          '${producto.nombre} ${producto.codigoPersonalizado ?? ''}';
      return queryWords.every(
        (qWord) => FuzzySearch.isMatch(qWord, targetText),
      );
    }).toList();

    return filtered.take(15).toList();
  }

  Future<void> asignarCodigoAProducto({
    required String productId,
    required String barcode,
  }) {
    return _db.inventoryDao.assignBarcodeToProduct(
      productoId: productId,
      barcode: barcode,
    );
  }

  Future<ProductoVariante> resolveVariantForEntry({
    required String productId,
    required String? sku,
    required String? talla,
    required String? color,
    required double? precioVenta,
    required double? costo,
  }) {
    return _db.inventoryDao.resolveVariantForEntry(
      productoId: productId,
      sku: sku,
      talla: talla,
      color: color,
      precioVenta: precioVenta,
      costo: costo,
    );
  }

  Future<void> actualizarPrecioVentaVariante({
    required String productId,
    required String productVariantId,
    required String? bodegaId,
    required double precioVenta,
  }) {
    return _db.inventoryDao.actualizarPrecioVentaVariante(
      productoId: productId,
      productoVarianteId: productVariantId,
      bodegaId: bodegaId,
      precioVenta: precioVenta,
    );
  }

  Future<void> actualizarCostoVariante({
    required String productId,
    required String productVariantId,
    required String? bodegaId,
    required double costo,
  }) {
    return _db.inventoryDao.actualizarCostoVariante(
      productoId: productId,
      productoVarianteId: productVariantId,
      bodegaId: bodegaId,
      costo: costo,
    );
  }

  Future<TransferItemDraft?> crearBorradorTrasladoDesdeCodigo({
    required String query,
    required String bodegaOrigenId,
  }) async {
    final producto = await buscarProductoPorCodigoONombre(query);
    if (producto == null) return null;

    final inventario = await getStockByProductAndBodega(
      producto.productId,
      bodegaOrigenId,
      producto.productVariantId,
    );

    if (inventario == null || inventario.cantidadActual <= 0) {
      return null;
    }

    return TransferItemDraft(
      productId: producto.productId,
      productVariantId: producto.productVariantId,
      nombre: producto.nombre,
      sku: producto.sku ?? producto.codigo ?? producto.productId,
      size: producto.talla ?? 'General',
      color: producto.color,
      availableStock: inventario.cantidadActual,
      cost: inventario.costoPromedio,
      price: inventario.precioVenta,
    );
  }

  Future<List<Map<String, dynamic>>> getVariantsWithStock(
    String productId,
    String bodegaId,
  ) async {
    if (bodegaId.isEmpty) {
      final variantes = await _db.inventoryDao.getVariantesByProductoId(
        productId,
      );
      final producto = await _db.inventoryDao.getProductoById(productId);
      return variantes
          .map(
            (item) => {
              'talla': item.talla ?? 'General',
              'color': item.color,
              'cantidad': 0.0,
              'stock': 0.0,
              'precio': _resolvePrice(
                null,
                item.precioEspecifico,
                producto?.precioBase,
                producto?.ultimoPrecioVenta,
              ),
              'costo': (item.costoEspecifico ?? 0) > 0
                  ? item.costoEspecifico!
                  : producto?.ultimoCosto ?? 0.0,
              'sku': item.sku,
              'varianteId': item.id,
            },
          )
          .toList();
    }

    final stock = await _db.inventoryDao.getStockRealPorBodega(bodegaId);
    return stock
        .where((item) => item.producto.id == productId)
        .map(
          (item) => {
            'talla': item.variante.talla ?? 'General',
            'color': item.variante.color,
            'cantidad': item.inventario.cantidadActual,
            'stock': item.inventario.cantidadActual,
            'precio': _resolvePrice(
              item.inventario.precioVenta,
              item.variante.precioEspecifico,
              item.producto.precioBase,
              item.producto.ultimoPrecioVenta,
            ),
            'costo': (item.variante.costoEspecifico ?? 0) > 0
                ? item.variante.costoEspecifico!
                : item.inventario.costoPromedio > 0
                ? item.inventario.costoPromedio
                : item.producto.ultimoCosto,
            'sku': item.variante.sku,
            'varianteId': item.variante.id,
          },
        )
        .toList();
  }

  double _resolvePrice(
    double? precioVenta,
    double? precioEspecifico,
    double? precioBase,
    double? ultimoPrecioVenta,
  ) {
    if ((precioVenta ?? 0) > 0) return precioVenta!;
    if ((precioEspecifico ?? 0) > 0) return precioEspecifico!;
    if ((precioBase ?? 0) > 0) return precioBase!;
    return ultimoPrecioVenta ?? 0.0;
  }

  Future<void> registrarEntrada(InventoryEntryRequest request) {
    return _db.inventoryDao.registrarMovimientoLogistico(request);
  }

  Future<void> registrarTraslado(TransferRequest request) {
    return _db.inventoryDao.registrarMovimientoLogistico(request);
  }

  Future<List<ProductoStockDrift>> getStockRealPorBodega(String bodegaId) {
    return _db.inventoryDao.getStockRealPorBodega(bodegaId);
  }
}
