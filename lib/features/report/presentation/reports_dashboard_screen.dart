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
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/core/utils/money.dart';

final todayStatsProvider =
    FutureProvider.autoDispose<ReportDashboardStatsDrift>((ref) async {
      final db = ref.watch(driftDatabaseProvider);
      final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
      return db.salesDao.getTodayStats(bodegaIds: validBodegaIds);
    });

enum ReportPeriod { hoy, semana, mes }

/// Inicio del periodo (inclusive) y fin (exclusivo) a partir de [now].
(DateTime, DateTime) reportPeriodRange(ReportPeriod p, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return switch (p) {
    ReportPeriod.hoy => (today, today.add(const Duration(days: 1))),
    ReportPeriod.semana => (
      today.subtract(Duration(days: today.weekday - 1)),
      today.add(const Duration(days: 1)),
    ),
    ReportPeriod.mes => (
      DateTime(now.year, now.month),
      today.add(const Duration(days: 1)),
    ),
  };
}

final periodStatsProvider = FutureProvider.autoDispose
    .family<ReportDashboardStatsDrift, ReportPeriod>((ref, period) async {
      if (period == ReportPeriod.hoy) {
        return ref.watch(todayStatsProvider.future);
      }
      final db = ref.watch(driftDatabaseProvider);
      final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
      if (validBodegaIds.isEmpty) {
        return const ReportDashboardStatsDrift(ventasHoy: 0, utilidadHoy: 0);
      }
      final (start, end) = reportPeriodRange(period, DateTime.now());
      final r = await db.salesDao.getFinancialReport(
        start: start,
        end: end,
        bodegaIds: validBodegaIds,
      );
      return ReportDashboardStatsDrift(
        ventasHoy: r.ingresos,
        utilidadHoy: r.utilidadNeta,
      );
    });

class _ReportEntry {
  const _ReportEntry(
    this.key,
    this.title,
    this.subtitle,
    this.icon,
    this.tone,
    this.route,
  );
  final String key;
  final String title;
  final String subtitle;
  final IconData icon;
  final DsTone tone;
  final String route;
}

const _reports = [
  _ReportEntry(
    'report_ventas',
    'Ventas',
    'Tendencia, productos y métodos de pago',
    Icons.bar_chart_rounded,
    DsTone.brand,
    '/reports/sales',
  ),
  _ReportEntry(
    'report_inventario',
    'Inventario',
    'Valor, salud de stock y faltantes',
    Icons.inventory_2_outlined,
    DsTone.warning,
    '/reports/inventory',
  ),
  _ReportEntry(
    'report_finanzas',
    'Finanzas',
    'Ingresos, costos, gastos y utilidad',
    Icons.pie_chart_outline_rounded,
    DsTone.success,
    '/reports/financial',
  ),
  _ReportEntry(
    'report_cobrar',
    'Cuentas por cobrar',
    'Clientes con saldo pendiente',
    Icons.account_balance_wallet_outlined,
    DsTone.info,
    '/reports/receivables',
  ),
  _ReportEntry(
    'report_cierres',
    'Auditoría de caja',
    'Faltantes y sobrantes por cierre',
    Icons.receipt_long_outlined,
    DsTone.neutral,
    '/reports/cash-history',
  ),
];

class ReportsDashboardScreen extends ConsumerStatefulWidget {
  const ReportsDashboardScreen({super.key});

  @override
  ConsumerState<ReportsDashboardScreen> createState() =>
      _ReportsDashboardScreenState();
}

class _ReportsDashboardScreenState extends ConsumerState<ReportsDashboardScreen>
    with AppBarConfigMixin {
  ReportPeriod _period = ReportPeriod.hoy;
  String? _bodegaNombre;

  static const _meses = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  @override
  void configureAppBar() {
    final now = DateTime.now();
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Reportes',
          subtitle: [
            ?_bodegaNombre,
            '${_meses[now.month - 1]} ${now.year}',
          ].join(' · '),
          showBackButton: false,
          actions: const [],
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
    _syncBodega(ref.watch(currentBodegaProvider).value?.nombre);
    final statsAsync = ref.watch(periodStatsProvider(_period));
    final money = Money.full;
    final periodo = switch (_period) {
      ReportPeriod.hoy => 'hoy',
      ReportPeriod.semana => 'esta semana',
      ReportPeriod.mes => 'este mes',
    };

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(periodStatsProvider(_period)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _PeriodSelector(
              value: _period,
              onChanged: (p) => setState(() => _period = p),
            ),
            const SizedBox(height: 12),
            statsAsync.when(
              loading: () => const _StatsRow(
                ventas: '—',
                utilidad: '—',
                ventasCaption: null,
                utilidadCaption: null,
                negativa: false,
              ),
              error: (e, _) => DsBanner(
                tone: DsTone.danger,
                icon: Icons.error_outline_rounded,
                title: 'No pudimos calcular el resumen',
                message: '$e',
                actionLabel: 'Reintentar',
                onAction: () => ref.invalidate(periodStatsProvider(_period)),
              ),
              data: (s) => _StatsRow(
                ventas: money.format(s.ventasHoy),
                utilidad: money.format(s.utilidadHoy),
                ventasCaption: s.ventasHoy == 0 ? 'Sin ventas $periodo' : null,
                utilidadCaption: s.utilidadHoy < 0
                    ? (s.ventasHoy == 0
                          ? 'Por gastos sin ventas'
                          : 'Los gastos superan la ganancia')
                    : null,
                negativa: s.utilidadHoy < 0,
              ),
            ),
            const DsSectionHeader(
              'Reportes',
              padding: EdgeInsets.only(top: 24, bottom: 8),
            ),
            Column(
              children: [
                for (var i = 0; i < _reports.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  DsListRow(
                    key: Key(_reports[i].key),
                    leading: DsIconTile(_reports[i].icon, tone: DsTone.brand),
                    title: _reports[i].title,
                    subtitle: _reports[i].subtitle,
                    onTap: () => context.push(_reports[i].route),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PeriodSelector extends StatelessWidget {
  const _PeriodSelector({required this.value, required this.onChanged});

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.bgSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final p in ReportPeriod.values)
            Expanded(
              child: Semantics(
                selected: p == value,
                button: true,
                child: Material(
                  color: p == value ? AppColors.bgSurface : Colors.transparent,
                  elevation: p == value ? 1 : 0,
                  shadowColor: const Color(0x14000000),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    key: Key('reports_periodo_${p.name}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onChanged(p),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(
                        child: Text(
                          switch (p) {
                            ReportPeriod.hoy => 'Hoy',
                            ReportPeriod.semana => 'Semana',
                            ReportPeriod.mes => 'Mes',
                          },
                          style: AppTypography.labelLarge.copyWith(
                            color: p == value
                                ? AppColors.textBrand
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.ventas,
    required this.utilidad,
    required this.ventasCaption,
    required this.utilidadCaption,
    required this.negativa,
  });
  final String ventas;
  final String utilidad;
  final String? ventasCaption;
  final String? utilidadCaption;
  final bool negativa;

  @override
  Widget build(BuildContext context) {
    final a = DsKpiCard(
      key: const Key('reports_kpi_ventas'),
      label: 'Ventas',
      value: ventas,
      caption: ventasCaption,
      icon: Icons.payments_outlined,
      tone: DsTone.brand,
    );
    final b = DsKpiCard(
      key: const Key('reports_kpi_utilidad'),
      label: 'Utilidad',
      value: utilidad,
      caption: utilidadCaption,
      icon: negativa ? Icons.receipt_long_outlined : Icons.savings_outlined,
      tone: negativa ? DsTone.danger : DsTone.success,
      valueColor: negativa ? AppColors.textDanger : null,
    );
    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        if (c.maxWidth < 340 || scale > 1.6) {
          return Column(children: [a, const SizedBox(height: 12), b]);
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          ),
        );
      },
    );
  }
}
