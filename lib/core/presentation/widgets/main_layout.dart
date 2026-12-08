import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/core/presentation/widgets/sync_status_banner.dart';
import 'package:inventario_v2/core/presentation/widgets/update_dialog.dart';
import 'package:inventario_v2/core/providers/app_update_provider.dart';
import 'package:inventario_v2/core/services/app_update_service.dart';
import 'package:inventario_v2/features/dashboard/presentation/widgets/bottom_app_bar_dashboard.dart';
import 'package:inventario_v2/features/dashboard/presentation/widgets/top_app_bar_dashboard.dart';

class MainLayout extends ConsumerStatefulWidget {
  final Widget child;
  final String location;

  const MainLayout({super.key, required this.child, required this.location});

  @override
  ConsumerState<MainLayout> createState() => _MainLayoutState();
}

class _MainLayoutState extends ConsumerState<MainLayout> {
  bool _dialogShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(appUpdateProvider.notifier).checkForUpdate();
    });
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(autoSyncProvider);
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    ref.listen<AppUpdateState>(appUpdateProvider, (_, next) {
      if (!mounted || _dialogShown) return;
      if (next.status != UpdateStatus.updateAvailable) return;

      _dialogShown = true;
      final isRequired = next.updateType == UpdateType.requiredUpdate;

      showDialog<void>(
        context: context,
        barrierDismissible: !isRequired,
        builder: (_) => const UpdateDialog(),
      ).then((_) {
        if (mounted && next.updateType == UpdateType.optionalUpdate) {
          _dialogShown = false;
        }
      });
    });

    return Scaffold(
      appBar: TopAppBarDashboard(location: widget.location),
      body: SafeArea(
        child: Column(
          children: [
            // Progreso de sincronización discreto (no tapa contenido).
            SizedBox(
              height: 2,
              child: syncState.isLoading
                  ? const LinearProgressIndicator(minHeight: 2)
                  : null,
            ),
            const SyncStatusBanner(),
            Expanded(child: widget.child),
          ],
        ),
      ),
      bottomNavigationBar: isKeyboardOpen
          ? null
          : BottomAppBarDashboard(location: widget.location),
    );
  }
}
