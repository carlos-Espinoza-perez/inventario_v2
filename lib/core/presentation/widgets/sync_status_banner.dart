import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';

/// Aviso de sincronización bajo la barra superior (Figma: Banner).
/// Solo aparece si hay cambios pendientes sin conexión o un error.
class SyncStatusBanner extends ConsumerWidget {
  const SyncStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncAsync = ref.watch(autoSyncProvider);

    return syncAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (e, st) => const SizedBox.shrink(),
      data: (syncState) {
        if (syncState.isOnline &&
            !syncState.hasPendingData &&
            !syncState.hasError) {
          return const SizedBox.shrink();
        }
        final n = syncState.pendingCount;
        final plural = n == 1 ? '' : 's';

        final DsBanner banner;
        if (!syncState.isOnline && syncState.hasPendingData) {
          banner = DsBanner(
            tone: DsTone.warning,
            icon: Icons.cloud_off,
            title: 'Sin conexión',
            message: '$n cambio$plural se subirá$plural al volver la conexión.',
          );
        } else if (syncState.hasError) {
          banner = DsBanner(
            tone: DsTone.danger,
            icon: Icons.sync_problem,
            title: 'No se pudo sincronizar',
            message: 'Tus datos están guardados en el teléfono.',
            actionLabel: 'Reintentar',
            onAction: () => ref.read(autoSyncProvider.notifier).runFullSync(),
          );
        } else if (syncState.hasPendingData) {
          banner = DsBanner(
            tone: DsTone.info,
            icon: Icons.sync,
            title: '$n registro$plural pendiente$plural de sincronizar',
          );
        } else {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: banner,
        );
      },
    );
  }
}
