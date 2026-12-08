import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_borders.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'ds_tone.dart';

/// Aviso con ícono, título, descripción y acción opcional (Figma: Banner).
class DsBanner extends StatelessWidget {
  const DsBanner({
    super.key,
    required this.title,
    this.message,
    this.tone = DsTone.info,
    this.icon,
    this.actionLabel,
    this.onAction,
    this.trailing,
  });

  final String title;
  final String? message;
  final DsTone tone;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? trailing;

  IconData get _defaultIcon => switch (tone) {
    DsTone.success => Icons.check_circle_outline,
    DsTone.warning => Icons.warning_amber_rounded,
    DsTone.danger => Icons.error_outline,
    _ => Icons.info_outline,
  };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      liveRegion: tone == DsTone.danger || tone == DsTone.warning,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        decoration: BoxDecoration(
          color: tone.background,
          borderRadius: AppBorders.r12,
        ),
        child: Row(
          children: [
            Icon(icon ?? _defaultIcon, color: tone.icon, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.titleSmall.copyWith(
                      color: tone.foreground,
                    ),
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      message!,
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
            if (actionLabel != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: tone.foreground,
                  minimumSize: const Size(48, 48),
                ),
                child: Text(actionLabel!),
              ),
          ],
        ),
      ),
    );
  }
}
