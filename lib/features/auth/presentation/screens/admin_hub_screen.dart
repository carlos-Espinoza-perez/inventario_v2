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
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Administración',
          subtitle: 'Equipo, permisos y sistema',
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
    final dataAsync = ref.watch(adminHubDataProvider);
    final authState = ref.watch(authorizationStateProvider).value;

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
          final pendingUsers = data.users
              .where((u) => u.passwordHash == null)
              .length;

          final kpis = [
            DsKpiCard(
              key: const ValueKey('ah_kpi_usuarios'),
              label: 'Usuarios activos',
              value: '$activeUsers',
              caption: 'de ${data.users.length}',
              icon: Icons.groups_2_outlined,
              tone: DsTone.brand,
            ),
            DsKpiCard(
              key: const ValueKey('ah_kpi_pendientes'),
              label: 'Por activar',
              value: '$pendingUsers',
              icon: Icons.hourglass_empty,
              tone: pendingUsers > 0 ? DsTone.warning : DsTone.neutral,
            ),
            DsKpiCard(
              key: const ValueKey('ah_kpi_roles'),
              label: 'Roles',
              value: '${data.roles.length}',
              icon: Icons.admin_panel_settings_outlined,
              tone: DsTone.info,
            ),
            DsKpiCard(
              key: const ValueKey('ah_kpi_bodegas'),
              label: 'Bodegas',
              value: '${data.warehouses.length}',
              icon: Icons.warehouse_outlined,
              tone: DsTone.neutral,
            ),
          ];

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(adminHubDataProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                _KpiGrid(children: kpis),
                const SizedBox(height: 24),
                const DsSectionHeader('Gestión'),
                const SizedBox(height: 8),
                if (authState?.can(PermissionCode.staffRead) ?? false)
                  _AdminRow(
                    key: const ValueKey('ah_personal'),
                    icon: Icons.groups_2_outlined,
                    tone: DsTone.info,
                    title: 'Personal',
                    subtitle: 'Equipo, roles asignados y bodegas',
                    onTap: () => context.push('/staff-management'),
                  ),
                if (authState?.can(PermissionCode.roleRead) ?? false)
                  _AdminRow(
                    key: const ValueKey('ah_roles'),
                    icon: Icons.admin_panel_settings_outlined,
                    tone: DsTone.info,
                    title: 'Roles y permisos',
                    subtitle: 'Qué puede hacer cada rol',
                    onTap: () => context.push('/role-management'),
                  ),
                if (authState?.can(PermissionCode.warehouseRead) ?? false)
                  _AdminRow(
                    key: const ValueKey('ah_bodegas'),
                    icon: Icons.warehouse_outlined,
                    tone: DsTone.brand,
                    title: 'Bodegas',
                    subtitle: 'Bodegas, puntos de venta y personal',
                    onTap: () => context.push('/warehouse'),
                  ),
                const SizedBox(height: 16),
                const DsSectionHeader('Sistema'),
                const SizedBox(height: 8),
                _AdminRow(
                  key: const ValueKey('ah_sync'),
                  icon: Icons.cloud_sync_outlined,
                  tone: DsTone.brand,
                  title: 'Sincronización',
                  subtitle: 'Conexión con el servidor y pendientes',
                  onTap: () => context.push('/sync-status'),
                ),
                if (authState?.isAdmin ?? false)
                  _AdminRow(
                    key: const ValueKey('ah_logs'),
                    icon: Icons.bug_report_outlined,
                    tone: DsTone.warning,
                    title: 'Registro del sistema',
                    subtitle: 'Actividad y errores en vivo',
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
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final DsTone tone;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DsListRow(
        title: title,
        subtitle: subtitle,
        leading: DsIconTile(icon, tone: tone),
        onTap: onTap,
      ),
    );
  }
}

/// KPIs en filas de 2 (4 en pantallas anchas) cuya altura se ajusta al
/// contenido, para que no se corten con texto grande.
class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final perRow = c.maxWidth >= 720
            ? 4
            : c.maxWidth >= 280
            ? 2
            : 1;
        final rows = <Widget>[];
        for (var i = 0; i < children.length; i += perRow) {
          final slice = children.skip(i).take(perRow).toList();
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = 0; j < perRow; j++) ...[
                    if (j > 0) const SizedBox(width: 12),
                    Expanded(
                      child: j < slice.length
                          ? slice[j]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
        }
        return Column(
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: 12),
              rows[r],
            ],
          ],
        );
      },
    );
  }
}
