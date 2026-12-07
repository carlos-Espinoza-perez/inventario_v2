import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/utils/money.dart';
import 'package:inventario_v2/features/report/presentation/widgets/report_widgets.dart';

final cashAuditProvider = FutureProvider.autoDispose<List<CashAuditDrift>>((
  ref,
) async {
  final db = ref.watch(driftDatabaseProvider);
  return db.salesDao.getCashAuditReport(limit: 20);
});

/// Estado visual de un cierre según su diferencia.
({String label, DsTone tone}) auditEstado(CashAuditDrift s) {
  if (s.estado == 'abierta') return (label: 'En curso', tone: DsTone.info);
  if (s.diferencia.abs() < 0.005) {
    return (label: 'Cuadrada', tone: DsTone.success);
  }
  if (s.diferencia > 0) {
    return (
      label: 'Sobrante ${Money.format(s.diferencia)}',
      tone: DsTone.warning,
    );
  }
  return (
    label: 'Faltante ${Money.format(-s.diferencia)}',
    tone: DsTone.danger,
  );
}

class CashFlowReportScreen extends ConsumerStatefulWidget {
  const CashFlowReportScreen({super.key});

  @override
  ConsumerState<CashFlowReportScreen> createState() =>
      _CashFlowReportScreenState();
}

class _CashFlowReportScreenState extends ConsumerState<CashFlowReportScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Cierres de caja', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(cashAuditProvider);
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ReportError(
          error: e,
          onRetry: () => ref.invalidate(cashAuditProvider),
        ),
        data: (sessions) {
          final cerradas = sessions
              .where((s) => s.estado == 'cerrada')
              .toList();
          final perfectos = cerradas
              .where((s) => s.diferencia.abs() < 0.005)
              .length;
          final faltante = cerradas
              .where((s) => s.diferencia < 0)
              .fold(0.0, (sum, s) => sum + s.diferencia);
          final pct = cerradas.isEmpty
              ? 0
              : (perfectos / cerradas.length * 100).round();
          // Gráfico: últimos 7 cierres, del más antiguo al más reciente.
          final chart = cerradas.take(7).toList().reversed.toList();

          return ReportBody(
            onRefresh: () => ref.refresh(cashAuditProvider.future),
            children: [
              Row(
                children: [
                  Expanded(
                    child: DsKpiCard(
                      key: const Key('cf_kpi_cuadradas'),
                      label: 'Cuadradas',
                      value: '$pct%',
                      icon: Icons.check_circle_outline,
                      caption: '$perfectos de ${cerradas.length} cierres',
                      tone: DsTone.success,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DsKpiCard(
                      key: const Key('cf_kpi_faltante'),
                      label: 'Faltante total',
                      value: Money.format(-faltante),
                      icon: faltante < 0
                          ? Icons.warning_amber_rounded
                          : Icons.verified_outlined,
                      caption: faltante < 0
                          ? 'Revisa los cierres'
                          : 'Sin faltantes',
                      tone: faltante < 0 ? DsTone.danger : DsTone.success,
                    ),
                  ),
                ],
              ),
              if (chart.isNotEmpty) ...[
                DsSectionHeader(
                  'Diferencias · últimos ${chart.length} cierres',
                ),
                ReportChartCard(
                  key: const Key('cf_chart'),
                  child: SizedBox(height: 180, child: _DiffChart(data: chart)),
                ),
              ],
              const DsSectionHeader('Turnos recientes'),
              if (sessions.isEmpty)
                const DsEmptyState(
                  icon: Icons.point_of_sale_outlined,
                  title: 'Sin turnos registrados',
                )
              else
                for (final s in sessions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _AuditRow(session: s),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _DiffChart extends StatelessWidget {
  const _DiffChart({required this.data});

  final List<CashAuditDrift> data;

  @override
  Widget build(BuildContext context) {
    final maxAbs = data.fold(
      0.0,
      (m, s) => s.diferencia.abs() > m ? s.diferencia.abs() : m,
    );
    final bound = maxAbs == 0 ? 1.0 : maxAbs * 1.2;
    return BarChart(
      BarChartData(
        minY: -bound,
        maxY: bound,
        borderData: FlBorderData(show: false),
        gridData: FlGridData(
          drawVerticalLine: false,
          horizontalInterval: bound,
          getDrawingHorizontalLine: (v) => FlLine(
            color: v == 0 ? AppColors.borderStrong : AppColors.borderDefault,
            strokeWidth: 1,
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => AppColors.bgInverse,
            getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
              Money.format(rod.toY),
              AppTypography.labelMedium.copyWith(color: AppColors.textOnBrand),
            ),
          ),
        ),
        titlesData: FlTitlesData(
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= data.length) return const SizedBox.shrink();
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(
                    EsDate.corta(data[i].openedAt),
                    style: AppTypography.labelSmall.copyWith(
                      color: AppColors.textMuted,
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
        barGroups: [
          for (var i = 0; i < data.length; i++)
            BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  // Una barra mínima marca los cierres cuadrados.
                  toY: data[i].diferencia.abs() < 0.005
                      ? bound * 0.03
                      : data[i].diferencia,
                  color: data[i].diferencia.abs() < 0.005
                      ? AppColors.iconSuccess
                      : data[i].diferencia > 0
                      ? AppColors.iconWarning
                      : AppColors.iconDanger,
                  width: 18,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.session});

  final CashAuditDrift session;

  @override
  Widget build(BuildContext context) {
    final s = session;
    final e = auditEstado(s);
    final abierta = s.estado == 'abierta';
    final rango = abierta
        ? 'Abierta ${EsDate.cortaHora(s.openedAt)}'
        : '${EsDate.cortaHora(s.openedAt)} – ${s.closedAt != null ? EsDate.hora(s.closedAt!) : '—'}';
    return DsListRow(
      key: Key('cf_turno_${s.sessionId}'),
      title: 'Ventas ${Money.format(s.totalVentas)}',
      subtitle: rango,
      leading: DsIconTile(
        abierta ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
        tone: e.tone,
      ),
      trailing: DsBadge(e.label, tone: e.tone),
      onTap: () => context.push('/cash-register-detail/${s.sessionId}'),
    );
  }
}
