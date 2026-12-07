import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/inventario_provider.dart';
import 'package:inventario_v2/features/inventory/data/repositories/inventario_repository.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/warehouse_inventory_provider.dart'
    show warehouseInventoryProvider;
import 'package:inventario_v2/features/inventory/presentation/screens/barcode_capture_screen.dart';
import 'package:inventario_v2/features/sales/presentation/cash_register_screen.dart';
import 'package:inventario_v2/features/sales/presentation/checkout_screen.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/money.dart';

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen> with AppBarConfigMixin {
  final List<Map<String, dynamic>> _cart = [];
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Nueva venta',
          showBackButton: true,
          actions: [
            IconButton(
              key: const Key('pos_vaciar'),
              onPressed: _clearCart,
              tooltip: 'Vaciar carrito',
              icon: const Icon(Icons.remove_shopping_cart_outlined),
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(
        () => _searchQuery = _searchController.text.trim().toLowerCase(),
      );
    });
    Future.microtask(configureAppBar);
  }

  @override
  void dispose() {
    _successOverlay?.remove();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  double get _subtotal => _cart.fold(
    0.0,
    (sum, item) =>
        sum +
        (((item['price'] as num?)?.toDouble() ?? 0.0) *
            ((item['qty'] as num?)?.toDouble() ?? 0.0)),
  );

  double get _total => _subtotal;

  int get _units =>
      _cart.fold(0, (sum, item) => sum + ((item['qty'] as num?)?.toInt() ?? 0));

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(dashboardProvider);

    return dashboardAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            tone: DsTone.danger,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar la caja',
            message: '$e',
          ),
        ),
      ),
      data: (dashboardState) {
        if (dashboardState.cajaAbierta == null) {
          return Scaffold(
            backgroundColor: AppColors.bgCanvas,
            body: DsEmptyState(
              icon: Icons.point_of_sale_rounded,
              title: 'La caja está cerrada',
              description: 'Abre la caja del turno para registrar ventas.',
              actionLabel: 'Abrir caja',
              onAction: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const CashRegisterScreen()),
              ),
            ),
          );
        }

        final selectedBodega = ref.watch(selectedBodegaProvider);
        if (selectedBodega == null) {
          return const _BodegaSelectorView();
        }

        final inventoryAsync = ref.watch(
          warehouseInventoryProvider(selectedBodega.serverId),
        );

        return inventoryAsync.when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (e, _) => Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: DsBanner(
                tone: DsTone.danger,
                icon: Icons.error_outline_rounded,
                title: 'No pudimos cargar los productos',
                message: '$e',
              ),
            ),
          ),
          data: (items) {
            final groupedProducts = _buildGroupedProducts(items);
            final filteredProducts =
                groupedProducts.where((item) {
                    if (_searchQuery.isEmpty) return true;
                    return item.nombre.toLowerCase().contains(_searchQuery) ||
                        item.skus.any(
                          (sku) => sku.toLowerCase().contains(_searchQuery),
                        );
                  }).toList()
                  // Primero lo que se puede vender; lo agotado queda al final.
                  ..sort((a, b) {
                    final aOut = a.stock <= 0 ? 1 : 0;
                    final bOut = b.stock <= 0 ? 1 : 0;
                    return aOut - bOut;
                  });

            return Scaffold(
              backgroundColor: AppColors.bgCanvas,
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          button: true,
                          label:
                              'Cambiar bodega, actual ${selectedBodega.nombre}',
                          child: InkWell(
                            key: const Key('pos_cambiar_bodega'),
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              setState(_cart.clear);
                              ref.read(selectedBodegaProvider.notifier).state =
                                  null;
                            },
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.warehouse_outlined,
                                    size: 18,
                                    color: AppColors.iconBrand,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      'Vendiendo desde ${selectedBodega.nombre}',
                                      style: AppTypography.labelMedium.copyWith(
                                        color: AppColors.textBrand,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const Icon(
                                    Icons.expand_more_rounded,
                                    size: 20,
                                    color: AppColors.iconBrand,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextField(
                          key: const Key('pos_search'),
                          controller: _searchController,
                          focusNode: _searchFocusNode,
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _handleScannedProduct(items),
                          decoration: InputDecoration(
                            hintText: 'Buscar o escanear producto',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: IconButton(
                              key: const Key('pos_scan'),
                              tooltip: 'Escanear código',
                              onPressed: () => _openBarcodeScanner(items),
                              icon: const Icon(Icons.qr_code_scanner_rounded),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: filteredProducts.isEmpty
                        ? DsEmptyState(
                            icon: _searchQuery.isEmpty
                                ? Icons.inventory_2_outlined
                                : Icons.search_off_rounded,
                            title: _searchQuery.isEmpty
                                ? 'No hay productos en esta bodega'
                                : 'Sin coincidencias',
                            description: _searchQuery.isEmpty
                                ? null
                                : 'Prueba con otro nombre o código.',
                          )
                        : LayoutBuilder(
                            builder: (context, c) {
                              final scale = MediaQuery.textScalerOf(
                                context,
                              ).scale(1);
                              final columns = c.maxWidth >= 600
                                  ? 3
                                  : (c.maxWidth < 340 || scale > 1.5 ? 1 : 2);
                              return GridView.builder(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  16,
                                ),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisExtent: 96 + 64 * scale,
                                      crossAxisSpacing: 12,
                                      mainAxisSpacing: 12,
                                    ),
                                itemCount: filteredProducts.length,
                                itemBuilder: (context, index) {
                                  final product = filteredProducts[index];
                                  return _ProductGridCard(
                                    product: product,
                                    onTap: () => _showProductModal(
                                      product.productoId,
                                      product.nombre,
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
              bottomNavigationBar: _cart.isEmpty
                  ? null
                  : _CartBar(
                      lines: _cart.length,
                      units: _units,
                      total: _total,
                      onTap: _showCartDetails,
                    ),
            );
          },
        );
      },
    );
  }

  List<_GroupedInventoryItem> _buildGroupedProducts(List<InventarioDTO> items) {
    final grouped = <String, _GroupedInventoryItem>{};

    for (final item in items) {
      final existing = grouped[item.productoId];
      if (existing == null) {
        grouped[item.productoId] = _GroupedInventoryItem.fromDto(item);
      } else {
        grouped[item.productoId] = existing.merge(item);
      }
    }

    final result = grouped.values.toList()
      ..sort(
        (a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()),
      );
    return result;
  }

  Future<void> _openBarcodeScanner(List<InventarioDTO> inventoryItems) async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const BarcodeCaptureScreen()),
    );
    if (code == null || code.isEmpty) {
      _searchFocusNode.requestFocus();
      return;
    }
    _searchController.text = code;
    await _processScannedCode(code, inventoryItems);
  }

  Future<void> _processScannedCode(
    String code,
    List<InventarioDTO> inventoryItems,
  ) async {
    final repo = ref.read(inventarioRepositoryProvider);
    final lookup = await repo.buscarProductoPorCodigoONombre(code);
    if (lookup == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se encontró un producto con ese código'),
        ),
      );
      return;
    }
    await _showProductModal(lookup.productId, lookup.nombre);
  }

  Future<void> _handleScannedProduct(List<InventarioDTO> inventoryItems) async {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return;

    final exactMatches = inventoryItems.where((item) {
      return item.sku.toLowerCase() == query ||
          item.nombre.toLowerCase() == query ||
          '${item.nombre} ${item.talla}'.toLowerCase() == query;
    }).toList();

    if (exactMatches.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se encontro un producto con ese codigo o nombre.'),
        ),
      );
      return;
    }

    if (exactMatches.length == 1) {
      final item = exactMatches.first;
      final success = _addToCart(
        productId: item.productoId,
        variantId: item.varianteId,
        sku: item.sku,
        name: item.nombre,
        size: item.talla,
        color: item.color,
        price: item.precio,
        qty: 1,
        stock: item.stock,
      );
      if (success) {
        _searchController.clear();
        _searchFocusNode.requestFocus();
        _showSuccessSnackbar(item.nombre);
      }
      return;
    }

    await _showProductModal(
      exactMatches.first.productoId,
      exactMatches.first.nombre,
    );
  }

  Future<void> _showProductModal(String productId, String productName) async {
    final selectedBodega = ref.read(selectedBodegaProvider);
    if (selectedBodega == null) return;

    final repo = ref.read(inventarioRepositoryProvider);
    final variants = await repo.getVariantsWithStock(
      productId,
      selectedBodega.serverId,
    );

    if (!mounted) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ProductDetailModal(
        productName: productName,
        variants: variants,
        onAddToCart: (variant, qty) {
          Navigator.pop(context);
          final success = _addToCart(
            productId: productId,
            variantId: variant['varianteId']?.toString(),
            sku: variant['sku']?.toString() ?? productId,
            name: productName,
            size: variant['talla']?.toString() ?? 'General',
            color: variant['color']?.toString(),
            price: (variant['precio'] as num?)?.toDouble() ?? 0.0,
            qty: qty,
            stock: (variant['stock'] as num?)?.toDouble() ?? 0.0,
          );
          if (success) {
            _searchController.clear();
            _searchFocusNode.requestFocus();
            _showSuccessSnackbar(productName);
          }
        },
      ),
    );
  }

  bool _addToCart({
    required String productId,
    required String? variantId,
    required String sku,
    required String name,
    required String size,
    required String? color,
    required double price,
    required int qty,
    required double stock,
  }) {
    final existingIndex = _cart.indexWhere(
      (item) => item['variantId'] == variantId && item['id'] == productId,
    );

    if (existingIndex >= 0) {
      final currentQty = (_cart[existingIndex]['qty'] as num?)?.toInt() ?? 0;
      if (currentQty + qty > stock) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Stock insuficiente para $name ($size).'),
            backgroundColor: AppColors.bgDanger,
          ),
        );
        return false;
      }

      setState(() {
        _cart[existingIndex]['qty'] = currentQty + qty;
      });
      return true;
    }

    if (qty > stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Stock insuficiente para $name ($size).'),
          backgroundColor: AppColors.bgDanger,
        ),
      );
      return false;
    }

    setState(() {
      _cart.add({
        'id': productId,
        'variantId': variantId,
        'sku': sku,
        'name': name,
        'size': size,
        'color': color,
        'price': price,
        'qty': qty,
        'stock': stock,
      });
    });
    return true;
  }

  OverlayEntry? _successOverlay;

  void _showSuccessSnackbar(String productName) {
    _successOverlay?.remove();
    _successOverlay = null;

    final overlay = Overlay.of(context);
    final overlayEntry = OverlayEntry(
      builder: (context) => Positioned(
        top: MediaQuery.of(context).padding.top + kToolbarHeight + 10,
        left: 20,
        right: 20,
        child: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.bgInverse,
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.green100),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '$productName agregado al carrito',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    _successOverlay = overlayEntry;
    overlay.insert(overlayEntry);

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _successOverlay == overlayEntry) {
        _successOverlay?.remove();
        _successOverlay = null;
      }
    });
  }

  void _showCartDetails() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CheckoutScreen(
          cartItems: _cart,
          subtotal: _subtotal,
          tax: 0.0,
          total: _total,
        ),
      ),
    );

    if (result == true) {
      setState(_cart.clear);
    }
  }

  void _clearCart() => setState(_cart.clear);
}

class _GroupedInventoryItem {
  final String productoId;
  final String nombre;
  final String categoria;
  final String? imagen;
  final double stock;
  final double precioMinimo;
  final List<String> skus;

  const _GroupedInventoryItem({
    required this.productoId,
    required this.nombre,
    required this.categoria,
    required this.imagen,
    required this.stock,
    required this.precioMinimo,
    required this.skus,
  });

  factory _GroupedInventoryItem.fromDto(InventarioDTO item) {
    return _GroupedInventoryItem(
      productoId: item.productoId,
      nombre: item.nombre,
      categoria: item.categoria,
      imagen: item.imagen,
      stock: item.stock,
      precioMinimo: item.precio,
      skus: [item.sku],
    );
  }

  _GroupedInventoryItem merge(InventarioDTO item) {
    return _GroupedInventoryItem(
      productoId: productoId,
      nombre: nombre,
      categoria: categoria,
      imagen: imagen,
      stock: stock + item.stock,
      precioMinimo: item.precio < precioMinimo ? item.precio : precioMinimo,
      skus: [...skus, item.sku],
    );
  }
}

class _CartBar extends StatelessWidget {
  const _CartBar({
    required this.lines,
    required this.units,
    required this.total,
    required this.onTap,
  });

  final int lines;
  final int units;
  final double total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: const BoxDecoration(
          color: AppColors.bgSurface,
          border: Border(top: BorderSide(color: AppColors.borderDefault)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$units ${units == 1 ? 'unidad' : 'unidades'} · $lines ${lines == 1 ? 'producto' : 'productos'}',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      Money.format(total),
                      key: const Key('pos_total'),
                      style: AppTypography.h3.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              key: const Key('pos_cobrar'),
              onPressed: onTap,
              icon: const Icon(Icons.shopping_cart_checkout_rounded),
              label: const Text('Cobrar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductGridCard extends StatelessWidget {
  final _GroupedInventoryItem product;
  final VoidCallback onTap;

  const _ProductGridCard({required this.product, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final hasImage = product.imagen != null && product.imagen!.isNotEmpty;
    final stock = product.stock.truncateToDouble() == product.stock
        ? product.stock.toStringAsFixed(0)
        : product.stock.toStringAsFixed(1);
    final agotado = product.stock <= 0;
    final low = product.stock <= 3;
    return DsCard(
      key: Key('pos_product_${product.productoId}'),
      padding: const EdgeInsets.all(10),
      onTap: onTap,
      semanticLabel:
          '${product.nombre}, desde ${Money.format(product.precioMinimo)}, ${agotado ? 'agotado' : '$stock disponibles'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: double.infinity,
                color: AppColors.bgSurfaceMuted,
                child: hasImage
                    ? Image.network(
                        product.imagen!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.inventory_2_outlined,
                          color: AppColors.iconMuted,
                        ),
                      )
                    : const Icon(
                        Icons.inventory_2_outlined,
                        size: 32,
                        color: AppColors.iconMuted,
                      ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            product.nombre,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.titleSmall.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Money.format(product.precioMinimo),
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.textBrand,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              DsBadge(
                agotado ? 'Agotado' : '$stock uds',
                tone: agotado
                    ? DsTone.danger
                    : (low ? DsTone.warning : DsTone.neutral),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProductDetailModal extends StatefulWidget {
  final String productName;
  final List<Map<String, dynamic>> variants;
  final void Function(Map<String, dynamic> variant, int qty) onAddToCart;

  const _ProductDetailModal({
    required this.productName,
    required this.variants,
    required this.onAddToCart,
  });

  @override
  State<_ProductDetailModal> createState() => _ProductDetailModalState();
}

class _ProductDetailModalState extends State<_ProductDetailModal> {
  int _qty = 1;
  int _selectedIndex = 0;
  late TextEditingController _precioController;

  @override
  void initState() {
    super.initState();
    _selectedIndex = _initialSelectedIndex();
    final initialVariant = widget.variants.isNotEmpty
        ? widget.variants[_selectedIndex]
        : null;
    final initialPrice = initialVariant != null
        ? (initialVariant['precio'] as num?)?.toDouble() ?? 0.0
        : 0.0;
    _precioController = TextEditingController(
      text: initialPrice.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _precioController.dispose();
    super.dispose();
  }

  int _initialSelectedIndex() {
    final firstWithStock = widget.variants.indexWhere(_hasStock);
    return firstWithStock >= 0 ? firstWithStock : 0;
  }

  static double _stockOf(Map<String, dynamic> variant) {
    return (variant['stock'] as num?)?.toDouble() ?? 0.0;
  }

  static bool _hasStock(Map<String, dynamic> variant) {
    return _stockOf(variant) > 0;
  }

  void _onVariantChanged(int index) {
    final stock = _stockOf(widget.variants[index]);
    setState(() {
      _selectedIndex = index;
      final maxQty = stock.toInt();
      if (maxQty > 0 && _qty > maxQty) {
        _qty = maxQty;
      } else if (maxQty <= 0) {
        _qty = 1;
      }
    });
    final price = (widget.variants[index]['precio'] as num?)?.toDouble() ?? 0.0;
    _precioController.text = price.toStringAsFixed(2);
  }

  String _fmtQty(double v) =>
      v.truncateToDouble() == v ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final variants = widget.variants;
    final current = variants.isEmpty ? null : variants[_selectedIndex];
    final currentStock = current == null ? 0.0 : _stockOf(current);
    final canAddCurrent = current != null && currentStock >= _qty;
    final canDec = _qty > 1;
    final canInc = _qty < currentStock.toInt();

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.productName, style: AppTypography.h3),
              if (current != null) ...[
                const SizedBox(height: 4),
                Text(
                  [
                    'SKU ${current['sku']}',
                    if (current['color'] != null) '${current['color']}',
                    '${_fmtQty(currentStock)} disponibles',
                  ].join(' · '),
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (variants.isEmpty)
                const DsBanner(
                  tone: DsTone.warning,
                  icon: Icons.info_outline_rounded,
                  title: 'Este producto no tiene variantes disponibles',
                )
              else ...[
                Text('Talla', style: AppTypography.labelMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: List.generate(variants.length, (index) {
                    final variant = variants[index];
                    final hasStock = _hasStock(variant);
                    final label = variant['talla']?.toString() ?? 'General';
                    return ChoiceChip(
                      key: Key('pos_variant_$index'),
                      label: Text(hasStock ? label : '$label · agotado'),
                      selected: index == _selectedIndex,
                      onSelected: hasStock
                          ? (_) => _onVariantChanged(index)
                          : null,
                    );
                  }),
                ),
              ],
              if (current != null) ...[
                if (currentStock <= 0) ...[
                  const SizedBox(height: 12),
                  const DsBanner(
                    tone: DsTone.danger,
                    icon: Icons.block_rounded,
                    title: 'Esta talla no tiene stock',
                  ),
                ],
                const SizedBox(height: 20),
                TextField(
                  key: const Key('pos_precio'),
                  controller: _precioController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Precio de venta',
                    prefixText: Money.symbol,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text('Cantidad', style: AppTypography.labelMedium),
                    ),
                    IconButton.outlined(
                      key: const Key('pos_qty_menos'),
                      tooltip: 'Quitar uno',
                      onPressed: canDec ? () => setState(() => _qty--) : null,
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        '$_qty',
                        key: const Key('pos_qty'),
                        textAlign: TextAlign.center,
                        style: AppTypography.h3,
                      ),
                    ),
                    IconButton.outlined(
                      key: const Key('pos_qty_mas'),
                      tooltip: 'Agregar uno',
                      onPressed: canInc ? () => setState(() => _qty++) : null,
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),
              FilledButton.icon(
                key: const Key('pos_agregar'),
                onPressed: !canAddCurrent
                    ? null
                    : () {
                        final editedPrice =
                            double.tryParse(_precioController.text) ??
                            (current['precio'] as num?)?.toDouble() ??
                            0.0;
                        widget.onAddToCart({
                          ...current,
                          'precio': editedPrice,
                        }, _qty);
                      },
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: const Text('Agregar al carrito'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BodegaSelectorView extends ConsumerWidget {
  const _BodegaSelectorView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bodegasAsync = ref.watch(bodegaListProvider);

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: bodegasAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            tone: DsTone.danger,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar las bodegas',
            message: '$e',
          ),
        ),
        data: (bodegas) {
          if (bodegas.isEmpty) {
            return const DsEmptyState(
              icon: Icons.warehouse_outlined,
              title: 'No hay bodegas disponibles',
              description: 'Pide a un administrador que te asigne una bodega.',
            );
          }

          if (bodegas.length == 1) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ref.read(selectedBodegaProvider) == null) {
                ref.read(selectedBodegaProvider.notifier).state = bodegas.first;
              }
            });
            return const Center(child: CircularProgressIndicator());
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('¿Desde qué bodega vas a vender?', style: AppTypography.h3),
              const SizedBox(height: 4),
              Text(
                'Solo verás los productos con stock en esa bodega.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              for (final bodega in bodegas) ...[
                DsListRow(
                  key: Key('pos_bodega_${bodega.serverId}'),
                  leading: const DsIconTile(Icons.warehouse_outlined),
                  title: bodega.nombre,
                  onTap: () =>
                      ref.read(selectedBodegaProvider.notifier).state = bodega,
                ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}
