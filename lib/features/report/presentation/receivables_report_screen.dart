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

/// Abonos a crédito recibidos en el mes en curso.
final receivablesCollectedProvider = FutureProvider.autoDispose<double>((
  ref,
) async {
  final db = ref.watch(driftDatabaseProvider);
  final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
  final (start, end) = reportPeriodRange(ReportPeriod.mes, DateTime.now());
  return db.salesDao.getCreditCollected(
    start: start,
    end: end,
    bodegaIds: validBodegaIds,
  );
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
  String _query = '';

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Cuentas por cobrar',
          subtitle: 'Al día de hoy',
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
    final async = ref.watch(receivablesProvider);
    final cobrado = ref.watch(receivablesCollectedProvider).valueOrNull;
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
          final ventas = sorted.fold(0, (s, c) => s + c.ventasCount);
          final q = _query.trim().toLowerCase();
          final visibles = q.isEmpty
              ? sorted
              : sorted.where((c) => c.name.toLowerCase().contains(q)).toList();

          final porCobrar = DsKpiCard(
            key: const Key('rr_kpi_total'),
            label: 'Por cobrar',
            value: Money.format(total),
            icon: Icons.warning_amber_rounded,
            tone: DsTone.warning,
            caption: sorted.isEmpty
                ? 'Nadie te debe'
                : '${sorted.length} ${sorted.length == 1 ? 'cliente' : 'clientes'} · $ventas ${ventas == 1 ? 'venta' : 'ventas'}',
          );
          final cobradoCard = DsKpiCard(
            key: const Key('rr_kpi_cobrado'),
            label: 'Cobrado este mes',
            value: cobrado == null ? '—' : Money.format(cobrado),
            icon: Icons.payments_outlined,
            tone: DsTone.success,
            caption: (cobrado ?? 0) > 0 ? 'En abonos' : 'Sin abonos',
          );

          return ReportBody(
            onRefresh: () async {
              ref.invalidate(receivablesCollectedProvider);
              final _ = await ref.refresh(receivablesProvider.future);
            },
            children: [
              LayoutBuilder(
                builder: (context, c) {
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  if (c.maxWidth < 340 || scale > 1.6) {
                    return Column(
                      children: [
                        porCobrar,
                        const SizedBox(height: 12),
                        cobradoCard,
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: porCobrar),
                        const SizedBox(width: 12),
                        Expanded(child: cobradoCard),
                      ],
                    ),
                  );
                },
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
                const SizedBox(height: 12),
                TextField(
                  key: const Key('rr_buscar'),
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Buscar cliente',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: AppColors.bgSurfaceMuted,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (visibles.isEmpty)
                  const DsEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Sin resultados',
                  ),
                for (final c in visibles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ClientCard(client: c),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.client});

  final ReceivableClientDrift client;

  @override
  Widget build(BuildContext context) {
    final c = client;
    final firstSale = c.ventas.isEmpty ? null : c.ventas.first;
    return DsCard(
      key: Key('rr_cliente_${c.clientId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => context.push(
              firstSale == null
                  ? '/sales'
                  : '/sales-detail/${firstSale.ventaId}',
            ),
            child: Row(
              children: [
                _Initials(c.name),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c.name,
                        style: AppTypography.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${c.ventasCount} ${c.ventasCount == 1 ? 'venta' : 'ventas'} · ${c.lastPaymentDate != null ? 'último abono ${EsDate.corta(c.lastPaymentDate!)}' : 'sin abonos'}',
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
                      Money.format(c.totalDebt),
                      style: AppTypography.titleMedium.copyWith(
                        color: AppColors.textWarning,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (c.ventas.isNotEmpty) ...[
            const Divider(height: 24, color: AppColors.borderDefault),
            for (final v in c.ventas)
              InkWell(
                key: Key('rr_venta_${v.ventaId}'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => context.push('/sales-detail/${v.ventaId}'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Venta #${v.shortId}',
                              style: AppTypography.titleSmall,
                            ),
                            Text(
                              '${EsDate.completa(v.fecha)} · ${v.pagado > 0 ? 'abonado ${Money.format(v.pagado)}' : 'sin abonos'}',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        Money.format(v.saldo),
                        style: AppTypography.titleSmall,
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            FilledButton(
              key: Key('rr_abono_${c.clientId}'),
              onPressed: () =>
                  context.push('/sales-detail/${firstSale!.ventaId}'),
              child: const Text('Registrar abono'),
            ),
          ],
        ],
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
    final initials = parts.take(1).map((p) => p[0].toUpperCase()).join();
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.bgBrandSubtle,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: AppTypography.titleSmall.copyWith(color: AppColors.textBrand),
      ),
    );
  }
}
