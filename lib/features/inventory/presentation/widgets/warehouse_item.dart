import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/warehouse_summary_provider.dart';
import 'package:inventario_v2/core/utils/money.dart';

/// Tarjeta de bodega con unidades, valor al costo y stock bajo (Figma I17).
class WarehouseItem extends ConsumerWidget {
  final Bodega bodega;
  final VoidCallback onTap;
  final VoidCallback? onManageUsers;

  const WarehouseItem({
    super.key,
    required this.bodega,
    required this.onTap,
    this.onManageUsers,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(warehouseSummaryProvider(bodega.id)).valueOrNull;
    final money = Money.full;
    String qty(double v) =>
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    final subtitle = (bodega.descripcion?.trim().isNotEmpty ?? false)
        ? bodega.descripcion!.trim()
        : (bodega.esPuntoVenta
              ? 'Bodega con punto de venta'
              : 'Solo almacenamiento');

    return DsCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const DsIconTile(Icons.warehouse_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bodega.nombre,
                      style: AppTypography.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subtitle,
                      style: AppTypography.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (onManageUsers == null)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(Icons.chevron_right, color: AppColors.iconBrand),
                )
              else
                PopupMenuButton<String>(
                  tooltip: 'Opciones de ${bodega.nombre}',
                  icon: const Icon(
                    Icons.more_vert,
                    color: AppColors.iconDefault,
                  ),
                  onSelected: (value) {
                    if (value == 'inventory') {
                      onTap();
                    } else if (value == 'users') {
                      onManageUsers!();
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'inventory',
                      child: ListTile(
                        leading: Icon(Icons.inventory_2_outlined),
                        title: Text('Ver inventario'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'users',
                      child: ListTile(
                        leading: Icon(Icons.groups_2_outlined),
                        title: Text('Gestionar usuarios'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(top: 12, bottom: 12, right: 8),
            child: Divider(),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                _Stat(
                  label: 'Unidades',
                  value: summary == null ? '—' : qty(summary.unidades),
                ),
                _Stat(
                  label: 'Valor al costo',
                  value: summary == null
                      ? '—'
                      : money.format(summary.valorCosto),
                  flex: 3,
                ),
                _Stat(
                  label: 'Stock bajo',
                  value: summary == null ? '—' : '${summary.stockBajo}',
                  color: (summary?.stockBajo ?? 0) > 0
                      ? AppColors.textDanger
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    this.color,
    this.flex = 2,
  });
  final String label;
  final String value;
  final Color? color;
  final int flex;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: AppTypography.titleSmall.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}
