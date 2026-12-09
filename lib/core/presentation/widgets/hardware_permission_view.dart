import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

/// Pantalla para cuando falta un permiso (cámara, micrófono). Explica para
/// qué se usa y lleva a los Ajustes de la app para activarlo.
class HardwarePermissionView extends StatelessWidget {
  const HardwarePermissionView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.no_photography_outlined,
  });

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const ValueKey('perm_abrir_ajustes'),
              onPressed: openAppSettings,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Abrir ajustes'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Vista para el error de `MobileScanner` según el motivo.
Widget cameraErrorView(BuildContext context, MobileScannerException error) {
  final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
  return HardwarePermissionView(
    title: denied ? 'Falta el permiso de cámara' : 'No se pudo usar la cámara',
    message: denied
        ? 'La cámara se usa solo para escanear códigos de barras y tomar fotos '
              'de productos. Actívala en los ajustes de la app.'
        : 'Cierra otras apps que usen la cámara e inténtalo de nuevo.',
  );
}
