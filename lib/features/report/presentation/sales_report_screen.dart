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

  /// {'nombre', 'cantidad', 'total'} ordenados por total.
  final List<Map<String, dynamic>> masVendidos;

  SalesReportModel({
    required this.ventasPorDia,
    required this.totalSemana,
    required this.ventasPorCategoria,
    required this.gananciaPorProducto,
    this.masVendidos = const [],
  });
}

final salesPeriodProvider = StateProvider.autoDispose<ReportPeriod>(
  (_) => ReportPeriod.semana,
);

/// Primer día y número de días (barras) del periodo.
(DateTime, int) salesPeriodBuckets(ReportPeriod p, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return switch (p) {
    ReportPeriod.hoy => (today, 1),
    ReportPeriod.semana => (today.subtract(Duration(days: now.weekday - 1)), 7),
    ReportPeriod.mes => (
      DateTime(now.year, now.month),
      DateTime(now.year, now.month + 1, 0).day,
    ),
  };
}

final salesReportProvider = FutureProvider.autoDispose<SalesReportModel>((
  ref,
) async {
  final db = ref.watch(driftDatabaseProvider);
  final period = ref.watch(salesPeriodProvider);
  final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
  final (start, days) = salesPeriodBuckets(period, DateTime.now());
  final report = await db.salesDao.getWeeklySalesReport(
    bodegaIds: validBodegaIds,
    start: start,
    days: days,
  );
  return SalesReportModel(
    ventasPorDia: report.ventasPorDia,
    totalSemana: report.totalSemana,
    ventasPorCategoria: report.ventasPorCategoria,
    gananciaPorProducto: report.gananciaPorProducto,
    masVendidos: report.masVendidos,
  );
});

class SalesReportScreen extends ConsumerStatefulWidget {
  const SalesReportScreen({super.key});

  @override
  ConsumerState<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends ConsumerState<SalesReportScreen>
    with AppBarConfigMixin {
  static const _weekLabels = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

  String _rangeLabel(ReportPeriod p) {
    final (start, days) = salesPeriodBuckets(p, DateTime.now());
    final end = start.add(Duration(days: days - 1));
    if (days == 1) return EsDate.completa(start);
    return start.month == end.month
        ? '${start.day} – ${EsDate.corta(end)} ${end.year}'
        : '${EsDate.corta(start)} – ${EsDate.corta(end)} ${end.year}';
  }

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Ventas',
          subtitle: _rangeLabel(ref.read(salesPeriodProvider)),
          showBackButton: true,
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  Future<void> _refresh() => ref.refresh(salesReportProvider.future);

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(salesPeriodProvider);
    final reportAsync = ref.watch(salesReportProvider);
    final (titulo, actual, vacio) = switch (period) {
      ReportPeriod.hoy => ('Total de hoy', 'Hoy', 'Sin ventas hoy'),
      ReportPeriod.semana => (
        'Total de la semana',
        'Semana actual',
        'Sin ventas esta semana',
      ),
      ReportPeriod.mes => (
        'Total del mes',
        'Mes actual',
        'Sin ventas este mes',
      ),
    };

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: ReportPeriodSelector(
              keyPrefix: 'sr',
              value: period,
              onChanged: (p) {
                ref.read(salesPeriodProvider.notifier).state = p;
                Future.microtask(configureAppBar);
              },
            ),
          ),
          Expanded(
            child: reportAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ReportError(
                error: e,
                onRetry: () => ref.invalidate(salesReportProvider),
              ),
              data: (report) {
                final dias = report.ventasPorDia.where((v) => v > 0).length;
                final promedio = dias == 0 ? 0.0 : report.totalSemana / dias;
                final labels = report.ventasPorDia.length == 7
                    ? _weekLabels
                    : [
                        for (var i = 0; i < report.ventasPorDia.length; i++)
                          report.ventasPorDia.length == 1
                              ? 'Hoy'
                              : (i == 0 || (i + 1) % 5 == 0 ? '${i + 1}' : ''),
                      ];
                return ReportBody(
                  onRefresh: _refresh,
                  children: [
                    DsCard(
                      key: const Key('sr_kpi_total'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  titulo,
                                  style: AppTypography.bodySmall.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: DsBadge(actual, tone: DsTone.brand),
                                ),
                              ),
                            ],
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              Money.format(report.totalSemana),
                              style: AppTypography.h2,
                            ),
                          ),
                          if (dias > 0)
                            Text(
                              '$dias ${dias == 1 ? 'día' : 'días'} con ventas · promedio ${Money.format(promedio)}',
                              key: const Key('sr_promedio'),
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 150,
                            child: _DayBarChart(
                              values: report.ventasPorDia,
                              labels: labels,
                            ),
                          ),
                          if (report.totalSemana == 0) ...[
                            const SizedBox(height: 8),
                            Text(
                              '$vacio. Cuando vendas, verás aquí el total por día.',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (report.masVendidos.isNotEmpty) ...[
                      const DsSectionHeader('Más vendidos'),
                      for (final item in report.masVendidos.take(5))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _TopProductRow(item: item),
                        ),
                    ],
                    if (report.gananciaPorProducto.isNotEmpty) ...[
                      const DsSectionHeader('Ganancia por producto'),
                      DsCard(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                        child: Column(
                          children: [
                            for (final item in report.gananciaPorProducto)
                              ReportValueRow(
                                label: '${item['nombre']}',
                                value: Money.format(
                                  (item['ganancia'] as num?)?.toDouble() ?? 0,
                                ),
                                valueColor: AppColors.textSuccess,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TopProductRow extends StatelessWidget {
  const _TopProductRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final cantidad = (item['cantidad'] as num?)?.toDouble() ?? 0;
    final unidades = cantidad % 1 == 0
        ? cantidad.toInt().toString()
        : cantidad.toStringAsFixed(1);
    return DsCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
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
                  '${item['nombre']}',
                  style: AppTypography.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '$unidades ${unidades == '1' ? 'unidad' : 'unidades'}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                Money.format((item['total'] as num?)?.toDouble() ?? 0),
                style: AppTypography.titleSmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Barras por día; los días sin ventas se ven como un trazo gris.
class _DayBarChart extends StatelessWidget {
  const _DayBarChart({required this.values, required this.labels});

  final List<double> values;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final maxV = values.fold(0.0, (m, v) => v > m ? v : m);
    final bound = maxV == 0 ? 1.0 : maxV * 1.15;
    final today = DateTime.now();
    final todayIdx = values.length == 7
        ? today.weekday - 1
        : values.length == 1
        ? 0
        : today.day - 1;
    final barWidth = values.length > 10 ? 6.0 : 22.0;
    return Semantics(
      label: [
        for (var i = 0; i < values.length; i++)
          if (values[i] > 0)
            '${labels[i].isEmpty ? i + 1 : labels[i]}: ${Money.format(values[i])}',
      ].join('; '),
      child: ExcludeSemantics(
        child: BarChart(
          BarChartData(
            minY: 0,
            maxY: bound,
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => AppColors.bgInverse,
                getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                    values[group.x] <= 0
                    ? null
                    : BarTooltipItem(
                        Money.compact(values[group.x]),
                        AppTypography.labelMedium.copyWith(
                          color: AppColors.textOnBrand,
                        ),
                      ),
              ),
            ),
            titlesData: FlTitlesData(
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 24,
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (i < 0 || i >= labels.length) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(
                      meta: meta,
                      space: 6,
                      child: Text(
                        labels[i],
                        style: AppTypography.labelSmall.copyWith(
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
            gridData: const FlGridData(show: false),
            barGroups: [
              for (var i = 0; i < values.length; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: values[i] > 0 ? values[i] : bound * 0.02,
                      color: values[i] <= 0
                          ? AppColors.borderStrong
                          : i == todayIdx
                          ? AppColors.bgBrand
                          : AppColors.teal200,
                      width: barWidth,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
