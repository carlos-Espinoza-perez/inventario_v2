import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/theme/app_borders.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/error_handler.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Formulario de inicio de sesión (Figma: A01).
///
/// Solo cambia la presentación: la autenticación sigue en
/// [AuthController.login] y la recuperación en `resetPasswordForEmail`.
class FormLogin extends ConsumerStatefulWidget {
  const FormLogin({super.key});

  @override
  FormLoginState createState() {
    return FormLoginState();
  }
}

class FormLoginState extends ConsumerState<FormLogin> {
  final _formKey = GlobalKey<FormState>();
  bool obscureText = true;

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  void toggleObscureText() {
    setState(() {
      obscureText = !obscureText;
    });
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _onLogin() async {
    if (_formKey.currentState!.validate()) {
      FocusScope.of(context).unfocus();

      await ref
          .read(authControllerProvider.notifier)
          .login(_emailCtrl.text.trim(), _passwordCtrl.text.trim());
    }
  }

  void _showMessage(String text, {required IconData icon, Color? background}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: AppColors.iconOnBrand),
            const SizedBox(width: 12),
            Expanded(child: Text(text)),
          ],
        ),
        backgroundColor: background,
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> _showResetPasswordDialog(BuildContext context) async {
    final emailForReset = _emailCtrl.text.trim();

    if (emailForReset.isEmpty) {
      _showMessage(
        'Ingresa tu correo primero para recuperar tu contraseña.',
        icon: Icons.info_outline,
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Recuperar contraseña'),
        content: Text(
          'Te enviaremos un enlace para crear una contraseña nueva a:\n\n$emailForReset',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enviar enlace'),
          ),
        ],
      ),
    );

    if (confirm != true || !context.mounted) return;

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        emailForReset,
        redirectTo: 'io.supabase.inventario://login-callback/',
      );

      if (!context.mounted) return;
      _showMessage(
        'Se envió un enlace de recuperación a $emailForReset',
        icon: Icons.check_circle_outline,
        background: AppColors.textSuccess,
      );
    } on AuthException catch (e) {
      if (!context.mounted) return;
      _showMessage(
        'Error: ${e.message}',
        icon: Icons.error_outline,
        background: AppColors.bgDanger,
      );
    } catch (e) {
      if (!context.mounted) return;
      _showMessage(
        'No se pudo enviar el correo. Verifica tu conexión.',
        icon: Icons.error_outline,
        background: AppColors.bgDanger,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState.isLoading;

    ref.listen(authControllerProvider, (previous, next) {
      if (next is AsyncError) {
        final mensajeAmigable = ErrorHandler.humanize(next.error);

        if (!context.mounted) return;
        _showMessage(
          mensajeAmigable,
          icon: Icons.error_outline,
          background: AppColors.bgDanger,
        );
      }

      if (next is AsyncData && !next.isLoading) {
        final auth = ref.read(authControllerProvider.notifier);
        if (auth.usuarioActual != null && context.mounted) {
          context.go('/dashboard');
        }
      }
    });

    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const _FieldLabel('Correo electrónico'),
            TextFormField(
              key: const Key('login_email'),
              controller: _emailCtrl,
              enabled: !isLoading,
              autofillHints: const [AutofillHints.email],
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              decoration: const InputDecoration(
                hintText: 'nombre@empresa.com',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Ingresa tu correo';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            const _FieldLabel('Contraseña'),
            TextFormField(
              key: const Key('login_password'),
              obscureText: obscureText,
              controller: _passwordCtrl,
              enabled: !isLoading,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => isLoading ? null : _onLogin(),
              decoration: InputDecoration(
                hintText: 'Tu contraseña',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: obscureText
                      ? 'Mostrar contraseña'
                      : 'Ocultar contraseña',
                  icon: Icon(
                    obscureText
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: toggleObscureText,
                ),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Ingresa tu contraseña';
                }
                return null;
              },
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: isLoading
                    ? null
                    : () => _showResetPasswordDialog(context),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              key: const Key('login_submit'),
              onPressed: isLoading ? null : _onLogin,
              child: isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: AppColors.iconOnBrand,
                        strokeWidth: 2,
                        semanticsLabel: 'Iniciando sesión',
                      ),
                    )
                  : const Text('Iniciar sesión'),
            ),
            const SizedBox(height: 24),
            const _OfflineNotice(),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text, style: AppTypography.titleSmall),
    );
  }
}

/// Aviso informativo: el primer acceso necesita internet; después la app
/// funciona sin conexión (offline first).
class _OfflineNotice extends StatelessWidget {
  const _OfflineNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        color: AppColors.bgInfoSubtle,
        borderRadius: AppBorders.r12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: AppColors.iconInfo, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Primer inicio requiere internet',
                  style: AppTypography.titleSmall.copyWith(
                    color: AppColors.textInfo,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Después podrás vender y registrar inventario sin conexión.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
