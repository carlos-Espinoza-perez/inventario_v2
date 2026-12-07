import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/widgets/custom_card.dart';
import 'package:inventario_v2/core/presentation/widgets/custom_status_badge.dart';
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
    ref.read(appBarProvider.notifier).setOptions(
      title: 'Estado de Sincronización',
      showBackButton: true,
      actions: [
        IconButton(
          icon: const Icon(Icons.receipt_long, color: AppColors.textPrimary),
          onPressed: () => context.push('/log-viewer'),
          tooltip: 'Ver Logs del Sistema',
        ),
        IconButton(
          icon: const Icon(Icons.refresh, color: AppColors.textPrimary),
          onPressed: () =>
              ref.read(syncStatusReportProvider.notifier).refreshStats(),
          tooltip: 'Recargar Contadores',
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

    return Scaffold(
      backgroundColor: AppColors.gray100,
      body: RefreshIndicator(
        onRefresh: () async {
          await ref.read(syncStatusReportProvider.notifier).refreshStats();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Panel Superior de Acciones Rápidas
              CustomCard(
                backgroundColor: isSyncing ? AppColors.bgInfoSubtle : Colors.white,
                child: Column(
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: isSyncing ? AppColors.iconInfo : AppColors.iconSuccess,
                          child: Icon(
                            isSyncing ? Icons.sync : Icons.cloud_done,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isSyncing ? "Sincronizando en segundo plano..." : "Motor de Sincronización Activo",
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                lastSync != null
                                    ? "Última sincronización: ${lastSync.hour.toString().padLeft(2, '0')}:${lastSync.minute.toString().padLeft(2, '0')}:${lastSync.second.toString().padLeft(2, '0')}"
                                    : "Esperando primer ciclo...",
                                style: TextStyle(color: AppColors.gray600, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (lastError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.bgDangerSubtle,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber, color: AppColors.iconDanger, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                lastError,
                                style: TextStyle(color: AppColors.textDanger, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: isSyncing
                                ? null
                                : () async {
                                    await ref.read(autoSyncProvider.notifier).runFullSync();
                                    await ref.read(syncStatusReportProvider.notifier).refreshStats();
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.bgBrand,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.cloud_sync),
                            label: const Text("FORZAR SINCRONIZACIÓN", style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/log-viewer'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.terminal),
                          label: const Text("Ver Logs"),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),
              const Text(
                "DESGLOSE POR TABLAS",
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),

              statsAsync.when(
                loading: () => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
                error: (err, _) => Center(child: Text("Error al cargar contadores: $err", style: const TextStyle(color: AppColors.iconDanger))),
                data: (stats) {
                  return ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: stats.length,
                    itemBuilder: (context, index) {
                      final s = stats[index];
                      return CustomCard(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.displayName,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.textPrimary),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "Tabla SQLite: ${s.tableName}",
                                    style: TextStyle(color: AppColors.gray500, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  "${s.total} registros",
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    if (s.synced > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: CustomStatusBadge(
                                          status: "${s.synced} web",
                                          fontColor: AppColors.textSuccess,
                                          backgroundColor: AppColors.bgSuccessSubtle,
                                        ),
                                      ),
                                    if (s.pending > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: CustomStatusBadge(
                                          status: "${s.pending} pend",
                                          fontColor: AppColors.textWarning,
                                          backgroundColor: AppColors.bgWarningSubtle,
                                        ),
                                      ),
                                    if (s.errors > 0)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: CustomStatusBadge(
                                          status: "${s.errors} err",
                                          fontColor: AppColors.textDanger,
                                          backgroundColor: AppColors.bgDangerSubtle,
                                        ),
                                      ),
                                    if (s.total == 0)
                                      const CustomStatusBadge(
                                        status: "Vacía",
                                        fontColor: AppColors.gray500,
                                        backgroundColor: Colors.black12,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
