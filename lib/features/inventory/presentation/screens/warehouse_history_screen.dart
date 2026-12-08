import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import '../providers/warehouse_history_provider.dart';

enum _MovFilter { todos, entradas, salidas, traslados }

class WarehouseHistoryScreen extends ConsumerStatefulWidget {
  final String warehouseId;
  const WarehouseHistoryScreen({super.key, required this.warehouseId});

  @override
  ConsumerState<WarehouseHistoryScreen> createState() =>
      _WarehouseHistoryScreenState();
}

class _WarehouseHistoryScreenState extends ConsumerState<WarehouseHistoryScreen>
    with AppBarConfigMixin {
  static const _ranges = <int, String>{
    7: 'últimos 7 días',
    30: 'últimos 30 días',
    90: 'últimos 90 días',
    0: 'todo el historial',
  };

  _MovFilter _filter = _MovFilter.todos;
  int _days = 30;
  String? _bodegaNombre;

  String get _subtitle => [?_bodegaNombre, _ranges[_days]!].join(' · ');

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Movimientos',
          subtitle: _subtitle,
          showBackButton: true,
          actions: [
            IconButton(
              key: const Key('wh_rango'),
              tooltip: 'Rango de fechas',
              icon: const Icon(Icons.calendar_today_outlined),
              onPressed: _pickRange,
            ),
          ],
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

  Future<void> _pickRange() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.bgSurface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Mostrar movimientos de', style: AppTypography.h3),
            ),
            for (final e in _ranges.entries)
              ListTile(
                key: Key('wh_rango_${e.key}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(
                  e.value[0].toUpperCase() + e.value.substring(1),
                  style: AppTypography.bodyMedium,
                ),
                trailing: e.key == _days
                    ? const Icon(Icons.check, color: AppColors.iconBrand)
                    : null,
                onTap: () => Navigator.pop(context, e.key),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _days = picked);
    configureAppBar();
  }

  bool _matches(Map<String, dynamic> m) {
    final traslado = _isTraslado(m);
    final dir = m['direccion']?.toString() ?? '';
    return switch (_filter) {
      _MovFilter.todos => true,
      _MovFilter.entradas => !traslado && dir.contains('ENTRADA'),
      _MovFilter.salidas => !traslado && dir.contains('SALIDA'),
      _MovFilter.traslados => traslado,
    };
  }

  bool _inRange(Map<String, dynamic> m) {
    if (_days == 0) return true;
    final f = m['fecha'];
    if (f is! DateTime) return true;
    return f.isAfter(DateTime.now().subtract(Duration(days: _days)));
  }

  @override
  Widget build(BuildContext context) {
    _syncBodega(
      ref.watch(bodegaByIdProvider(widget.warehouseId)).valueOrNull?.nombre,
    );
    final historyAsync = ref.watch(
      warehouseHistoryProvider(widget.warehouseId),
    );

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              children: [
                for (final f in _MovFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: DsFilterChip(
                      key: Key('wh_filter_${f.name}'),
                      label: switch (f) {
                        _MovFilter.todos => 'Todos',
                        _MovFilter.entradas => 'Entradas',
                        _MovFilter.salidas => 'Salidas',
                        _MovFilter.traslados => 'Traslados',
                      },
                      selected: _filter == f,
                      onTap: () => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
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
                final filtered = movements
                    .where((m) => _inRange(m) && _matches(m))
                    .toList();
                if (filtered.isEmpty) {
                  return DsEmptyState(
                    icon: Icons.swap_vert_rounded,
                    title: movements.isEmpty
                        ? 'Sin movimientos todavía'
                        : 'Nada en este filtro',
                    description: movements.isEmpty
                        ? 'Las entradas, ventas y traslados de esta bodega aparecerán aquí.'
                        : 'Prueba con otro tipo o amplía el rango de fechas.',
                    actionLabel: movements.isNotEmpty && _days != 0
                        ? 'Ver todo el historial'
                        : null,
                    onAction: movements.isNotEmpty && _days != 0
                        ? () {
                            setState(() => _days = 0);
                            configureAppBar();
                          }
                        : null,
                  );
                }
                final children = <Widget>[];
                String? lastDay;
                for (final m in filtered) {
                  final f = m['fecha'];
                  final day = f is DateTime ? _dayLabel(f) : '';
                  if (day != lastDay) {
                    children.add(
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          4,
                          lastDay == null ? 4 : 16,
                          4,
                          8,
                        ),
                        child: Text(
                          day,
                          style: AppTypography.overline.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    );
                    lastDay = day;
                  } else {
                    children.add(const SizedBox(height: 8));
                  }
                  children.add(_MovementRow(movement: m));
                }
                return RefreshIndicator(
                  onRefresh: () => ref.refresh(
                    warehouseHistoryProvider(widget.warehouseId).future,
                  ),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    children: children,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static String _dayLabel(DateTime d) {
    final label = EsDate.corta(d).toUpperCase();
    return d.year == DateTime.now().year ? label : '$label ${d.year}';
  }
}

bool _isTraslado(Map<String, dynamic> m) =>
    m['tipo']?.toString() == 'TRASLADO' ||
    m['direccion']?.toString() == 'TRASLADO';

class _MovementRow extends StatelessWidget {
  final Map<String, dynamic> movement;

  const _MovementRow({required this.movement});

  @override
  Widget build(BuildContext context) {
    final direccion = movement['direccion']?.toString() ?? '';
    final isTraslado = _isTraslado(movement);
    final isEntrada = direccion.contains('ENTRADA');
    final pendiente = movement['estado'].toString().contains('PENDIENTE');

    final (IconData icon, DsTone tone, String badge) = isTraslado
        ? (Icons.swap_horiz_rounded, DsTone.info, 'Traslado')
        : isEntrada
        ? (Icons.download_rounded, DsTone.success, 'Entrada')
        : (Icons.upload_rounded, DsTone.warning, 'Salida');

    final fecha = movement['fecha'];
    final usuario = movement['usuario']?.toString() ?? '';
    final items = movement['items'] as int? ?? 0;
    final title = _title(isTraslado, isEntrada, direccion);

    return DsCard(
      key: Key('wh_mov_${movement['id']}'),
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      semanticLabel: '$badge: $title',
      onTap: () => context.push('/movement-detail/${movement['id']}'),
      child: Row(
        children: [
          DsIconTile(icon, tone: tone),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (fecha is DateTime) EsDate.hora(fecha),
                    if (usuario.isNotEmpty) usuario,
                  ].join(' · '),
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
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$items ${items == 1 ? 'item' : 'items'}',
                style: AppTypography.titleSmall,
              ),
              const SizedBox(height: 4),
              pendiente
                  ? const DsBadge('Pendiente', tone: DsTone.warning)
                  : DsBadge(badge, tone: tone),
            ],
          ),
        ],
      ),
    );
  }

  String _title(bool isTraslado, bool isEntrada, String direccion) {
    if (isTraslado) {
      final sale = direccion.contains('SALIDA');
      final otra = movement[sale ? 'destino' : 'origen']?.toString();
      if (otra != null && otra.isNotEmpty) {
        return sale ? 'A $otra' : 'Desde $otra';
      }
    }
    final ref = movement['referencia']?.toString().trim() ?? '';
    if (ref.isNotEmpty && ref != 'Movimiento sin descripcion') return ref;
    if (isTraslado) return 'Traslado';
    return isEntrada ? 'Ingreso de inventario' : 'Salida de inventario';
  }
}
