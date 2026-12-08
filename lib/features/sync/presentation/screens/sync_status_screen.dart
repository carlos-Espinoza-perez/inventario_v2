import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/features/sync/presentation/providers/sync_status_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

class SyncStatusScreen extends ConsumerStatefulWidget {
  const SyncStatusScreen({super.key});

  @override
  ConsumerState<SyncStatusScreen> createState() => _SyncStatusScreenState();
}

class _SyncStatusScreenState extends ConsumerState<SyncStatusScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Sincronización',
          showBackButton: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.receipt_long_outlined),
              onPressed: () => context.push('/log-viewer'),
              tooltip: 'Registro del sistema',
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () =>
                  ref.read(syncStatusReportProvider.notifier).refreshStats(),
              tooltip: 'Recargar contadores',
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(autoSyncProvider);
    final isSyncing = syncState.value?.isSyncing ?? false;
    final lastSync = syncState.value?.lastSync;
    final lastError = syncState.value?.lastError;

    final statsAsync = ref.watch(syncStatusReportProvider);
    final stats = statsAsync.value ?? const [];
    final pending = stats.fold<int>(0, (a, s) => a + s.pending);
    final errors = stats.fold<int>(0, (a, s) => a + s.errors);

    final (statusTitle, statusTone, statusIcon) = isSyncing
        ? ('Sincronizando…', DsTone.info, Icons.sync)
        : lastError != null
        ? ('Hubo un problema', DsTone.danger, Icons.cloud_off_outlined)
        : pending > 0
        ? ('Hay cambios por subir', DsTone.warning, Icons.cloud_upload_outlined)
        : ('Todo sincronizado', DsTone.success, Icons.cloud_done_outlined);

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(syncStatusReportProvider.notifier).refreshStats();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            DsCard(
              key: const ValueKey('ss_estado'),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      DsIconTile(statusIcon, tone: statusTone, size: 48),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              statusTitle,
                              style: AppTypography.titleMedium.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              lastSync != null
                                  ? 'Última vez ${EsDate.hora(lastSync)}'
                                  : 'Esperando el primer ciclo',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (lastError != null) ...[
                    const SizedBox(height: 12),
                    DsBanner(
                      title: 'Último error',
                      message: lastError,
                      tone: DsTone.danger,
                      icon: Icons.warning_amber,
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('ss_sincronizar'),
                    onPressed: isSyncing
                        ? null
                        : () async {
                            await ref
                                .read(autoSyncProvider.notifier)
                                .runFullSync();
                            await ref
                                .read(syncStatusReportProvider.notifier)
                                .refreshStats();
                          },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: const Icon(Icons.cloud_sync_outlined),
                    label: const Text('Sincronizar ahora'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DsKpiCard(
                    key: const ValueKey('ss_kpi_pendientes'),
                    label: 'Por subir',
                    value: '$pending',
                    icon: Icons.cloud_upload_outlined,
                    tone: pending > 0 ? DsTone.warning : DsTone.neutral,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DsKpiCard(
                    key: const ValueKey('ss_kpi_errores'),
                    label: 'Con error',
                    value: '$errors',
                    icon: Icons.error_outline,
                    tone: errors > 0 ? DsTone.danger : DsTone.neutral,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            const DsSectionHeader('Detalle por tabla'),
            const SizedBox(height: 8),
            ...statsAsync.when(
              loading: () => const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (err, _) => [
                DsBanner(
                  title: 'No se pudieron cargar los contadores',
                  message: '$err',
                  tone: DsTone.danger,
                  icon: Icons.error_outline,
                ),
              ],
              data: (stats) => stats
                  .map(
                    (s) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: DsCard(
                        key: ValueKey('ss_tabla_${s.tableName}'),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    s.displayName,
                                    style: AppTypography.titleSmall.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${s.total}',
                                  style: AppTypography.titleSmall.copyWith(
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              s.tableName,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (s.synced > 0)
                                  DsBadge(
                                    '${s.synced} en la nube',
                                    tone: DsTone.success,
                                  ),
                                if (s.pending > 0)
                                  DsBadge(
                                    '${s.pending} por subir',
                                    tone: DsTone.warning,
                                  ),
                                if (s.errors > 0)
                                  DsBadge(
                                    '${s.errors} con error',
                                    tone: DsTone.danger,
                                  ),
                                if (s.total == 0)
                                  const DsBadge('Vacía', tone: DsTone.neutral),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}
