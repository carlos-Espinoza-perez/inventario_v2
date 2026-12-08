import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'ds_tone.dart';

/// Etiqueta de estado compacta (Figma: Badge).
class DsBadge extends StatelessWidget {
  const DsBadge(this.label, {super.key, this.tone = DsTone.neutral, this.icon});

  final String label;
  final DsTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: tone.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: tone.icon),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: AppTypography.labelSmall.copyWith(
              color: tone.foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
