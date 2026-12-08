import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/money.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/report/presentation/widgets/report_widgets.dart';

class InventoryReportModel {
  final double valorTotal;
  final int totalItems;
  final int criticos;
  final int medios;
  final int saludables;
  final List<LowStockItem> lowStock;

  InventoryReportModel({
    required this.valorTotal,
    required this.totalItems,
    required this.criticos,
    required this.medios,
    required this.saludables,
    required this.lowStock,
  });
}

class LowStockItem {
  final String nombre;
  final String sku;
  final int cantidadActual;
  final int stockMinimo;

  LowStockItem({
    required this.nombre,
    required this.sku,
    required this.cantidadActual,
    required this.stockMinimo,
  });
}

final inventoryReportProvider =
    FutureProvider.autoDispose<InventoryReportModel>((ref) async {
      final db = ref.watch(driftDatabaseProvider);
      final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
      final report = await db.inventoryDao.getInventoryReport(
        bodegaIds: validBodegaIds,
      );

      return InventoryReportModel(
        valorTotal: report.valorTotal,
        totalItems: report.totalItems,
        criticos: report.criticos,
        medios: report.medios,
        saludables: report.saludables,
        lowStock: report.lowStock
            .map(
              (item) => LowStockItem(
                nombre: item.nombre,
                sku: item.sku,
                cantidadActual: item.cantidadActual,
                stockMinimo: item.stockMinimo,
              ),
            )
            .toList(),
      );
    });

class InventoryReportScreen extends ConsumerStatefulWidget {
  const InventoryReportScreen({super.key});

  @override
  ConsumerState<InventoryReportScreen> createState() =>
      _InventoryReportScreenState();
}

class _InventoryReportScreenState extends ConsumerState<InventoryReportScreen>
    with AppBarConfigMixin {
  String? _bodegaNombre;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Inventario',
          subtitle: [?_bodegaNombre, 'hoy'].join(' · '),
          showBackButton: true,
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  void _syncBodega(String? nombre) {
    if (nombre == null || nombre == _bodegaNombre) return;
    _bodegaNombre = nombre;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final bodega = ref.watch(currentBodegaProvider).valueOrNull;
    _syncBodega(bodega?.nombre);
    final reportAsync = ref.watch(inventoryReportProvider);
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ReportError(
          error: e,
          onRetry: () => ref.invalidate(inventoryReportProvider),
        ),
        data: (r) {
          final bajos = r.lowStock.length;
          return ReportBody(
            onRefresh: () => ref.refresh(inventoryReportProvider.future),
            children: [
              LayoutBuilder(
                builder: (context, c) {
                  final valor = DsKpiCard(
                    key: const Key('ir_kpi_valor'),
                    label: 'Valor al costo',
                    value: Money.format(r.valorTotal),
                    icon: Icons.inventory_2_outlined,
                    caption: '${r.totalItems} productos en stock',
                    highlighted: true,
                  );
                  final bajo = DsKpiCard(
                    key: const Key('ir_kpi_bajo'),
                    label: 'Stock bajo',
                    value: '$bajos ${bajos == 1 ? 'producto' : 'productos'}',
                    icon: Icons.warning_amber_rounded,
                    caption: bajos > 0 ? 'Revisar abajo' : 'Todo en orden',
                    tone: r.criticos > 0 ? DsTone.danger : DsTone.warning,
                  );
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  if (c.maxWidth < 340 || scale > 1.6) {
                    return Column(
                      children: [valor, const SizedBox(height: 12), bajo],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: valor),
                        const SizedBox(width: 12),
                        Expanded(child: bajo),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              if (r.totalItems == 0)
                const DsEmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'Sin productos en inventario',
                )
              else
                _HealthCard(report: r),
              if (r.lowStock.isNotEmpty) ...[
                DsSectionHeader(
                  'Stock bajo (${r.lowStock.length})',
                  actionLabel: bodega == null ? null : 'Crear entrada',
                  onAction: bodega == null
                      ? null
                      : () => context.push('/batch-entry/${bodega.id}'),
                ),
                DsCard(
                  key: const Key('ir_bajos'),
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < r.lowStock.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: AppColors.borderDefault,
                          ),
                        _LowStockRow(item: r.lowStock[i]),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _HealthCard extends StatelessWidget {
  const _HealthCard({required this.report});

  final InventoryReportModel report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    final parts = <(String, int, Color)>[
      ('Saludable', r.saludables, AppColors.iconSuccess),
      ('Medio', r.medios, AppColors.iconWarning),
      ('Crítico', r.criticos, AppColors.iconDanger),
    ];
    return DsCard(
      key: const Key('ir_salud'),
      semanticLabel:
          'Salud del stock: ${parts.map((p) => '${p.$1} ${p.$2}').join(', ')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Salud del stock', style: AppTypography.titleSmall),
          const SizedBox(height: 12),
          ExcludeSemantics(
            child: Row(
              children: [
                for (final p in parts)
                  if (p.$2 > 0)
                    Expanded(
                      flex: p.$2,
                      child: Container(
                        height: 10,
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        decoration: BoxDecoration(
                          color: p.$3,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ExcludeSemantics(
            child: Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                for (final p in parts)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: p.$3,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '${p.$1} ${p.$2}',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LowStockRow extends StatelessWidget {
  const _LowStockRow({required this.item});

  final LowStockItem item;

  @override
  Widget build(BuildContext context) {
    final agotado = item.cantidadActual <= 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.bgSurfaceMuted,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.checkroom_outlined,
              size: 20,
              color: AppColors.iconMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.nombre,
                  style: AppTypography.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.cantidadActual} de ${item.stockMinimo} mínimo',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: _StockTrailing(item: item, agotado: agotado),
            ),
          ),
        ],
      ),
    );
  }
}

class _StockTrailing extends StatelessWidget {
  const _StockTrailing({required this.item, required this.agotado});

  final LowStockItem item;
  final bool agotado;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('${item.cantidadActual} und', style: AppTypography.titleSmall),
        const SizedBox(height: 4),
        DsBadge(
          agotado ? 'Agotado' : 'Stock bajo',
          tone: agotado ? DsTone.danger : DsTone.warning,
        ),
      ],
    );
  }
}
