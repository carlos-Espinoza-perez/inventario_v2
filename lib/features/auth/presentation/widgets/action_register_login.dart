import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

/// Enlace para registrar una empresa nueva (Figma: A01, pie).
class ActionRegisterLogin extends StatelessWidget {
  const ActionRegisterLogin({super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '¿Tu negocio es nuevo?',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        TextButton(
          onPressed: () => context.push('/create-company'),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: const Text('Crear empresa'),
        ),
      ],
    );
  }
}
