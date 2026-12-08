import 'package:flutter/material.dart';

/// Sombras del sistema de diseño v2 (estilos de efecto "Shadow/*" de Figma).
/// Todas usan gray/900 (#111827) con distinta opacidad.
class AppShadows {
  AppShadows._();

  static const Color _ink = Color(0xFF111827);

  /// Shadow/Subtle — tarjetas y elementos en reposo.
  static final List<BoxShadow> subtle = [
    BoxShadow(
      color: _ink.withValues(alpha: 0x0A / 255),
      blurRadius: 10,
      offset: const Offset(0, 4),
    ),
  ];

  /// Shadow/Medium — tarjetas destacadas o menús pequeños.
  static final List<BoxShadow> medium = [
    BoxShadow(
      color: _ink.withValues(alpha: 0x14 / 255),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ];

  /// Shadow/Elevated — modales, hojas inferiores y menús flotantes.
  static final List<BoxShadow> elevated = [
    BoxShadow(
      color: _ink.withValues(alpha: 0x1F / 255),
      blurRadius: 24,
      offset: const Offset(0, 8),
    ),
  ];

  /// Shadow/Bottom bar — barra de navegación inferior.
  static final List<BoxShadow> bottomBar = [
    BoxShadow(
      color: _ink.withValues(alpha: 0x0F / 255),
      blurRadius: 12,
      offset: const Offset(0, -4),
    ),
  ];

  /// Sombra de acento para elementos de color.
  static List<BoxShadow> primaryAccent(Color color) => [
    BoxShadow(
      color: color.withValues(alpha: 0.3),
      blurRadius: 10,
      offset: const Offset(0, 6),
    ),
  ];
}
