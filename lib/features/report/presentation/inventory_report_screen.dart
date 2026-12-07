import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Reporte de inventario', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(inventoryReportProvider);
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ReportError(
          error: e,
          onRetry: () => ref.invalidate(inventoryReportProvider),
        ),
        data: (r) => ReportBody(
          onRefresh: () => ref.refresh(inventoryReportProvider.future),
          children: [
            Row(
              children: [
                Expanded(
                  child: DsKpiCard(
                    key: const Key('ir_kpi_valor'),
                    label: 'Valor en bodega',
                    value: Money.format(r.valorTotal),
                    icon: Icons.inventory_2_outlined,
                    caption: '${r.totalItems} productos',
                    highlighted: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DsKpiCard(
                    key: const Key('ir_kpi_bajo'),
                    label: 'Stock bajo',
                    value: '${r.criticos + r.medios}',
                    icon: Icons.warning_amber_rounded,
                    caption: '${r.criticos} críticos',
                    tone: r.criticos > 0 ? DsTone.danger : DsTone.warning,
                  ),
                ),
              ],
            ),
            const DsSectionHeader('Salud del stock'),
            if (r.totalItems == 0)
              const DsEmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'Sin productos en inventario',
              )
            else
              _HealthCard(report: r),
            if (r.lowStock.isNotEmpty) ...[
              DsSectionHeader('Por reponer (${r.lowStock.length})'),
              for (final item in r.lowStock)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _LowStockRow(item: item),
                ),
            ],
          ],
        ),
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
    return ReportChartCard(
      key: const Key('ir_salud'),
      child: Column(
        children: [
          SizedBox(
            height: 160,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: 2,
                    centerSpaceRadius: 48,
                    sections: [
                      for (final p in parts)
                        if (p.$2 > 0)
                          PieChartSectionData(
                            color: p.$3,
                            value: p.$2.toDouble(),
                            showTitle: false,
                            radius: 26,
                          ),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${r.totalItems}', style: AppTypography.h2),
                    Text(
                      'productos',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (final p in parts)
            ReportLegendRow(color: p.$3, label: p.$1, value: '${p.$2}'),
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
    final critico =
        item.cantidadActual <= 0 || item.cantidadActual < item.stockMinimo / 2;
    final tone = critico ? DsTone.danger : DsTone.warning;
    return DsListRow(
      title: item.nombre,
      subtitle: 'SKU ${item.sku} · mínimo ${item.stockMinimo}',
      leading: DsIconTile(
        critico ? Icons.error_outline : Icons.warning_amber_rounded,
        tone: tone,
      ),
      trailing: DsBadge(
        item.cantidadActual <= 0 ? 'Agotado' : '${item.cantidadActual} uds',
        tone: tone,
      ),
      showChevron: false,
    );
  }
}
