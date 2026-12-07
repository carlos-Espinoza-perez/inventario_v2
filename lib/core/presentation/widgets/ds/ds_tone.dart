import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

/// Tonos semánticos del sistema de diseño (Figma: Badge / Banner / Icon tile).
enum DsTone { neutral, brand, success, warning, danger, info }

extension DsToneColors on DsTone {
  Color get background => switch (this) {
        DsTone.neutral => AppColors.bgSurfaceMuted,
        DsTone.brand => AppColors.bgBrandSubtle,
        DsTone.success => AppColors.bgSuccessSubtle,
        DsTone.warning => AppColors.bgWarningSubtle,
        DsTone.danger => AppColors.bgDangerSubtle,
        DsTone.info => AppColors.bgInfoSubtle,
      };

  Color get foreground => switch (this) {
        DsTone.neutral => AppColors.textSecondary,
        DsTone.brand => AppColors.textBrand,
        DsTone.success => AppColors.textSuccess,
        DsTone.warning => AppColors.textWarning,
        DsTone.danger => AppColors.textDanger,
        DsTone.info => AppColors.textInfo,
      };

  Color get icon => switch (this) {
        DsTone.neutral => AppColors.iconDefault,
        DsTone.brand => AppColors.iconBrand,
        DsTone.success => AppColors.iconSuccess,
        DsTone.warning => AppColors.iconWarning,
        DsTone.danger => AppColors.iconDanger,
        DsTone.info => AppColors.iconInfo,
      };
}
