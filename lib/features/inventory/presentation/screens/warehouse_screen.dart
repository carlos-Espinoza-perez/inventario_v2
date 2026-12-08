import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:drift/drift.dart' hide Column; // Drift for queries
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/presentation/widgets/warehouse_item.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_borders.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/warehouse_summary_provider.dart';

class WarehouseScreen extends ConsumerStatefulWidget {
  const WarehouseScreen({super.key});

  @override
  ConsumerState<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends ConsumerState<WarehouseScreen>
    with AppBarConfigMixin {
  bool _showSearch = false;
  String? _subtitle;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Inventario',
          subtitle: _subtitle,
          showBackButton: false,
          actions: [
            IconButton(
              key: const Key('warehouse_search_toggle'),
              tooltip: _showSearch ? 'Cerrar búsqueda' : 'Buscar bodega',
              icon: Icon(_showSearch ? Icons.close : Icons.search),
              onPressed: () {
                setState(() => _showSearch = !_showSearch);
                if (!_showSearch) {
                  ref.read(bodegaSearchQueryProvider.notifier).state = '';
                }
                configureAppBar();
              },
            ),
          ],
        );
  }

  void _syncSubtitle(int bodegas, int? productos) {
    final s = [
      '$bodegas ${bodegas == 1 ? 'bodega' : 'bodegas'}',
      if (productos != null)
        '$productos ${productos == 1 ? 'producto' : 'productos'}',
    ].join(' · ');
    if (s == _subtitle) return;
    _subtitle = s;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final bodegasAsync = ref.watch(bodegaListProvider);
    final counts = ref.watch(catalogCountsProvider).valueOrNull;
    final authorization = ref.watch(authorizationStateProvider).value;
    final canUpdateStaff =
        authorization?.can(PermissionCode.staffUpdate) ?? false;
    final canCreate =
        authorization?.can(PermissionCode.warehouseCreate) ?? false;
    final bodegaId = ref.watch(currentBodegaProvider).valueOrNull?.id;

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Catálogo global (Figma I17: tarjetas Productos / Categorías / Escanear)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _CatalogCard(
                          key: const Key('catalog_productos'),
                          icon: Icons.inventory_2_outlined,
                          title: 'Productos',
                          caption: counts == null
                              ? ' '
                              : '${counts.productos} registrados',
                          onTap: () => context.push('/product-list'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _CatalogCard(
                          key: const Key('catalog_categorias'),
                          icon: Icons.category_outlined,
                          title: 'Categorías',
                          caption: counts == null
                              ? ' '
                              : '${counts.categorias} registradas',
                          onTap: () => context.push('/category-manage'),
                          onLongPress: () => context.push('/category-tree'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _CatalogCard(
                          key: const Key('catalog_escanear'),
                          icon: Icons.qr_code_scanner,
                          title: 'Escanear',
                          caption: 'Buscar por código',
                          onTap: () => context.push(
                            bodegaId == null
                                ? '/barcode-scanner'
                                : '/barcode-scanner?bodegaId=$bodegaId',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                DsSectionHeader(
                  'Bodegas',
                  actionLabel: canCreate ? '+ Nueva bodega' : null,
                  onAction: () => context.push('/warehouse-create'),
                ),
                if (_showSearch) ...[
                  TextField(
                    key: const Key('warehouse_search'),
                    autofocus: true,
                    onChanged: (value) =>
                        ref.read(bodegaSearchQueryProvider.notifier).state =
                            value,
                    decoration: const InputDecoration(
                      hintText: 'Buscar bodega',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        ),
        ...bodegasAsync.when(
          loading: () => [
            const SliverFillRemaining(
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (err, stack) => [
            SliverToBoxAdapter(
              child: DsEmptyState(
                icon: Icons.error_outline,
                title: 'No se pudieron cargar las bodegas',
                description: '$err',
              ),
            ),
          ],
          data: (bodegas) {
            _syncSubtitle(bodegas.length, counts?.productos);
            if (bodegas.isEmpty) {
              return [
                SliverToBoxAdapter(
                  child: DsEmptyState(
                    icon: Icons.warehouse_outlined,
                    title: 'No hay bodegas',
                    description:
                        'Crea una bodega para registrar tu inventario.',
                    actionLabel: canCreate ? 'Nueva bodega' : null,
                    onAction: () => context.push('/warehouse-create'),
                  ),
                ),
              ];
            }
            return [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.separated(
                  itemCount: bodegas.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final bodega = bodegas[index];
                    return WarehouseItem(
                      bodega: bodega,
                      onTap: () => _navegarABodega(context, bodega),
                      onManageUsers: canUpdateStaff
                          ? () => _showManageUsersDialog(context, bodega)
                          : null,
                    );
                  },
                ),
              ),
            ];
          },
        ),
      ],
    );
  }

  void _navegarABodega(BuildContext context, Bodega bodega) {
    // ¡CRÍTICO! Usar serverId (UUID) para sincronización con Supabase.
    // NO usar bodega.id (int local), ya que causará error 22P02 en Postgres.
    context.push('/warehouse-inventory/${bodega.serverId}', extra: bodega);
  }

  Future<void> _showManageUsersDialog(
    BuildContext context,
    Bodega bodega,
  ) async {
    final db = ref.read(driftDatabaseProvider);
    final auth = ref.read(authControllerProvider.notifier);
    final currentUser = auth.usuarioActual ?? await auth.getUser();
    if (currentUser == null) return;

    if (!mounted) return;

    try {
      final users = await db.authDao.getActiveUsersByEmpresa(
        currentUser.empresaId,
      );
      final assignments =
          await (db.select(db.bodegasUsuarios)..where(
                (tbl) =>
                    tbl.bodegaId.equals(bodega.serverId) &
                    tbl.estado.equals(true),
              ))
              .get();
      final activeUserIds = assignments.map((a) => a.usuarioId).toSet();

      if (!context.mounted) return;

      final selectedUserIds = Set<String>.from(activeUserIds);

      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (context, setLocalState) => AlertDialog(
            title: Text('Accesos - ${bodega.nombre}'),
            content: SizedBox(
              width: 400,
              height: 350,
              child: users.isEmpty
                  ? const Center(
                      child: Text('No hay personal registrado en la empresa.'),
                    )
                  : ListView.builder(
                      itemCount: users.length,
                      itemBuilder: (c, idx) {
                        final user = users[idx];
                        final isSelected = selectedUserIds.contains(user.id);
                        return CheckboxListTile(
                          title: Text(user.nombreCompleto),
                          subtitle: Text(user.correo ?? ''),
                          value: isSelected,
                          onChanged: (checked) {
                            setLocalState(() {
                              if (checked == true) {
                                selectedUserIds.add(user.id);
                              } else {
                                selectedUserIds.remove(user.id);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    await db.authDao.replaceWarehouseUserAssignments(
                      warehouseId: bodega.serverId,
                      currentUserId: currentUser.serverId,
                      userIds: selectedUserIds,
                    );

                    if (!mounted) return;
                    ref.invalidate(bodegaListProvider);

                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Accesos de la bodega actualizados correctamente.',
                          ),
                          backgroundColor: AppColors.textSuccess,
                        ),
                      );
                    }
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text('Error al guardar accesos: $e'),
                          backgroundColor: AppColors.iconDanger,
                        ),
                      );
                    }
                  }
                },
                child: const Text('Guardar'),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al cargar datos: $e'),
            backgroundColor: AppColors.iconDanger,
          ),
        );
      }
    }
  }
}

class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    super.key,
    required this.icon,
    required this.title,
    required this.caption,
    required this.onTap,
    this.onLongPress,
  });
  final IconData icon;
  final String title;
  final String caption;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title. $caption',
      child: Material(
        color: AppColors.bgSurface,
        shape: const RoundedRectangleBorder(
          borderRadius: AppBorders.r16,
          side: BorderSide(color: AppColors.borderDefault),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DsIconTile(icon, size: 36),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: AppTypography.titleSmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    caption,
                    style: AppTypography.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
