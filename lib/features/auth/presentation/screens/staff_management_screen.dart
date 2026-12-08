import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
  String _query = '';
  _StaffFilter _filter = _StaffFilter.activos;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Personal',
          subtitle: 'Quién entra y en qué bodegas',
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
            icon: const Icon(Icons.add),
            label: const Text('Agregar persona'),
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
          final counts = {
            for (final f in _StaffFilter.values)
              f: data.users.where(f.matches).length,
          };
          final q = _query.trim().toLowerCase();
          final visible = data.users.where((u) {
            if (!_filter.matches(u)) return false;
            if (q.isEmpty) return true;
            return u.nombreCompleto.toLowerCase().contains(q) ||
                (u.correo?.toLowerCase().contains(q) ?? false);
          }).toList();

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(staffAdminDataProvider),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                TextField(
                  key: const ValueKey('sm_buscar'),
                  decoration: InputDecoration(
                    hintText: 'Buscar por nombre o correo',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: AppColors.bgSurfaceMuted,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in _StaffFilter.values) ...[
                        if (f.index > 0) const SizedBox(width: 8),
                        _FilterPill(
                          key: ValueKey('sm_filtro_${f.name}'),
                          label: '${f.label} · ${counts[f]}',
                          selected: _filter == f,
                          onTap: () => setState(() => _filter = f),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (visible.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: DsEmptyState(
                      title: q.isNotEmpty
                          ? 'Sin coincidencias'
                          : 'No hay personas en «${_filter.label.toLowerCase()}»',
                      description: q.isNotEmpty
                          ? 'Prueba con otro nombre o correo.'
                          : 'Cambia de filtro o agrega a alguien de tu equipo.',
                      icon: Icons.groups_2_outlined,
                    ),
                  ),
                ...visible.map((user) {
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
                const SizedBox(height: 4),
                const DsBanner(
                  title: 'Invita a tu equipo',
                  message:
                      'Cada persona entra con su correo y solo ve las bodegas que le asignes.',
                  tone: DsTone.info,
                  icon: Icons.info_outline,
                ),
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

    Widget label(String text, {bool muted = false}) => Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 16),
      child: Text(
        text,
        style: AppTypography.titleSmall.copyWith(
          color: muted ? AppColors.textMuted : AppColors.textPrimary,
        ),
      ),
    );
    Widget helper(String text) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: AppTypography.bodySmall.copyWith(color: AppColors.textSecondary),
      ),
    );

    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (ctx) => StatefulBuilder(
          builder: (context, setLocalState) {
            final role = data.roles
                .where((r) => r.id == selectedRoleId)
                .firstOrNull;
            Future<void> save() async {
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
            }

            return PopScope(
              canPop: !isSaving,
              child: Scaffold(
                backgroundColor: AppColors.bgCanvas,
                appBar: AppBar(
                  title: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        existing == null ? 'Agregar persona' : 'Editar persona',
                      ),
                      if (existing != null)
                        Text(
                          existing.nombreCompleto,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                bottomNavigationBar: SafeArea(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: const BoxDecoration(
                      color: AppColors.bgSurface,
                      border: Border(
                        top: BorderSide(color: AppColors.borderDefault),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            key: const Key('sp_cancelar'),
                            onPressed: isSaving
                                ? null
                                : () => Navigator.pop(ctx),
                            child: const Text('Cancelar'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            key: const Key('sp_guardar'),
                            onPressed: isSaving ? null : save,
                            icon: isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    existing == null
                                        ? Icons.send_outlined
                                        : Icons.check_rounded,
                                  ),
                            label: Text(
                              existing == null
                                  ? 'Enviar invitación'
                                  : 'Guardar cambios',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                body: Form(
                  key: formKey,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    children: [
                      label('Nombre completo'),
                      TextFormField(
                        key: const Key('sp_nombre'),
                        controller: nameCtrl,
                        enabled: !isSaving,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          hintText: 'Ej. María López',
                          prefixIcon: Icon(Icons.person_outline_rounded),
                        ),
                      ),
                      label('Correo', muted: existing != null),
                      TextFormField(
                        key: const Key('sp_correo'),
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textCapitalization: TextCapitalization.none,
                        enabled: existing == null && !isSaving,
                        decoration: InputDecoration(
                          hintText: 'nombre@correo.com',
                          prefixIcon: const Icon(Icons.mail_outline_rounded),
                          errorText: emailErrorText,
                        ),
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
                      helper(
                        existing == null
                            ? 'Le enviaremos una invitación para crear su contraseña.'
                            : 'El correo es su usuario de acceso y no se puede cambiar.',
                      ),
                      label('Rol'),
                      DropdownButtonFormField<String>(
                        key: const Key('sp_rol'),
                        initialValue: selectedRoleId,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.lock_outline_rounded),
                        ),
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
                      if (role != null)
                        helper(
                          role.userAdmin
                              ? 'Acceso total al sistema.'
                              : 'Puede hacer lo que permita el rol ${role.nombre}.',
                        ),
                      label('Bodegas asignadas'),
                      DsCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            for (final (i, warehouse)
                                in data.warehouses.indexed) ...[
                              if (i > 0)
                                const Divider(
                                  height: 1,
                                  indent: 16,
                                  endIndent: 16,
                                ),
                              CheckboxListTile(
                                key: Key('sp_bodega_${warehouse.id}'),
                                value: selectedWarehouses.contains(
                                  warehouse.id,
                                ),
                                title: Text(
                                  warehouse.nombre,
                                  style: AppTypography.titleSmall,
                                ),
                                subtitle: Text(
                                  warehouse.esPuntoVenta
                                      ? 'Bodega y punto de venta'
                                      : 'Bodega',
                                  style: AppTypography.bodySmall.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                enabled: !isSaving,
                                onChanged: isSaving
                                    ? null
                                    : (checked) {
                                        setLocalState(() {
                                          if (checked == true) {
                                            selectedWarehouses.add(
                                              warehouse.id,
                                            );
                                          } else {
                                            selectedWarehouses.remove(
                                              warehouse.id,
                                            );
                                          }
                                        });
                                      },
                              ),
                            ],
                          ],
                        ),
                      ),
                      helper(
                        'Debe tener al menos una bodega para poder vender.',
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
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

enum _StaffFilter {
  activos('Activos'),
  invitados('Invitados'),
  inactivos('Inactivos');

  const _StaffFilter(this.label);
  final String label;

  bool matches(Usuario u) => switch (this) {
    _StaffFilter.activos => u.estado && u.passwordHash != null,
    _StaffFilter.invitados => u.estado && u.passwordHash == null,
    _StaffFilter.inactivos => !u.estado,
  };
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      label: Text(label),
      selected: selected,
      showCheckmark: true,
      checkmarkColor: AppColors.textOnBrand,
      selectedColor: AppColors.bgBrand,
      backgroundColor: AppColors.bgSurface,
      labelStyle: AppTypography.labelLarge.copyWith(
        color: selected ? AppColors.textOnBrand : AppColors.textPrimary,
      ),
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.bgBrand : AppColors.borderDefault,
        ),
      ),
      onSelected: (_) => onTap(),
    );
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
      padding: const EdgeInsets.only(bottom: 12),
      child: DsCard(
        padding: const EdgeInsets.fromLTRB(16, 16, 4, 16),
        onTap: onEdit,
        semanticLabel: user.nombreCompleto,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.bgBrandSubtle,
                shape: BoxShape.circle,
              ),
              child: Text(
                iniciales.isEmpty ? '?' : iniciales,
                style: AppTypography.titleMedium.copyWith(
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
                  const SizedBox(height: 2),
                  Text(
                    user.correo ?? 'Sin correo',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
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
                            : DsTone.neutral,
                      ),
                      for (final w in warehouses)
                        DsBadge(w, tone: DsTone.neutral),
                      if (user.passwordHash == null)
                        const DsBadge(
                          'Invitación pendiente',
                          tone: DsTone.warning,
                        ),
                      if (!user.estado)
                        const DsBadge('Inactivo', tone: DsTone.danger),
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
