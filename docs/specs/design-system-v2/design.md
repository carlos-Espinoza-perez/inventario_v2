# Diseño — Sistema de diseño v2

## Enfoque
Se cambia el **tema global** (`AppTheme.lightTheme`) en lugar de cada pantalla. Así toda la app adopta el rediseño en un solo PR pequeño y fácil de revertir. Las pantallas se migran después, módulo por módulo, a los tokens semánticos.

## Archivos
| Archivo | Cambio |
|---|---|
| `lib/core/theme/app_colors.dart` | Primitivos teal/gray, tokens semánticos (bg/text/border/icon) y alias históricos |
| `lib/core/theme/app_typography.dart` | Escala de Figma con `height` = lineHeight/fontSize; `h4` queda como alias de Title/Large |
| `lib/core/theme/app_borders.dart` | Radio 28, `pill` = 999, bordes strong/focus; tarjeta con borde; botón con radio 12 |
| `lib/core/theme/app_shadows.dart` | Sombras con gray/900 y las opacidades de Figma |
| `lib/core/theme/app_theme.dart` | ColorScheme completo y temas de componentes |
| `lib/core/presentation/widgets/custom_button.dart` | Valores por defecto: alto 52 y radio 12 |

## Decisiones
- **Marca:** antes `Colors.teal` (#009688) y ahora teal/700 (#0F766E). El blanco sobre #009688 daba solo 3.7:1 y no cumplía AA; ahora da 5.5:1.
- **Campos:** pasan de fondo gris sin borde a fondo blanco con borde gris/300 y foco teal/600 de 2 px, como en Figma.
- **Regla de contraste detectada por las pruebas:** `textMuted` sobre `bgSurfaceMuted` da 4.39:1. Sobre superficies grises se usa `textSecondary`.
- **Sin dependencias nuevas.** La fuente es Roboto, la del sistema en Android.

## Riesgos
- Las pantallas que fijan colores a mano (`Colors.teal`, `Colors.grey[...]`; 62 archivos) mezclarán el teal antiguo con el nuevo hasta que se migre su módulo.
- Las pantallas que dependían de que los botones fueran tipo píldora ahora los tendrán con radio 12.
