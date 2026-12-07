import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_theme.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/screens/login_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Controlador falso: registra los intentos de login sin tocar Supabase.
class FakeAuthController extends AuthController {
  final List<(String, String)> calls = [];
  Completer<void>? pending;

  @override
  FutureOr<void> build() {}

  @override
  FutureOr<void> login(String email, String password) async {
    calls.add((email, password));
    state = const AsyncLoading();
    pending = Completer<void>();
    await pending!.future;
    state = const AsyncData(null);
  }
}

void main() {
  late FakeAuthController fake;

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Inventario',
      packageName: 'com.inventario.pos',
      version: '1.0.4',
      buildNumber: '6',
      buildSignature: '',
    );
    fake = FakeAuthController();
  });

  Future<void> pumpLogin(WidgetTester tester, {Size size = const Size(390, 844), double textScale = 1}) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [authControllerProvider.overrideWith(() => fake)],
      child: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale)),
        child: MaterialApp(theme: AppTheme.lightTheme, home: const LoginScreen()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('muestra el contenido del diseño A01', (tester) async {
    await pumpLogin(tester);
    expect(find.text('Bienvenido'), findsOneWidget);
    expect(find.text('Inicia sesión para gestionar tu inventario y tus ventas.'), findsOneWidget);
    expect(find.text('Correo electrónico'), findsOneWidget);
    expect(find.text('Contraseña'), findsOneWidget);
    expect(find.text('¿Olvidaste tu contraseña?'), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(find.text('Primer inicio requiere internet'), findsOneWidget);
    expect(find.text('¿Tu negocio es nuevo?'), findsOneWidget);
    expect(find.text('Crear empresa'), findsOneWidget);
    expect(find.text('Inventario v1.0.4'), findsOneWidget);
  });

  testWidgets('campos vacíos: muestra errores y no intenta iniciar sesión', (tester) async {
    await pumpLogin(tester);
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa tu correo'), findsOneWidget);
    expect(find.text('Ingresa tu contraseña'), findsOneWidget);
    expect(fake.calls, isEmpty);
  });

  testWidgets('envía el correo sin espacios y la contraseña al controlador', (tester) async {
    await pumpLogin(tester);
    await tester.enterText(find.byKey(const Key('login_email')), '  demo@prueba.test ');
    await tester.enterText(find.byKey(const Key('login_password')), 'clave-de-prueba');
    await tester.tap(find.byKey(const Key('login_submit')));
    await tester.pump();
    expect(fake.calls, [('demo@prueba.test', 'clave-de-prueba')]);

    // Mientras carga: botón deshabilitado, indicador visible y campos bloqueados.
    final button = tester.widget<FilledButton>(find.byKey(const Key('login_submit')));
    expect(button.onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final email = tester.widget<TextField>(
      find.descendant(of: find.byKey(const Key('login_email')), matching: find.byType(TextField)),
    );
    expect(email.enabled, isFalse);

    fake.pending!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('el ojo alterna la visibilidad de la contraseña', (tester) async {
    await pumpLogin(tester);
    TextField pass() => tester.widget<TextField>(
          find.descendant(of: find.byKey(const Key('login_password')), matching: find.byType(TextField)),
        );
    expect(pass().obscureText, isTrue);
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(pass().obscureText, isFalse);
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
  });

  testWidgets('recuperar sin correo pide ingresarlo primero', (tester) async {
    await pumpLogin(tester);
    await tester.tap(find.text('¿Olvidaste tu contraseña?'));
    await tester.pump();
    expect(find.text('Ingresa tu correo primero para recuperar tu contraseña.'), findsOneWidget);
  });

  testWidgets('el botón usa el color de marca y mide al menos 52 px', (tester) async {
    await pumpLogin(tester);
    final finder = find.byKey(const Key('login_submit'));
    expect(tester.getSize(finder).height, greaterThanOrEqualTo(52));
    final material = tester.widget<Material>(find.descendant(of: finder, matching: find.byType(Material)));
    expect(material.color, AppColors.bgBrand);
  });

  testWidgets('cumple guías de accesibilidad (área táctil, etiquetas, contraste)', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpLogin(tester);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  for (final (name, size) in [('pantalla pequeña 320x568', const Size(320, 568)), ('tablet 800x1280', const Size(800, 1280))]) {
    testWidgets('sin desbordes en $name', (tester) async {
      await pumpLogin(tester, size: size);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('sin desbordes con texto al 200 %', (tester) async {
    await pumpLogin(tester, textScale: 2);
    expect(tester.takeException(), isNull);
  });
}
