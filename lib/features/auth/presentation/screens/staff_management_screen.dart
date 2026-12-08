import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/auth_admin_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/providers/supabase_provider.dart';
import 'package:inventario_v2/features/auth/data/repositories/role_access_repository.dart';
import 'package:inventario_v2/features/auth/data/repositories/staff_account_repository.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

final staffAdminDataProvider = FutureProvider.autoDispose<StaffAdminDataDrift>((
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

class StaffManagementScreen extends ConsumerStatefulWidget {
  const StaffManagementScreen({super.key});

  @override
  ConsumerState<StaffManagementScreen> createState() =>
      _StaffManagementScreenState();
}

class _StaffManagementScreenState extends ConsumerState<StaffManagementScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Personal y accesos',
          subtitle: 'Usuarios, roles y bodegas asignadas',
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
    final dataAsync = ref.watch(staffAdminDataProvider);
    final authorization = ref.watch(authorizationStateProvider).value;

    final canUpdate = authorization?.can(PermissionCode.staffUpdate) ?? false;
    final canDelete = authorization?.can(PermissionCode.staffDelete) ?? false;
    final canReadRoles = authorization?.can(PermissionCode.roleRead) ?? false;

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            color: AppColors.bgSurface,
            border: Border(top: BorderSide(color: AppColors.borderDefault)),
          ),
          child: FilledButton.icon(
            key: const ValueKey('sm_nuevo'),
            onPressed: dataAsync.hasValue
                ? () => _showUserDialog(dataAsync.requireValue)
                : null,
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Nuevo personal'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
          ),
        ),
      ),
      body: dataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudo cargar el personal',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
            actionLabel: 'Reintentar',
            onAction: () => ref.invalidate(staffAdminDataProvider),
          ),
        ),
        data: (data) {
          final roleById = {for (final role in data.roles) role.id: role};
          final warehouseById = {for (final w in data.warehouses) w.id: w};
          final assignmentsByUser = <String, List<BodegasUsuario>>{};
          for (final assignment in data.assignments) {
            assignmentsByUser
                .putIfAbsent(assignment.usuarioId, () => [])
                .add(assignment);
          }
          final pending = data.users
              .where((u) => u.passwordHash == null)
              .length;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(staffAdminDataProvider),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DsKpiCard(
                        key: const ValueKey('sm_kpi_personal'),
                        label: 'Personal',
                        value: '${data.users.length}',
                        icon: Icons.groups_2_outlined,
                        tone: DsTone.brand,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DsKpiCard(
                        key: const ValueKey('sm_kpi_pendientes'),
                        label: 'Por activar',
                        value: '$pending',
                        icon: Icons.mark_email_unread_outlined,
                        tone: pending > 0 ? DsTone.warning : DsTone.neutral,
                      ),
                    ),
                  ],
                ),
                if (canReadRoles) ...[
                  const SizedBox(height: 12),
                  DsListRow(
                    key: const ValueKey('sm_roles'),
                    title: 'Roles y permisos',
                    subtitle: '${data.roles.length} roles configurados',
                    leading: const DsIconTile(
                      Icons.admin_panel_settings_outlined,
                      tone: DsTone.info,
                    ),
                    onTap: () => context.push('/role-management'),
                  ),
                ],
                const SizedBox(height: 24),
                const DsSectionHeader('Equipo'),
                const SizedBox(height: 8),
                if (data.users.isEmpty)
                  const DsEmptyState(
                    title: 'Aún no hay personal',
                    description:
                        'Agrega a tu equipo para que pueda vender y registrar inventario.',
                    icon: Icons.groups_2_outlined,
                  ),
                ...data.users.map((user) {
                  final role = roleById[user.rolId];
                  final warehouseNames =
                      (assignmentsByUser[user.id] ?? const [])
                          .map((a) => warehouseById[a.bodegaId]?.nombre)
                          .whereType<String>()
                          .where((name) => name.isNotEmpty)
                          .toList();
                  final isSelf = user.id == authorization?.user?.id;

                  return _StaffRow(
                    key: ValueKey('sm_user_${user.id}'),
                    user: user,
                    roleName: role?.nombre,
                    isAdmin: role?.userAdmin ?? false,
                    warehouses: warehouseNames,
                    isSelf: isSelf,
                    onEdit: canUpdate
                        ? () => _showUserDialog(data, existing: user)
                        : null,
                    onResetPassword: canUpdate && !isSelf
                        ? () => _resetPassword(user)
                        : null,
                    onResendInvitation:
                        canUpdate &&
                            user.passwordHash == null &&
                            user.correo != null
                        ? () => _resendInvitation(user)
                        : null,
                    onDisable: canDelete && !isSelf
                        ? () => _disableUser(user)
                        : null,
                  );
                }),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showUserDialog(
    StaffAdminDataDrift data, {
    Usuario? existing,
  }) async {
    final nameCtrl = TextEditingController(
      text: existing?.nombreCompleto ?? '',
    );
    final emailCtrl = TextEditingController(text: existing?.correo ?? '');
    String? selectedRoleId =
        existing?.rolId ?? (data.roles.isNotEmpty ? data.roles.first.id : null);
    final selectedWarehouses = data.assignments
        .where((assignment) => assignment.usuarioId == existing?.id)
        .map((assignment) => assignment.bodegaId)
        .toSet();

    final formKey = GlobalKey<FormState>();
    String? emailErrorText;
    bool isSaving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false, // Prevent dismissing while saving
      builder: (ctx) => StatefulBuilder(
        builder: (context, setLocalState) => AlertDialog(
          title: Text(existing == null ? 'Nuevo personal' : 'Editar personal'),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre completo',
                      ),
                      enabled: !isSaving,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      textCapitalization: TextCapitalization.none,
                      decoration: InputDecoration(
                        labelText: 'Correo de acceso',
                        helperText: existing == null
                            ? 'Se enviará una invitación a este correo.'
                            : null,
                        errorText: emailErrorText,
                      ),
                      enabled: existing == null && !isSaving,
                      validator: (value) {
                        final normalizedEmail = (value ?? '').trim();
                        if (existing == null && normalizedEmail.isEmpty) {
                          return 'El correo es obligatorio.';
                        }
                        if (normalizedEmail.isNotEmpty &&
                            !_isValidEmail(normalizedEmail)) {
                          return 'Ingresa un correo válido.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedRoleId,
                      decoration: const InputDecoration(labelText: 'Rol'),
                      items: data.roles
                          .map(
                            (role) => DropdownMenuItem<String>(
                              value: role.id,
                              child: Text(role.nombre),
                            ),
                          )
                          .toList(),
                      onChanged: isSaving
                          ? null
                          : (value) {
                              setLocalState(() => selectedRoleId = value);
                            },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Bodegas asignadas',
                      style: TextStyle(
                        color: AppColors.gray700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...data.warehouses.map(
                      (warehouse) => CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: selectedWarehouses.contains(warehouse.id),
                        title: Text(warehouse.nombre),
                        enabled: !isSaving,
                        onChanged: isSaving
                            ? null
                            : (checked) {
                                setLocalState(() {
                                  if (checked == true) {
                                    selectedWarehouses.add(warehouse.id);
                                  } else {
                                    selectedWarehouses.remove(warehouse.id);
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
          actions: [
            if (!isSaving)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
            FilledButton(
              onPressed: isSaving
                  ? null
                  : () async {
                      final normalizedEmail = emailCtrl.text.trim();
                      emailCtrl.value = emailCtrl.value.copyWith(
                        text: normalizedEmail,
                        selection: TextSelection.collapsed(
                          offset: normalizedEmail.length,
                        ),
                      );
                      final isValid = formKey.currentState?.validate() ?? false;
                      if (!isValid) return;

                      setLocalState(() {
                        isSaving = true;
                        emailErrorText = null;
                      });

                      final saveError = await _saveUser(
                        existing: existing,
                        name: nameCtrl.text.trim(),
                        email: normalizedEmail,
                        roleId: selectedRoleId,
                        warehouseIds: selectedWarehouses,
                      );

                      if (saveError != null &&
                          saveError.toLowerCase().contains('correo')) {
                        setLocalState(() {
                          emailErrorText = 'Ingresa un correo válido.';
                          isSaving = false;
                        });
                        return;
                      }

                      if (ctx.mounted) Navigator.pop(ctx);
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  bool _isValidEmail(String value) {
    final emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
    return emailRegex.hasMatch(value);
  }

  Future<String?> _saveUser({
    required Usuario? existing,
    required String name,
    required String email,
    required String? roleId,
    required Set<String> warehouseIds,
  }) async {
    if (name.isEmpty || roleId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nombre y rol son obligatorios')),
      );
      return null;
    }

    if (existing == null && email.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('El correo es obligatorio')));
      return null;
    }

    final auth = ref.read(authControllerProvider.notifier);
    final currentUser = auth.usuarioActual ?? await auth.getUser();
    if (currentUser == null) return null;

    final db = ref.read(driftDatabaseProvider);
    try {
      if (existing == null) {
        final repository = StaffAccountRepository(
          ref.read(supabaseClientProvider),
          db,
        );
        await repository.createStaffAccount(
          currentUser: currentUser,
          nombre: name,
          correo: email,
          rolId: roleId,
          bodegaIds: warehouseIds,
        );
      } else {
        await db.authDao.updateStaffUser(
          userId: existing.id,
          empresaId: currentUser.empresaId,
          roleId: roleId,
          nombre: name,
          correo: email,
        );
        await db.authDao.replaceUserWarehouseAssignments(
          userId: existing.id,
          currentUserId: currentUser.serverId,
          warehouseIds: warehouseIds,
        );
      }

      ref.invalidate(staffAdminDataProvider);
      ref.invalidate(authorizationStateProvider);
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            existing == null
                ? 'Personal invitado correctamente'
                : 'Personal actualizado correctamente',
          ),
        ),
      );
      return null;
    } catch (error) {
      if (!mounted) return error.toString();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AppColors.textDanger,
        ),
      );
      return error.toString();
    }
  }

  Future<void> _resetPassword(Usuario user) async {
    // Diálogo de confirmación
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restablecer contraseña'),
        content: Text(
          '¿Restablecer la contraseña de ${user.nombreCompleto}?\n\n'
          'Se generará una contraseña temporal que deberás comunicarle. '
          'Al iniciar sesión, se le pedirá que la cambie.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restablecer'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final auth = ref.read(authControllerProvider.notifier);
    final currentUser = auth.usuarioActual ?? await auth.getUser();
    if (currentUser == null || !mounted) return;

    try {
      final repository = StaffAccountRepository(
        ref.read(supabaseClientProvider),
        ref.read(driftDatabaseProvider),
      );

      final tempPassword = await repository.resetStaffPassword(
        targetUserId: user.id,
        empresaId: currentUser.empresaId,
      );

      ref.invalidate(staffAdminDataProvider);

      if (!mounted) return;

      // Mostrar diálogo con la contraseña temporal
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.check_circle, color: AppColors.iconSuccess),
              const SizedBox(width: 10),
              const Expanded(child: Text('Contraseña restablecida')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'La nueva contraseña temporal de ${user.nombreCompleto} es:',
                style: const TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: AppColors.gray100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.gray300),
                ),
                child: Column(
                  children: [
                    Text(
                      tempPassword,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                        fontFamily: 'monospace',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(
                          ClipboardData(text: tempPassword),
                        );
                        if (!ctx.mounted) return;
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          const SnackBar(
                            content: Text('Contraseña temporal copiada'),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy, size: 18),
                      label: const Text('Copiar contraseña'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgWarningSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.amber100),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      color: AppColors.iconWarning,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Comunica esta contraseña al usuario. '
                        'Se le pedirá cambiarla al iniciar sesión.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
      return;
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AppColors.textDanger,
        ),
      );
      return;
    }
  }

  Future<void> _resendInvitation(Usuario user) async {
    final dataAsync = ref.read(staffAdminDataProvider);
    final data = dataAsync.value;
    if (data == null) return;

    final auth = ref.read(authControllerProvider.notifier);
    final currentUser = auth.usuarioActual ?? await auth.getUser();
    if (currentUser == null || !mounted) return;

    final assignments = data.assignments
        .where((a) => a.usuarioId == user.id)
        .map((a) => a.bodegaId)
        .toSet();

    try {
      final repository = StaffAccountRepository(
        ref.read(supabaseClientProvider),
        ref.read(driftDatabaseProvider),
      );

      await repository.resendInvitation(
        correo: user.correo!,
        empresaId: currentUser.empresaId,
        adminUserId: currentUser.serverId,
        nombre: user.nombreCompleto,
        rolId: user.rolId,
        bodegaIds: assignments,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Invitación reenviada a ${user.correo}'),
          backgroundColor: AppColors.textSuccess,
        ),
      );
      return;
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AppColors.textDanger,
        ),
      );
      return;
    }
  }

  Future<void> _disableUser(Usuario user) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desactivar y eliminar personal'),
        content: Text(
          'Se desactivará a ${user.nombreCompleto} del sistema y se eliminará su acceso.',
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

    final auth = ref.read(authControllerProvider.notifier);
    final currentUser = auth.usuarioActual ?? await auth.getUser();
    if (currentUser == null || !mounted) return;

    // Show loading indicator
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final repository = StaffAccountRepository(
        ref.read(supabaseClientProvider),
        ref.read(driftDatabaseProvider),
      );

      // Eliminar de Supabase Auth
      await repository.deleteStaffAccount(
        targetUserId: user.id,
        empresaId: currentUser.empresaId,
      );

      // Desactivar localmente
      final db = ref.read(driftDatabaseProvider);
      await db.authDao.deactivateUser(user.id);
      ref.invalidate(staffAdminDataProvider);

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // Close loading dialog
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Usuario ${user.nombreCompleto} eliminado.')),
      );
    } catch (error) {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(); // Close loading dialog
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AppColors.textDanger,
        ),
      );
    }
  }
}

enum _StaffAction { edit, resetPassword, resendInvitation, disable }

class _StaffRow extends StatelessWidget {
  const _StaffRow({
    super.key,
    required this.user,
    required this.roleName,
    required this.isAdmin,
    required this.warehouses,
    required this.isSelf,
    this.onEdit,
    this.onResetPassword,
    this.onResendInvitation,
    this.onDisable,
  });

  final Usuario user;
  final String? roleName;
  final bool isAdmin;
  final List<String> warehouses;
  final bool isSelf;
  final VoidCallback? onEdit;
  final VoidCallback? onResetPassword;
  final VoidCallback? onResendInvitation;
  final VoidCallback? onDisable;

  @override
  Widget build(BuildContext context) {
    final iniciales = user.nombreCompleto
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final hasActions =
        onEdit != null ||
        onResetPassword != null ||
        onResendInvitation != null ||
        onDisable != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DsCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
        onTap: onEdit,
        semanticLabel: user.nombreCompleto,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.bgBrandSubtle,
                shape: BoxShape.circle,
              ),
              child: Text(
                iniciales.isEmpty ? '?' : iniciales,
                style: AppTypography.titleSmall.copyWith(
                  color: AppColors.textBrand,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isSelf
                        ? '${user.nombreCompleto} (tú)'
                        : user.nombreCompleto,
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    user.correo ?? 'Sin correo',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      DsBadge(
                        roleName ?? 'Sin rol',
                        tone: roleName == null
                            ? DsTone.warning
                            : isAdmin
                            ? DsTone.brand
                            : DsTone.info,
                      ),
                      if (user.passwordHash == null)
                        const DsBadge(
                          'Invitación pendiente',
                          tone: DsTone.warning,
                        ),
                      if (!user.estado)
                        const DsBadge('Inactivo', tone: DsTone.danger),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        Icons.warehouse_outlined,
                        size: 14,
                        color: AppColors.iconMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          warehouses.isEmpty
                              ? 'Sin bodegas'
                              : warehouses.join(', '),
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasActions)
              PopupMenuButton<_StaffAction>(
                key: ValueKey('sm_menu_${user.id}'),
                tooltip: 'Acciones para ${user.nombreCompleto}',
                icon: const Icon(Icons.more_vert),
                onSelected: (action) => switch (action) {
                  _StaffAction.edit => onEdit?.call(),
                  _StaffAction.resetPassword => onResetPassword?.call(),
                  _StaffAction.resendInvitation => onResendInvitation?.call(),
                  _StaffAction.disable => onDisable?.call(),
                },
                itemBuilder: (_) => [
                  if (onEdit != null)
                    const PopupMenuItem(
                      value: _StaffAction.edit,
                      child: ListTile(
                        leading: Icon(Icons.edit_outlined),
                        title: Text('Editar'),
                      ),
                    ),
                  if (onResendInvitation != null)
                    const PopupMenuItem(
                      value: _StaffAction.resendInvitation,
                      child: ListTile(
                        leading: Icon(Icons.email_outlined),
                        title: Text('Reenviar invitación'),
                      ),
                    ),
                  if (onResetPassword != null)
                    const PopupMenuItem(
                      value: _StaffAction.resetPassword,
                      child: ListTile(
                        leading: Icon(Icons.lock_reset_outlined),
                        title: Text('Restablecer contraseña'),
                      ),
                    ),
                  if (onDisable != null)
                    PopupMenuItem(
                      value: _StaffAction.disable,
                      child: ListTile(
                        leading: Icon(
                          Icons.person_remove_outlined,
                          color: AppColors.iconDanger,
                        ),
                        title: Text(
                          'Desactivar',
                          style: TextStyle(color: AppColors.textDanger),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
