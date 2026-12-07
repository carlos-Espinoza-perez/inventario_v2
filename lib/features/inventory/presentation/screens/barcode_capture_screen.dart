import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.textPrimary,
      appBar: AppBar(
        title: const Text(
          "Escanear Código",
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
                    icon: const Icon(Icons.flash_off, color: AppColors.gray500),
                    onPressed: () => _controller.toggleTorch(),
                  );
                case TorchState.on:
                  return IconButton(
                    icon: const Icon(Icons.flash_on, color: AppColors.iconWarning),
                    onPressed: () => _controller.toggleTorch(),
                  );
                default:
                  return const Icon(Icons.flash_off, color: AppColors.gray500);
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
                    icon: const Icon(Icons.camera_front),
                    onPressed: () => _controller.switchCamera(),
                  );
                case CameraFacing.back:
                  return IconButton(
                    icon: const Icon(Icons.camera_rear),
                    onPressed: () => _controller.switchCamera(),
                  );
                default:
                  return IconButton(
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
          // AQUÍ ESTÁ EL CAMBIO DEL RECUADRO
          _buildScanOverlay(),
          Positioned(
            bottom: 50,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.textSecondary,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Text(
                  "Apunta el código dentro del cuadro",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // --- WIDGET DEL RECUADRO MODIFICADO ---
  Widget _buildScanOverlay() {
    // Definimos las nuevas dimensiones aquí para usarlas en ambos contenedores
    const double scanWidth = 320.0; // Más ancho
    const double scanHeight = 150.0; // Menos alto

    return Stack(
      children: [
        // 1. La máscara oscura con el recorte
        ColorFiltered(
          colorFilter: ColorFilter.mode(
            AppColors.textPrimary.withValues(alpha: 0.6),
            BlendMode.srcOut,
          ),
          child: Stack(
            children: [
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.textPrimary,
                  backgroundBlendMode: BlendMode.dstOut,
                ),
              ),
              Center(
                // El recorte transparente
                child: Container(
                  height: scanHeight,
                  width: scanWidth,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ),
        ),
        // 2. El borde visual (Cyan)
        Center(
          child: Container(
            height: scanHeight,
            width: scanWidth,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.bgBrand, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
