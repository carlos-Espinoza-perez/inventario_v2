import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';

class InvalidLinkScreen extends ConsumerWidget {
  const InvalidLinkScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final linkError = ref.read(authControllerProvider.notifier).linkError;
    final isExpired = linkError == 'otp_expired';

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: DsIconTile(
                      Icons.link_off,
                      tone: DsTone.warning,
                      size: 72,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Semantics(
                    header: true,
                    child: Text(
                      isExpired
                          ? 'Este enlace ya caducó'
                          : 'No pudimos abrir este enlace',
                      textAlign: TextAlign.center,
                      style: AppTypography.h2.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isExpired
                        ? 'El enlace expiró o ya se usó. Por seguridad, '
                              'pide uno nuevo desde la app o a tu administrador.'
                        : 'No se pudo validar el enlace. Pide uno nuevo; '
                              'si el problema sigue, contacta a tu administrador.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyLarge.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 32),
                  FilledButton(
                    key: const ValueKey('il_volver'),
                    onPressed: () {
                      ref
                          .read(authControllerProvider.notifier)
                          .clearLinkError();
                      context.go('/login');
                    },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: const Text('Ir al inicio de sesión'),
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
