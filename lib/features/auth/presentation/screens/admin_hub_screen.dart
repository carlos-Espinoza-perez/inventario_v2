import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/db/models/auth_admin_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/features/auth/data/repositories/role_access_repository.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/sync/presentation/providers/log_entries_provider.dart';

/// Provider que carga los datos necesarios para el hub de administración.
/// Reutiliza la misma lógica que staffAdminDataProvider.
final adminHubDataProvider = FutureProvider.autoDispose<StaffAdminDataDrift>((
  ref,
) async {
  final auth = ref.read(authControllerProvider.notifier);
  final user = auth.usuarioActual ?? await auth.getUser();
  if (user == null) {
    return const StaffAdminDataDrift(
      users: [],
      roles: [],
      warehouses: [],
      assignments: [],
    );
  }

  final db = ref.watch(driftDatabaseProvider);
  await RoleAccessRepository(db).ensureBaseRolesForUser(user);
  return db.authDao.getStaffAdminData(user.empresaId);
});

class AdminHubScreen extends ConsumerStatefulWidget {
  const AdminHubScreen({super.key});

  @override
  ConsumerState<AdminHubScreen> createState() => _AdminHubScreenState();
}

class _AdminHubScreenState extends ConsumerState<AdminHubScreen>
    with AppBarConfigMixin {
  String _subtitle = 'Tu negocio';

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Administración',
          subtitle: _subtitle,
          showBackButton: true,
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  void _syncSubtitle(int bodegas) {
    final s = 'Tu negocio · $bodegas ${bodegas == 1 ? 'bodega' : 'bodegas'}';
    if (s == _subtitle) return;
    _subtitle = s;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(adminHubDataProvider);
    final authState = ref.watch(authorizationStateProvider).value;
    final sync = ref.watch(autoSyncProvider).value;
    final isAdmin = authState?.isAdmin ?? false;
    final logs = isAdmin ? ref.watch(logEntriesProvider).value : null;

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: dataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudo cargar la administración',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
            actionLabel: 'Reintentar',
            onAction: () => ref.invalidate(adminHubDataProvider),
          ),
        ),
        data: (data) {
          final activeUsers = data.users.where((u) => u.estado).length;
          final activeWarehouses = data.warehouses
              .where((w) => w.estado)
              .toList();
          _syncSubtitle(activeWarehouses.length);

          final canStaff = authState?.can(PermissionCode.staffRead) ?? false;
          final canRoles = authState?.can(PermissionCode.roleRead) ?? false;
          final canWarehouses =
              authState?.can(PermissionCode.warehouseRead) ?? false;

          final syncText = sync == null
              ? 'Conexión con el servidor'
              : sync.isSyncing
              ? 'Sincronizando…'
              : sync.lastError != null
              ? 'Hubo un problema · toca para revisar'
              : sync.pendingCount > 0
              ? '${sync.pendingCount} cambios por subir'
              : sync.lastSync != null
              ? 'Al día · ${EsDate.hace(sync.lastSync!)}'
              : 'Aún no se ha sincronizado';
          final syncAlert = sync?.lastError != null;

          final errorsToday = logs?.errorsOn(DateTime.now()) ?? 0;
          final names = activeWarehouses.map((w) => w.nombre).join(', ');

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(adminHubDataProvider);
              ref.invalidate(logEntriesProvider);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                if (canStaff || canRoles) ...[
                  const DsSectionHeader('Equipo'),
                  const SizedBox(height: 8),
                  if (canStaff)
                    _AdminRow(
                      key: const ValueKey('ah_personal'),
                      icon: Icons.person_outline,
                      title: 'Personal',
                      subtitle:
                          '$activeUsers ${activeUsers == 1 ? 'persona activa' : 'personas activas'} · invitar y asignar bodegas',
                      onTap: () => context.push('/staff-management'),
                    ),
                  if (canRoles)
                    _AdminRow(
                      key: const ValueKey('ah_roles'),
                      icon: Icons.lock_outline,
                      title: 'Roles y permisos',
                      subtitle:
                          '${data.roles.length} ${data.roles.length == 1 ? 'rol' : 'roles'} · qué puede hacer cada persona',
                      onTap: () => context.push('/role-management'),
                    ),
                  const SizedBox(height: 8),
                ],
                if (canWarehouses) ...[
                  const DsSectionHeader('Negocio'),
                  const SizedBox(height: 8),
                  _AdminRow(
                    key: const ValueKey('ah_bodegas'),
                    icon: Icons.warehouse_outlined,
                    title: 'Bodegas',
                    subtitle: activeWarehouses.isEmpty
                        ? 'Crea tu primera bodega'
                        : '${activeWarehouses.length} ${activeWarehouses.length == 1 ? 'activa' : 'activas'} · $names',
                    onTap: () => context.push('/warehouse'),
                  ),
                  const SizedBox(height: 8),
                ],
                const DsSectionHeader('Sistema'),
                const SizedBox(height: 8),
                _AdminRow(
                  key: const ValueKey('ah_sync'),
                  icon: Icons.sync,
                  title: 'Sincronización',
                  subtitle: syncText,
                  alert: syncAlert,
                  onTap: () => context.push('/sync-status'),
                ),
                if (isAdmin)
                  _AdminRow(
                    key: const ValueKey('ah_logs'),
                    icon: Icons.receipt_long_outlined,
                    title: 'Registro del sistema',
                    subtitle: errorsToday > 0
                        ? '$errorsToday ${errorsToday == 1 ? 'error' : 'errores'} hoy · toca para revisar'
                        : 'Sin errores hoy',
                    alert: errorsToday > 0,
                    onTap: () => context.push('/log-viewer'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AdminRow extends StatelessWidget {
  const _AdminRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.alert = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DsCard(
        onTap: onTap,
        semanticLabel: '$title. $subtitle',
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            DsIconTile(icon, tone: DsTone.brand),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.titleMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppTypography.bodySmall.copyWith(
                      color: alert
                          ? AppColors.textDanger
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: AppColors.iconMuted),
          ],
        ),
      ),
    );
  }
}
