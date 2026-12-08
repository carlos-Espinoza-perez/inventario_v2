import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';

/// Resumen de una bodega para la tarjeta de Inventario (Figma I17).
/// Solo lectura; reutiliza consultas existentes del DAO.
class WarehouseSummary {
  const WarehouseSummary({
    required this.unidades,
    required this.valorCosto,
    required this.stockBajo,
  });
  final double unidades;
  final double valorCosto;
  final int stockBajo;
}

final warehouseSummaryProvider = FutureProvider.autoDispose
    .family<WarehouseSummary, String>((ref, bodegaId) async {
      ref.watch(autoSyncProvider.select((s) => s.value?.lastSync));
      final db = ref.watch(driftDatabaseProvider);
      final inv = db.inventarios;
      final sumExp = inv.cantidadActual.sum();
      final row =
          await (db.selectOnly(inv)
                ..addColumns([sumExp])
                ..where(
                  inv.bodegaId.equals(bodegaId) &
                      inv.estado.equals(true) &
                      inv.fechaEliminacion.isNull(),
                ))
              .getSingleOrNull();
      final valor = await db.inventoryDao.getValorTotalInventario(
        bodegaIds: {bodegaId},
      );
      final low = await db.inventoryDao.getLowStockProducts(
        bodegaIds: {bodegaId},
      );
      return WarehouseSummary(
        unidades: row?.read(sumExp) ?? 0,
        valorCosto: valor,
        stockBajo: low.length,
      );
    });

/// Conteos del catálogo global (productos y categorías activas de la empresa).
class CatalogCounts {
  const CatalogCounts({required this.productos, required this.categorias});
  final int productos;
  final int categorias;
}

final catalogCountsProvider = FutureProvider.autoDispose<CatalogCounts>((
  ref,
) async {
  ref.watch(autoSyncProvider.select((s) => s.value?.lastSync));
  final db = ref.watch(driftDatabaseProvider);
  final empresaId = await db.inventoryDao.getRequiredEmpresaId();
  final p = db.productos;
  final c = db.categorias;
  final pCount = p.id.count();
  final cCount = c.id.count();
  final pr =
      await (db.selectOnly(p)
            ..addColumns([pCount])
            ..where(
              p.empresaId.equals(empresaId) &
                  p.estado.equals(true) &
                  p.fechaEliminacion.isNull(),
            ))
          .getSingle();
  final cr =
      await (db.selectOnly(c)
            ..addColumns([cCount])
            ..where(
              c.empresaId.equals(empresaId) &
                  c.estado.equals(true) &
                  c.fechaEliminacion.isNull(),
            ))
          .getSingle();
  return CatalogCounts(
    productos: pr.read(pCount) ?? 0,
    categorias: cr.read(cCount) ?? 0,
  );
});
