import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:inventario_v2/core/presentation/widgets/hardware_permission_view.dart';

import 'package:inventario_v2/core/db/models/product_catalog_models.dart';
import 'package:inventario_v2/features/inventory/data/providers/codigo_producto_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/utils/money.dart';

class BarcodeScannerScreen extends ConsumerStatefulWidget {
  final String? bodegaId;
  const BarcodeScannerScreen({super.key, this.bodegaId});

  @override
  ConsumerState<BarcodeScannerScreen> createState() =>
      _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends ConsumerState<BarcodeScannerScreen> {
  String? _lastScannedCode;
  bool _isScanning = true;
  bool _torchOn = false;

  void _onDetect(BarcodeCapture capture) {
    if (!_isScanning) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    final code = raw.trim().replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');
    if (code.isNotEmpty && code != _lastScannedCode) {
      setState(() {
        _lastScannedCode = code;
        _isScanning = false;
      });
    }
  }

  void _resetScanner() {
    setState(() {
      _lastScannedCode = null;
      _isScanning = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final panelHeight = MediaQuery.of(context).size.height * 0.68;
    return Scaffold(
      backgroundColor: AppColors.bgInverse,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: AppColors.bgInverse.withValues(alpha: 0.55),
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Escáner de producto',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            tooltip: _torchOn ? 'Apagar linterna' : 'Encender linterna',
            icon: Icon(
              _torchOn ? Icons.flashlight_on : Icons.flashlight_off,
              color: _torchOn ? AppColors.iconWarning : Colors.white70,
            ),
            onPressed: () => setState(() => _torchOn = !_torchOn),
          ),
          if (_lastScannedCode != null)
            IconButton(
              icon: const Icon(Icons.refresh, color: AppColors.iconWarning),
              tooltip: 'Volver a escanear',
              onPressed: _resetScanner,
            ),
        ],
      ),
      body: Stack(
        children: [
          if (_isScanning)
            MobileScanner(
              onDetect: _onDetect,
              errorBuilder: (context, error) => cameraErrorView(context, error),
            )
          else
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AppColors.bgInverse, AppColors.gray900],
                ),
              ),
            ),
          if (_isScanning) const Center(child: _ScannerFrame()),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeOutCubic,
            bottom: 0,
            left: 0,
            right: 0,
            height: _lastScannedCode != null ? panelHeight : 0,
            child: _lastScannedCode != null
                ? _ResultsPanel(
                    scannedCode: _lastScannedCode!,
                    bodegaId: widget.bodegaId,
                    onReset: _resetScanner,
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _ScannerFrame extends StatelessWidget {
  const _ScannerFrame();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 40),
        Container(
          width: 270,
          height: 150,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.teal200, width: 2.5),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Text(
            'Apunta al código de barras del producto',
            style: TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

class _ResultsPanel extends ConsumerWidget {
  final String scannedCode;
  final String? bodegaId;
  final VoidCallback onReset;

  const _ResultsPanel({
    required this.scannedCode,
    this.bodegaId,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncResults = ref.watch(barcodeLookupProvider(scannedCode));
    return Container(
      decoration: BoxDecoration(
        color: AppColors.bgCanvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            decoration: BoxDecoration(
              color: AppColors.borderStrong,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Productos encontrados',
                        style: AppTypography.titleMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Código $scannedCode',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('bs_escanear_otro'),
                  onPressed: onReset,
                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                  label: const Text('Escanear otro'),
                ),
              ],
            ),
          ),
          Expanded(
            child: asyncResults.when(
              loading: () => const Center(
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              error: (err, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: DsBanner(
                  title: 'No se pudo buscar el código',
                  message: '$err',
                  tone: DsTone.danger,
                  icon: Icons.error_outline,
                ),
              ),
              data: (results) {
                if (results.isEmpty) {
                  return Center(
                    child: SingleChildScrollView(
                      child: DsEmptyState(
                        title: 'Sin resultados',
                        description:
                            'Ningún producto tiene el código $scannedCode.',
                        icon: Icons.search_off,
                        actionLabel: 'Escanear de nuevo',
                        onAction: onReset,
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _ProductResultCard(
                    result: results[i],
                    bodegaId: bodegaId,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductResultCard extends StatelessWidget {
  final BarcodeLookupResultDrift result;
  final String? bodegaId;

  const _ProductResultCard({required this.result, this.bodegaId});

  @override
  Widget build(BuildContext context) {
    final precio = (result.variante.precioEspecifico ?? 0) > 0
        ? result.variante.precioEspecifico!
        : (result.producto.precioBase ?? 0) > 0
        ? result.producto.precioBase!
        : result.producto.ultimoPrecioVenta;
    final costo = (result.variante.costoEspecifico ?? 0) > 0
        ? result.variante.costoEspecifico!
        : result.producto.ultimoCosto > 0
        ? result.producto.ultimoCosto
        : 0.0;
    final margen = (precio > 0 && costo > 0)
        ? ((precio - costo) / costo * 100)
        : null;
    final detalles = [
      result.variante.sku,
      'Talla ${result.variante.talla ?? 'general'}',
      if ((result.variante.color ?? '').isNotEmpty) result.variante.color!,
    ].join(' · ');

    return DsCard(
      key: ValueKey('bs_result_${result.variante.id}'),
      padding: const EdgeInsets.all(12),
      semanticLabel: result.producto.nombre,
      onTap: () {
        if (bodegaId != null) {
          context.push(
            '/product-detail/${result.producto.id}?bodegaId=$bodegaId',
          );
        } else {
          context.push('/product-detail/${result.producto.id}');
        }
      },
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: _buildImage(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.producto.nombre,
                  style: AppTypography.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  detalles,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      precio > 0 ? Money.format(precio) : 'Sin precio',
                      style: AppTypography.titleMedium.copyWith(
                        color: precio > 0
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                      ),
                    ),
                    if (margen != null)
                      DsBadge(
                        'Margen ${margen.toStringAsFixed(0)}%',
                        tone: margen >= 0 ? DsTone.success : DsTone.danger,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, color: AppColors.iconMuted),
        ],
      ),
    );
  }

  Widget _buildImage() {
    if (result.producto.imagenLocal != null &&
        File(result.producto.imagenLocal!).existsSync()) {
      return Image.file(
        File(result.producto.imagenLocal!),
        width: 64,
        height: 64,
        fit: BoxFit.cover,
      );
    }
    if ((result.producto.imagenUrl ?? '').isNotEmpty) {
      return Image.network(
        result.producto.imagenUrl!,
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        errorBuilder: (_, error, stackTrace) => const _ImagePlaceholder(),
      );
    }
    return const _ImagePlaceholder();
  }
}

class _ImagePlaceholder extends StatelessWidget {
  const _ImagePlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      color: AppColors.bgSurfaceMuted,
      child: Icon(Icons.inventory_2_outlined, color: AppColors.iconMuted),
    );
  }
}
