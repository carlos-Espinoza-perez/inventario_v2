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
              key: const ValueKey('ss_historial'),
              icon: const Icon(Icons.history),
              onPressed: () => context.push('/log-viewer'),
              tooltip: 'Registro del sistema',
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  Future<void> _syncNow() async {
    await ref.read(autoSyncProvider.notifier).runFullSync();
    await ref.read(syncStatusReportProvider.notifier).refreshStats();
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(autoSyncProvider);
    final isSyncing = syncState.value?.isSyncing ?? false;
    final lastSync = syncState.value?.lastSync;
    final lastError = syncState.value?.lastError;

    final statsAsync = ref.watch(syncStatusReportProvider);
    final stats = statsAsync.value ?? const <TableSyncStats>[];
    final pending = stats.fold<int>(0, (a, s) => a + s.pending);
    final errors = stats.fold<int>(0, (a, s) => a + s.errors);

    final (statusTitle, statusTone, statusIcon) = isSyncing
        ? ('Sincronizando…', DsTone.info, Icons.sync)
        : lastError != null || errors > 0
        ? ('Hubo un problema', DsTone.danger, Icons.error_outline)
        : pending > 0
        ? ('Hay cambios por subir', DsTone.warning, Icons.cloud_upload_outlined)
        : ('Todo sincronizado', DsTone.success, Icons.check_circle_outline);

    final when = lastSync != null
        ? 'Última vez ${EsDate.diaHora(lastSync)}'
        : 'Aún no se ha sincronizado';
    final pendingText = pending == 1
        ? '1 cambio pendiente'
        : '$pending cambios pendientes';

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(syncStatusReportProvider.notifier).refreshStats(),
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
                            const SizedBox(height: 2),
                            Text(
                              '$when · $pendingText',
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
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('ss_sincronizar'),
                          onPressed: isSyncing ? null : _syncNow,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          icon: isSyncing
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.sync),
                          label: const Text(
                            'Sincronizar ahora',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        key: const ValueKey('ss_ver_registro'),
                        onPressed: () => context.push('/log-viewer'),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        icon: const Icon(Icons.receipt_long_outlined),
                        label: const Text('Ver registro'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const DsSectionHeader('Datos en este dispositivo'),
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
              data: (stats) => [
                DsCard(
                  key: const ValueKey('ss_tablas'),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children: [
                      for (var i = 0; i < stats.length; i++) ...[
                        if (i > 0)
                          Divider(height: 1, color: AppColors.borderDefault),
                        _TableRow(stats: stats[i]),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Si un número no coincide, la fila se marca en amarillo; '
                  'toca «Sincronizar ahora» para subir los cambios.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TableRow extends StatelessWidget {
  const _TableRow({required this.stats});

  final TableSyncStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final (badge, tone) = s.errors > 0
        ? ('${s.errors} con error', DsTone.danger)
        : s.pending > 0
        ? ('${s.pending} por subir', DsTone.warning)
        : ('Al día', DsTone.success);

    return Semantics(
      container: true,
      child: Padding(
        key: ValueKey('ss_tabla_${s.tableName}'),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.displayName,
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${s.total} en el teléfono · ${s.synced} en la nube',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            DsBadge(badge, tone: tone),
          ],
        ),
      ),
    );
  }
}
