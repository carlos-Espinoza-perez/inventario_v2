import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/providers/supabase_provider.dart';
import 'package:inventario_v2/core/utils/error_handler.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/privacy_actions.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

class UserProfileScreen extends ConsumerStatefulWidget {
  const UserProfileScreen({super.key});

  @override
  ConsumerState<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends ConsumerState<UserProfileScreen>
    with AppBarConfigMixin {
  bool _isLoggingOut = false;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Mi perfil', showBackButton: true, actions: []);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  Future<void> _logout() async {
    setState(() => _isLoggingOut = true);
    try {
      await ref.read(authControllerProvider.notifier).logout();
      if (!mounted) return;
      context.go('/login');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ErrorHandler.humanize(e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final usuario = ref.watch(authControllerProvider.notifier).usuarioActual;
    final authState = ref.watch(authorizationStateProvider).value;
    final bodega = ref.watch(currentBodegaProvider).valueOrNull;
    final sync = ref.watch(autoSyncProvider).value;
    final version = ref.watch(_appVersionProvider).value;
    final canSeeAdmin =
        authState != null &&
        (authState.can(PermissionCode.staffRead) ||
            authState.can(PermissionCode.roleRead) ||
            authState.can(PermissionCode.warehouseRead) ||
            authState.isAdmin);
    final nombre = usuario?.nombreCompleto ?? 'Usuario';
    final iniciales = nombre
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0].toUpperCase())
        .join();
    final role = authState?.isAdmin ?? false
        ? 'Administrador'
        : _capitalize(authState?.role);

    final syncText = sync == null
        ? 'Datos pendientes y registro'
        : sync.isSyncing
        ? 'Sincronizando…'
        : sync.lastError != null
        ? 'Hubo un problema · toca para revisar'
        : sync.pendingCount > 0
        ? '${sync.pendingCount} cambios por subir'
        : sync.lastSync != null
        ? 'Al día · ${EsDate.hace(sync.lastSync!)}'
        : 'Aún no se ha sincronizado';

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DsCard(
                      key: const ValueKey('up_header'),
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: Container(
                              width: 64,
                              height: 64,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                color: AppColors.bgBrand,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                iniciales.isEmpty ? '?' : iniciales,
                                style: AppTypography.titleLarge.copyWith(
                                  color: AppColors.textOnBrand,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  nombre,
                                  style: AppTypography.titleLarge.copyWith(
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  usuario?.correo ?? 'Sin correo',
                                  style: AppTypography.bodyMedium.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                if (role != null || bodega != null) ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      if (role != null)
                                        DsBadge(role, tone: DsTone.brand),
                                      if (bodega != null)
                                        DsBadge(
                                          bodega.nombre,
                                          tone: DsTone.neutral,
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    const DsSectionHeader('Cuenta'),
                    const SizedBox(height: 8),
                    _ProfileRow(
                      key: const ValueKey('up_password'),
                      icon: Icons.lock_outline,
                      title: 'Cambiar contraseña',
                      subtitle: 'Actualiza tu contraseña de acceso',
                      onTap: () => _showChangePasswordSheet(
                        context,
                        ref,
                        usuario?.correo,
                      ),
                    ),
                    _ProfileRow(
                      key: const ValueKey('up_sync'),
                      icon: Icons.sync,
                      title: 'Sincronización',
                      subtitle: syncText,
                      onTap: () => context.push('/sync-status'),
                    ),
                    if (canSeeAdmin) ...[
                      const SizedBox(height: 12),
                      const DsSectionHeader('Negocio'),
                      const SizedBox(height: 8),
                      _ProfileRow(
                        key: const ValueKey('up_admin'),
                        icon: Icons.account_tree_outlined,
                        title: 'Administración',
                        subtitle: 'Personal, roles y bodegas',
                        onTap: () => context.push('/admin'),
                      ),
                    ],
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 12),
                    const DsSectionHeader('Privacidad'),
                    const SizedBox(height: 8),
                    _ProfileRow(
                      key: const ValueKey('up_privacy'),
                      icon: Icons.privacy_tip_outlined,
                      title: 'Política de privacidad',
                      subtitle: 'Qué datos usamos y para qué',
                      onTap: () => openPrivacyPolicy(context),
                    ),
                    _ProfileRow(
                      key: const ValueKey('up_delete_account'),
                      icon: Icons.person_remove_outlined,
                      title: 'Eliminar mi cuenta',
                      subtitle: 'Solicita borrar tu cuenta y tus datos',
                      onTap: () => requestAccountDeletion(
                        context,
                        ref.read(supabaseClientProvider),
                      ),
                    ),
                    const SizedBox(height: 32),
                    Center(
                      child: TextButton.icon(
                        key: const ValueKey('up_logout'),
                        onPressed: _isLoggingOut ? null : _logout,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textDanger,
                          minimumSize: const Size(0, 48),
                          textStyle: AppTypography.titleSmall,
                        ),
                        icon: _isLoggingOut
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.logout),
                        label: Text(
                          _isLoggingOut ? 'Cerrando sesión…' : 'Cerrar sesión',
                        ),
                      ),
                    ),
                    if (version != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        version,
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String? _capitalize(String? s) {
  final t = s?.trim();
  if (t == null || t.isEmpty) return null;
  return t[0].toUpperCase() + t.substring(1);
}

final _appVersionProvider = FutureProvider.autoDispose<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return 'Inventario v${info.version} · build ${info.buildNumber}';
});

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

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
                      color: AppColors.textSecondary,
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

void _showChangePasswordSheet(
  BuildContext context,
  WidgetRef ref,
  String? correo,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.bgSurface,
    builder: (_) => _ChangePasswordSheet(ref: ref, correo: correo),
  );
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet({required this.ref, required this.correo});

  final WidgetRef ref;
  final String? correo;

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _currentCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = false;
  String? _dialogError;

  bool get _askCurrent => widget.correo != null;
  bool get _longEnough => _passwordCtrl.text.length >= 8;
  bool get _hasNumber => RegExp(r'\d').hasMatch(_passwordCtrl.text);
  bool get _isDifferent =>
      _passwordCtrl.text.isNotEmpty &&
      (!_askCurrent || _passwordCtrl.text != _currentCtrl.text);

  @override
  void initState() {
    super.initState();
    _passwordCtrl.addListener(() => setState(() {}));
    _currentCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_longEnough || !_hasNumber || !_isDifferent) return;

    setState(() {
      _isLoading = true;
      _dialogError = null;
    });

    final supabase = widget.ref.read(supabaseClientProvider);
    try {
      if (_askCurrent) {
        try {
          await supabase.auth.signInWithPassword(
            email: widget.correo!,
            password: _currentCtrl.text,
          );
        } on AuthException {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _dialogError = 'La contraseña actual no es correcta.';
          });
          return;
        }
      }
      await supabase.auth.updateUser(
        UserAttributes(password: _passwordCtrl.text),
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Contraseña actualizada')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _dialogError = ErrorHandler.humanize(e);
      });
    }
  }

  Widget _field({
    required Key key,
    required String label,
    required TextEditingController controller,
    String? Function(String?)? validator,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.titleSmall.copyWith(
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        _PasswordField(
          key: key,
          label: label,
          controller: controller,
          enabled: !_isLoading,
          validator: validator,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Cambiar contraseña',
                style: AppTypography.h2.copyWith(color: AppColors.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                _askCurrent
                    ? 'Por seguridad, confirma tu contraseña actual.'
                    : 'Escribe tu nueva contraseña.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              if (_dialogError != null) ...[
                const SizedBox(height: 16),
                DsBanner(
                  title: 'No se pudo cambiar',
                  message: _dialogError!,
                  tone: DsTone.danger,
                  icon: Icons.error_outline,
                ),
              ],
              const SizedBox(height: 16),
              if (_askCurrent) ...[
                _field(
                  key: const ValueKey('up_pw_actual'),
                  label: 'Contraseña actual',
                  controller: _currentCtrl,
                  validator: (v) => (v == null || v.isEmpty)
                      ? 'Escribe tu contraseña actual'
                      : null,
                ),
                const SizedBox(height: 16),
              ],
              _field(
                key: const ValueKey('up_pw_nueva'),
                label: 'Nueva contraseña',
                controller: _passwordCtrl,
              ),
              const SizedBox(height: 8),
              _Rule(ok: _longEnough, text: '8 caracteres o más'),
              _Rule(ok: _hasNumber, text: 'Incluye al menos un número'),
              if (_askCurrent)
                _Rule(ok: _isDifferent, text: 'Distinta a la actual'),
              const SizedBox(height: 16),
              _field(
                key: const ValueKey('up_pw_confirmar'),
                label: 'Confirmar nueva contraseña',
                controller: _confirmCtrl,
                validator: (v) => v != _passwordCtrl.text
                    ? 'Las contraseñas no coinciden'
                    : null,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      key: const ValueKey('up_pw_cancelar'),
                      onPressed: _isLoading
                          ? null
                          : () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: const Text('Cancelar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('up_pw_guardar'),
                      onPressed:
                          _isLoading ||
                              !_longEnough ||
                              !_hasNumber ||
                              !_isDifferent
                          ? null
                          : _submit,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Actualizar'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.ok, required this.text});

  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = ok ? AppColors.textBrand : AppColors.textMuted;
    return Semantics(
      label: '$text: ${ok ? 'cumple' : 'pendiente'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Icon(
              ok ? Icons.check_circle_outline : Icons.radio_button_unchecked,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 8),
            Text(text, style: AppTypography.bodySmall.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    super.key,
    required this.label,
    required this.controller,
    required this.enabled,
    this.validator,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final String? Function(String?)? validator;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _obscure,
      enabled: widget.enabled,
      autocorrect: false,
      enableSuggestions: false,
      validator: widget.validator,
      decoration: InputDecoration(
        hintText: widget.label,
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Mostrar contraseña' : 'Ocultar contraseña',
          icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
    );
  }
}
