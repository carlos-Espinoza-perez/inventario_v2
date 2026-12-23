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

String _chipLabel(String status) => switch (status) {
  'Todos' => 'Todas',
  'Pagado' => 'Pagadas',
  'Pendiente' => 'Pendientes',
  'Anulado' => 'Anuladas',
  _ => status,
};

String _badgeLabel(String status) => switch (status) {
  'Pagado' => 'Pagada',
  'Anulado' => 'Anulada',
  _ => status,
};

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
  String? _bodegaNombre;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Ventas',
          subtitle: _bodegaNombre,
          showBackButton: false,
          actions: [
            IconButton(
              key: const Key('sales_caja'),
              onPressed: () => context.push('/cash-register'),
              icon: const Icon(Icons.point_of_sale_rounded),
              tooltip: 'Caja',
            ),
            IconButton(
              key: const Key('sales_reportes'),
              onPressed: () => context.push('/reports'),
              icon: const Icon(Icons.bar_chart_rounded),
              tooltip: 'Reportes',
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

  void _syncBodega(String? nombre) {
    if (nombre == null || nombre == _bodegaNombre) return;
    _bodegaNombre = nombre;
    Future.microtask(() {
      if (mounted) configureAppBar();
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
    _syncBodega(ref.watch(currentBodegaProvider).valueOrNull?.nombre);
    final dashboardState = ref.watch(dashboardProvider).value;
    final isCajaAbierta = dashboardState?.cajaAbierta != null;
    final salesAsync = ref.watch(salesListProvider);
    final money = Money.full;

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('sales_nueva_venta'),
        backgroundColor: AppColors.bgBrand,
        foregroundColor: AppColors.textOnBrand,
        onPressed: () =>
            context.push(isCajaAbierta ? '/pos' : '/cash-register'),
        icon: const Icon(Icons.add_rounded),
        label: Text(isCajaAbierta ? 'Nueva venta' : 'Abrir caja para vender'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(salesListProvider),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverList.list(
                children: [
                  TextField(
                    key: const Key('sales_search'),
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Buscar por cliente o # de venta',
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
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final s in _statuses)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: DsFilterChip(
                              key: Key('sales_filter_$s'),
                              label: _chipLabel(s),
                              selected: _selectedStatus == s,
                              onTap: () => setState(() => _selectedStatus = s),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _MonthSummary(
                    sales: salesAsync.value ?? const [],
                    porCobrar: dashboardState?.montoTotalFiados,
                    money: money,
                  ),
                  const SizedBox(height: 8),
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
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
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
      final l = EsDate.corta(d);
      return d.year == today.year ? l : '$l ${d.year}';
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
                  padding: const EdgeInsets.only(bottom: 8, top: 8),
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

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({
    required this.sales,
    required this.porCobrar,
    required this.money,
  });

  final List<SalesListItemDrift> sales;
  final double? porCobrar;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final month = sales.where(
      (s) =>
          s.status != 'Anulado' &&
          s.date.year == now.year &&
          s.date.month == now.month,
    );
    final total = month.fold<double>(0, (a, s) => a + s.total);
    final pendiente =
        porCobrar ??
        sales
            .where((s) => s.status == 'Pendiente')
            .fold<double>(0, (a, s) => a + s.total);

    Widget cell(String label, String value, Color color, Key key) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            key: key,
            style: AppTypography.titleMedium.copyWith(color: color),
          ),
        ),
      ],
    );

    return DsCard(
      key: const Key('sales_resumen'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: cell(
              'Vendido este mes',
              money.format(total),
              AppColors.textPrimary,
              const Key('sales_mes'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: cell(
              'Por cobrar',
              money.format(pendiente),
              pendiente > 0 ? AppColors.textWarning : AppColors.textPrimary,
              const Key('sales_por_cobrar'),
            ),
          ),
        ],
      ),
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
    final badgeText = sale.status == 'Pendiente' && sale.pendingAmount > 0
        ? 'Pendiente ${money.format(sale.pendingAmount)}'
        : _badgeLabel(sale.status);
    return DsListRow(
      key: Key('sale_${sale.fullId}'),
      leading: DsIconTile(
        Icons.receipt_long_rounded,
        tone: anulada ? DsTone.neutral : DsTone.brand,
      ),
      title: sale.client.replaceAll(' (sin nombre)', ''),
      subtitle:
          '${sale.id.startsWith('#') ? '' : '#'}${sale.id} · ${EsDate.hora(sale.date)} · ${sale.itemsCount} ${sale.itemsCount == 1 ? 'producto' : 'productos'}',
      trailing: DsAmount(
        money.format(sale.total),
        color: anulada ? AppColors.textMuted : AppColors.textPrimary,
        badge: DsBadge(badgeText, tone: tone),
      ),
      showChevron: false,
      onTap: () => context.push('/sales-detail/${sale.fullId}'),
    );
  }
}
