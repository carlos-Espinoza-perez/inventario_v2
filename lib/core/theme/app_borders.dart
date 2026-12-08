import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Radios y bordes del sistema de diseño v2 (variables "Radius" de Figma:
/// sm 8 · md 12 · lg 16 · xl 20 · 2xl 28 · full).
class AppBorders {
  AppBorders._();

  // --- Radios Base (Double) ---
  static const double s8 = 8.0; // radius/sm
  static const double s12 = 12.0; // radius/md
  static const double s16 = 16.0; // radius/lg
  static const double s20 = 20.0; // radius/xl
  static const double s28 = 28.0; // radius/2xl
  static const double s32 = 32.0;
  static const double s55 = 55.0;
  static const double full = 999.0; // radius/full

  // --- BorderRadius Completo ---
  static const BorderRadius r8 = BorderRadius.all(Radius.circular(s8));
  static const BorderRadius r12 = BorderRadius.all(Radius.circular(s12));
  static const BorderRadius r16 = BorderRadius.all(Radius.circular(s16));
  static const BorderRadius r20 = BorderRadius.all(Radius.circular(s20));
  static const BorderRadius r28 = BorderRadius.all(Radius.circular(s28));
  static const BorderRadius r32 = BorderRadius.all(Radius.circular(s32));
  static const BorderRadius pill = BorderRadius.all(Radius.circular(full));

  // --- BorderRadius Parciales ---
  static const BorderRadius top20 = BorderRadius.vertical(
    top: Radius.circular(s20),
  );
  static const BorderRadius top28 = BorderRadius.vertical(
    top: Radius.circular(s28),
  );
  static const BorderRadius bottom20 = BorderRadius.vertical(
    bottom: Radius.circular(s20),
  );

  // --- BorderSide (Líneas) ---
  static const BorderSide defaultSide = BorderSide(
    color: AppColors.borderDefault,
    width: 1.0,
  );
  static const BorderSide strongSide = BorderSide(
    color: AppColors.borderStrong,
    width: 1.0,
  );
  static const BorderSide focusSide = BorderSide(
    color: AppColors.borderFocus,
    width: 2.0,
  );
  static const BorderSide lightSide = BorderSide(
    color: AppColors.borderLight,
    width: 1.0,
  );
  static const BorderSide none = BorderSide.none;

  // --- Shapes ---
  /// Tarjetas: radio 16 con borde sutil (Figma: Card / List Item).
  static const RoundedRectangleBorder cardShape = RoundedRectangleBorder(
    borderRadius: r16,
    side: defaultSide,
  );

  /// Hojas inferiores: radio 28 arriba (Figma: Sheet).
  static const RoundedRectangleBorder modalShape = RoundedRectangleBorder(
    borderRadius: top28,
  );

  /// Diálogos: radio 28 (Figma: Dialog).
  static const RoundedRectangleBorder dialogShape = RoundedRectangleBorder(
    borderRadius: r28,
  );

  /// Botones: radio 12 (Figma: Button).
  static const RoundedRectangleBorder buttonShape = RoundedRectangleBorder(
    borderRadius: r12,
  );
}
