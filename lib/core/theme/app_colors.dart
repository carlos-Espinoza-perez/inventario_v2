import 'package:flutter/material.dart';

/// Paleta del sistema de diseño v2.
///
/// Los valores provienen de las variables de Figma (colección "Color",
/// modo Light). Los nombres históricos (`primary`, `surfaceVariant`,
/// `success`, ...) se conservan como alias para no romper pantallas aún no
/// rediseñadas; las pantallas nuevas deben usar los nombres semánticos
/// (`bgBrand`, `textBrand`, `borderDefault`, ...).
class AppColors {
  AppColors._();

  // --- Primitivos: teal (marca) ---
  static const Color teal50 = Color(0xFFF0FDFA);
  static const Color teal100 = Color(0xFFCCFBF1);
  static const Color teal200 = Color(0xFF99F6E4);
  static const Color teal500 = Color(0xFF14B8A6);
  static const Color teal600 = Color(0xFF0D9488);
  static const Color teal700 = Color(0xFF0F766E);
  static const Color teal800 = Color(0xFF115E59);
  static const Color teal900 = Color(0xFF134E4A);

  // --- Primitivos: gris ---
  static const Color gray0 = Color(0xFFFFFFFF);
  static const Color gray50 = Color(0xFFF9FAFB);
  static const Color gray100 = Color(0xFFF3F4F6);
  static const Color gray200 = Color(0xFFE5E7EB);
  static const Color gray300 = Color(0xFFD1D5DB);
  static const Color gray400 = Color(0xFF9CA3AF);
  static const Color gray500 = Color(0xFF6B7280);
  static const Color gray600 = Color(0xFF4B5563);
  static const Color gray700 = Color(0xFF374151);
  static const Color gray800 = Color(0xFF1F2937);
  static const Color gray900 = Color(0xFF111827);

  // --- Primitivos de estado (tono 100, para bordes/rellenos suaves) ---
  static const Color green100 = Color(0xFFD1FAE5);
  static const Color amber100 = Color(0xFFFEF3C7);
  static const Color red100 = Color(0xFFFEE2E2);
  static const Color blue100 = Color(0xFFDBEAFE);

  // --- Semánticos: fondos ---
  static const Color bgCanvas = gray50;
  static const Color bgSurface = gray0;
  static const Color bgSurfaceMuted = gray100;
  static const Color bgBrand = teal700;
  static const Color bgBrandPressed = teal800;
  static const Color bgBrandSubtle = teal50;
  static const Color bgSuccessSubtle = Color(0xFFECFDF5);
  static const Color bgWarningSubtle = Color(0xFFFFFBEB);
  static const Color bgDangerSubtle = Color(0xFFFEF2F2);
  static const Color bgInfoSubtle = Color(0xFFEFF6FF);
  static const Color bgDanger = Color(0xFFDC2626);
  static const Color bgInverse = gray900;

  // --- Semánticos: texto ---
  static const Color textPrimary = gray900;
  static const Color textSecondary = gray600;
  static const Color textMuted = gray500;
  static const Color textOnBrand = gray0;
  static const Color textBrand = teal700;
  static const Color textSuccess = Color(0xFF047857);
  static const Color textWarning = Color(0xFFB45309);
  static const Color textDanger = Color(0xFFB91C1C);
  static const Color textInfo = Color(0xFF1D4ED8);

  // --- Semánticos: bordes ---
  static const Color borderDefault = gray200;
  static const Color borderStrong = gray300;
  static const Color borderFocus = teal600;
  static const Color borderDanger = Color(0xFFEF4444);

  // --- Semánticos: iconos ---
  static const Color iconDefault = gray600;
  static const Color iconMuted = gray400;
  static const Color iconBrand = teal700;
  static const Color iconOnBrand = gray0;
  static const Color iconSuccess = Color(0xFF059669);
  static const Color iconWarning = Color(0xFFD97706);
  static const Color iconDanger = Color(0xFFDC2626);
  static const Color iconInfo = Color(0xFF2563EB);

  // ---------------------------------------------------------------------------
  // Alias históricos (compatibilidad con pantallas aún no rediseñadas).
  // ---------------------------------------------------------------------------
  static const Color primary = bgBrand;
  static const Color primaryDark = bgBrandPressed;
  static const Color primaryLight = teal100;
  static const Color accent = teal600;
  static const Color accentDark = teal800;

  static const Color background = bgCanvas;
  static const Color surface = bgSurface;
  static const Color surfaceVariant = bgSurfaceMuted;
  static const Color border = borderDefault;
  static const Color borderLight = gray100;

  static const Color textInverse = textOnBrand;

  static const Color success = Color(0xFF10B981);
  static const Color successDark = textSuccess;
  static const Color successLight = bgSuccessSubtle;

  static const Color warning = Color(0xFFF59E0B);
  static const Color warningDark = textWarning;
  static const Color warningLight = bgWarningSubtle;

  static const Color error = Color(0xFFEF4444);
  static const Color errorDark = textDanger;
  static const Color errorLight = bgDangerSubtle;

  static const Color info = Color(0xFF3B82F6);
  static const Color infoDark = textInfo;
  static const Color infoLight = bgInfoSubtle;
}
