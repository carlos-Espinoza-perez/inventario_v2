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

final financialPeriodProvider = StateProvider.autoDispose<ReportPeriod>(
  (_) => ReportPeriod.mes,
);

final financialReportProvider =
    FutureProvider.autoDispose<FinancialReportDrift>((ref) async {
      final db = ref.watch(driftDatabaseProvider);
      final period = ref.watch(financialPeriodProvider);
      final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
      final (start, end) = reportPeriodRange(period, DateTime.now());
      return db.salesDao.getFinancialReport(
        start: start,
        end: end,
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
    final now = DateTime.now();
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Finanzas',
          subtitle: '${_meses[now.month - 1]} ${now.year}',
          showBackButton: true,
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(financialPeriodProvider);
    final reportAsync = ref.watch(financialReportProvider);
    final del = switch (period) {
      ReportPeriod.hoy => 'de hoy',
      ReportPeriod.semana => 'de la semana',
      ReportPeriod.mes => 'del mes',
    };
    final enPeriodo = reportPeriodLabel(period);

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: ReportPeriodSelector(
              keyPrefix: 'fr',
              value: period,
              onChanged: (p) =>
                  ref.read(financialPeriodProvider.notifier).state = p,
            ),
          ),
          Expanded(
            child: reportAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => ReportError(
                error: e,
                onRetry: () => ref.invalidate(financialReportProvider),
              ),
              data: (r) {
                final positivo = r.utilidadNeta >= 0;
                final netColor = positivo
                    ? AppColors.textSuccess
                    : AppColors.textDanger;
                final explicacion = r.ingresos == 0
                    ? (r.gastosOperativos > 0
                          ? 'Hubo gastos pero no ventas $enPeriodo'
                          : 'Sin ventas ni gastos $enPeriodo')
                    : positivo
                    ? 'Lo que queda después de costos y gastos'
                    : 'Los costos y gastos superan los ingresos';
                return ReportBody(
                  onRefresh: () => ref.refresh(financialReportProvider.future),
                  children: [
                    DsCard(
                      key: const Key('fr_utilidad'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Utilidad neta $del',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              Money.format(r.utilidadNeta),
                              style: AppTypography.h2.copyWith(color: netColor),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: DsBadge(
                                  'Margen ${r.margen.toStringAsFixed(1)}%',
                                  tone: positivo
                                      ? DsTone.success
                                      : DsTone.danger,
                                ),
                              ),
                              Text(
                                explicacion,
                                style: AppTypography.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const _Overline('Estado de resultados'),
                    DsCard(
                      key: const Key('fr_estado'),
                      child: Column(
                        children: [
                          ReportValueRow(
                            label: 'Ingresos por ventas',
                            value: Money.format(r.ingresos),
                          ),
                          ReportValueRow(
                            label: 'Costo de lo vendido',
                            value: '− ${Money.format(r.costoVenta)}',
                          ),
                          const Divider(height: 20),
                          ReportValueRow(
                            label: 'Utilidad bruta',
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
                            label: 'Utilidad neta',
                            value: Money.format(r.utilidadNeta),
                            valueColor: netColor,
                            strong: true,
                          ),
                        ],
                      ),
                    ),
                    if (r.gastosPorCategoria.isNotEmpty) ...[
                      const _Overline('Gastos por categoría'),
                      _ExpensesByCategory(report: r),
                    ],
                    if (r.ingresos == 0 && r.gastosOperativos == 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 24),
                        child: DsEmptyState(
                          icon: Icons.pie_chart_outline_rounded,
                          title: 'Sin movimientos $enPeriodo',
                          description:
                              'Cuando registres ventas o gastos verás aquí tu estado de resultados.',
                        ),
                      ),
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

class _Overline extends StatelessWidget {
  const _Overline(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        text.toUpperCase(),
        style: AppTypography.overline.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}

class _ExpensesByCategory extends StatelessWidget {
  const _ExpensesByCategory({required this.report});

  final FinancialReportDrift report;

  @override
  Widget build(BuildContext context) {
    final total = report.gastosOperativos <= 0 ? 1.0 : report.gastosOperativos;
    final entries = report.gastosPorCategoria.entries.toList();
    return DsCard(
      key: const Key('fr_gastos'),
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    entries[i].key,
                    style: AppTypography.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${Money.format(entries[i].value)} · ${(entries[i].value / total * 100).toStringAsFixed(0)}%',
                      style: AppTypography.titleSmall,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (entries[i].value / total).clamp(0, 1).toDouble(),
                minHeight: 6,
                color: AppColors.iconDanger,
                backgroundColor: AppColors.bgSurfaceMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
