import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/utils/money.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/report/presentation/widgets/report_widgets.dart';

class SalesReportModel {
  final List<double> ventasPorDia;
  final double totalSemana;
  final Map<String, double> ventasPorCategoria;
  final List<Map<String, dynamic>> gananciaPorProducto;

  SalesReportModel({
    required this.ventasPorDia,
    required this.totalSemana,
    required this.ventasPorCategoria,
    required this.gananciaPorProducto,
  });
}

final salesReportProvider = FutureProvider.autoDispose<SalesReportModel>((
  ref,
) async {
  final db = ref.watch(driftDatabaseProvider);
  final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
  final report = await db.salesDao.getWeeklySalesReport(
    bodegaIds: validBodegaIds,
  );
  return SalesReportModel(
    ventasPorDia: report.ventasPorDia,
    totalSemana: report.totalSemana,
    ventasPorCategoria: report.ventasPorCategoria,
    gananciaPorProducto: report.gananciaPorProducto,
  );
});

class SalesReportScreen extends ConsumerStatefulWidget {
  const SalesReportScreen({super.key});

  @override
  ConsumerState<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends ConsumerState<SalesReportScreen>
    with AppBarConfigMixin {
  int _touchedIndex = -1;

  static const _dayLabels = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Reporte de ventas', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  Future<void> _refresh() => ref.refresh(salesReportProvider.future);

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(salesReportProvider);
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    final weekLabel = '${EsDate.corta(monday)} – ${EsDate.corta(sunday)}';

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ReportError(
          error: e,
          onRetry: () => ref.invalidate(salesReportProvider),
        ),
        data: (report) {
          final dias = report.ventasPorDia.where((v) => v > 0).length;
          final promedio = dias == 0 ? 0.0 : report.totalSemana / dias;
          return ReportBody(
            onRefresh: _refresh,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DsKpiCard(
                      key: const Key('sr_kpi_total'),
                      label: 'Esta semana',
                      value: Money.format(report.totalSemana),
                      icon: Icons.trending_up_rounded,
                      caption: weekLabel,
                      highlighted: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DsKpiCard(
                      key: const Key('sr_kpi_promedio'),
                      label: 'Promedio diario',
                      value: Money.format(promedio),
                      icon: Icons.calendar_today_outlined,
                      caption: '$dias ${dias == 1 ? 'día' : 'días'} con ventas',
                      tone: DsTone.info,
                    ),
                  ),
                ],
              ),
              const DsSectionHeader('Ventas por día'),
              ReportChartCard(
                key: const Key('sr_chart_dias'),
                child: SizedBox(
                  height: 200,
                  child: report.totalSemana == 0
                      ? const DsEmptyState(
                          icon: Icons.bar_chart_outlined,
                          title: 'Sin ventas esta semana',
                        )
                      : _WeekBarChart(
                          values: report.ventasPorDia,
                          labels: _dayLabels,
                          touchedIndex: _touchedIndex,
                          onTouch: (i) => setState(() => _touchedIndex = i),
                        ),
                ),
              ),
              if (report.ventasPorCategoria.isNotEmpty) ...[
                const DsSectionHeader('Ventas por categoría'),
                _CategoryCard(data: report.ventasPorCategoria),
              ],
              if (report.gananciaPorProducto.isNotEmpty) ...[
                const DsSectionHeader('Ganancia por producto'),
                for (final item in report.gananciaPorProducto)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DsListRow(
                      title: '${item['nombre']}',
                      leading: const DsIconTile(
                        Icons.sell_outlined,
                        tone: DsTone.success,
                      ),
                      trailing: DsAmount(
                        Money.format(
                          (item['ganancia'] as num?)?.toDouble() ?? 0,
                        ),
                        color: AppColors.textSuccess,
                      ),
                      showChevron: false,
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

class _WeekBarChart extends StatelessWidget {
  const _WeekBarChart({
    required this.values,
    required this.labels,
    required this.touchedIndex,
    required this.onTouch,
  });

  final List<double> values;
  final List<String> labels;
  final int touchedIndex;
  final ValueChanged<int> onTouch;

  @override
  Widget build(BuildContext context) {
    final todayIdx = DateTime.now().weekday - 1;
    return BarChart(
      BarChartData(
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.bgInverse,
            getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                BarTooltipItem(
                  Money.compact(rod.toY),
                  AppTypography.labelMedium.copyWith(
                    color: AppColors.textOnBrand,
                  ),
                ),
          ),
          touchCallback: (event, response) {
            if (!event.isInterestedForInteractions || response?.spot == null) {
              onTouch(-1);
              return;
            }
            onTouch(response!.spot!.touchedBarGroupIndex);
          },
        ),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                final i = value.toInt().clamp(0, 6);
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(
                    labels[i],
                    style: AppTypography.labelMedium.copyWith(
                      color: i == todayIdx
                          ? AppColors.textBrand
                          : AppColors.textMuted,
                    ),
                  ),
                );
              },
            ),
          ),
          leftTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
        ),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppColors.borderDefault, strokeWidth: 1),
        ),
        barGroups: List.generate(7, (i) {
          final active =
              i == touchedIndex || (touchedIndex < 0 && i == todayIdx);
          return BarChartGroupData(
            x: i,
            barRods: [
              BarChartRodData(
                toY: values[i],
                color: active ? AppColors.bgBrand : AppColors.teal200,
                width: 22,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(6),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.data});

  final Map<String, double> data;

  @override
  Widget build(BuildContext context) {
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold(0.0, (s, e) => s + e.value);
    return ReportChartCard(
      key: const Key('sr_chart_categorias'),
      child: Column(
        children: [
          SizedBox(
            height: 160,
            child: PieChart(
              PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 44,
                sections: [
                  for (var i = 0; i < entries.length; i++)
                    PieChartSectionData(
                      color: reportChartColor(i),
                      value: entries[i].value,
                      showTitle: false,
                      radius: 28,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < entries.length; i++)
            ReportLegendRow(
              color: reportChartColor(i),
              label: entries[i].key,
              value:
                  '${Money.format(entries[i].value)} · ${total > 0 ? (entries[i].value / total * 100).toStringAsFixed(0) : 0}%',
            ),
        ],
      ),
    );
  }
}
