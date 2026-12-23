import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_borders.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/core/utils/money.dart';

/// Contenido de Inicio (Figma: M11 · Inicio).
class ContentViewDashboard extends ConsumerWidget {
  final DashboardState state;

  const ContentViewDashboard({super.key, required this.state});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final money = Money.full;
    final auth = ref.watch(authorizationStateProvider).value;
    bool can(String p) => auth?.can(p) ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _QuickActions(
            canSell: can(PermissionCode.saleCreate),
            canScan: can(PermissionCode.warehouseRead),
            canMove: can(PermissionCode.warehouseUpdate),
          ),
          const SizedBox(height: 16),
          _CashCard(state: state, money: money),
          const SizedBox(height: 16),
          _KpiGrid(
            children: [
              DsKpiCard(
                key: const Key('kpi_ventas_hoy'),
                highlighted: true,
                icon: Icons.point_of_sale_outlined,
                label: 'Ventas de hoy',
                value: money.format(state.ventasDelDia),
                caption: state.ventasDelDia == 0
                    ? 'Sin ventas aún'
                    : 'Total del día',
                onTap: can(PermissionCode.saleRead)
                    ? () => context.go('/sales')
                    : null,
              ),
              DsKpiCard(
                key: const Key('kpi_por_cobrar'),
                icon: Icons.receipt_long_outlined,
                tone: DsTone.warning,
                label: 'Por cobrar',
                value: money.format(state.montoTotalFiados),
                caption: 'Ver fiados',
                onTap: can(PermissionCode.saleRead)
                    ? () => context.go('/sales')
                    : null,
              ),
              DsKpiCard(
                key: const Key('kpi_inventario'),
                icon: Icons.inventory_2_outlined,
                label: 'Inventario',
                value: money.format(state.montoTotalInventario),
                caption: 'Valor al costo',
                onTap: can(PermissionCode.warehouseRead)
                    ? () => context.go('/warehouse')
                    : null,
              ),
              DsKpiCard(
                key: const Key('kpi_stock_bajo'),
                icon: Icons.warning_amber_rounded,
                tone: state.stockBajo > 0 ? DsTone.danger : DsTone.success,
                label: 'Stock bajo',
                value: state.stockBajo == 1
                    ? '1 producto'
                    : '${state.stockBajo} productos',
                caption: state.stockBajo > 0 ? 'Revisar' : 'Todo en orden',
                onTap: can(PermissionCode.reportRead)
                    ? () => context.push('/reports/inventory')
                    : null,
              ),
            ],
          ),
          if (state.productosMasVendidos.isNotEmpty) ...[
            DsSectionHeader(
              'Más vendidos',
              actionLabel: can(PermissionCode.reportRead)
                  ? 'Ver reporte'
                  : null,
              onAction: () => context.push('/reports/sales'),
            ),
            for (final p in state.productosMasVendidos) ...[
              DsListRow(
                leading: const DsIconTile(
                  Icons.checkroom_outlined,
                  tone: DsTone.neutral,
                  size: 44,
                ),
                title: p.nombre,
                subtitle:
                    '${_qty(p.cantidadVendida)} ${p.cantidadVendida == 1 ? 'unidad' : 'unidades'}',
                trailing: DsAmount(money.format(p.totalVendido)),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (state.ultimasTransacciones.isNotEmpty) ...[
            DsSectionHeader(
              'Últimos movimientos',
              actionLabel: can(PermissionCode.saleRead) ? 'Ver todos' : null,
              onAction: () => context.go('/sales'),
            ),
            for (final tx in state.ultimasTransacciones) ...[
              DsListRow(
                leading: DsIconTile(
                  tx.isCredit
                      ? Icons.receipt_long_outlined
                      : (tx.isIncome ? Icons.trending_up : Icons.trending_down),
                  tone: tx.isCredit
                      ? DsTone.warning
                      : (tx.isIncome ? DsTone.success : DsTone.danger),
                ),
                title: tx.title,
                subtitle: '${tx.subtitle} · ${EsDate.cortaHora(tx.date)}',
                trailing: DsAmount(
                  tx.isCredit
                      ? money.format(tx.amount)
                      : '${tx.isIncome ? '+' : '−'}${money.format(tx.amount)}',
                  color: tx.isCredit
                      ? AppColors.textWarning
                      : (tx.isIncome
                            ? AppColors.textSuccess
                            : AppColors.textDanger),
                  badge: tx.isCredit
                      ? const DsBadge('Crédito', tone: DsTone.warning)
                      : null,
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
          if (state.productosMasVendidos.isEmpty &&
              state.ultimasTransacciones.isEmpty)
            const DsEmptyState(
              icon: Icons.storefront_outlined,
              title: 'Aún no hay movimientos',
              description:
                  'Cuando registres ventas o entradas, aparecerán aquí.',
            ),
        ],
      ),
    );
  }

  static String _qty(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

/// Cuadrícula 2×N que se vuelve una columna si el texto está muy grande.
class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(10) > 14;
    if (big) {
      return Column(
        children: [
          for (final c in children)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: c),
        ],
      );
    }
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: children[i]),
              const SizedBox(width: 12),
              Expanded(
                child: i + 1 < children.length
                    ? children[i + 1]
                    : const SizedBox(),
              ),
            ],
          ),
        ),
      );
      if (i + 2 < children.length) rows.add(const SizedBox(height: 12));
    }
    return Column(children: rows);
  }
}

class _QuickActions extends ConsumerWidget {
  const _QuickActions({
    required this.canSell,
    required this.canScan,
    required this.canMove,
  });
  final bool canSell;
  final bool canScan;
  final bool canMove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bodegaId = ref.watch(currentBodegaProvider).valueOrNull?.id;
    void goWithBodega(String Function(String id) path) {
      if (bodegaId == null) {
        context.go('/warehouse');
      } else {
        context.push(path(bodegaId));
      }
    }

    final actions = <Widget>[
      if (canSell)
        _QuickAction(
          key: const Key('qa_nueva_venta'),
          primary: true,
          icon: Icons.point_of_sale,
          label: 'Nueva venta',
          onTap: () => context.push('/pos'),
        ),
      if (canScan)
        _QuickAction(
          key: const Key('qa_escanear'),
          icon: Icons.qr_code_scanner,
          label: 'Escanear',
          onTap: () => context.push(
            bodegaId == null
                ? '/barcode-scanner'
                : '/barcode-scanner?bodegaId=$bodegaId',
          ),
        ),
      if (canMove)
        _QuickAction(
          key: const Key('qa_entrada'),
          icon: Icons.download_outlined,
          label: 'Entrada',
          onTap: () => goWithBodega((id) => '/batch-entry/$id'),
        ),
      if (canMove)
        _QuickAction(
          key: const Key('qa_traslado'),
          icon: Icons.swap_horiz,
          label: 'Traslado',
          onTap: () => goWithBodega((id) => '/warehouse-transfer/$id'),
        ),
    ];
    if (actions.isEmpty) return const SizedBox.shrink();
    return Row(
      children: [
        for (var i = 0; i < actions.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: actions[i]),
        ],
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final fg = primary ? AppColors.textOnBrand : AppColors.textPrimary;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: primary ? AppColors.bgBrand : AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: AppBorders.r16,
          side: primary
              ? BorderSide.none
              : const BorderSide(color: AppColors.borderDefault),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              child: ExcludeSemantics(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: primary
                          ? AppColors.iconOnBrand
                          : AppColors.iconBrand,
                      size: 24,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      style: AppTypography.labelSmall.copyWith(
                        color: fg,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tarjeta de caja (Figma: "Caja abierta · En curso").
class _CashCard extends StatelessWidget {
  const _CashCard({required this.state, required this.money});
  final DashboardState state;
  final NumberFormat money;

  @override
  Widget build(BuildContext context) {
    final caja = state.cajaAbierta;
    final open = caja != null;
    return DsCard(
      key: const Key('cash_card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              DsIconTile(
                Icons.point_of_sale_outlined,
                tone: open ? DsTone.brand : DsTone.neutral,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      open ? 'Caja abierta' : 'Caja cerrada',
                      style: AppTypography.titleMedium,
                    ),
                    Text(
                      open
                          ? 'Desde ${EsDate.cortaHora(caja.fechaApertura)}'
                          : 'Abre la caja para empezar a vender',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ),
              ),
              if (open) const DsBadge('En curso', tone: DsTone.success),
            ],
          ),
          if (open) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Metric(
                    label: 'Ventas del turno',
                    value: money.format(state.ventasEnCurso),
                  ),
                ),
                Expanded(
                  child: _Metric(
                    label: 'Ganancia estimada',
                    value: money.format(state.gananciasEsperadas),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          open
              ? FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.bgBrandSubtle,
                    foregroundColor: AppColors.textBrand,
                  ),
                  onPressed: () => context.push('/cash-register'),
                  child: const Text('Ver caja'),
                )
              : FilledButton(
                  onPressed: () => context.push('/cash-register'),
                  child: const Text('Abrir caja'),
                ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.bodySmall),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: AppTypography.titleLarge),
        ),
      ],
    );
  }
}
