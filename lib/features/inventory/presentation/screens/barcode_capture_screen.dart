import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:inventario_v2/core/presentation/widgets/hardware_permission_view.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

class BarcodeCaptureScreen extends StatefulWidget {
  const BarcodeCaptureScreen({super.key});

  @override
  State<BarcodeCaptureScreen> createState() => _BarcodeCaptureScreenState();
}

class _BarcodeCaptureScreenState extends State<BarcodeCaptureScreen> {
  // Configuración del controlador
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    returnImage: false,
  );

  bool _isScanned = false;
  final _manualCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgInverse,
      appBar: AppBar(
        title: const Text(
          "Escanear producto",
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        actions: [
          // BOTÓN FLASH
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, state, child) {
              switch (state.torchState) {
                case TorchState.off:
                  return IconButton(
                    tooltip: 'Encender linterna',
                    icon: const Icon(Icons.flash_off, color: Colors.white70),
                    onPressed: () => _controller.toggleTorch(),
                  );
                case TorchState.on:
                  return IconButton(
                    tooltip: 'Apagar linterna',
                    icon: const Icon(
                      Icons.flash_on,
                      color: AppColors.iconWarning,
                    ),
                    onPressed: () => _controller.toggleTorch(),
                  );
                default:
                  return const Icon(Icons.flash_off, color: Colors.white38);
              }
            },
          ),

          // BOTÓN CAMBIAR CÁMARA
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, state, child) {
              switch (state.cameraDirection) {
                case CameraFacing.front:
                  return IconButton(
                    tooltip: 'Cambiar cámara',
                    icon: const Icon(Icons.camera_front),
                    onPressed: () => _controller.switchCamera(),
                  );
                case CameraFacing.back:
                  return IconButton(
                    tooltip: 'Cambiar cámara',
                    icon: const Icon(Icons.camera_rear),
                    onPressed: () => _controller.switchCamera(),
                  );
                default:
                  return IconButton(
                    tooltip: 'Cambiar cámara',
                    icon: const Icon(Icons.camera_rear),
                    onPressed: () => _controller.switchCamera(),
                  );
              }
            },
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            errorBuilder: (context, error) => cameraErrorView(context, error),
            onDetect: (capture) {
              if (_isScanned) return;
              final List<Barcode> barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                final raw = barcode.rawValue;
                if (raw != null) {
                  // Normalizar: trim + eliminar caracteres de control (\n, \r, \t, etc.)
                  final code = raw.trim().replaceAll(
                    RegExp(r'[\x00-\x1F\x7F]'),
                    '',
                  );
                  if (code.isNotEmpty) {
                    setState(() => _isScanned = true);
                    Navigator.pop(context, code);
                    break;
                  }
                }
              }
            },
          ),
          LayoutBuilder(
            builder: (context, box) {
              final width = (box.maxWidth - 96).clamp(200.0, 320.0);
              final rect = Rect.fromLTWH(
                (box.maxWidth - width) / 2,
                box.maxHeight * 0.18,
                width,
                width * 0.62,
              );
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(painter: _ScanMaskPainter(rect)),
                  ),
                  Positioned.fromRect(
                    rect: rect,
                    child: Container(
                      key: const Key('bc_marco'),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.white, width: 2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: 20),
                        color: AppColors.bgBrand,
                      ),
                    ),
                  ),
                  Positioned(
                    top: rect.bottom + 20,
                    left: 24,
                    right: 24,
                    child: Column(
                      children: [
                        Text(
                          'Apunta al código de barras o QR',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyMedium.copyWith(
                            color: Colors.white70,
                          ),
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          key: const Key('bc_escribir'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.textPrimary,
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: _typeCode,
                          child: const Text('Escribir código'),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// Entrada manual cuando la etiqueta está dañada o no se lee.
  Future<void> _typeCode() async {
    final ctrl = _manualCtrl..clear();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Escribir código'),
        content: TextField(
          key: const Key('bc_codigo'),
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'SKU o código de barras'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('Buscar'),
          ),
        ],
      ),
    );
    final normalized = code?.trim().replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');
    if (!mounted || normalized == null || normalized.isEmpty) return;
    _isScanned = true;
    Navigator.pop(context, normalized);
  }

  @override
  void dispose() {
    _controller.dispose();
    _manualCtrl.dispose();
    super.dispose();
  }
}

/// Oscurece todo menos el recuadro de escaneo.
class _ScanMaskPainter extends CustomPainter {
  _ScanMaskPainter(this.hole);

  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(16)));
    canvas.drawPath(
      path,
      Paint()..color = AppColors.bgInverse.withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_ScanMaskPainter old) => old.hole != hole;
}
