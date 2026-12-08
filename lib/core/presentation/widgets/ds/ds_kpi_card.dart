import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'ds_card.dart';
import 'ds_icon_tile.dart';
import 'ds_tone.dart';

/// Indicador con ícono, etiqueta, valor y nota (Figma: KPI).
/// [highlighted] pinta la tarjeta con el color de marca.
class DsKpiCard extends StatelessWidget {
  const DsKpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.caption,
    this.tone = DsTone.brand,
    this.highlighted = false,
    this.valueColor,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? caption;
  final DsTone tone;
  final bool highlighted;

  /// Color del valor (p. ej. rojo para montos negativos). Solo sin resaltar.
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fg = highlighted ? AppColors.textOnBrand : AppColors.textPrimary;
    final sub = highlighted ? AppColors.teal100 : AppColors.textSecondary;
    return DsCard(
      onTap: onTap,
      color: highlighted ? AppColors.bgBrand : AppColors.bgSurface,
      borderColor: highlighted ? null : AppColors.borderDefault,
      semanticLabel: '$label: $value${caption != null ? '. $caption' : ''}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                DsIconTile(
                  icon,
                  tone: tone,
                  size: 32,
                  background: highlighted
                      ? AppColors.textOnBrand.withValues(alpha: 0.16)
                      : null,
                  color: highlighted ? AppColors.textOnBrand : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.labelMedium.copyWith(color: fg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: AppTypography.h3.copyWith(
                  color: highlighted ? fg : (valueColor ?? fg),
                ),
              ),
            ),
            if (caption != null) ...[
              const SizedBox(height: 4),
              Text(
                caption!,
                style: AppTypography.bodySmall.copyWith(color: sub),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
