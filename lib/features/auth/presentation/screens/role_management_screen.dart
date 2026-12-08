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
import 'package:inventario_v2/features/auth/presentation/screens/admin_hub_screen.dart';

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
          subtitle: 'Qué puede hacer cada persona',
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
    final users = ref.watch(adminHubDataProvider).value?.users ?? const [];
    final peopleByRole = <String, int>{};
    for (final u in users.where((u) => u.estado)) {
      peopleByRole[u.rolId] = (peopleByRole[u.rolId] ?? 0) + 1;
    }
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
                  label: const Text('Crear rol'),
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
              ...data.roles.map(
                (role) => _RoleCard(
                  key: ValueKey('rm_rol_${role.id}'),
                  role: role,
                  enabledCodes: accessByRole[role.id] ?? <String>{},
                  people: peopleByRole[role.id] ?? 0,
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
  final int people;
  final bool canEdit;
  final bool canDelete;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const _RoleCard({
    super.key,
    required this.role,
    required this.enabledCodes,
    required this.people,
    required this.canEdit,
    required this.canDelete,
    required this.onEdit,
    required this.onDelete,
  });

  static String _verbs(List<String> labels) {
    final verbs = labels
        .map((l) => l.split(' ').first.toLowerCase())
        .toSet()
        .toList();
    if (verbs.isEmpty) return '';
    verbs[0] = verbs[0][0].toUpperCase() + verbs[0].substring(1);
    if (verbs.length == 1) return verbs.first;
    return '${verbs.sublist(0, verbs.length - 1).join(', ')} y ${verbs.last}';
  }

  @override
  Widget build(BuildContext context) {
    final peopleText = people == 1 ? '1 persona' : '$people personas';
    final title = Text(
      role.nombre,
      style: AppTypography.titleMedium.copyWith(color: AppColors.textPrimary),
    );
    TextStyle sub() =>
        AppTypography.bodySmall.copyWith(color: AppColors.textSecondary);

    if (role.userAdmin) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DsCard(
          padding: const EdgeInsets.all(16),
          semanticLabel:
              '${role.nombre}. Acceso total, no editable. $peopleText',
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 2),
                    Text('Acceso total · no editable', style: sub()),
                  ],
                ),
              ),
              DsBadge(peopleText, tone: DsTone.brand),
            ],
          ),
        ),
      );
    }

    final total = permissionSections.fold<int>(
      0,
      (a, s) => a + s.permissions.length,
    );
    final on = permissionSections.fold<int>(
      0,
      (a, s) =>
          a + s.permissions.where((p) => enabledCodes.contains(p.code)).length,
    );
    final sections = permissionSections
        .map(
          (s) => (
            section: s,
            labels: s.permissions
                .where((p) => enabledCodes.contains(p.code))
                .map((p) => p.label)
                .toList(),
          ),
        )
        .where((e) => e.labels.isNotEmpty)
        .toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DsCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: ValueKey('rm_editar_${role.id}'),
              onTap: canEdit ? onEdit : null,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          title,
                          const SizedBox(height: 2),
                          Text(
                            '$on de $total permisos · $peopleText',
                            style: sub(),
                          ),
                        ],
                      ),
                    ),
                    if (canDelete && onDelete != null)
                      PopupMenuButton<String>(
                        key: ValueKey('rm_menu_${role.id}'),
                        tooltip: 'Acciones para ${role.nombre}',
                        onSelected: (v) =>
                            v == 'editar' ? onEdit() : onDelete!(),
                        itemBuilder: (_) => [
                          if (canEdit)
                            const PopupMenuItem(
                              value: 'editar',
                              child: ListTile(
                                leading: Icon(Icons.edit_outlined),
                                title: Text('Editar'),
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          PopupMenuItem(
                            value: 'eliminar',
                            child: ListTile(
                              leading: Icon(
                                Icons.delete_outline,
                                color: AppColors.iconDanger,
                              ),
                              title: Text(
                                'Desactivar',
                                style: TextStyle(color: AppColors.textDanger),
                              ),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                      )
                    else if (canEdit)
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Icon(
                          Icons.chevron_right,
                          color: AppColors.iconMuted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: sections.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Este rol todavía no tiene permisos.',
                        style: sub(),
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < sections.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              indent: 32,
                              color: AppColors.borderDefault,
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  sections[i].section.icon,
                                  size: 20,
                                  color: AppColors.iconBrand,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sections[i].section.title,
                                        style: AppTypography.titleSmall
                                            .copyWith(
                                              color: AppColors.textPrimary,
                                            ),
                                      ),
                                      Text(
                                        _verbs(sections[i].labels),
                                        style: sub(),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
