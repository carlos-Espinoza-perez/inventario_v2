import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_borders.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

/// Superficie blanca con borde sutil y radio 16 (Figma: Card).
class DsCard extends StatelessWidget {
  const DsCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.color = AppColors.bgSurface,
    this.borderColor = AppColors.borderDefault,
    this.borderWidth = 1,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color? borderColor;
  final double borderWidth;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: AppBorders.r16,
          side: borderColor == null
              ? BorderSide.none
              : BorderSide(color: borderColor!, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
