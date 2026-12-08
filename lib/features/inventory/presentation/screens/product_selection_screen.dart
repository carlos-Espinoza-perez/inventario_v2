import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/product_catalog_models.dart';
import 'package:inventario_v2/core/db/models/producto_stock_drift.dart';
import 'package:inventario_v2/features/inventory/data/domain/models/product_with_stock.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/codigo_producto_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/inventario_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/producto_provider.dart';

import 'product_create_screen.dart';
import 'product_detail_entry_screen.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/money.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

enum ProductSelectionMode { entry, transfer }

class ProductSelectionScreen extends ConsumerStatefulWidget {
  final ProductSelectionMode mode;
  final String? originWarehouseId;

  const ProductSelectionScreen({
    super.key,
    required this.mode,
    this.originWarehouseId,
    String? bodegaId,
  }) : assert(
         mode == ProductSelectionMode.entry || originWarehouseId != null,
         'originWarehouseId is required for transfer mode',
       );

  @override
  ConsumerState<ProductSelectionScreen> createState() =>
      _ProductSelectionScreenState();
}

class _ProductSelectionScreenState
    extends ConsumerState<ProductSelectionScreen> {
  String _selectedCategoryId = 'Todos';
  final TextEditingController _searchCtrl = TextEditingController();
  bool _showScanner = false;
  bool _isScannerActive = true;
  String? _scannedBarcode;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _openScanner() {
    setState(() {
      _showScanner = true;
      _isScannerActive = true;
    });
  }

  void _closeScanner() {
    setState(() {
      _showScanner = false;
      _isScannerActive = false;
      _scannedBarcode = null;
    });
  }

  Future<void> _onBarcodeDetected(BarcodeCapture capture) async {
    if (!_isScannerActive) return;
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null) return;
    final code = raw.trim().replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');
    if (code.isEmpty) return;

    setState(() => _isScannerActive = false);
    final results = await ref.read(barcodeLookupProvider(code).future);
    if (!mounted) return;

    if (results.isEmpty) {
      setState(() {
        _showScanner = false;
        _scannedBarcode = code;
      });
      await _handleUnknownBarcode(code);
      return;
    }

    setState(() {
      _showScanner = false;
      _scannedBarcode = code;
      _searchCtrl.text = results.first.producto.nombre;
    });
  }

  @override
  Widget build(BuildContext context) {
    final categorias = ref.watch(listCategoriasAllProvider).value ?? [];
    final categoryNameMap = {for (final cat in categorias) cat.id: cat.nombre};
    final AsyncValue<List<ProductWithStock>> asyncProducts;

    if (widget.mode == ProductSelectionMode.entry) {
      // Stock real de la bodega actual (el campo `stock` del producto no se
      // mantiene al día).
      final bodegaActual = ref.watch(currentBodegaProvider).valueOrNull?.id;
      final stockRows = bodegaActual == null
          ? null
          : ref.watch(stockDriftByBodegaProvider(bodegaActual)).valueOrNull;
      final stockPorProducto = <String, double>{
        for (final g in _groupStockByProduct(stockRows ?? const []))
          g.item.id: g.cantidad,
      };
      asyncProducts = ref
          .watch(listaProductosProvider)
          .whenData(
            (list) => list
                .map(
                  (p) => ProductWithStock(
                    item: p,
                    cantidad: stockPorProducto[p.id] ?? p.stock,
                    costoPromedio: p.costoPromedio,
                  ),
                )
                .toList(),
          );
    } else {
      asyncProducts = ref
          .watch(stockDriftByBodegaProvider(widget.originWarehouseId!))
          .whenData(_groupStockByProduct);
    }

    final isEntry = widget.mode == ProductSelectionMode.entry;

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      appBar: AppBar(
        title: Text(isEntry ? 'Elegir producto' : 'Producto a trasladar'),
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        children: [
          _buildHeader(context),
          _buildCategoryChips(
            categorias,
            asyncProducts.valueOrNull
                    ?.map((p) => p.item.categoriaId)
                    .whereType<String>()
                    .toSet() ??
                const <String>{},
          ),
          if (_showScanner) _buildInlineScanner(),
          const Divider(height: 1),
          Expanded(
            child: asyncProducts.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: DsBanner(
                  title: 'No se pudieron cargar los productos',
                  message: '$err',
                  tone: DsTone.danger,
                  icon: Icons.error_outline,
                ),
              ),
              data: (allProducts) {
                final query = _searchCtrl.text.trim().toLowerCase();
                final filteredProducts = allProducts.where((item) {
                  final matchesCategory =
                      _selectedCategoryId == 'Todos' ||
                      _selectedCategoryId
                          .split(',')
                          .contains(item.item.categoriaId);
                  final matchesSearch =
                      item.item.nombre.toLowerCase().contains(query) ||
                      item.item.sku.toLowerCase().contains(query);
                  if (!isEntry && item.cantidad < 1.0) return false;
                  return matchesCategory && matchesSearch;
                }).toList();

                if (filteredProducts.isEmpty) {
                  return DsEmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Sin resultados',
                    description: isEntry
                        ? 'Prueba con otro nombre o escanea el código.'
                        : 'Solo aparecen productos con stock en la bodega de origen.',
                  );
                }

                return LayoutBuilder(
                  builder: (context, c) {
                    final scale = MediaQuery.textScalerOf(context).scale(1);
                    final columns = (c.maxWidth / 180).floor().clamp(1, 4);
                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: 140 + 72 * scale,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: filteredProducts.length,
                      itemBuilder: (context, index) {
                        final item = filteredProducts[index];
                        final catName =
                            categoryNameMap[item.item.categoriaId] ?? 'General';
                        return _buildProductGridCard(item, catName);
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      color: AppColors.bgSurface,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const Key('ps_search'),
              controller: _searchCtrl,
              onChanged: (_) => setState(() => _scannedBarcode = null),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre o SKU',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon:
                    _searchCtrl.text.isNotEmpty || _scannedBarcode != null
                    ? IconButton(
                        tooltip: 'Borrar',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          setState(() {
                            _searchCtrl.clear();
                            _scannedBarcode = null;
                          });
                        },
                      )
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            key: const Key('ps_scan'),
            tooltip: _showScanner ? 'Cerrar escáner' : 'Escanear código',
            onPressed: _showScanner ? _closeScanner : _openScanner,
            icon: Icon(
              _showScanner
                  ? Icons.close_rounded
                  : Icons.qr_code_scanner_rounded,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips(List<Categoria> categorias, Set<String> usadas) {
    // Solo categorías con productos en la lista; si dos comparten nombre se
    // muestra el padre para distinguirlas.
    final visibles = categorias.where((c) => usadas.contains(c.id)).toList();
    final nombres = <String, int>{};
    for (final c in visibles) {
      nombres[c.nombre] = (nombres[c.nombre] ?? 0) + 1;
    }
    final porId = {for (final c in categorias) c.id: c};
    String etiqueta(Categoria c) {
      if ((nombres[c.nombre] ?? 0) < 2) return c.nombre;
      final padre = porId[c.categoriaPadreId];
      return padre == null ? c.nombre : '${padre.nombre} › ${c.nombre}';
    }

    // Categorías duplicadas (mismo nombre y padre) se agrupan en un chip.
    final grupos = <String, List<String>>{};
    for (final c in visibles) {
      grupos.putIfAbsent(etiqueta(c), () => []).add(c.id);
    }

    return Container(
      color: AppColors.bgSurface,
      height: 56,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        scrollDirection: Axis.horizontal,
        children: [
          _buildFilterChip('Todos', 'Todos'),
          for (final e in grupos.entries)
            _buildFilterChip(e.key, e.value.join(',')),
        ],
      ),
    );
  }

  Widget _buildInlineScanner() {
    return Container(
      height: 220,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.bgInverse,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          if (_isScannerActive)
            MobileScanner(onDetect: _onBarcodeDetected)
          else
            const Center(
              child: CircularProgressIndicator(color: AppColors.textOnBrand),
            ),
          Positioned(
            bottom: 12,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.bgInverse.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'Apunta al código de barras',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textOnBrand,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String id) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        key: Key('ps_cat_$id'),
        label: Text(label),
        selected: _selectedCategoryId == id,
        onSelected: (_) => setState(() => _selectedCategoryId = id),
      ),
    );
  }

  List<ProductWithStock> _groupStockByProduct(
    List<ProductoStockDrift> stockRows,
  ) {
    final grouped = <String, ProductWithStock>{};

    for (final row in stockRows) {
      if (!row.producto.estado ||
          !row.variante.estado ||
          !row.inventario.estado) {
        continue;
      }

      final productId = row.producto.id;
      final stock = row.inventario.cantidadActual;
      final cost = row.inventario.costoPromedio;
      final current = grouped[productId];

      if (current == null) {
        grouped[productId] = ProductWithStock(
          item: ProductCatalogItemDrift(
            producto: row.producto,
            variante: row.variante,
            stock: stock,
            costoPromedio: cost,
          ),
          cantidad: stock,
          costoPromedio: cost,
        );
        continue;
      }

      final totalStock = current.cantidad + stock;
      final weightedCost = totalStock > 0
          ? ((current.costoPromedio * current.cantidad) + (cost * stock)) /
                totalStock
          : current.costoPromedio;

      grouped[productId] = ProductWithStock(
        item: ProductCatalogItemDrift(
          producto: current.item.producto,
          variante: current.item.variante,
          stock: totalStock,
          costoPromedio: weightedCost,
        ),
        cantidad: totalStock,
        costoPromedio: weightedCost,
      );
    }

    return grouped.values.toList()
      ..sort((a, b) => a.item.nombre.compareTo(b.item.nombre));
  }

  Widget _buildProductGridCard(ProductWithStock item, String categoryName) {
    final product = item.item;
    final isTransfer = widget.mode == ProductSelectionMode.transfer;
    final stock = item.cantidad;
    return Semantics(
      key: Key('ps_product_${product.id}'),
      button: true,
      label: product.nombre,
      child: Material(
        color: AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.borderDefault),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _onProductSelected(item),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ColoredBox(
                  color: AppColors.bgSurfaceMuted,
                  child: _buildImageWidget(product),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      categoryName.toUpperCase(),
                      style: AppTypography.overline.copyWith(
                        color: AppColors.textMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      product.nombre,
                      style: AppTypography.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Flexible(
                          child: DsBadge(
                            stock <= 0
                                ? 'Agotado'
                                : '${stock.toStringAsFixed(0)} uds',
                            tone: stock <= 0
                                ? DsTone.danger
                                : stock <= 3
                                ? DsTone.warning
                                : DsTone.success,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          isTransfer
                              ? Icons.chevron_right_rounded
                              : Icons.add_circle_outline_rounded,
                          color: AppColors.iconBrand,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageWidget(ProductCatalogItemDrift product) {
    if (product.imagenLocal != null &&
        File(product.imagenLocal!).existsSync()) {
      return Image.file(File(product.imagenLocal!), fit: BoxFit.cover);
    }
    if (product.imagenUrl != null && product.imagenUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: product.imagenUrl!,
        fit: BoxFit.cover,
        placeholder: (context, url) => _buildPlaceholder(),
        errorWidget: (context, url, error) => _buildPlaceholder(),
      );
    }
    return _buildPlaceholder();
  }

  Widget _buildPlaceholder() {
    return const Center(
      child: Icon(
        Icons.checkroom_outlined,
        size: 40,
        color: AppColors.iconMuted,
      ),
    );
  }

  Future<void> _onProductSelected(ProductWithStock item) async {
    final product = item.item;
    if (widget.mode == ProductSelectionMode.entry) {
      final result = await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          builder: (context) => ProductDetailEntryScreen(
            productId: product.id,
            categoriaId: product.categoriaId ?? '',
            preferredBarcode: _scannedBarcode == product.sku
                ? _scannedBarcode
                : null,
          ),
        ),
      );
      if (result != null && mounted) {
        Navigator.pop(context, result);
      }
      return;
    }

    final repo = ref.read(inventarioRepositoryProvider);
    final variantes = await repo.getVariantsWithStock(
      product.id,
      widget.originWarehouseId!,
    );
    if (!mounted) return;

    if (variantes.isNotEmpty) {
      final seleccion = await showModalBottomSheet<List<Map<String, dynamic>>>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (ctx) =>
            _VariantSelectorSheet(variantes: variantes, product: product),
      );

      if (seleccion != null && seleccion.isNotEmpty && mounted) {
        Navigator.pop(context, seleccion);
      }
      return;
    }

    Navigator.pop(context, [
      {
        'productId': product.id,
        'productVariantId': product.variante?.id,
        'name': product.nombre,
        'qr': product.sku,
        'size': product.talla ?? 'General',
        'cantidad': 1.0,
        'price': product.precioVenta,
        'cost': item.costoPromedio,
        'availableStock': item.cantidad,
        'image': product.imagenUrl,
      },
    ]);
  }

  Future<void> _handleUnknownBarcode(String barcode) async {
    if (!mounted) return;
    final action = await showModalBottomSheet<_UnknownBarcodeAction>(
      context: context,
      builder: (context) => _UnknownBarcodeSheet(barcode: barcode),
    );
    if (!mounted || action == null) return;

    switch (action) {
      case _UnknownBarcodeAction.create:
        final result = await Navigator.push<Map<String, dynamic>>(
          context,
          MaterialPageRoute(
            builder: (context) => ProductCreateScreen(initialBarcode: barcode),
          ),
        );
        if (!mounted || result == null) return;
        await _openProductEntryFromBarcode(
          productId: result['productId'] as String,
          categoriaId: result['categoriaId'] as String?,
          barcode: barcode,
        );
        return;
      case _UnknownBarcodeAction.assign:
        final product = await showModalBottomSheet<ProductCatalogItemDrift>(
          context: context,
          isScrollControlled: true,
          builder: (context) => const _ProductPickerSheet(),
        );
        if (!mounted || product == null) return;
        try {
          final repo = ref.read(inventarioRepositoryProvider);
          await repo.asignarCodigoAProducto(
            productId: product.id,
            barcode: barcode,
          );
          await _openProductEntryFromBarcode(
            productId: product.id,
            categoriaId: product.categoriaId,
            barcode: barcode,
          );
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$e'),
              backgroundColor: AppColors.textDanger,
            ),
          );
        }
        return;
    }
  }

  Future<void> _openProductEntryFromBarcode({
    required String productId,
    required String? categoriaId,
    required String barcode,
  }) async {
    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => ProductDetailEntryScreen(
          productId: productId,
          categoriaId: categoriaId ?? '',
          preferredBarcode: barcode,
        ),
      ),
    );
    if (result != null && mounted) {
      Navigator.pop(context, result);
    }
  }
}

enum _UnknownBarcodeAction { create, assign }

class _UnknownBarcodeSheet extends StatelessWidget {
  final String barcode;

  const _UnknownBarcodeSheet({required this.barcode});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Código no registrado', style: AppTypography.h3),
            const SizedBox(height: 4),
            Text(
              barcode,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            DsListRow(
              key: const Key('ps_unknown_crear'),
              title: 'Crear producto nuevo',
              subtitle: 'El código queda como su SKU',
              leading: const DsIconTile(Icons.add_box_outlined),
              onTap: () => Navigator.pop(context, _UnknownBarcodeAction.create),
            ),
            const SizedBox(height: 8),
            DsListRow(
              key: const Key('ps_unknown_asignar'),
              title: 'Asignar a un producto existente',
              subtitle: 'Le agrega este código',
              leading: const DsIconTile(Icons.link_rounded, tone: DsTone.info),
              onTap: () => Navigator.pop(context, _UnknownBarcodeAction.assign),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductPickerSheet extends ConsumerStatefulWidget {
  const _ProductPickerSheet();

  @override
  ConsumerState<_ProductPickerSheet> createState() =>
      _ProductPickerSheetState();
}

class _ProductPickerSheetState extends ConsumerState<_ProductPickerSheet> {
  final TextEditingController _filterCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(listaProductosProvider);

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Elige el producto', style: AppTypography.h3),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _filterCtrl,
                    autofocus: true,
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      hintText: 'Buscar por nombre o SKU',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: productsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => Padding(
                  padding: const EdgeInsets.all(20),
                  child: DsBanner(
                    title: 'No se pudieron cargar los productos',
                    message: '$err',
                    tone: DsTone.danger,
                  ),
                ),
                data: (products) {
                  final filtered = products.where((product) {
                    return product.nombre.toLowerCase().contains(_query) ||
                        product.sku.toLowerCase().contains(_query);
                  }).toList();

                  if (filtered.isEmpty) {
                    return const DsEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Sin resultados',
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final product = filtered[index];
                      return DsListRow(
                        title: product.nombre,
                        subtitle: product.sku,
                        onTap: () => Navigator.pop(context, product),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VariantSelectorSheet extends StatefulWidget {
  final List<Map<String, dynamic>> variantes;
  final ProductCatalogItemDrift product;

  const _VariantSelectorSheet({required this.variantes, required this.product});

  @override
  State<_VariantSelectorSheet> createState() => _VariantSelectorSheetState();
}

class _VariantSelectorSheetState extends State<_VariantSelectorSheet> {
  final Map<String, double> _quantities = {};

  @override
  void initState() {
    super.initState();
    final grouped = _groupVariants();
    for (final key in grouped.keys) {
      _quantities[key] = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _groupVariants();
    final totalUnits = _quantities.values.fold<double>(0, (s, q) => s + q);

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '¿Cuántas de cada talla?',
                          style: AppTypography.h3,
                        ),
                        Text(
                          widget.product.nombre,
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                itemCount: grouped.keys.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final key = grouped.keys.elementAt(index);
                  final items = grouped[key]!;
                  final parts = key.split('_#_');
                  final talla = parts[0];
                  final costoGrp = double.tryParse(parts[1]) ?? 0.0;
                  final precioGrp = double.tryParse(parts[2]) ?? 0.0;
                  double totalStock = 0;
                  for (final i in items) {
                    totalStock += (i['cantidad'] as num).toDouble();
                  }
                  final currentQty = _quantities[key] ?? 0.0;
                  final hasStock = totalStock > 0;

                  return DsCard(
                    key: Key('ps_var_$index'),
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(talla, style: AppTypography.titleSmall),
                              Text(
                                'Venta ${Money.format(precioGrp)} · costo ${Money.format(costoGrp)}',
                                style: AppTypography.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              Text(
                                hasStock
                                    ? '${totalStock.toInt()} disponibles'
                                    : 'Agotado',
                                style: AppTypography.bodySmall.copyWith(
                                  color: hasStock
                                      ? AppColors.textSuccess
                                      : AppColors.textDanger,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (hasStock) ...[
                          IconButton.outlined(
                            tooltip: 'Quitar uno',
                            icon: const Icon(Icons.remove_rounded),
                            onPressed: currentQty > 0
                                ? () => setState(
                                    () => _quantities[key] = currentQty - 1,
                                  )
                                : null,
                          ),
                          SizedBox(
                            width: 36,
                            child: Text(
                              currentQty.toInt().toString(),
                              textAlign: TextAlign.center,
                              style: AppTypography.titleMedium,
                            ),
                          ),
                          IconButton.outlined(
                            tooltip: 'Agregar uno',
                            icon: const Icon(Icons.add_rounded),
                            onPressed: currentQty < totalStock
                                ? () => setState(
                                    () => _quantities[key] = currentQty + 1,
                                  )
                                : null,
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.borderDefault)),
              ),
              child: FilledButton(
                key: const Key('ps_var_agregar'),
                onPressed: totalUnits > 0 ? _confirmSelection : null,
                child: Text(
                  totalUnits > 0
                      ? 'Agregar ${totalUnits.toInt()} ${totalUnits == 1 ? 'unidad' : 'unidades'}'
                      : 'Elige al menos una',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, List<Map<String, dynamic>>> _groupVariants() {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final v in widget.variantes) {
      final talla = (v['talla'] as String?) ?? 'U';
      final costo =
          ((v['costoPromedio'] ?? v['costo']) as num?)?.toDouble() ?? 0.0;
      final precioEspecifico =
          ((v['precioEspecifico']) as num?)?.toDouble() ?? 0.0;
      final precioFallback = ((v['precio']) as num?)?.toDouble() ?? 0.0;
      final precio = precioEspecifico > 0
          ? precioEspecifico
          : precioFallback > 0
          ? precioFallback
          : widget.product.precioVenta;
      final key = '${talla}_#_${costo}_#_$precio';
      grouped.putIfAbsent(key, () => []).add(v);
    }
    return grouped;
  }

  void _confirmSelection() {
    final seleccionados = <Map<String, dynamic>>[];
    final grouped = _groupVariants();
    grouped.forEach((key, items) {
      var qtyNeeded = _quantities[key] ?? 0.0;
      if (qtyNeeded <= 0) return;
      for (final item in items) {
        if (qtyNeeded <= 0) break;
        final stockItem = (item['cantidad'] as num).toDouble();
        if (stockItem <= 0) continue;
        final toTake = qtyNeeded > stockItem ? stockItem : qtyNeeded;
        seleccionados.add({
          'productId': widget.product.id,
          'productVariantId': item['varianteId'],
          'name': widget.product.nombre,
          'qr': item['sku'],
          'size': item['talla'],
          'cantidad': toTake,
          'availableStock': stockItem,
          'cost':
              ((item['costoPromedio'] ?? item['costo']) as num?)?.toDouble() ??
              0.0,
          'price':
              ((item['precioEspecifico'] ?? item['precio']) as num?)
                  ?.toDouble() ??
              widget.product.precioVenta,
          'image': widget.product.imagenUrl,
        });
        qtyNeeded -= toTake;
      }
    });
    Navigator.pop(context, seleccionados);
  }
}
