import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_spacing.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/action_register_login.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/all_reserved_login.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/form_login.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/headline_custom.dart';

/// Pantalla de inicio de sesión (Figma: A01 · Login).
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 48, 24, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 64,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const HeadlineCustom(
                          title: 'Bienvenido',
                          subtitle:
                              'Inicia sesión para gestionar tu inventario y tus ventas.',
                          icon: Icons.inventory_2_outlined,
                        ),
                        const FormLogin(),
                        const Spacer(),
                        AppSpacing.gap32,
                        const ActionRegisterLogin(),
                        AppSpacing.gap12,
                        AllReservedLogin(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
