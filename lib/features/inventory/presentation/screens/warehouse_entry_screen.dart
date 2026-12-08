import 'package:flutter/material.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/models/product_catalog_models.dart';
import 'package:inventario_v2/core/db/exceptions/dao_exceptions.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/inventario_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/producto_provider.dart';
import 'package:inventario_v2/features/inventory/domain/use_cases/registrar_entrada_use_case.dart';

import 'barcode_capture_screen.dart';
import 'product_create_screen.dart';
import 'product_detail_entry_screen.dart';
import 'product_selection_screen.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/warehouse_entry_draft_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/utils/money.dart';

class WarehouseEntryScreen extends ConsumerStatefulWidget {
  final String bodegaId;

  const WarehouseEntryScreen({super.key, required this.bodegaId});

  @override
  ConsumerState<WarehouseEntryScreen> createState() =>
      _WarehouseEntryScreenState();
}

class _WarehouseEntryScreenState extends ConsumerState<WarehouseEntryScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Entrada de mercadería',
          subtitle: _bodegaNombre ?? 'Ingreso de mercadería',
          showBackButton: true,
          actions: [
            IconButton(
              key: const Key('we_scan_bar'),
              tooltip: 'Escanear código',
              icon: const Icon(Icons.qr_code_scanner_rounded),
              onPressed: _openScanner,
            ),
            PopupMenuButton<String>(
              key: const Key('we_mas'),
              tooltip: 'Más opciones',
              onSelected: (v) {
                if (v == 'nuevo') _createNewProduct();
                if (v == 'vaciar') _confirmClearDraft();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: 'nuevo',
                  child: Text('Crear producto nuevo'),
                ),
                PopupMenuItem(value: 'vaciar', child: Text('Vaciar entrada')),
              ],
            ),
          ],
        );
  }

  String? _bodegaNombre;

  void _syncBodega(String? nombre) {
    if (nombre == null || nombre == _bodegaNombre) return;
    _bodegaNombre = nombre;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  final TextEditingController _descriptionCtrl = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _focusDescripcion = FocusNode();

  bool _isLoading = false;
  bool _isLoadingProduct = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final draft = ref.read(warehouseEntryDraftProvider(widget.bodegaId));
      if (draft.description.isNotEmpty) {
        _descriptionCtrl.text = draft.description;
      }
    });
    _descriptionCtrl.addListener(() {
      ref
          .read(warehouseEntryDraftProvider(widget.bodegaId).notifier)
          .updateDescription(_descriptionCtrl.text);
    });
  }

  double _totalInvestment(List<Map<String, dynamic>> orderLines) =>
      orderLines.fold(0.0, (sum, item) {
        final cost = (item['cost'] as num?)?.toDouble() ?? 0.0;
        final qty = ((item['items'] as List?)?.length ?? 0).toDouble();
        return sum + (cost * qty);
      });

  int _totalItemsCount(List<Map<String, dynamic>> orderLines) => orderLines
      .fold(0, (sum, item) => sum + ((item['items'] as List?)?.length ?? 0));

  @override
  void dispose() {
    _descriptionCtrl.dispose();
    _searchController.dispose();
    _focusDescripcion.dispose();
    super.dispose();
  }

  Future<void> _saveEntireOrderToDB(
    List<Map<String, dynamic>> orderLines,
  ) async {
    final descripcion = _descriptionCtrl.text.trim().isEmpty
        ? 'Ingreso de inventario'
        : _descriptionCtrl.text.trim();

    setState(() => _isLoading = true);

    try {
      final registrarEntrada = ref.read(registrarEntradaUseCaseProvider);

      await registrarEntrada.ejecutar(
        bodegaId: widget.bodegaId,
        descripcion: descripcion,
        orderLines: orderLines,
      );

      if (!mounted) return;
      ref.read(warehouseEntryDraftProvider(widget.bodegaId).notifier).clear();
      _descriptionCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Entrada de inventario registrada con exito'),
          backgroundColor: AppColors.textSuccess,
        ),
      );
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_inventoryErrorMessage(e)),
          backgroundColor: AppColors.iconDanger,
          duration: const Duration(seconds: 4),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _inventoryErrorMessage(Object error) {
    return switch (error) {
      WarehouseNotFoundException(:final message) => message,
      ContextoInvalidoException(:final message) => message,
      DaoException(:final message) => message,
      _ => 'Error al guardar: $error',
    };
  }

  Future<void> _confirmClearDraft() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Vaciar la entrada?'),
        content: const Text(
          'Se quitarán todos los productos y la descripción. No se guarda nada.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.textDanger),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      ref.read(warehouseEntryDraftProvider(widget.bodegaId).notifier).clear();
      _descriptionCtrl.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncBodega(
      ref.watch(bodegaByIdProvider(widget.bodegaId)).valueOrNull?.nombre,
    );
    final draftState = ref.watch(warehouseEntryDraftProvider(widget.bodegaId));
    final orderLines = draftState.orderLines;
    final units = _totalItemsCount(orderLines);
    final total = _totalInvestment(orderLines);

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      bottomNavigationBar: SafeArea(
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
                      '$units ${units == 1 ? 'unidad' : 'unidades'} · costo total',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money.format(total),
                        key: const Key('we_total'),
                        style: AppTypography.h3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                key: const Key('we_finalizar'),
                onPressed: (orderLines.isEmpty || _isLoading)
                    ? null
                    : () => _saveEntireOrderToDB(orderLines),
                child: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Finalizar entrada'),
              ),
            ],
          ),
        ),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Text('Referencia (opcional)', style: AppTypography.titleSmall),
              const SizedBox(height: 8),
              TextField(
                key: const Key('we_referencia'),
                controller: _descriptionCtrl,
                focusNode: _focusDescripcion,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  hintText: 'Ej. Compra semanal · Proveedor',
                  prefixIcon: const Icon(Icons.receipt_long_outlined),
                  filled: true,
                  fillColor: AppColors.bgSurface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.borderDefault,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppColors.borderDefault,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Productos (${orderLines.length})',
                      style: AppTypography.titleMedium,
                    ),
                  ),
                  TextButton(
                    key: const Key('we_agregar'),
                    onPressed: _isLoading
                        ? null
                        : _selectProductAndStartScanning,
                    child: const Text('+ Agregar'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (orderLines.isNotEmpty) ...[
                DsCard(
                  key: const Key('we_lineas'),
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < orderLines.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: AppColors.borderDefault,
                          ),
                        _buildOrderLine(i, orderLines),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _buildSearchRow(),
              if (orderLines.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text(
                    'Escanea un código o busca un producto para empezar. ¿No existe? Créalo desde el menú ⋮.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
          if (_isLoading)
            const ModalBarrier(dismissible: false, color: Color(0x33000000)),
        ],
      ),
    );
  }

  Widget _buildSearchRow() {
    return Row(
      children: [
        Expanded(
          child: SearchAnchor(
            builder: (context, controller) {
              return SearchBar(
                key: const Key('we_search'),
                controller: controller,
                hintText: 'Buscar o escanear para agregar',
                leading: const Icon(
                  Icons.search_rounded,
                  color: AppColors.textSecondary,
                ),
                elevation: const WidgetStatePropertyAll(0.0),
                backgroundColor: const WidgetStatePropertyAll(
                  AppColors.bgSurfaceMuted,
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                constraints: const BoxConstraints(minHeight: 48),
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 16),
                ),
                onTap: () => controller.openView(),
                onChanged: (_) => controller.openView(),
                trailing: [
                  if (_isLoadingProduct)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              );
            },
            suggestionsBuilder: (context, controller) async {
              final query = controller.text.trim();
              final repo = ref.read(inventarioRepositoryProvider);
              final productos = await repo.searchCatalogItems(
                query,
                widget.bodegaId,
              );
              if (productos.isEmpty) {
                return [
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: DsEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Sin resultados',
                    ),
                  ),
                ];
              }
              return productos.map((item) {
                final producto = item.producto;
                return ListTile(
                  leading: const DsIconTile(Icons.inventory_2_outlined),
                  title: Text(producto.nombre, style: AppTypography.titleSmall),
                  subtitle: Text(
                    '${producto.codigoPersonalizado ?? 'Sin código'} · stock ${item.stock.toStringAsFixed(0)} · ${Money.format(item.precioVenta)}',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  onTap: () {
                    controller.closeView('');
                    FocusScope.of(context).unfocus();
                    _goToProductDetail(
                      productId: producto.id,
                      categoriaId: producto.categoriaId,
                      preferredBarcode: producto.codigoPersonalizado,
                    );
                  },
                );
              });
            },
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filled(
          key: const Key('we_scan'),
          tooltip: 'Escanear código',
          style: IconButton.styleFrom(
            fixedSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          onPressed: _isLoading || _isLoadingProduct ? null : _openScanner,
          icon: const Icon(Icons.qr_code_scanner_rounded),
        ),
      ],
    );
  }

  /// "S ×3 · M ×3" en el orden en que se agregaron las tallas.
  static String _sizesSummary(List items) {
    final counts = <String, int>{};
    for (final item in items) {
      final size = (item as Map)['size']?.toString() ?? '';
      if (size.isEmpty) continue;
      counts[size] = (counts[size] ?? 0) + 1;
    }
    return counts.entries.map((e) => '${e.key} ×${e.value}').join(' · ');
  }

  Widget _buildOrderLine(int index, List<Map<String, dynamic>> orderLines) {
    final line = orderLines[index];
    final items = (line['items'] as List?) ?? const [];
    final qty = items.length;
    final cost = (line['cost'] as num?)?.toDouble() ?? 0.0;
    final sizes = _sizesSummary(items);

    return Dismissible(
      key: Key('we_line_$index'),
      direction: _isLoading
          ? DismissDirection.none
          : DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: AppColors.bgDangerSubtle,
        child: const Icon(
          Icons.delete_outline_rounded,
          color: AppColors.iconDanger,
        ),
      ),
      onDismissed: (_) => ref
          .read(warehouseEntryDraftProvider(widget.bodegaId).notifier)
          .removeOrderLine(index),
      child: InkWell(
        onTap: _isLoading
            ? null
            : () => _editExistingProduct(index, orderLines),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.bgSurfaceMuted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.checkroom_outlined,
                  size: 20,
                  color: AppColors.iconMuted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line['productName']?.toString() ?? 'Producto',
                      style: AppTypography.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (sizes.isNotEmpty) sizes,
                        'costo ${Money.format(cost)}',
                      ].join(' · '),
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    Money.format(cost * qty),
                    style: AppTypography.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$qty und',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _selectProductAndStartScanning() async {
    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) =>
            const ProductSelectionScreen(mode: ProductSelectionMode.entry),
      ),
    );

    if (result is Map<String, dynamic>) {
      ref
          .read(warehouseEntryDraftProvider(widget.bodegaId).notifier)
          .addOrderLine(result);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Se agregaron ${((result['items'] as List?)?.length ?? 0)} unidades',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _editExistingProduct(
    int index,
    List<Map<String, dynamic>> orderLines,
  ) async {
    final line = orderLines[index];
    final existingItems = ((line['items'] as List?) ?? const [])
        .map((item) => Map<String, String>.from(item as Map))
        .toList();

    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => ProductDetailEntryScreen(
          productId: line['productId'] as String,
          categoriaId: (line['categoriaId'] as String?) ?? '',
          initialCost: (line['cost'] as num?)?.toDouble() ?? 0.0,
          initialPrice: (line['price'] as num?)?.toDouble() ?? 0.0,
          initialItems: existingItems,
        ),
      ),
    );

    if (result is Map<String, dynamic>) {
      ref
          .read(warehouseEntryDraftProvider(widget.bodegaId).notifier)
          .updateOrderLine(index, result);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Lote actualizado')));
    }
  }

  Future<void> _openScanner() async {
    final code = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (context) => const BarcodeCaptureScreen()),
    );
    if (code is String) {
      await _handleScannedProduct(code);
    }
  }

  Future<void> _handleScannedProduct(String rawSku) async {
    final sku = rawSku.trim().replaceAll(RegExp(r'[\x00-\x1F\x7F]'), '');
    if (sku.isEmpty) return;

    setState(() => _isLoadingProduct = true);
    try {
      final repository = ref.read(inventarioRepositoryProvider);
      final product = await repository.buscarProductoPorCodigoONombre(sku);

      if (product == null) {
        await _handleUnknownBarcode(sku);
        return;
      }

      await _goToProductDetail(
        productId: product.productId,
        categoriaId: product.categoriaId,
        preferredBarcode: product.sku == sku ? sku : null,
      );
    } finally {
      if (mounted) setState(() => _isLoadingProduct = false);
    }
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
        await _createProductFromBarcode(barcode);
        return;
      case _UnknownBarcodeAction.assign:
        await _assignBarcodeToExistingProduct(barcode);
        return;
    }
  }

  Future<void> _createNewProduct() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (context) => const ProductCreateScreen()),
    );
    if (!mounted || result == null) return;

    await _goToProductDetail(
      productId: result['productId'] as String,
      categoriaId: result['categoriaId'] as String?,
    );
  }

  Future<void> _createProductFromBarcode(String barcode) async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (context) => ProductCreateScreen(initialBarcode: barcode),
      ),
    );
    if (!mounted || result == null) return;

    await _goToProductDetail(
      productId: result['productId'] as String,
      categoriaId: result['categoriaId'] as String?,
      preferredBarcode: barcode,
    );
  }

  Future<void> _assignBarcodeToExistingProduct(String barcode) async {
    final product = await showModalBottomSheet<ProductCatalogItemDrift>(
      context: context,
      isScrollControlled: true,
      builder: (context) => const _ProductPickerSheet(),
    );
    if (!mounted || product == null) return;

    try {
      final repository = ref.read(inventarioRepositoryProvider);
      await repository.asignarCodigoAProducto(
        productId: product.id,
        barcode: barcode,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Codigo asignado a ${product.nombre}'),
          backgroundColor: AppColors.textSuccess,
        ),
      );
      await _goToProductDetail(
        productId: product.id,
        categoriaId: product.categoriaId,
        preferredBarcode: barcode,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_inventoryErrorMessage(e)),
          backgroundColor: AppColors.iconDanger,
        ),
      );
    }
  }

  Future<void> _goToProductDetail({
    required String productId,
    required String? categoriaId,
    String? preferredBarcode,
  }) async {
    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => ProductDetailEntryScreen(
          productId: productId,
          categoriaId: categoriaId ?? '',
          preferredBarcode: preferredBarcode,
        ),
      ),
    );

    if (result is Map<String, dynamic>) {
      ref
          .read(warehouseEntryDraftProvider(widget.bodegaId).notifier)
          .addOrderLine(result);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Se agregaron ${((result['items'] as List?)?.length ?? 0)} unidades',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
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
