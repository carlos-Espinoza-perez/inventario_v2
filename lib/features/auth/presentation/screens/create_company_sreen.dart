import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/all_reserved_login.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/form_company_create.dart';

class CreateCompanyScreen extends ConsumerWidget {
  const CreateCompanyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      bottomNavigationBar: AllReservedLogin(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: const FormCompanyCreate(),
            ),
          ),
        ),
      ),
    );
  }
}
