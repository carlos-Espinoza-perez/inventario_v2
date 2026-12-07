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
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/report/presentation/widgets/report_widgets.dart';

final receivablesProvider =
    FutureProvider.autoDispose<List<ReceivableClientDrift>>((ref) async {
      final db = ref.watch(driftDatabaseProvider);
      final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
      return db.salesDao.getReceivablesReport(bodegaIds: validBodegaIds);
    });

class ReceivablesReportScreen extends ConsumerStatefulWidget {
  const ReceivablesReportScreen({super.key});

  @override
  ConsumerState<ReceivablesReportScreen> createState() =>
      _ReceivablesReportScreenState();
}

class _ReceivablesReportScreenState
    extends ConsumerState<ReceivablesReportScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Cuentas por cobrar', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(receivablesProvider);
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ReportError(
          error: e,
          onRetry: () => ref.invalidate(receivablesProvider),
        ),
        data: (clients) {
          final sorted = [...clients]
            ..sort((a, b) => b.totalDebt.compareTo(a.totalDebt));
          final total = sorted.fold(0.0, (s, c) => s + c.totalDebt);
          return ReportBody(
            onRefresh: () => ref.refresh(receivablesProvider.future),
            children: [
              DsKpiCard(
                key: const Key('rr_kpi_total'),
                label: 'Total por cobrar',
                value: Money.format(total),
                icon: Icons.account_balance_wallet_outlined,
                caption: sorted.isEmpty
                    ? 'Nadie te debe'
                    : '${sorted.length} ${sorted.length == 1 ? 'cliente' : 'clientes'} con saldo',
                highlighted: true,
              ),
              if (sorted.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: DsEmptyState(
                    icon: Icons.check_circle_outline,
                    title: 'Sin cuentas pendientes',
                    description: 'Todos tus clientes están al día.',
                  ),
                )
              else ...[
                const DsSectionHeader('Clientes con saldo'),
                for (final c in sorted)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: DsListRow(
                      key: Key('rr_cliente_${c.clientId}'),
                      title: c.name,
                      subtitle:
                          '${c.ventasCount} ${c.ventasCount == 1 ? 'venta' : 'ventas'} · ${c.lastPaymentDate != null ? 'último abono ${EsDate.corta(c.lastPaymentDate!)}' : 'sin abonos'}',
                      leading: _Initials(c.name),
                      trailing: DsAmount(
                        Money.format(c.totalDebt),
                        color: AppColors.textWarning,
                      ),
                      onTap: () => context.push('/sales'),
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

class _Initials extends StatelessWidget {
  const _Initials(this.name);

  final String name;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials = parts.take(2).map((p) => p[0].toUpperCase()).join();
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.bgWarningSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: AppTypography.titleSmall.copyWith(color: AppColors.textWarning),
      ),
    );
  }
}
