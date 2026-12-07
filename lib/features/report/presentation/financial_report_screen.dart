import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/money.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/report/presentation/widgets/report_widgets.dart';

final financialReportProvider =
    FutureProvider.autoDispose<FinancialReportDrift>((ref) async {
      final db = ref.watch(driftDatabaseProvider);
      final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
      final now = DateTime.now();
      final startOfMonth = DateTime(now.year, now.month, 1);
      final endOfMonth = DateTime(now.year, now.month + 1, 1);
      return db.salesDao.getFinancialReport(
        start: startOfMonth,
        end: endOfMonth,
        bodegaIds: validBodegaIds,
      );
    });

const _meses = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', //
  'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

class FinancialReportScreen extends ConsumerStatefulWidget {
  const FinancialReportScreen({super.key});

  @override
  ConsumerState<FinancialReportScreen> createState() =>
      _FinancialReportScreenState();
}

class _FinancialReportScreenState extends ConsumerState<FinancialReportScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Finanzas', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final reportAsync = ref.watch(financialReportProvider);
    final now = DateTime.now();
    final mes = '${_meses[now.month - 1]} ${now.year}';

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: reportAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ReportError(
          error: e,
          onRetry: () => ref.invalidate(financialReportProvider),
        ),
        data: (r) {
          final positivo = r.utilidadNeta >= 0;
          return ReportBody(
            onRefresh: () => ref.refresh(financialReportProvider.future),
            children: [
              ReportChartCard(
                key: const Key('fr_utilidad'),
                title: 'Ganancia neta · $mes',
                value: Money.format(r.utilidadNeta),
                badge: DsBadge(
                  'Margen ${r.margen.toStringAsFixed(1)}%',
                  tone: positivo ? DsTone.success : DsTone.danger,
                ),
                child: Text(
                  positivo
                      ? 'Lo que te queda después de costos y gastos del mes.'
                      : 'Este mes los costos y gastos superan los ingresos.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const DsSectionHeader('Estado de resultados'),
              DsCard(
                key: const Key('fr_estado'),
                child: Column(
                  children: [
                    ReportValueRow(
                      label: 'Ingresos',
                      value: '+ ${Money.format(r.ingresos)}',
                      valueColor: AppColors.textSuccess,
                    ),
                    ReportValueRow(
                      label: 'Costo de lo vendido',
                      value: '− ${Money.format(r.costoVenta)}',
                      valueColor: AppColors.textDanger,
                    ),
                    const Divider(height: 20),
                    ReportValueRow(
                      label: 'Ganancia bruta',
                      value: Money.format(r.utilidadBruta),
                      strong: true,
                    ),
                    ReportValueRow(
                      label: 'Gastos operativos',
                      value: '− ${Money.format(r.gastosOperativos)}',
                      valueColor: AppColors.textDanger,
                    ),
                    const Divider(height: 20),
                    ReportValueRow(
                      key: const Key('fr_neta'),
                      label: 'Ganancia neta',
                      value: Money.format(r.utilidadNeta),
                      valueColor: positivo
                          ? AppColors.textSuccess
                          : AppColors.textDanger,
                      strong: true,
                    ),
                  ],
                ),
              ),
              if (r.ingresos > 0) ...[
                const DsSectionHeader('¿A dónde va cada córdoba?'),
                _Distribution(report: r),
              ] else
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: DsEmptyState(
                    icon: Icons.pie_chart_outline_rounded,
                    title: 'Sin ventas este mes',
                    description:
                        'Cuando registres ventas verás aquí cómo se reparten tus ingresos.',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Distribution extends StatelessWidget {
  const _Distribution({required this.report});

  final FinancialReportDrift report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    String pct(double v) => '${(v / r.ingresos * 100).toStringAsFixed(0)}%';
    final parts = <(String, double, Color)>[
      ('Costo de lo vendido', r.costoVenta, AppColors.iconDanger),
      if (r.gastosOperativos > 0)
        ('Gastos operativos', r.gastosOperativos, AppColors.iconWarning),
      if (r.utilidadNeta > 0) ('Ganancia', r.utilidadNeta, AppColors.bgBrand),
    ];
    return ReportChartCard(
      key: const Key('fr_distribucion'),
      child: Column(
        children: [
          SizedBox(
            height: 160,
            child: PieChart(
              PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 44,
                sections: [
                  for (final p in parts)
                    PieChartSectionData(
                      color: p.$3,
                      value: p.$2,
                      showTitle: false,
                      radius: 28,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (final p in parts)
            ReportLegendRow(
              color: p.$3,
              label: p.$1,
              value: '${Money.format(p.$2)} · ${pct(p.$2)}',
            ),
        ],
      ),
    );
  }
}
