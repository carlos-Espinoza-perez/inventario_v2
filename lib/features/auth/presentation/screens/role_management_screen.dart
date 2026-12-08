import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/auth_admin_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/features/auth/data/repositories/role_access_repository.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

final roleManagementDataProvider =
    FutureProvider.autoDispose<RoleManagementDataDrift>((ref) async {
      final auth = ref.read(authControllerProvider.notifier);
      final user = auth.usuarioActual ?? await auth.getUser();
      if (user == null) {
        return const RoleManagementDataDrift(roles: [], accesses: []);
      }

      final db = ref.watch(driftDatabaseProvider);
      await RoleAccessRepository(db).ensureBaseRolesForUser(user);
      return db.authDao.getRoleManagementData(user.empresaId);
    });

class RoleManagementScreen extends ConsumerStatefulWidget {
  const RoleManagementScreen({super.key});

  @override
  ConsumerState<RoleManagementScreen> createState() =>
      _RoleManagementScreenState();
}

class _RoleManagementScreenState extends ConsumerState<RoleManagementScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Roles y permisos',
          subtitle: 'Controla el acceso por pantalla y acción',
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
    final authorization = ref.watch(authorizationStateProvider).value;
    final dataAsync = ref.watch(roleManagementDataProvider);
    final canCreate = authorization?.can(PermissionCode.roleCreate) ?? false;

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      bottomNavigationBar: canCreate
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: AppColors.bgSurface,
                  border: Border(
                    top: BorderSide(color: AppColors.borderDefault),
                  ),
                ),
                child: FilledButton.icon(
                  key: const ValueKey('rm_nuevo'),
                  onPressed: () => _showRoleDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo rol'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ),
            )
          : null,
      body: dataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudieron cargar los roles',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
          ),
        ),
        data: (data) {
          final accessByRole = <String, Set<String>>{};
          for (final access in data.accesses) {
            accessByRole
                .putIfAbsent(access.rolId, () => <String>{})
                .add(access.codigoAcceso);
          }

          if (data.roles.isEmpty) {
            return const Center(
              child: DsEmptyState(
                title: 'Sin roles',
                description: 'Crea un rol para asignar permisos a tu equipo.',
                icon: Icons.admin_panel_settings_outlined,
              ),
            );
          }

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              const DsBanner(
                title: 'Permisos por rol',
                message:
                    'Cada rol define qué puede ver, crear, editar o borrar su personal.',
                tone: DsTone.info,
                icon: Icons.verified_user_outlined,
              ),
              const SizedBox(height: 16),
              ...data.roles.map(
                (role) => _RoleCard(
                  key: ValueKey('rm_rol_${role.id}'),
                  role: role,
                  enabledCodes: accessByRole[role.id] ?? <String>{},
                  canEdit:
                      authorization?.can(PermissionCode.roleUpdate) ?? false,
                  canDelete:
                      authorization?.can(PermissionCode.roleDelete) ?? false,
                  onEdit: () => _showRoleDialog(role: role),
                  onDelete: role.userAdmin ? null : () => _deleteRole(role),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showRoleDialog({Role? role}) async {
    final nameCtrl = TextEditingController(text: role?.nombre ?? '');
    final selectedCodes = <String>{
      ...(role == null ? <String>{} : await _loadPermissions(role.id)),
    };
    var isAdmin = role?.userAdmin ?? false;

    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocalState) => AlertDialog(
          title: Text(role == null ? 'Nuevo rol' : 'Editar rol'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del rol',
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: isAdmin,
                    title: const Text('Administrador'),
                    subtitle: const Text(
                      'Un rol administrador tiene acceso total al sistema.',
                    ),
                    onChanged: (value) {
                      setLocalState(() {
                        isAdmin = value;
                        if (isAdmin) {
                          selectedCodes
                            ..clear()
                            ..addAll(adminDefaultPermissionCodes);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  ...permissionSections.map(
                    (section) => Card(
                      elevation: 0,
                      color: AppColors.bgSurfaceMuted,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  section.icon,
                                  size: 18,
                                  color: AppColors.iconBrand,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  section.title,
                                  style: AppTypography.titleSmall,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ...section.permissions.map(
                              (permission) => CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                value: selectedCodes.contains(permission.code),
                                title: Text(permission.label),
                                subtitle: Text(permission.description),
                                onChanged: isAdmin
                                    ? null
                                    : (checked) {
                                        setLocalState(() {
                                          if (checked == true) {
                                            selectedCodes.add(permission.code);
                                          } else {
                                            selectedCodes.remove(
                                              permission.code,
                                            );
                                          }
                                        });
                                      },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const ValueKey('rm_guardar'),
              onPressed: () async {
                await _saveRole(
                  existing: role,
                  name: nameCtrl.text.trim(),
                  isAdmin: isAdmin,
                  selectedCodes: isAdmin
                      ? adminDefaultPermissionCodes.toSet()
                      : selectedCodes,
                );
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<Set<String>> _loadPermissions(String roleId) async {
    final db = ref.read(driftDatabaseProvider);
    return db.authDao.getRolePermissionCodes(roleId);
  }

  Future<void> _saveRole({
    required Role? existing,
    required String name,
    required bool isAdmin,
    required Set<String> selectedCodes,
  }) async {
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El nombre del rol es obligatorio')),
      );
      return;
    }

    final auth = ref.read(authControllerProvider.notifier);
    final user = auth.usuarioActual ?? await auth.getUser();
    if (user == null) return;

    final db = ref.read(driftDatabaseProvider);
    final duplicated = await db.authDao.findActiveRoleByName(
      empresaId: user.empresaId,
      name: name,
      excludeRoleId: existing?.id,
    );
    if (duplicated != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ya existe un rol con ese nombre')),
      );
      return;
    }

    final role = await db.authDao.upsertRoleForEmpresa(
      empresaId: user.empresaId,
      currentUserId: user.serverId,
      roleId: existing?.id,
      name: name,
      isAdmin: isAdmin,
    );

    await RoleAccessRepository(db).syncRolePermissions(
      roleId: role.id,
      codes: selectedCodes,
      currentUserId: user.serverId,
    );

    ref.invalidate(roleManagementDataProvider);
    ref.invalidate(authorizationStateProvider);
  }

  Future<void> _deleteRole(Role role) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desactivar rol'),
        content: Text(
          'El rol "${role.nombre}" dejará de estar disponible para asignar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bgDanger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Desactivar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    final db = ref.read(driftDatabaseProvider);
    await db.authDao.deactivateRole(role.id);
    ref.invalidate(roleManagementDataProvider);
  }
}

class _RoleCard extends StatelessWidget {
  final Role role;
  final Set<String> enabledCodes;
  final bool canEdit;
  final bool canDelete;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const _RoleCard({
    super.key,
    required this.role,
    required this.enabledCodes,
    required this.canEdit,
    required this.canDelete,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final sections = permissionSections
        .map((section) {
          final total = section.permissions.length;
          final on = section.permissions
              .where((p) => enabledCodes.contains(p.code))
              .length;
          return (title: section.title, on: on, total: total);
        })
        .where((s) => s.on > 0)
        .toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DsCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DsIconTile(
                  role.userAdmin
                      ? Icons.workspace_premium_outlined
                      : Icons.badge_outlined,
                  tone: role.userAdmin ? DsTone.brand : DsTone.info,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        role.nombre,
                        style: AppTypography.titleMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        role.userAdmin
                            ? 'Acceso total al sistema'
                            : '${enabledCodes.length} permisos activos',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canEdit)
                  IconButton(
                    key: ValueKey('rm_editar_${role.id}'),
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Editar ${role.nombre}',
                  ),
                if (canDelete && onDelete != null)
                  IconButton(
                    key: ValueKey('rm_eliminar_${role.id}'),
                    onPressed: onDelete,
                    icon: Icon(
                      Icons.delete_outline,
                      color: AppColors.iconDanger,
                    ),
                    tooltip: 'Desactivar ${role.nombre}',
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: role.userAdmin
                    ? const [DsBadge('Acceso total', tone: DsTone.brand)]
                    : sections.isEmpty
                    ? const [DsBadge('Sin permisos', tone: DsTone.warning)]
                    : sections
                          .map(
                            (s) => DsBadge(
                              '${s.title} ${s.on}/${s.total}',
                              tone: s.on == s.total
                                  ? DsTone.success
                                  : DsTone.neutral,
                            ),
                          )
                          .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
