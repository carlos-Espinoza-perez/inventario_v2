import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_borders.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

/// Encabezado de las pantallas de acceso: ícono en mosaico de marca,
/// título H1 y descripción (Figma: A01/A02).
class HeadlineCustom extends StatelessWidget {
  const HeadlineCustom({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: AppColors.bgBrandSubtle,
            borderRadius: AppBorders.r16,
          ),
          child: Icon(icon, color: AppColors.iconBrand, size: 32),
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(title, style: AppTypography.h1),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: AppTypography.bodyLarge.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}
