import 'package:flutter/material.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Pie de las pantallas de acceso con la versión instalada
/// (Figma: "Inventario v1.0.4").
class AllReservedLogin extends StatelessWidget {
  AllReservedLogin({super.key});

  final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: Center(
        child: FutureBuilder<PackageInfo>(
          future: _info,
          builder: (context, snap) {
            final version = snap.data?.version;
            return Text(
              version == null || version.isEmpty
                  ? 'Inventario'
                  : 'Inventario v$version',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textMuted,
              ),
            );
          },
        ),
      ),
    );
  }
}
