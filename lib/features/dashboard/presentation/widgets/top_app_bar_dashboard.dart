import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';

/// Barra superior (Figma: App Bar).
///
/// En Inicio muestra el saludo, la bodega y la fecha; en el resto, botón
/// atrás, título y subtítulo configurados con [appBarProvider].
class TopAppBarDashboard extends ConsumerWidget implements PreferredSizeWidget {
  final String location;

  const TopAppBarDashboard({super.key, required this.location});

  final double toolbarHeight = 64;

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appBarState = ref.watch(appBarProvider);
    final bool isDashboardRoot = location == '/dashboard';
    // Las raíces de las pestañas no llevan flecha atrás (Figma: App Bar raíz).
    const tabRoots = {
      '/dashboard',
      '/warehouse',
      '/sales',
      '/reports',
      '/secretary',
    };
    final bool isTabRoot = tabRoots.contains(location);
    final bool showBackButton = !isTabRoot;

    String title = appBarState.title;
    String? subtitle = appBarState.subtitle;
    if (isDashboardRoot) {
      ref.watch(authControllerProvider);
      final user = ref.read(authControllerProvider.notifier).usuarioActual;
      final firstName = user?.nombreCompleto.trim().split(RegExp(r'\s+')).first;
      title = (firstName == null || firstName.isEmpty)
          ? 'Hola'
          : 'Hola, $firstName';
      final bodega = ref.watch(currentBodegaProvider).valueOrNull?.nombre;
      final fecha = EsDate.diaLargo(DateTime.now());
      subtitle = bodega == null ? fecha : '$bodega · $fecha';
    }

    return AppBar(
      toolbarHeight: toolbarHeight,
      titleSpacing: showBackButton ? 0 : 20,
      automaticallyImplyLeading: false,
      leading: showBackButton
          ? IconButton(
              tooltip: 'Atrás',
              icon: const Icon(Icons.arrow_back),
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/dashboard');
                }
              },
            )
          : null,
      title: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: isDashboardRoot
                ? AppTypography.h3
                : AppTypography.titleLarge,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (subtitle != null)
            Text(
              subtitle,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
      actions: [
        if (!isDashboardRoot && appBarState.actions != null)
          ...appBarState.actions!,
        if (isDashboardRoot) const _SyncAction(),
        Padding(
          padding: const EdgeInsets.only(right: 12, left: 4),
          child: IconButton.outlined(
            tooltip: 'Mi perfil',
            style: IconButton.styleFrom(
              side: const BorderSide(color: AppColors.borderStrong),
            ),
            icon: const Icon(
              Icons.person_outline,
              color: AppColors.iconDefault,
            ),
            onPressed: () => context.push('/profile'),
          ),
        ),
      ],
    );
  }
}

class _SyncAction extends ConsumerWidget {
  const _SyncAction();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncing = ref.watch(
      autoSyncProvider.select((s) => s.value?.isSyncing ?? false),
    );
    return IconButton(
      tooltip: syncing ? 'Sincronizando…' : 'Estado de sincronización',
      onPressed: () => context.push('/sync-status'),
      icon: syncing
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync, color: AppColors.iconDefault),
    );
  }
}
