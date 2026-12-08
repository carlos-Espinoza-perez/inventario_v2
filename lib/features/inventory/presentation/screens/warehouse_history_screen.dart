import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import '../providers/warehouse_history_provider.dart';

class WarehouseHistoryScreen extends ConsumerStatefulWidget {
  final String warehouseId;
  const WarehouseHistoryScreen({super.key, required this.warehouseId});

  @override
  ConsumerState<WarehouseHistoryScreen> createState() =>
      _WarehouseHistoryScreenState();
}

class _WarehouseHistoryScreenState extends ConsumerState<WarehouseHistoryScreen>
    with AppBarConfigMixin {
  static const _filters = ['Todos', 'Entradas', 'Salidas', 'Pendientes'];
  String _selectedFilter = 'Todos';

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Movimientos', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  List<Map<String, dynamic>> _getFilteredMovements(
    List<Map<String, dynamic>> movements,
  ) {
    return switch (_selectedFilter) {
      'Entradas' =>
        movements
            .where((m) => m['direccion'].toString().contains('ENTRADA'))
            .toList(),
      'Salidas' =>
        movements
            .where((m) => m['direccion'].toString().contains('SALIDA'))
            .toList(),
      'Pendientes' =>
        movements
            .where((m) => m['estado'].toString().contains('PENDIENTE'))
            .toList(),
      _ => movements,
    };
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(
      warehouseHistoryProvider(widget.warehouseId),
    );

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Column(
        children: [
          Container(
            color: AppColors.bgSurface,
            height: 64,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              children: [
                for (final f in _filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: Key('wh_filter_$f'),
                      label: Text(f),
                      selected: _selectedFilter == f,
                      onSelected: (_) => setState(() => _selectedFilter = f),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: historyAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Padding(
                padding: const EdgeInsets.all(16),
                child: DsBanner(
                  title: 'No se pudo cargar el historial',
                  message: '$err',
                  tone: DsTone.danger,
                  icon: Icons.error_outline,
                  actionLabel: 'Reintentar',
                  onAction: () => ref.invalidate(
                    warehouseHistoryProvider(widget.warehouseId),
                  ),
                ),
              ),
              data: (movements) {
                final filtered = _getFilteredMovements(movements);
                if (filtered.isEmpty) {
                  return DsEmptyState(
                    icon: Icons.swap_vert_rounded,
                    title: movements.isEmpty
                        ? 'Sin movimientos todavía'
                        : 'Nada en este filtro',
                    description: movements.isEmpty
                        ? 'Las entradas, ventas y traslados de esta bodega aparecerán aquí.'
                        : null,
                  );
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(
                    warehouseHistoryProvider(widget.warehouseId).future,
                  ),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _MovementRow(movement: filtered[index]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MovementRow extends StatelessWidget {
  final Map<String, dynamic> movement;

  const _MovementRow({required this.movement});

  @override
  Widget build(BuildContext context) {
    final String direccion = movement['direccion']?.toString() ?? '';
    final String tipo = movement['tipo']?.toString() ?? '';
    final bool isEntrada = direccion.contains('ENTRADA');
    final bool isTraslado = tipo == 'TRASLADO';
    final bool pendiente = movement['estado'].toString().contains('PENDIENTE');

    final (IconData icon, DsTone tone) = isTraslado
        ? (Icons.swap_horiz_rounded, DsTone.info)
        : isEntrada
        ? (Icons.south_west_rounded, DsTone.success)
        : (Icons.north_east_rounded, DsTone.warning);

    final fecha = movement['fecha'];
    final referencia = movement['referencia']?.toString() ?? '';
    final usuario = movement['usuario']?.toString() ?? '';

    return DsListRow(
      key: Key('wh_mov_${movement['id']}'),
      title: _formatType(tipo),
      subtitle: [
        if (referencia.isNotEmpty) referencia,
        if (fecha is DateTime) EsDate.cortaHora(fecha),
        if (usuario.isNotEmpty) usuario,
      ].join(' · '),
      leading: DsIconTile(icon, tone: tone),
      trailing: pendiente
          ? const DsBadge('Pendiente', tone: DsTone.warning)
          : DsBadge(
              '${movement['items']} ${movement['items'] == 1 ? 'ud' : 'uds'}',
              tone: tone,
            ),
      onTap: () => context.push('/movement-detail/${movement['id']}'),
    );
  }

  String _formatType(String tipo) {
    if (tipo.isEmpty) return 'Movimiento';
    return tipo[0] + tipo.substring(1).toLowerCase();
  }
}
