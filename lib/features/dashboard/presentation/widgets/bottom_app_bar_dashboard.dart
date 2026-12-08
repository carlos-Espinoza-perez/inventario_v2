import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';

class _Tab {
  const _Tab(
    this.label,
    this.icon,
    this.selectedIcon,
    this.path, [
    this.permission,
    this.prefixes = const [],
  ]);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String path;
  final String? permission;
  final List<String> prefixes;
}

const _tabs = <_Tab>[
  _Tab('Inicio', Icons.home_outlined, Icons.home_rounded, '/dashboard', null, [
    '/profile',
    '/admin',
    '/staff-management',
    '/role-management',
    '/sync-status',
    '/log-viewer',
  ]),
  _Tab(
    'Inventario',
    Icons.inventory_2_outlined,
    Icons.inventory_2,
    '/warehouse',
    PermissionCode.warehouseRead,
    [
      '/warehouse',
      '/product',
      '/movement-detail',
      '/barcode-scanner',
      '/batch-entry',
      '/magic-camera',
      '/category',
    ],
  ),
  _Tab(
    'Ventas',
    Icons.point_of_sale_outlined,
    Icons.point_of_sale,
    '/sales',
    PermissionCode.saleRead,
    ['/sales', '/pos', '/cash-register'],
  ),
  _Tab(
    'Reportes',
    Icons.bar_chart_outlined,
    Icons.bar_chart_rounded,
    '/reports',
    PermissionCode.reportRead,
    ['/reports'],
  ),
  _Tab(
    'Asistente',
    Icons.auto_awesome_outlined,
    Icons.auto_awesome,
    '/secretary',
    null,
    ['/secretary', '/assistant'],
  ),
];

/// Barra de navegación inferior de 5 pestañas (Figma: Bottom Nav).
/// Oculta las pestañas para las que el rol no tiene permiso.
class BottomAppBarDashboard extends ConsumerWidget {
  const BottomAppBarDashboard({super.key, required this.location});

  final String location;

  static int indexFor(String location, List<String> paths) {
    for (var i = 0; i < _tabs.length; i++) {
      final t = _tabs[i];
      if (!paths.contains(t.path)) continue;
      if (location == t.path ||
          location.startsWith('${t.path}/') ||
          location.startsWith('${t.path}?') ||
          t.prefixes.any(location.startsWith)) {
        return paths.indexOf(t.path);
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authorizationStateProvider).value;
    final visible = _tabs
        .where(
          (t) => t.permission == null || (auth?.can(t.permission!) ?? false),
        )
        .toList();
    final paths = visible.map((t) => t.path).toList();
    final selected = indexFor(location, paths);

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.borderDefault)),
      ),
      child: NavigationBar(
        selectedIndex: selected,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (i) {
          final target = visible[i].path;
          if (location != target) context.go(target);
        },
        destinations: [
          for (final t in visible)
            NavigationDestination(
              icon: Icon(t.icon),
              selectedIcon: Icon(t.selectedIcon),
              label: t.label,
            ),
        ],
      ),
    );
  }
}
