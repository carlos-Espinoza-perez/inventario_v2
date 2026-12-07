# Requerimientos (EARS) — Sistema de diseño v2

Origen: rediseño en Figma (archivo `n7tro9m9iZh1mD5WzyKYt7`, página "Design System" y prototipo "10 · Prototipo").

## Requerimientos
1. [Req-01] El sistema deberá usar como fuente única de color los tokens de Figma (colección "Color", modo Light), expuestos en `AppColors`.
2. [Req-02] El sistema deberá conservar los nombres históricos de `AppColors` como alias, para que las pantallas aún no rediseñadas sigan compilando.
3. [Req-03] El sistema deberá aplicar la escala tipográfica de Figma (Display/Amount, Heading H1–H3, Title L/M/S, Body L/M/S, Label L/M/S, Overline) con tamaño, interlineado y peso exactos.
4. [Req-04] El sistema deberá aplicar los radios de Figma (8/12/16/20/28/full) y las sombras Shadow/Subtle, Medium, Elevated y Bottom bar.
5. [Req-05] Cuando una pantalla use componentes Material (botones, campos, tarjetas, chips, barra de navegación, hojas, diálogos, snackbars, pestañas, switches), el sistema deberá mostrarlos con el estilo del rediseño sin cambios en la pantalla.
6. [Req-06] El sistema deberá garantizar un contraste WCAG AA de al menos 4.5:1 en todos los pares de texto/fondo definidos, y de al menos 3:1 en el borde de foco.
7. [Req-07] El sistema deberá ofrecer un área táctil mínima de 48 px; los botones y campos tienen 52 px de alto.
8. [Req-08] Mientras el usuario tenga la fuente del sistema al 200 %, los botones no deberán desbordarse.

## Fuera de alcance
- Rediseño de pantallas concretas: se hace en PRs por módulo.
- Migración de `package:flutter/material.dart` a `material_ui`: requiere una dependencia nueva y va en un PR aparte.
- Modo oscuro: no está definido en Figma.
