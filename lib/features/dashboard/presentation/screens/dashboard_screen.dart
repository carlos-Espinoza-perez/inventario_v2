import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/auto_sync_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/widgets/content_view_dashboard.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(appBarProvider.notifier).reset();
      ref.invalidate(dashboardProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(dashboardProvider);
    final syncErrorCount = ref.watch(syncErrorCountProvider).valueOrNull ?? 0;
    final isSyncing = ref.watch(
      autoSyncProvider.select((s) => s.value?.isSyncing ?? false),
    );
    final isOnline = ref.watch(
      autoSyncProvider.select((s) => s.value?.isOnline ?? true),
    );

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(dashboardProvider);
        await ref.read(dashboardProvider.future);
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (!isOnline)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: DsBanner(
                tone: DsTone.neutral,
                icon: Icons.cloud_off,
                title: 'Trabajando sin conexión',
                message:
                    'Los datos se guardan en el teléfono y se suben después.',
              ),
            ),
          if (syncErrorCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: DsBanner(
                tone: DsTone.warning,
                icon: Icons.sync_problem,
                title:
                    '$syncErrorCount registro${syncErrorCount == 1 ? '' : 's'} sin sincronizar',
                message: 'Revisa la conexión y vuelve a intentar.',
                actionLabel: isSyncing ? null : 'Reintentar',
                onAction: () =>
                    ref.read(autoSyncProvider.notifier).runFullSync(),
                trailing: isSyncing
                    ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
            ),
          asyncData.when(
            loading: () => const _DashboardSkeletonView(),
            error: (err, stack) => DsEmptyState(
              icon: Icons.error_outline,
              title: 'No se pudo cargar Inicio',
              description: '$err',
              actionLabel: 'Reintentar',
              onAction: () => ref.invalidate(dashboardProvider),
            ),
            data: (state) => ContentViewDashboard(state: state),
          ),
        ],
      ),
    );
  }
}

class _DashboardSkeletonView extends StatelessWidget {
  const _DashboardSkeletonView();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.bgSurface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const _SkeletonBox(width: 60, height: 60, isCircle: true),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      _SkeletonBox(width: 150, height: 20),
                      SizedBox(height: 10),
                      _SkeletonBox(width: 100, height: 14),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          const _SkeletonBox(width: 120, height: 24),
          const SizedBox(height: 15),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 15,
              mainAxisSpacing: 15,
              childAspectRatio: 1.1,
            ),
            itemCount: 4,
            itemBuilder: (context, index) {
              return Container(
                decoration: BoxDecoration(
                  color: AppColors.bgSurface,
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    _SkeletonBox(width: 50, height: 50, isCircle: true),
                    SizedBox(height: 15),
                    _SkeletonBox(width: 80, height: 16),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SkeletonBox extends StatefulWidget {
  final double width;
  final double height;
  final bool isCircle;

  const _SkeletonBox({
    required this.width,
    required this.height,
    this.isCircle = false,
  });

  @override
  State<_SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<_SkeletonBox>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Color?> _colorAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _colorAnimation = ColorTween(
      begin: AppColors.gray100,
      end: AppColors.gray200,
    ).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _colorAnimation,
      builder: (context, child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: _colorAnimation.value,
            borderRadius: widget.isCircle ? null : BorderRadius.circular(8),
            shape: widget.isCircle ? BoxShape.circle : BoxShape.rectangle,
          ),
        );
      },
    );
  }
}
