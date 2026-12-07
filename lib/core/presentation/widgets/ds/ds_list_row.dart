import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'ds_card.dart';

/// Fila de lista dentro de tarjeta (Figma: List Item).
/// [trailing] suele ser un monto + badge; si hay [onTap] y no hay
/// [trailing], muestra un chevron.
class DsListRow extends StatelessWidget {
  const DsListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.showChevron,
    this.dense = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool? showChevron;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final chevron = showChevron ?? (onTap != null && trailing == null);
    return LayoutBuilder(
      builder: (context, c) {
        final maxTrailing = c.maxWidth.isFinite ? c.maxWidth * 0.45 : 200.0;
        return DsCard(
          onTap: onTap,
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: dense ? 10 : 14,
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: AppTypography.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 12),
                // El trailing ocupa solo lo que necesita (hasta 45% del ancho);
                // con texto grande se reduce en vez de desbordar.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxTrailing),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: trailing!,
                  ),
                ),
              ],
              if (chevron) ...[
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: AppColors.iconMuted),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Monto alineado a la derecha con badge opcional debajo.
class DsAmount extends StatelessWidget {
  const DsAmount(
    this.amount, {
    super.key,
    this.color = AppColors.textPrimary,
    this.badge,
  });

  final String amount;
  final Color color;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(amount, style: AppTypography.titleSmall.copyWith(color: color)),
        if (badge != null) ...[const SizedBox(height: 4), badge!],
      ],
    );
  }
}
