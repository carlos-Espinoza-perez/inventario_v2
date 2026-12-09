import 'package:flutter/material.dart';
import 'package:inventario_v2/core/constants/app_constants.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abre la política de privacidad en el navegador.
Future<void> openPrivacyPolicy(BuildContext context) async {
  final ok = await launchUrl(
    Uri.parse(AppConstants.privacyPolicyUrl),
    mode: LaunchMode.externalApplication,
  );
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('No se pudo abrir la política de privacidad.'),
      ),
    );
  }
}

/// Pide confirmación y registra la solicitud de eliminación de la cuenta.
Future<void> requestAccountDeletion(
  BuildContext context,
  SupabaseClient supabase,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Solicitar eliminación de cuenta'),
      content: const Text(
        'Se enviará una solicitud para eliminar tu cuenta y tus datos '
        'personales. Se procesa en un plazo máximo de 30 días y recibirás '
        'confirmación. Mientras tanto puedes seguir usando la app.\n\n'
        'Los registros del negocio (ventas, inventario) pertenecen a la '
        'empresa y se conservan.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('adr_confirmar'),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Enviar solicitud'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  String message;
  try {
    await supabase.from('account_deletion_requests').insert({
      'user_id': supabase.auth.currentUser?.id,
    });
    message = 'Solicitud enviada. Te avisaremos cuando esté lista.';
  } catch (_) {
    message =
        'No se pudo enviar la solicitud. Revisa tu conexión e inténtalo de nuevo.';
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
