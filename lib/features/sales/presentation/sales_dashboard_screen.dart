import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/core/utils/money.dart';

final salesListProvider = FutureProvider.autoDispose<List<SalesListItemDrift>>((
  ref,
) async {
  // Se re-ejecuta cuando termina una sincronización exitosa con el servidor
  ref.watch(autoSyncProvider.select((s) => s.value?.lastSync));

  final db = ref.watch(driftDatabaseProvider);
  final validBodegaIds = await ref.watch(validBodegasIdsProvider.future);
  return db.salesDao.getSalesList(bodegaIds: validBodegaIds);
});

const _statuses = ['Todos', 'Pagado', 'Pendiente', 'Anulado'];

DsTone _toneFor(String status) => switch (status) {
  'Pagado' => DsTone.success,
  'Pendiente' => DsTone.warning,
  'Anulado' => DsTone.danger,
  _ => DsTone.neutral,
};

class SalesDashboardScreen extends ConsumerStatefulWidget {
  const SalesDashboardScreen({super.key});

  @override
  ConsumerState<SalesDashboardScreen> createState() =>
      _SalesDashboardScreenState();
}

class _SalesDashboardScreenState extends ConsumerState<SalesDashboardScreen>
    with AppBarConfigMixin {
  String _searchQuery = '';
  String _selectedStatus = 'Todos';

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Ventas',
          showBackButton: false,
          actions: [
            IconButton(
              onPressed: () => context.push('/reports'),
              icon: const Icon(Icons.bar_chart_rounded),
              tooltip: 'Estadísticas',
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.invalidate(salesListProvider);
      configureAppBar();
    });
  }

  List<SalesListItemDrift> _filter(List<SalesListItemDrift> all) {
    final q = _searchQuery.trim().toLowerCase();
    return all.where((s) {
      final matchesSearch =
          q.isEmpty ||
          s.client.toLowerCase().contains(q) ||
          s.id.toLowerCase().contains(q);
      final matchesStatus =
          _selectedStatus == 'Todos' || s.status == _selectedStatus;
      return matchesSearch && matchesStatus;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dashboardState = ref.watch(dashboardProvider).value;
    final isCajaAbierta = dashboardState?.cajaAbierta != null;
    final salesAsync = ref.watch(salesListProvider);
    final money = Money.full;

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(salesListProvider),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverList.list(
                children: [
                  FilledButton.icon(
                    key: const Key('sales_nueva_venta'),
                    onPressed: () =>
                        context.push(isCajaAbierta ? '/pos' : '/cash-register'),
                    icon: const Icon(Icons.add_shopping_cart_rounded),
                    label: Text(
                      isCajaAbierta ? 'Nueva venta' : 'Abrir caja para vender',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _TodaySummary(
                    sales: salesAsync.value ?? const [],
                    money: money,
                    cajaAbierta: isCajaAbierta,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('sales_caja'),
                          onPressed: () => context.push('/cash-register'),
                          icon: const Icon(Icons.point_of_sale_rounded),
                          label: const Text('Caja'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('sales_cortes'),
                          onPressed: () =>
                              context.push('/cash-register-history'),
                          icon: const Icon(Icons.history_rounded),
                          label: const Text('Cortes'),
                        ),
                      ),
                    ],
                  ),
                  const DsSectionHeader(
                    'Historial',
                    padding: EdgeInsets.only(top: 24, bottom: 8),
                  ),
                  TextField(
                    key: const Key('sales_search'),
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: const InputDecoration(
                      hintText: 'Buscar cliente o # de ticket',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in _statuses)
                        ChoiceChip(
                          key: Key('sales_filter_$s'),
                          label: Text(s),
                          selected: _selectedStatus == s,
                          onSelected: (_) =>
                              setState(() => _selectedStatus = s),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            ...salesAsync.when(
              data: (all) {
                final sales = _filter(all);
                if (sales.isEmpty) {
                  return [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: DsEmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: all.isEmpty
                            ? 'Aún no hay ventas'
                            : 'Sin resultados',
                        description: all.isEmpty
                            ? 'Las ventas que registres aparecerán aquí.'
                            : 'Prueba con otro nombre o estado.',
                      ),
                    ),
                  ];
                }
                return _groupedSlivers(sales, money);
              },
              loading: () => const [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (err, _) => [
                SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverToBoxAdapter(
                    child: DsBanner(
                      tone: DsTone.danger,
                      icon: Icons.error_outline_rounded,
                      title: 'No pudimos cargar las ventas',
                      message: '$err',
                      actionLabel: 'Reintentar',
                      onAction: () => ref.invalidate(salesListProvider),
                    ),
                  ),
                ),
              ],
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  List<Widget> _groupedSlivers(
    List<SalesListItemDrift> sales,
    NumberFormat money,
  ) {
    final groups = <DateTime, List<SalesListItemDrift>>{};
    for (final s in sales) {
      final day = DateTime(s.date.year, s.date.month, s.date.day);
      groups.putIfAbsent(day, () => []).add(s);
    }
    final today = DateTime.now();
    final todayKey = DateTime(today.year, today.month, today.day);
    String label(DateTime d) {
      final diff = todayKey.difference(d).inDays;
      if (diff == 0) return 'Hoy';
      if (diff == 1) return 'Ayer';
      return EsDate.diaLargo(d);
    }

    return [
      for (final entry in groups.entries)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8, top: 4),
                  child: Text(
                    label(entry.key).toUpperCase(),
                    style: AppTypography.overline.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Column(
                  children: [
                    for (var i = 0; i < entry.value.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _SaleRow(sale: entry.value[i], money: money),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }
}

class _TodaySummary extends StatelessWidget {
  const _TodaySummary({
    required this.sales,
    required this.money,
    required this.cajaAbierta,
  });

  final List<SalesListItemDrift> sales;
  final NumberFormat money;
  final bool cajaAbierta;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = sales.where(
      (s) =>
          s.status != 'Anulado' &&
          s.date.year == now.year &&
          s.date.month == now.month &&
          s.date.day == now.day,
    );
    final total = today.fold<double>(0, (a, s) => a + s.total);
    final pendientes = sales.where((s) => s.status == 'Pendiente').length;

    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final stack = c.maxWidth < 340 || scale > 1.6;
        final a = DsKpiCard(
          key: const Key('sales_kpi_hoy'),
          label: 'Vendido hoy',
          value: money.format(total),
          caption: '${today.length} ${today.length == 1 ? 'venta' : 'ventas'}',
          icon: Icons.trending_up_rounded,
          tone: DsTone.brand,
          highlighted: true,
        );
        final b = DsKpiCard(
          key: const Key('sales_kpi_pendientes'),
          label: 'Por cobrar',
          value: '$pendientes',
          caption: cajaAbierta ? 'Caja abierta' : 'Caja cerrada',
          icon: Icons.schedule_rounded,
          tone: pendientes > 0 ? DsTone.warning : DsTone.neutral,
        );
        if (stack) {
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

class _SaleRow extends StatelessWidget {
  const _SaleRow({required this.sale, required this.money});

  final SalesListItemDrift sale;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final tone = _toneFor(sale.status);
    final anulada = sale.status == 'Anulado';
    return DsListRow(
      key: Key('sale_${sale.fullId}'),
      leading: const DsIconTile(
        Icons.receipt_long_rounded,
        tone: DsTone.neutral,
      ),
      title: sale.client,
      subtitle:
          '${sale.id} · ${EsDate.hora(sale.date)} · ${sale.itemsCount} ${sale.itemsCount == 1 ? 'producto' : 'productos'}',
      trailing: DsAmount(
        money.format(sale.total),
        color: anulada ? AppColors.textMuted : AppColors.textPrimary,
        badge: DsBadge(sale.status, tone: tone),
      ),
      showChevron: false,
      onTap: () => context.push('/sales-detail/${sale.fullId}'),
    );
  }
}
