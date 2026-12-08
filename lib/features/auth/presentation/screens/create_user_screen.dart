import 'package:flutter/material.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/all_reserved_login.dart';
import 'package:inventario_v2/features/auth/presentation/widgets/form_user_create.dart';

class CreateUserScreen extends StatelessWidget {
  const CreateUserScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      bottomNavigationBar: AllReservedLogin(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: const FormUserCreate(),
            ),
          ),
        ),
      ),
    );
  }
}
