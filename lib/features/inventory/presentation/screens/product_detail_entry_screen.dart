import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:uuid/uuid.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/services/app_logger.dart';

import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/inventario_provider.dart';
import 'package:inventario_v2/features/inventory/presentation/widgets/product_label_widget.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/utils/money.dart';

class ProductEntryArgs {
  final String productId;
  final String categoriaId;
  final String? preferredBarcode;

  ProductEntryArgs({
    required this.productId,
    required this.categoriaId,
    this.preferredBarcode,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProductEntryArgs &&
          productId == other.productId &&
          categoriaId == other.categoriaId &&
          preferredBarcode == other.preferredBarcode;

  @override
  int get hashCode =>
      productId.hashCode ^ categoriaId.hashCode ^ preferredBarcode.hashCode;
}

class ProductEntryData {
  final Producto producto;
  final List<String> tallasDisponibles;
  final double margenSugerido;
  final double ultimoCosto;
  final double ultimoPrecioVenta;
  final int stockActual;
  final bool hasRealBarcode;

  /// SKU existente por talla (para reutilizar la variante al sumar unidades).
  final Map<String, String> skuPorTalla;

  /// Unidades en la bodega actual por talla.
  final Map<String, int> stockPorTalla;

  ProductEntryData({
    this.skuPorTalla = const {},
    this.stockPorTalla = const {},
    required this.producto,
    required this.tallasDisponibles,
    required this.margenSugerido,
    required this.ultimoCosto,
    required this.ultimoPrecioVenta,
    required this.stockActual,
    required this.hasRealBarcode,
  });
}

final productEntryDataProvider = FutureProvider.autoDispose
    .family<ProductEntryData, ProductEntryArgs>((ref, args) async {
      final db = ref.read(driftDatabaseProvider);
      final repoInventario = ref.read(inventarioRepositoryProvider);

      final producto = await db.inventoryDao.getProductoById(args.productId);
      final categoria = await db.inventoryDao.getCategoriaById(
        args.categoriaId,
      );
      if (producto == null || categoria == null) {
        throw Exception(
          'No se pudo cargar el producto o la categoria desde Drift.',
        );
      }
      final inventarios = await repoInventario.getInventariosByProductId(
        args.productId,
      );

      List<String> tallas = ["S", "M", "L"];
      double margen = 30.0;

      if (categoria.especificacionJson != null) {
        try {
          final specs = jsonDecode(categoria.especificacionJson!);
          if (specs['tallas'] != null) {
            tallas = List<String>.from(specs['tallas']);
          } else if (specs['tallas_permitidas'] != null) {
            tallas = List<String>.from(specs['tallas_permitidas']);
          }
          if (specs['porcentaje_ganancia'] != null) {
            double val = (specs['porcentaje_ganancia'] is int)
                ? (specs['porcentaje_ganancia'] as int).toDouble()
                : specs['porcentaje_ganancia'];
            if (val <= 1.0) val = val * 100;
            margen = val;
          }
        } catch (e, st) {
          AppLogger.error("Error specs", e, st);
        }
      }

      bool hasRealBarcode =
          args.preferredBarcode != null && args.preferredBarcode!.isNotEmpty;

      final variantes = await db.inventoryDao.getVariantesByProductoId(
        args.productId,
      );
      if (variantes.isNotEmpty) {
        if (variantes.any((v) => !v.sku.toUpperCase().startsWith('GEN-'))) {
          hasRealBarcode = true;
        }
        final dbTallas = variantes
            .map((v) => v.talla)
            .whereType<String>()
            .toSet()
            .toList();
        if (dbTallas.isNotEmpty &&
            !(dbTallas.length == 1 && dbTallas.first == 'General')) {
          tallas = {...tallas, ...dbTallas}.toList();
        }
      }

      String? bodegaId;
      try {
        bodegaId = (await ref.read(currentBodegaProvider.future))?.id;
      } catch (_) {}
      final skuPorTalla = <String, String>{};
      final tallaPorVariante = <String, String>{};
      for (final v in variantes) {
        final t = v.talla;
        if (t == null || t.isEmpty) continue;
        tallaPorVariante[v.id] = t;
        skuPorTalla.putIfAbsent(t, () => v.sku);
      }
      final stockPorTalla = <String, int>{};
      for (final inv in inventarios) {
        if (bodegaId != null && inv.bodegaId != bodegaId) continue;
        final t = tallaPorVariante[inv.productoVarianteId];
        if (t == null) continue;
        stockPorTalla[t] = (stockPorTalla[t] ?? 0) + inv.cantidadActual.toInt();
      }

      final stockTotal = inventarios
          .fold(0.0, (sum, inv) => sum + inv.cantidadActual)
          .toInt();
      final lastCost = producto.ultimoCosto;
      final lastPrice = (producto.precioBase ?? 0.0) > 0
          ? producto.precioBase!
          : producto.ultimoPrecioVenta;

      return ProductEntryData(
        producto: producto,
        tallasDisponibles: tallas,
        margenSugerido: margen,
        ultimoCosto: lastCost,
        ultimoPrecioVenta: lastPrice,
        stockActual: stockTotal,
        hasRealBarcode: hasRealBarcode,
        skuPorTalla: skuPorTalla,
        stockPorTalla: stockPorTalla,
      );
    });

class ProductDetailEntryScreen extends ConsumerStatefulWidget {
  final String productId;
  final String categoriaId;
  final double? initialCost;
  final double? initialPrice;
  final List<Map<String, String>>? initialItems;
  final String? preferredBarcode;

  const ProductDetailEntryScreen({
    super.key,
    required this.productId,
    required this.categoriaId,
    this.initialCost,
    this.initialPrice,
    this.initialItems,
    this.preferredBarcode,
  });

  @override
  ConsumerState<ProductDetailEntryScreen> createState() =>
      _ProductDetailEntryScreenState();
}

class _ProductDetailEntryScreenState
    extends ConsumerState<ProductDetailEntryScreen> {
  final TextEditingController _costCtrl = TextEditingController();
  final TextEditingController _marginCtrl = TextEditingController();
  final TextEditingController _priceCtrl = TextEditingController();

  // Lista plana interna (para DB)
  final List<Map<String, dynamic>> _generatedItems = [];
  bool _isInitialized = false;

  // Preferencias
  bool _defaultPrint = true;
  bool _defaultShowPrice = true;
  bool _defaultOnePerLot = false;
  bool _isFirstTimeModal = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialItems != null) {
      _generatedItems.addAll(
        widget.initialItems!.map((item) {
          return {
            'qr': item['qr'],
            'size': item['size'],
            'printed': item['printed'] == 'true',
            'price': double.tryParse(item['price'] ?? '0') ?? 0.0,
          };
        }),
      );
    }
  }

  @override
  void dispose() {
    _costCtrl.dispose();
    _marginCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  void _initializeWithData(ProductEntryData data) {
    if (_isInitialized) return;
    double startCost = widget.initialCost ?? 0.0;
    double startPrice = widget.initialPrice ?? 0.0;

    if (startCost == 0 && data.ultimoCosto > 0) startCost = data.ultimoCosto;
    if (startPrice == 0 && data.ultimoPrecioVenta > 0)
      startPrice = data.ultimoPrecioVenta;

    String startMarginStr = "";

    if (startCost > 0 && startPrice > 0) {
      double margin = ((startPrice - startCost) / startCost) * 100;
      startMarginStr = margin.toStringAsFixed(2);
    } else {
      startMarginStr = data.margenSugerido.toStringAsFixed(0);
    }

    String priceText = "";
    if (startPrice > 0) {
      priceText = (startPrice % 1 == 0)
          ? startPrice.toInt().toString()
          : startPrice.toStringAsFixed(2);
    }

    _costCtrl.text = startCost > 0 ? startCost.toStringAsFixed(2) : "";
    _priceCtrl.text = priceText;
    _marginCtrl.text = startMarginStr;
    setState(() => _isInitialized = true);
  }

  // --- LÓGICA MATEMÁTICA ---
  void _onCostChanged(String val) {
    if (_marginCtrl.text.isNotEmpty) {
      _calculatePriceFromMargin();
    } else if (_priceCtrl.text.isNotEmpty) {
      _calculateMarginFromPrice();
    }
  }

  void _onPriceChanged(String val) {
    if (_costCtrl.text.isNotEmpty) _calculateMarginFromPrice();
  }

  void _calculatePriceFromMargin() {
    double cost = double.tryParse(_costCtrl.text) ?? 0;
    double margin = double.tryParse(_marginCtrl.text) ?? 0;
    if (cost > 0) {
      double rawPrice = cost * (1 + (margin / 100));
      int priceInt = rawPrice.round();
      _priceCtrl.text = priceInt.toString();
    }
  }

  void _calculateMarginFromPrice() {
    double cost = double.tryParse(_costCtrl.text) ?? 0;
    double price = double.tryParse(_priceCtrl.text) ?? 0;
    if (cost > 0 && price > 0) {
      double margin = ((price - cost) / cost) * 100;
      _marginCtrl.text = margin.toStringAsFixed(1);
    }
  }

  // --- AGRUPACIÓN PARA VISUALIZACIÓN ---
  List<Map<String, dynamic>> _getGroupedItems() {
    final Map<String, Map<String, dynamic>> grouped = {};

    for (var item in _generatedItems) {
      final String sku = item['qr'];
      final String size = item['size'];
      final String key = '${sku}_$size';

      if (!grouped.containsKey(key)) {
        grouped[key] = {
          'qr': sku,
          'size': size,
          'printed': item['printed'],
          'price': item['price'],
          'count': 0,
        };
      }

      grouped[key]!['count'] = (grouped[key]!['count'] as int) + 1;
    }

    return grouped.values.toList().reversed.toList();
  }

  @override
  Widget build(BuildContext context) {
    final args = ProductEntryArgs(
      productId: widget.productId,
      categoriaId: widget.categoriaId,
      preferredBarcode: widget.preferredBarcode,
    );
    final asyncData = ref.watch(productEntryDataProvider(args));
    final groupedItems = _getGroupedItems();

    final units = _generatedItems.length;
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Agregar al lote'),
        actions: [
          IconButton(
            tooltip: 'Cerrar',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.bgSurface,
            border: Border(top: BorderSide(color: AppColors.borderDefault)),
          ),
          child: FilledButton(
            key: const Key('pe_guardar'),
            onPressed: units == 0 || !asyncData.hasValue
                ? null
                : () => _finishProductEntry(asyncData.value!),
            child: Text(
              units == 0
                  ? 'Agrega unidades'
                  : 'Agregar $units ${units == 1 ? 'unidad' : 'unidades'}',
            ),
          ),
        ),
      ),
      body: asyncData.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudo cargar el producto',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
          ),
        ),
        data: (data) {
          if (!_isInitialized) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _initializeWithData(data),
            );
          }
          final cost = double.tryParse(_costCtrl.text) ?? 0;
          final price = double.tryParse(_priceCtrl.text) ?? 0;
          final porSize = <String, int>{};
          for (final it in _generatedItems) {
            final sz = '${it['size']}';
            porSize[sz] = (porSize[sz] ?? 0) + 1;
          }
          final tallas = [
            ...data.tallasDisponibles.where(
              (t) => t.trim().toLowerCase() != 'general' || porSize[t] != null,
            ),
            for (final sz in porSize.keys)
              if (!data.tallasDisponibles.contains(sz)) sz,
          ];

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.bgSurfaceMuted,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.checkroom_outlined,
                      color: AppColors.iconMuted,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.producto.nombre,
                          key: const Key('pe_nombre'),
                          style: AppTypography.h4,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          'Último costo ${Money.format(data.ultimoCosto)} · última venta ${Money.format(data.ultimoPrecioVenta)}',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _MoneyField(
                      fieldKey: const Key('pe_costo'),
                      label: 'Costo',
                      controller: _costCtrl,
                      onChanged: (v) {
                        _onCostChanged(v);
                        setState(() {});
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _MoneyField(
                      fieldKey: const Key('pe_precio'),
                      label: 'Precio de venta',
                      controller: _priceCtrl,
                      onChanged: (v) {
                        _onPriceChanged(v);
                        setState(() {});
                      },
                    ),
                  ),
                ],
              ),
              if (cost > 0 && price > 0) ...[
                const SizedBox(height: 8),
                Text(
                  'Margen ${((price - cost) / price * 100).toStringAsFixed(1)}% · ${Money.format(price - cost)} por unidad',
                  key: const Key('pe_margen'),
                  style: AppTypography.bodySmall.copyWith(
                    color: price >= cost
                        ? AppColors.textSuccess
                        : AppColors.textDanger,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              Text('Cantidad por talla', style: AppTypography.titleSmall),
              const SizedBox(height: 8),
              DsCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < tallas.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      _SizeStepperRow(
                        size: tallas[i],
                        stock: data.stockPorTalla[tallas[i]] ?? 0,
                        count: porSize[tallas[i]] ?? 0,
                        onMinus: () => _removeOne(tallas[i]),
                        onPlus: () => _addOne(data, tallas[i]),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('pe_agregar_tallas'),
                onPressed: () => _openAddSizesModal(data),
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('Otra talla, código o etiquetas'),
              ),
              if (groupedItems.isNotEmpty) ...[
                DsSectionHeader('En este lote (${groupedItems.length})'),
                for (final group in groupedItems)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildGroupedItemTile(group, data.producto.nombre),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  void _addOne(ProductEntryData data, String size) {
    if (_costCtrl.text.isEmpty || _priceCtrl.text.isEmpty) {
      _showErrorSnack('Escribe el costo y el precio primero');
      return;
    }
    final price = double.tryParse(_priceCtrl.text) ?? 0.0;
    final existing = _generatedItems
        .where((it) => it['size'] == size)
        .map((it) => it['qr'] as String)
        .firstOrNull;
    String? sku = existing ?? data.skuPorTalla[size];
    if (sku == null) {
      final variantUuid = const Uuid().v4().substring(0, 8).toUpperCase();
      sku = '${widget.productId.substring(0, 4)}-$size-$variantUuid'
          .toUpperCase();
    }
    setState(() {
      _generatedItems.add({
        'qr': sku,
        'size': size,
        'printed': false,
        'price': price,
      });
    });
  }

  void _removeOne(String size) {
    final idx = _generatedItems.lastIndexWhere((it) => it['size'] == size);
    if (idx < 0) return;
    setState(() => _generatedItems.removeAt(idx));
  }

  // --- LÓGICA DE MODALES Y GENERACIÓN ---

  void _openAddSizesModal(ProductEntryData data) {
    if (_costCtrl.text.isEmpty || _priceCtrl.text.isEmpty) {
      _showErrorSnack("Escribe el costo y el precio primero");
      return;
    }

    if (_isFirstTimeModal) {
      _defaultPrint = !data.hasRealBarcode;
      _isFirstTimeModal = false;
    }

    final double basePrice = double.tryParse(_priceCtrl.text) ?? 0.0;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _SizeSelectorModal(
        tallasDisponibles: data.tallasDisponibles,
        basePrice: basePrice,
        initialBarcode: widget.preferredBarcode,
        initialPrint: _defaultPrint,
        initialShowPrice: _defaultShowPrice,
        initialOnePerLot: _defaultOnePerLot,
        onAdd:
            (
              String size,
              int qty,
              double price,
              bool shouldPrint,
              bool showPrice,
              bool onePerLot,
              String? qrCode, // null = generar nuevo UUID
            ) {
              setState(() {
                _defaultPrint = shouldPrint;
                _defaultShowPrice = showPrice;
                _defaultOnePerLot = onePerLot;
              });
              _generateAndPrintLabels(
                size,
                qty,
                data.producto.nombre,
                price,
                shouldPrint,
                showPrice,
                onePerLot,
                qrCode, // null = generar automático
              );
              Navigator.pop(context);
            },
      ),
    );
  }

  void _generateAndPrintLabels(
    String size,
    int qty,
    String productName,
    double price,
    bool printNow,
    bool showPrice,
    bool onePerLot,
    String? existingQrCode,
  ) async {
    // Si viene un código existente lo usamos; si no, generamos uno nuevo
    final String skuFinal;
    if (existingQrCode != null && existingQrCode.isNotEmpty) {
      skuFinal = existingQrCode;
    } else {
      final variantUuid = const Uuid().v4().substring(0, 8).toUpperCase();
      skuFinal = "${widget.productId.substring(0, 4)}-$size-$variantUuid"
          .toUpperCase();
    }

    for (int i = 0; i < qty; i++) {
      setState(() {
        _generatedItems.add({
          'qr': skuFinal,
          'size': size,
          'printed': printNow,
          'price': price,
        });
      });
    }

    if (printNow) {
      if (!onePerLot) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("🖨️ Enviando $qty etiquetas..."),
            duration: const Duration(seconds: 1),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("🖨️ Enviando 1 etiqueta de lote..."),
            duration: Duration(seconds: 1),
          ),
        );
      }
      _showLabelPreviewDialog(productName, skuFinal, size, price, showPrice);
    }
  }

  void _showLabelPreviewDialog(
    String name,
    String sku,
    String size,
    double price,
    bool showPrice,
  ) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        Future.delayed(const Duration(seconds: 2), () {
          // ignore: use_build_context_synchronously
          if (mounted && Navigator.canPop(context)) Navigator.pop(context);
        });
        return AlertDialog(
          contentPadding: const EdgeInsets.all(10),
          title: const Text(
            "Imprimiendo...",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ProductLabelWidget(
                productName: name,
                sku: sku,
                size: size,
                price: price,
                showPrice: showPrice,
              ),
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
          ),
        );
      },
    );
  }

  // --- UI TILES (AGRUPADOS) ---

  Widget _buildGroupedItemTile(Map<String, dynamic> group, String prodName) {
    final bool isPrinted = group['printed'] == true;
    final int count = group['count'];
    final String sku = group['qr'];
    final double itemPrice = group['price'] ?? 0.0;
    final double basePrice = double.tryParse(_priceCtrl.text) ?? 0.0;
    final bool hasCustomPrice = (itemPrice != basePrice);
    final String size = group['size'];

    return DsCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
      onTap: () => _showLabelPreviewDialog(
        prodName,
        sku,
        size,
        itemPrice,
        _defaultShowPrice,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.bgBrandSubtle,
              borderRadius: BorderRadius.circular(12),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  size,
                  style: AppTypography.titleSmall.copyWith(
                    color: AppColors.textBrand,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count ${count == 1 ? 'unidad' : 'unidades'}',
                  style: AppTypography.titleSmall,
                ),
                Text(
                  [
                    if (hasCustomPrice) Money.format(itemPrice),
                    isPrinted ? 'Etiquetas impresas' : 'Sin imprimir',
                    sku,
                  ].join(' · '),
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Quitar del lote',
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppColors.iconDanger,
            ),
            onPressed: () {
              setState(() {
                _generatedItems.removeWhere(
                  (item) => item['qr'] == sku && item['size'] == size,
                );
              });
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Quitaste $count ${count == 1 ? 'unidad' : 'unidades'} talla $size',
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  void _finishProductEntry(ProductEntryData data) {
    if (_costCtrl.text.isEmpty) {
      _showErrorSnack("Falta el costo");
      return;
    }

    if (_generatedItems.isEmpty) {
      _showErrorSnack(
        "Agrega al menos una talla con cantidad antes de confirmar",
      );
      return;
    }

    final List<Map<String, String>> finalItems = _generatedItems
        .map(
          (e) => {
            'qr': e['qr'].toString(),
            'size': e['size'].toString(),
            'printed': (e['printed'] ?? false).toString(),
            'price': (e['price'] ?? 0.0).toString(),
          },
        )
        .toList();

    final result = {
      'productId': widget.productId,
      'categoriaId': widget.categoriaId,
      'productName': data.producto.nombre,
      'image': data.producto.imagenLocal ?? data.producto.imagenUrl ?? '',
      'cost': double.parse(_costCtrl.text),
      'price': double.parse(_priceCtrl.text),
      'items': finalItems,
    };
    Navigator.pop(context, result);
  }

  void _showErrorSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.textDanger),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// ENUM: Modo de asignación del código QR/barras
// ═══════════════════════════════════════════════════════════
enum QrMode { generate, scan }

// ═══════════════════════════════════════════════════════════
// MODAL: Selector de talla + modo QR
// ═══════════════════════════════════════════════════════════
class _SizeSelectorModal extends StatefulWidget {
  final List<String> tallasDisponibles;
  final double basePrice;
  final String? initialBarcode;
  final bool initialPrint;
  final bool initialShowPrice;
  final bool initialOnePerLot;

  final void Function(
    String size,
    int qty,
    double price,
    bool shouldPrint,
    bool showPrice,
    bool onePerLot,
    String? qrCode, // null = generar nuevo; valor = código escaneado
  )
  onAdd;

  const _SizeSelectorModal({
    required this.tallasDisponibles,
    required this.basePrice,
    this.initialBarcode,
    required this.onAdd,
    this.initialPrint = true,
    this.initialShowPrice = true,
    this.initialOnePerLot = false,
  });

  @override
  State<_SizeSelectorModal> createState() => _SizeSelectorModalState();
}

class _SizeSelectorModalState extends State<_SizeSelectorModal> {
  String? _selectedSize;
  final TextEditingController _qtyCtrl = TextEditingController();
  final TextEditingController _priceCtrl = TextEditingController();
  late bool _shouldPrint;
  late bool _showPrice;
  late bool _onePerLot;

  // --- QR MODE ---
  QrMode _qrMode = QrMode.generate;
  String? _scannedCode;

  @override
  void initState() {
    super.initState();
    _shouldPrint = widget.initialPrint;
    _showPrice = widget.initialShowPrice;
    _onePerLot = widget.initialOnePerLot;
    if (widget.initialBarcode != null && widget.initialBarcode!.isNotEmpty) {
      _qrMode = QrMode.scan;
      _scannedCode = widget.initialBarcode;
    }

    _priceCtrl.text = widget.basePrice % 1 == 0
        ? widget.basePrice.toInt().toString()
        : widget.basePrice.toStringAsFixed(2);

    _qtyCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.textDanger),
    );
  }

  Future<void> _openScanner() async {
    final result = await Navigator.of(context, rootNavigator: true)
        .push<String>(
          MaterialPageRoute(builder: (_) => const _BarcodeScannerPage()),
        );
    if (result != null && result.isNotEmpty) {
      setState(() {
        _scannedCode = result;
        _shouldPrint = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final int qty = int.tryParse(_qtyCtrl.text) ?? 0;
    final String confirmationText;
    final DsTone confirmationTone;
    final IconData confirmationIcon;
    if (!_shouldPrint) {
      confirmationText = 'Sin etiquetas: solo se suma al stock.';
      confirmationTone = DsTone.neutral;
      confirmationIcon = Icons.print_disabled_outlined;
    } else if (qty > 0) {
      confirmationText =
          '${_onePerLot ? 'Se imprimirá 1 etiqueta para todo el lote' : 'Se imprimirán $qty etiquetas'}${_showPrice ? ', con precio' : ''}.';
      confirmationTone = DsTone.success;
      confirmationIcon = Icons.print_outlined;
    } else {
      confirmationText =
          'Escribe la cantidad para ver cuántas etiquetas salen.';
      confirmationTone = DsTone.neutral;
      confirmationIcon = Icons.print_outlined;
    }

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 20,
        right: 20,
        top: 8,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Agregar talla al lote', style: AppTypography.h3),
            const SizedBox(height: 16),
            Text('Talla', style: AppTypography.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final talla in widget.tallasDisponibles)
                  ChoiceChip(
                    key: Key('pe_talla_$talla'),
                    label: Text(talla),
                    selected: _selectedSize == talla,
                    onSelected: (_) => setState(() => _selectedSize = talla),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('pe_cantidad'),
                    controller: _qtyCtrl,
                    keyboardType: TextInputType.number,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Cantidad',
                      hintText: 'Ej: 12',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('pe_precio_talla'),
                    controller: _priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Precio',
                      prefixText: Money.symbol,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Código de barras', style: AppTypography.titleSmall),
            const SizedBox(height: 8),
            SegmentedButton<QrMode>(
              key: const Key('pe_qr_modo'),
              segments: const [
                ButtonSegment(
                  value: QrMode.generate,
                  icon: Icon(Icons.auto_awesome_outlined),
                  label: Text('Generar'),
                ),
                ButtonSegment(
                  value: QrMode.scan,
                  icon: Icon(Icons.qr_code_scanner_rounded),
                  label: Text('Escanear'),
                ),
              ],
              selected: {_qrMode},
              onSelectionChanged: (s) async {
                final mode = s.first;
                setState(() {
                  _qrMode = mode;
                  if (mode == QrMode.generate) _scannedCode = null;
                });
                if (mode == QrMode.scan) await _openScanner();
              },
            ),
            if (_qrMode == QrMode.scan) ...[
              const SizedBox(height: 8),
              DsCard(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                onTap: _openScanner,
                child: Row(
                  children: [
                    Icon(
                      _scannedCode != null
                          ? Icons.check_circle_rounded
                          : Icons.photo_camera_outlined,
                      color: _scannedCode != null
                          ? AppColors.iconSuccess
                          : AppColors.iconInfo,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _scannedCode ?? 'Toca para escanear el código',
                        style: AppTypography.bodyMedium,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Escanear',
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      onPressed: _openScanner,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            DsCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    key: const Key('pe_imprimir'),
                    title: const Text('Imprimir etiquetas'),
                    value: _shouldPrint,
                    onChanged: (val) => setState(() => _shouldPrint = val),
                  ),
                  if (_shouldPrint) ...[
                    const Divider(height: 1),
                    CheckboxListTile(
                      title: const Text('Mostrar precio en la etiqueta'),
                      value: _showPrice,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (val) =>
                          setState(() => _showPrice = val ?? true),
                    ),
                    CheckboxListTile(
                      title: const Text('Una sola etiqueta por lote'),
                      value: _onePerLot,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (val) =>
                          setState(() => _onePerLot = val ?? false),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            DsBanner(
              title: confirmationText,
              tone: confirmationTone,
              icon: confirmationIcon,
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('pe_confirmar'),
              onPressed: () {
                if (_selectedSize == null) {
                  _showError('Elige una talla');
                  return;
                }
                if (_qrMode == QrMode.scan && _scannedCode == null) {
                  _openScanner();
                  return;
                }
                final int qtyLocal = int.tryParse(_qtyCtrl.text) ?? 0;
                if (qtyLocal <= 0) {
                  _showError('Escribe una cantidad mayor a 0');
                  return;
                }
                final double priceLocal =
                    double.tryParse(_priceCtrl.text) ?? 0.0;
                widget.onAdd(
                  _selectedSize!,
                  qtyLocal,
                  priceLocal,
                  _shouldPrint,
                  _showPrice,
                  _onePerLot,
                  _qrMode == QrMode.scan ? _scannedCode : null,
                );
              },
              child: const Text('Agregar al lote'),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
// PANTALLA: Escáner de código de barras con MobileScanner
// ═══════════════════════════════════════════════════════════
class _BarcodeScannerPage extends StatefulWidget {
  const _BarcodeScannerPage();

  @override
  State<_BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<_BarcodeScannerPage> {
  bool _hasScanned = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.textPrimary,
      appBar: AppBar(
        backgroundColor: AppColors.textPrimary,
        foregroundColor: Colors.white,
        title: const Text(
          "Escanear código",
          style: TextStyle(color: Colors.white),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: (capture) {
              if (_hasScanned) return;
              final barcode = capture.barcodes.firstOrNull;
              final code = barcode?.rawValue;
              if (code != null && code.isNotEmpty) {
                _hasScanned = true;
                Navigator.pop(context, code);
              }
            },
          ),

          // Visor de alineación
          Center(
            child: Container(
              width: 260,
              height: 130,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.iconWarning, width: 2.5),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),

          // Instrucción inferior
          Positioned(
            bottom: 60,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.textSecondary,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  "Apunta al código de barras del producto",
                  style: TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MoneyField extends StatelessWidget {
  const _MoneyField({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.titleSmall),
        const SizedBox(height: 6),
        TextField(
          key: fieldKey,
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: '0.00',
            prefixText: Money.symbol,
          ),
        ),
      ],
    );
  }
}

class _SizeStepperRow extends StatelessWidget {
  const _SizeStepperRow({
    required this.size,
    required this.stock,
    required this.count,
    required this.onMinus,
    required this.onPlus,
  });

  final String size;
  final int stock;
  final int count;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Talla $size', style: AppTypography.titleSmall),
                Text(
                  '$stock en bodega',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: Key('pe_menos_$size'),
            tooltip: 'Quitar una talla $size',
            onPressed: count == 0 ? null : onMinus,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.bgSurfaceMuted,
            ),
            icon: const Icon(Icons.remove_rounded),
          ),
          SizedBox(
            width: 40,
            child: Text(
              '$count',
              key: Key('pe_cant_$size'),
              textAlign: TextAlign.center,
              style: AppTypography.titleMedium,
            ),
          ),
          IconButton.filled(
            key: Key('pe_mas_$size'),
            tooltip: 'Agregar una talla $size',
            onPressed: onPlus,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
    );
  }
}
