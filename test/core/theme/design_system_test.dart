import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/theme/app_borders.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

/// Relación de contraste WCAG 2.1 entre dos colores opacos.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

void main() {
  group('Tokens de color = variables de Figma (Color / Light)', () {
    // Valores exportados de Figma (archivo n7tro9m9iZh1mD5WzyKYt7).
    final figma = <String, Color>{
      '#F9FAFB': AppColors.bgCanvas,
      '#FFFFFF': AppColors.bgSurface,
      '#F3F4F6': AppColors.bgSurfaceMuted,
      '#0F766E': AppColors.bgBrand,
      '#115E59': AppColors.bgBrandPressed,
      '#F0FDFA': AppColors.bgBrandSubtle,
      '#ECFDF5': AppColors.bgSuccessSubtle,
      '#FFFBEB': AppColors.bgWarningSubtle,
      '#FEF2F2': AppColors.bgDangerSubtle,
      '#EFF6FF': AppColors.bgInfoSubtle,
      '#DC2626': AppColors.bgDanger,
      '#111827': AppColors.textPrimary,
      '#4B5563': AppColors.textSecondary,
      '#6B7280': AppColors.textMuted,
      '#047857': AppColors.textSuccess,
      '#B45309': AppColors.textWarning,
      '#B91C1C': AppColors.textDanger,
      '#1D4ED8': AppColors.textInfo,
      '#E5E7EB': AppColors.borderDefault,
      '#D1D5DB': AppColors.borderStrong,
      '#0D9488': AppColors.borderFocus,
      '#EF4444': AppColors.borderDanger,
    };
    figma.forEach((expected, token) {
      test('token $expected', () => expect(hex(token), expected));
    });

    test('los alias históricos apuntan a los tokens semánticos', () {
      expect(AppColors.primary, AppColors.bgBrand);
      expect(AppColors.background, AppColors.bgCanvas);
      expect(AppColors.surfaceVariant, AppColors.bgSurfaceMuted);
      expect(AppColors.border, AppColors.borderDefault);
      expect(AppColors.textInverse, AppColors.textOnBrand);
    });
  });

  group('Contraste WCAG AA (≥ 4.5:1 texto normal)', () {
    final pairs = <String, (Color, Color)>{
      'texto primario / lienzo': (AppColors.textPrimary, AppColors.bgCanvas),
      'texto secundario / superficie': (AppColors.textSecondary, AppColors.bgSurface),
      'texto secundario / lienzo': (AppColors.textSecondary, AppColors.bgCanvas),
      'texto tenue / superficie': (AppColors.textMuted, AppColors.bgSurface),
      // Regla: sobre bgSurfaceMuted se usa textSecondary (textMuted da 4.39:1).
      'texto secundario / superficie atenuada': (AppColors.textSecondary, AppColors.bgSurfaceMuted),
      'texto sobre marca': (AppColors.textOnBrand, AppColors.bgBrand),
      'texto sobre marca presionada': (AppColors.textOnBrand, AppColors.bgBrandPressed),
      'texto de marca / superficie': (AppColors.textBrand, AppColors.bgSurface),
      'texto de marca / marca sutil': (AppColors.textBrand, AppColors.bgBrandSubtle),
      'éxito / fondo éxito': (AppColors.textSuccess, AppColors.bgSuccessSubtle),
      'advertencia / fondo advertencia': (AppColors.textWarning, AppColors.bgWarningSubtle),
      'peligro / fondo peligro': (AppColors.textDanger, AppColors.bgDangerSubtle),
      'info / fondo info': (AppColors.textInfo, AppColors.bgInfoSubtle),
      'texto sobre peligro': (AppColors.textOnBrand, AppColors.bgDanger),
      'texto sobre inverso': (AppColors.textOnBrand, AppColors.bgInverse),
    };
    pairs.forEach((name, p) {
      test(name, () {
        final ratio = contrast(p.$1, p.$2);
        expect(ratio, greaterThanOrEqualTo(4.5), reason: '$name = ${ratio.toStringAsFixed(2)}:1');
      });
    });

    test('documentado: textMuted NO alcanza AA sobre bgSurfaceMuted', () {
      expect(contrast(AppColors.textMuted, AppColors.bgSurfaceMuted), lessThan(4.5));
    });

    test('borde de foco visible contra superficie (≥ 3:1, WCAG 1.4.11)', () {
      expect(contrast(AppColors.borderFocus, AppColors.bgSurface), greaterThanOrEqualTo(3));
    });
  });

  group('Escala tipográfica = estilos de texto de Figma', () {
    void expectStyle(TextStyle s, double size, double line, FontWeight w) {
      expect(s.fontSize, size);
      expect(s.height! * size, closeTo(line, 0.001));
      expect(s.fontWeight, w);
    }

    test('Display/Amount 32/40 Bold', () => expectStyle(AppTypography.displayAmount, 32, 40, FontWeight.w700));
    test('Heading/H1 28/36 Bold', () => expectStyle(AppTypography.h1, 28, 36, FontWeight.w700));
    test('Heading/H2 24/32 Bold', () => expectStyle(AppTypography.h2, 24, 32, FontWeight.w700));
    test('Heading/H3 20/28 Bold', () => expectStyle(AppTypography.h3, 20, 28, FontWeight.w700));
    test('Title/Large 18/24 SemiBold', () => expectStyle(AppTypography.titleLarge, 18, 24, FontWeight.w600));
    test('Title/Medium 16/22 SemiBold', () => expectStyle(AppTypography.titleMedium, 16, 22, FontWeight.w600));
    test('Title/Small 14/20 SemiBold', () => expectStyle(AppTypography.titleSmall, 14, 20, FontWeight.w600));
    test('Body/Large 16/24 Regular', () => expectStyle(AppTypography.bodyLarge, 16, 24, FontWeight.w400));
    test('Body/Medium 14/20 Regular', () => expectStyle(AppTypography.bodyMedium, 14, 20, FontWeight.w400));
    test('Body/Small 12/16 Regular', () => expectStyle(AppTypography.bodySmall, 12, 16, FontWeight.w400));
    test('Label/Large 15/20 SemiBold', () => expectStyle(AppTypography.button, 15, 20, FontWeight.w600));
    test('Label/Medium 14/20 Medium', () => expectStyle(AppTypography.labelMedium, 14, 20, FontWeight.w500));
    test('Label/Small 12/16 Medium', () => expectStyle(AppTypography.labelSmall, 12, 16, FontWeight.w500));
    test('Overline 11/16 Bold', () => expectStyle(AppTypography.overline, 11, 16, FontWeight.w700));
  });

  group('Radios = variables Radius de Figma', () {
    test('sm/md/lg/xl/2xl', () {
      expect([AppBorders.s8, AppBorders.s12, AppBorders.s16, AppBorders.s20, AppBorders.s28], [8, 12, 16, 20, 28]);
    });
  });

  group('Tema aplicado a componentes', () {
    Widget host(Widget child) => MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: Center(child: child)),
        );

    testWidgets('botón principal: marca, radio 12 y alto ≥ 52 (área táctil)', (tester) async {
      await tester.pumpWidget(host(ElevatedButton(onPressed: () {}, child: const Text('Guardar'))));
      final size = tester.getSize(find.byType(ElevatedButton));
      expect(size.height, greaterThanOrEqualTo(AppTheme.controlHeight));

      final material = tester.widget<Material>(
        find.descendant(of: find.byType(ElevatedButton), matching: find.byType(Material)),
      );
      expect(material.color, AppColors.bgBrand);
      expect((material.shape as RoundedRectangleBorder).borderRadius, AppBorders.r12);
    });

    testWidgets('botón secundario: borde fuerte y texto de marca', (tester) async {
      await tester.pumpWidget(host(OutlinedButton(onPressed: () {}, child: const Text('Cancelar'))));
      final material = tester.widget<Material>(
        find.descendant(of: find.byType(OutlinedButton), matching: find.byType(Material)),
      );
      final shape = material.shape as RoundedRectangleBorder;
      expect(shape.side.color, AppColors.borderStrong);
      expect(material.textStyle?.color, AppColors.textBrand);
      expect(tester.getSize(find.byType(OutlinedButton)).height, greaterThanOrEqualTo(AppTheme.controlHeight));
    });

    testWidgets('campo de texto: fondo blanco, borde fuerte y foco de 2 px', (tester) async {
      await tester.pumpWidget(host(const SizedBox(width: 300, child: TextField())));
      final theme = Theme.of(tester.element(find.byType(TextField))).inputDecorationTheme;
      expect(theme.fillColor, AppColors.bgSurface);
      expect((theme.enabledBorder as OutlineInputBorder).borderSide.color, AppColors.borderStrong);
      final focused = theme.focusedBorder as OutlineInputBorder;
      expect(focused.borderSide.color, AppColors.borderFocus);
      expect(focused.borderSide.width, 2);
      expect(tester.getSize(find.byType(TextField)).height, greaterThanOrEqualTo(48));
    });

    testWidgets('tarjeta: sin sombra, radio 16 y borde por defecto', (tester) async {
      await tester.pumpWidget(host(const Card(child: SizedBox(width: 100, height: 50))));
      final material = tester.widget<Material>(
        find.descendant(of: find.byType(Card), matching: find.byType(Material)),
      );
      expect(material.elevation, 0);
      final shape = material.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, AppBorders.r16);
      expect(shape.side.color, AppColors.borderDefault);
    });

    testWidgets('barra de navegación: indicador sutil y etiqueta seleccionada en marca', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: NavigationBar(
            selectedIndex: 0,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Inicio'),
              NavigationDestination(icon: Icon(Icons.inventory_2_outlined), label: 'Inventario'),
            ],
          ),
        ),
      ));
      final theme = Theme.of(tester.element(find.byType(NavigationBar))).navigationBarTheme;
      expect(theme.indicatorColor, AppColors.bgBrandSubtle);
      final selected = theme.labelTextStyle!.resolve({WidgetState.selected})!;
      expect(selected.color, AppColors.textBrand);
      final idle = theme.labelTextStyle!.resolve(<WidgetState>{})!;
      expect(idle.color, AppColors.textSecondary);
    });

    testWidgets('hoja inferior y diálogo: radio 28', (tester) async {
      await tester.pumpWidget(host(const SizedBox()));
      final t = Theme.of(tester.element(find.byType(SizedBox).first));
      expect((t.bottomSheetTheme.shape as RoundedRectangleBorder).borderRadius, AppBorders.top28);
      expect((t.dialogTheme.shape as RoundedRectangleBorder).borderRadius, AppBorders.r28);
    });

    testWidgets('texto escala sin desbordar con fuente al 200 %', (tester) async {
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: host(SizedBox(
          width: 360,
          child: ElevatedButton(onPressed: () {}, child: const Text('Iniciar sesión')),
        )),
      ));
      expect(tester.takeException(), isNull);
    });
  });
}
