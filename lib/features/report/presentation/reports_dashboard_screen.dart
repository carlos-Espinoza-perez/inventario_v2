import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/core/utils/money.dart';

final todayStatsProvider =
    FutureProvider.autoDispose<ReportDashboardStatsDrift>((ref) async {
      final db = ref.watch(driftDatabaseProvider);
      final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
      return db.salesDao.getTodayStats(bodegaIds: validBodegaIds);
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
    'Historial, tendencias y más vendidos',
    Icons.bar_chart_rounded,
    DsTone.brand,
    '/reports/sales',
  ),
  _ReportEntry(
    'report_inventario',
    'Inventario',
    'Valor, stock bajo y movimientos',
    Icons.inventory_2_outlined,
    DsTone.warning,
    '/reports/inventory',
  ),
  _ReportEntry(
    'report_finanzas',
    'Finanzas',
    'Ganancias, gastos y márgenes',
    Icons.pie_chart_outline_rounded,
    DsTone.success,
    '/reports/financial',
  ),
  _ReportEntry(
    'report_cobrar',
    'Cuentas por cobrar',
    'Clientes con saldo y créditos',
    Icons.account_balance_wallet_outlined,
    DsTone.info,
    '/reports/receivables',
  ),
  _ReportEntry(
    'report_cierres',
    'Cierres de caja',
    'Turnos anteriores y diferencias',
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
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Reportes', showBackButton: false, actions: []);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(todayStatsProvider);
    final money = Money.full;

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(todayStatsProvider),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const DsSectionHeader('Hoy'),
            statsAsync.when(
              loading: () => _StatsRow(ventas: '—', utilidad: '—'),
              error: (e, _) => DsBanner(
                tone: DsTone.danger,
                icon: Icons.error_outline_rounded,
                title: 'No pudimos calcular el resumen',
                message: '$e',
                actionLabel: 'Reintentar',
                onAction: () => ref.invalidate(todayStatsProvider),
              ),
              data: (s) => _StatsRow(
                ventas: money.format(s.ventasHoy),
                utilidad: money.format(s.utilidadHoy),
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
                    leading: DsIconTile(
                      _reports[i].icon,
                      tone: _reports[i].tone,
                    ),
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

class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.ventas, required this.utilidad});
  final String ventas;
  final String utilidad;

  @override
  Widget build(BuildContext context) {
    final a = DsKpiCard(
      key: const Key('reports_kpi_ventas'),
      label: 'Ventas de hoy',
      value: ventas,
      icon: Icons.trending_up_rounded,
      tone: DsTone.brand,
      highlighted: true,
    );
    final b = DsKpiCard(
      key: const Key('reports_kpi_utilidad'),
      label: 'Utilidad de hoy',
      value: utilidad,
      icon: Icons.savings_outlined,
      tone: DsTone.success,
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
