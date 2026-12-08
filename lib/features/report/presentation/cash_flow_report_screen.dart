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
  if (s.estado == 'abierta') return (label: 'Abierta', tone: DsTone.info);
  if (s.diferencia.abs() < 0.005) {
    return (label: 'Cuadrado', tone: DsTone.success);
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

Color _diffColor(double d) => d.abs() < 0.005
    ? AppColors.textSuccess
    : d > 0
    ? AppColors.textWarning
    : AppColors.textDanger;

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
        .setOptions(
          title: 'Auditoría de caja',
          subtitle: 'Últimos cierres',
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
          final acumulada = cerradas.fold(0.0, (sum, s) => sum + s.diferencia);
          final faltantes = cerradas.where((s) => s.diferencia < -0.005).length;
          final pct = cerradas.isEmpty
              ? 0
              : (perfectos / cerradas.length * 100).round();
          // Gráfico: últimos 7 cierres, del más antiguo al más reciente.
          final chart = cerradas.take(7).toList().reversed.toList();

          final kpiCuadrados = DsKpiCard(
            key: const Key('cf_kpi_cuadradas'),
            label: 'Cierres cuadrados',
            value: '$perfectos de ${cerradas.length}',
            icon: Icons.point_of_sale_rounded,
            caption: '$pct%',
            highlighted: true,
          );
          final kpiDiferencia = DsKpiCard(
            key: const Key('cf_kpi_faltante'),
            label: 'Diferencia acumulada',
            value: Money.format(acumulada),
            valueColor: acumulada < -0.005 ? AppColors.textDanger : null,
            icon: Icons.payments_outlined,
            caption: faltantes == 0
                ? 'Sin faltantes'
                : '$faltantes ${faltantes == 1 ? 'cierre' : 'cierres'} con faltante',
            tone: acumulada < -0.005 ? DsTone.danger : DsTone.success,
          );

          return ReportBody(
            onRefresh: () => ref.refresh(cashAuditProvider.future),
            children: [
              LayoutBuilder(
                builder: (context, c) {
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  if (c.maxWidth < 340 || scale > 1.6) {
                    return Column(
                      children: [
                        kpiCuadrados,
                        const SizedBox(height: 12),
                        kpiDiferencia,
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: kpiCuadrados),
                        const SizedBox(width: 12),
                        Expanded(child: kpiDiferencia),
                      ],
                    ),
                  );
                },
              ),
              if (chart.isNotEmpty) ...[
                const SizedBox(height: 12),
                DsCard(
                  key: const Key('cf_chart'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Diferencia por cierre',
                        style: AppTypography.titleSmall,
                      ),
                      const SizedBox(height: 16),
                      _DiffDots(data: chart),
                      const SizedBox(height: 16),
                      Text(
                        'Línea base: sin diferencia. Faltantes se muestran en rojo, sobrantes en ámbar.',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
                child: Text(
                  'CIERRES',
                  style: AppTypography.overline.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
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

/// Un punto por cierre sobre una línea base; el color indica el resultado.
class _DiffDots extends StatelessWidget {
  const _DiffDots({required this.data});

  final List<CashAuditDrift> data;

  static String _short(double v) {
    final r = v.round();
    if (r == 0) return 'C\$ 0';
    return r < 0 ? '-C\$ ${-r}' : '+C\$ $r';
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final maxAbs = data.fold(
      0.0,
      (m, s) => s.diferencia.abs() > m ? s.diferencia.abs() : m,
    );
    const half = 28.0;
    return Semantics(
      label: data
          .map((s) => '${EsDate.corta(s.openedAt)}: ${auditEstado(s).label}')
          .join('; '),
      child: ExcludeSemantics(
        child: Stack(
          children: [
            const Positioned(
              left: 0,
              right: 0,
              top: half,
              child: Divider(height: 1, color: AppColors.borderDefault),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final s in data)
                  Expanded(
                    child: Column(
                      children: [
                        SizedBox(
                          height: half * 2,
                          child: Align(
                            alignment: Alignment(
                              0,
                              maxAbs == 0 ? 0 : -s.diferencia / maxAbs * 0.8,
                            ),
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: _diffColor(s.diferencia),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _short(s.diferencia),
                            style: AppTypography.labelSmall.copyWith(
                              color: _diffColor(s.diferencia),
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${_pad(s.openedAt.day)}/${_pad(s.openedAt.month)}',
                            style: AppTypography.labelSmall.copyWith(
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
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
    final quien = s.responsable;
    final detalle = abierta
        ? ['En curso', ?quien].join(' · ')
        : [?quien, 'contado ${Money.format(s.totalEfectivo)}'].join(' · ');
    return DsCard(
      key: Key('cf_turno_${s.sessionId}'),
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      semanticLabel: '${EsDate.completa(s.openedAt)}, $detalle, ${e.label}',
      onTap: () => context.push('/cash-register-detail/${s.sessionId}'),
      child: Row(
        children: [
          const DsIconTile(Icons.point_of_sale_rounded, tone: DsTone.brand),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  EsDate.completa(s.openedAt),
                  style: AppTypography.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  detalle,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Money.format(s.diferencia),
                    style: AppTypography.titleSmall.copyWith(
                      color: abierta
                          ? AppColors.textPrimary
                          : _diffColor(s.diferencia),
                    ),
                  ),
                  const SizedBox(height: 4),
                  DsBadge(e.label, tone: e.tone),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
