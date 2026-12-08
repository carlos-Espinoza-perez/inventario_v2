import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

/// Chip de filtro (Figma: "Chip / Filtro"): relleno de marca con check al
/// estar seleccionado, borde neutro cuando no.
class DsFilterChip extends StatelessWidget {
  const DsFilterChip({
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
