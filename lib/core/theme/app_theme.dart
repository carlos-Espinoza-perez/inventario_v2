import 'package:flutter/material.dart';
import 'app_borders.dart';
import 'app_colors.dart';
import 'app_typography.dart';

/// Tema global del sistema de diseño v2.
///
/// Concentra el estilo de los componentes Material para que las pantallas
/// existentes adopten el rediseño sin tener que cambiar cada widget.
class AppTheme {
  AppTheme._();

  /// Alto mínimo de los botones y campos (Figma: Button/Text Field md = 52).
  static const double controlHeight = 52;

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: AppColors.bgBrand,
      primary: AppColors.bgBrand,
      onPrimary: AppColors.textOnBrand,
      primaryContainer: AppColors.bgBrandSubtle,
      onPrimaryContainer: AppColors.teal900,
      secondary: AppColors.teal600,
      onSecondary: AppColors.textOnBrand,
      secondaryContainer: AppColors.teal100,
      onSecondaryContainer: AppColors.teal900,
      surface: AppColors.bgSurface,
      onSurface: AppColors.textPrimary,
      onSurfaceVariant: AppColors.textSecondary,
      surfaceContainerLowest: AppColors.bgSurface,
      surfaceContainerLow: AppColors.bgCanvas,
      surfaceContainer: AppColors.bgSurface,
      surfaceContainerHigh: AppColors.bgSurface,
      surfaceContainerHighest: AppColors.bgSurfaceMuted,
      outline: AppColors.borderStrong,
      outlineVariant: AppColors.borderDefault,
      error: AppColors.bgDanger,
      onError: AppColors.textOnBrand,
      errorContainer: AppColors.bgDangerSubtle,
      onErrorContainer: AppColors.textDanger,
      inverseSurface: AppColors.bgInverse,
      onInverseSurface: AppColors.textOnBrand,
    );

    final textTheme = AppTypography.getTextTheme();

    final buttonMinSize = WidgetStateProperty.all(
      const Size(64, controlHeight),
    );
    const buttonPadding = EdgeInsets.symmetric(horizontal: 24, vertical: 14);

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: AppColors.bgCanvas,
      textTheme: textTheme,
      dividerColor: AppColors.borderDefault,
      splashFactory: InkSparkle.splashFactory,

      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bgSurface,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: AppTypography.titleLarge,
        iconTheme: IconThemeData(color: AppColors.iconDefault),
        shape: Border(bottom: AppBorders.defaultSide),
      ),

      cardTheme: const CardThemeData(
        color: AppColors.bgSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: AppBorders.cardShape,
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.bgBrand,
          foregroundColor: AppColors.textOnBrand,
          disabledBackgroundColor: AppColors.gray200,
          disabledForegroundColor: AppColors.gray400,
          elevation: 0,
          shape: AppBorders.buttonShape,
          padding: buttonPadding,
          textStyle: AppTypography.button,
        ).copyWith(minimumSize: buttonMinSize),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.bgBrand,
          foregroundColor: AppColors.textOnBrand,
          disabledBackgroundColor: AppColors.gray200,
          disabledForegroundColor: AppColors.gray400,
          shape: AppBorders.buttonShape,
          padding: buttonPadding,
          textStyle: AppTypography.button,
        ).copyWith(minimumSize: buttonMinSize),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textBrand,
          backgroundColor: AppColors.bgSurface,
          side: AppBorders.strongSide,
          shape: AppBorders.buttonShape,
          padding: buttonPadding,
          textStyle: AppTypography.button,
        ).copyWith(minimumSize: buttonMinSize),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textBrand,
          shape: AppBorders.buttonShape,
          textStyle: AppTypography.button,
        ),
      ),

      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.bgBrand,
        foregroundColor: AppColors.textOnBrand,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: AppBorders.r16),
      ),

      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: AppColors.bgSurface,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        prefixIconColor: AppColors.iconMuted,
        suffixIconColor: AppColors.iconMuted,
        border: OutlineInputBorder(
          borderRadius: AppBorders.r12,
          borderSide: AppBorders.strongSide,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppBorders.r12,
          borderSide: AppBorders.strongSide,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppBorders.r12,
          borderSide: AppBorders.focusSide,
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppBorders.r12,
          borderSide: BorderSide(color: AppColors.borderDanger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppBorders.r12,
          borderSide: BorderSide(color: AppColors.borderDanger, width: 2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: AppBorders.r12,
          borderSide: AppBorders.defaultSide,
        ),
        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 16),
        labelStyle: TextStyle(color: AppColors.textSecondary, fontSize: 14),
        floatingLabelStyle: TextStyle(color: AppColors.textBrand, fontSize: 14),
        errorStyle: TextStyle(color: AppColors.textDanger, fontSize: 12),
        helperStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),

      chipTheme: const ChipThemeData(
        backgroundColor: AppColors.bgSurface,
        selectedColor: AppColors.bgBrandSubtle,
        disabledColor: AppColors.bgSurfaceMuted,
        side: AppBorders.defaultSide,
        shape: StadiumBorder(side: AppBorders.defaultSide),
        labelStyle: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: TextStyle(
          color: AppColors.textBrand,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
        checkmarkColor: AppColors.iconBrand,
        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      ),

      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.bgSurface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: AppColors.bgBrandSubtle,
        elevation: 0,
        height: 72,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => AppTypography.labelSmall.copyWith(
            color: states.contains(WidgetState.selected)
                ? AppColors.textBrand
                : AppColors.textSecondary,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected)
                ? AppColors.iconBrand
                : AppColors.iconDefault,
          ),
        ),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: AppColors.bgSurface,
        selectedItemColor: AppColors.iconBrand,
        unselectedItemColor: AppColors.iconDefault,
        type: BottomNavigationBarType.fixed,
        elevation: 0,
        selectedLabelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),

      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.bgSurface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: AppColors.bgSurface,
        shape: AppBorders.modalShape,
        showDragHandle: true,
        dragHandleColor: AppColors.gray300,
        clipBehavior: Clip.antiAlias,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: AppColors.bgSurface,
        surfaceTintColor: Colors.transparent,
        shape: AppBorders.dialogShape,
        titleTextStyle: AppTypography.h3,
        contentTextStyle: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 14,
          height: 20 / 14,
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.bgInverse,
        contentTextStyle: TextStyle(color: AppColors.textOnBrand, fontSize: 14),
        actionTextColor: AppColors.teal200,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: AppBorders.r12),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.borderDefault,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: AppColors.iconDefault,
        titleTextStyle: AppTypography.titleSmall,
        subtitleTextStyle: TextStyle(
          color: AppColors.textSecondary,
          fontSize: 12,
          height: 16 / 12,
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.textBrand,
        unselectedLabelColor: AppColors.textSecondary,
        indicatorColor: AppColors.bgBrand,
        dividerColor: AppColors.borderDefault,
        labelStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? AppColors.bgSurface
                : AppColors.bgSurfaceMuted,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? AppColors.textPrimary
                : AppColors.textSecondary,
          ),
          side: WidgetStateProperty.all(AppBorders.none),
          shape: WidgetStateProperty.all(
            const RoundedRectangleBorder(borderRadius: AppBorders.r12),
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.textOnBrand
              : AppColors.gray400,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.bgBrand
              : AppColors.bgSurfaceMuted,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.bgBrand,
        linearTrackColor: AppColors.bgBrandSubtle,
      ),
    );
  }
}
