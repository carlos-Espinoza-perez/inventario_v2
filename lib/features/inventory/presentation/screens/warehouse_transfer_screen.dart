import 'package:flutter/material.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/models/inventory_requests.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/exceptions/dao_exceptions.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/inventario_provider.dart';
import 'package:inventario_v2/features/inventory/domain/use_cases/registrar_traslado_use_case.dart';
import 'package:inventario_v2/features/inventory/presentation/screens/barcode_capture_screen.dart';
import 'package:inventario_v2/features/inventory/presentation/screens/product_selection_screen.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/utils/money.dart';

class WarehouseTransferScreen extends ConsumerStatefulWidget {
  final String bodegaOrigenId;

  const WarehouseTransferScreen({super.key, this.bodegaOrigenId = ''});

  @override
  ConsumerState<WarehouseTransferScreen> createState() =>
      _WarehouseTransferScreenState();
}

class _WarehouseTransferScreenState
    extends ConsumerState<WarehouseTransferScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Traslado entre bodegas', showBackButton: true);
  }

  String? _selectedOriginWarehouseId;
  String? _selectedDestinationWarehouseId;
  final List<Map<String, dynamic>> _transferItems = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
    if (widget.bodegaOrigenId.isNotEmpty) {
      _selectedOriginWarehouseId = widget.bodegaOrigenId;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bodegasAsync = ref.watch(bodegaListProvider);
    final units = _transferItems.fold<double>(
      0,
      (s, i) => s + ((i['cantidad'] as num?)?.toDouble() ?? 0),
    );
    final value = _transferItems.fold<double>(
      0,
      (s, i) =>
          s +
          ((i['cantidad'] as num?)?.toDouble() ?? 0) *
              ((i['cost'] as num?)?.toDouble() ?? 0),
    );
    final bodegas = bodegasAsync.value ?? const <Bodega>[];
    final destinationBodegas = _destinationWarehouses(bodegas);
    if (bodegasAsync.hasValue) _syncDestinationSelection(destinationBodegas);
    String? nameOf(String? id) =>
        bodegas.where((b) => b.serverId == id).firstOrNull?.nombre;
    final originName = nameOf(_selectedOriginWarehouseId);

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
                      '${_formatTransferQuantity(units)} ${units == 1 ? 'unidad' : 'unidades'} · valor al costo',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money.format(value),
                        key: const Key('wt_total'),
                        style: AppTypography.h3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                key: const Key('wt_finalizar'),
                onPressed:
                    (_transferItems.isEmpty ||
                        _hasInvalidTransferItems ||
                        _selectedDestinationWarehouseId == null ||
                        _isLoading)
                    ? null
                    : _finalizeTransfer,
                child: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Enviar traslado'),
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
              if (bodegasAsync.isLoading && !bodegasAsync.hasValue)
                const LinearProgressIndicator(minHeight: 2)
              else if (bodegasAsync.hasError && !bodegasAsync.hasValue)
                DsBanner(
                  title: 'No se pudieron cargar las bodegas',
                  message: '${bodegasAsync.error}',
                  tone: DsTone.danger,
                )
              else ...[
                DsCard(
                  key: const Key('wt_ruta'),
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: _RouteEnd(
                          key: const Key('wt_origen'),
                          label: 'DESDE',
                          name: originName,
                          onTap: () => _pickWarehouse(
                            title: 'Desde qué bodega',
                            options: bodegas,
                            selected: _selectedOriginWarehouseId,
                            onPicked: _setOrigin,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('wt_intercambiar'),
                        tooltip: 'Intercambiar origen y destino',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.bgBrandSubtle,
                          foregroundColor: AppColors.iconBrand,
                        ),
                        onPressed: _selectedDestinationWarehouseId == null
                            ? null
                            : _swapWarehouses,
                        icon: const Icon(Icons.swap_horiz_rounded),
                      ),
                      Expanded(
                        child: _RouteEnd(
                          key: const Key('wt_destino'),
                          label: 'HACIA',
                          name: nameOf(_selectedDestinationWarehouseId),
                          onTap: destinationBodegas.isEmpty
                              ? null
                              : () => _pickWarehouse(
                                  title: 'Hacia qué bodega',
                                  options: destinationBodegas,
                                  selected: _selectedDestinationWarehouseId,
                                  onPicked: (id) => setState(
                                    () => _selectedDestinationWarehouseId = id,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (destinationBodegas.isEmpty && bodegas.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const DsBanner(
                    title: 'No hay otra bodega a la cual trasladar',
                    tone: DsTone.warning,
                  ),
                ],
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Productos (${_transferItems.length})',
                      style: AppTypography.titleMedium,
                    ),
                  ),
                  TextButton(
                    key: const Key('wt_seleccionar'),
                    onPressed: _isLoading ? null : _selectProductFromList,
                    child: const Text('+ Agregar'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (_transferItems.isNotEmpty) ...[
                DsCard(
                  key: const Key('wt_lineas'),
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < _transferItems.length; i++) ...[
                        if (i > 0)
                          const Divider(
                            height: 1,
                            indent: 16,
                            endIndent: 16,
                            color: AppColors.borderDefault,
                          ),
                        _TransferItemRow(
                          key: ObjectKey(_transferItems[i]),
                          item: _transferItems[i],
                          originName: originName,
                          onTap: () => _editItem(i),
                          onDelete: () =>
                              setState(() => _transferItems.removeAt(i)),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Row(
                children: [
                  Expanded(
                    child: Material(
                      color: AppColors.bgSurfaceMuted,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        key: const Key('wt_buscar'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: _isLoading ? null : _selectProductFromList,
                        child: SizedBox(
                          height: 48,
                          child: Row(
                            children: [
                              const SizedBox(width: 16),
                              const Icon(
                                Icons.search_rounded,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Buscar o escanear producto',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const Key('wt_escanear'),
                    tooltip: 'Escanear código',
                    style: IconButton.styleFrom(
                      fixedSize: const Size(48, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _isLoading ? null : _scanSingleProduct,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                ],
              ),
              if (_transferItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: Text(
                    'Elige la bodega de origen y agrega lo que vas a mover.',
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

  void _setOrigin(String id) {
    if (id == _selectedOriginWarehouseId) return;
    setState(() {
      _selectedOriginWarehouseId = id;
      if (_selectedDestinationWarehouseId == id) {
        _selectedDestinationWarehouseId = null;
      }
      _transferItems.clear();
    });
  }

  void _swapWarehouses() {
    final origin = _selectedOriginWarehouseId;
    final destination = _selectedDestinationWarehouseId;
    if (destination == null) return;
    final hadItems = _transferItems.isNotEmpty;
    setState(() {
      _selectedOriginWarehouseId = destination;
      _selectedDestinationWarehouseId = origin;
      _transferItems.clear();
    });
    if (hadItems) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Cambió el origen: vuelve a agregar los productos con su stock.',
          ),
        ),
      );
    }
  }

  Future<void> _pickWarehouse({
    required String title,
    required List<Bodega> options,
    required String? selected,
    required ValueChanged<String> onPicked,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.bgSurface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(title, style: AppTypography.h3),
            ),
            for (final b in options)
              ListTile(
                key: Key('wt_bodega_${b.serverId}'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: const Icon(
                  Icons.warehouse_outlined,
                  color: AppColors.iconMuted,
                ),
                title: Text(b.nombre, style: AppTypography.bodyMedium),
                trailing: b.serverId == selected
                    ? const Icon(Icons.check, color: AppColors.iconBrand)
                    : null,
                onTap: () => Navigator.pop(context, b.serverId),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null && mounted) onPicked(picked);
  }

  Future<void> _editItem(int index) async {
    final item = _transferItems[index];
    final remove = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.bgSurface,
      builder: (context) => _TransferItemSheet(item: item),
    );
    if (!mounted) return;
    setState(() {
      if (remove == true) _transferItems.removeAt(index);
    });
  }

  List<Bodega> _destinationWarehouses(List<Bodega> bodegas) {
    final originId = _selectedOriginWarehouseId;
    if (originId == null || originId.isEmpty) return bodegas;

    return bodegas.where((b) => b.serverId != originId).toList();
  }

  void _syncDestinationSelection(List<Bodega> destinationBodegas) {
    final currentDestination = _selectedDestinationWarehouseId;
    final hasCurrent = destinationBodegas.any(
      (b) => b.serverId == currentDestination,
    );

    if (destinationBodegas.isEmpty) {
      if (currentDestination != null) {
        _selectedDestinationWarehouseId = null;
      }
      return;
    }

    if (destinationBodegas.length == 1) {
      final onlyDestination = destinationBodegas.first.serverId;
      if (currentDestination != onlyDestination) {
        _selectedDestinationWarehouseId = onlyDestination;
      }
      return;
    }

    if (!hasCurrent) {
      _selectedDestinationWarehouseId = null;
    }
  }

  Future<void> _scanSingleProduct() async {
    final originWarehouseId = _selectedOriginWarehouseId;
    if (originWarehouseId == null || originWarehouseId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selecciona primero la bodega de origen'),
          backgroundColor: AppColors.textWarning,
        ),
      );
      return;
    }

    final scannedCode = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (context) => const BarcodeCaptureScreen()),
    );

    if (scannedCode is! String) return;

    final normalizedCode = scannedCode.trim().replaceAll(
      RegExp(r'[\x00-\x1F\x7F]'),
      '',
    );
    if (normalizedCode.isEmpty) return;

    final repository = ref.read(inventarioRepositoryProvider);
    final draft = await repository.crearBorradorTrasladoDesdeCodigo(
      query: normalizedCode,
      bodegaOrigenId: originWarehouseId,
    );

    if (draft == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No se encontro stock disponible para el codigo: $normalizedCode',
          ),
          backgroundColor: AppColors.textWarning,
        ),
      );
      return;
    }

    _addTransferDraft(draft);
  }

  Future<void> _selectProductFromList() async {
    final originWarehouseId = _selectedOriginWarehouseId;
    if (originWarehouseId == null || originWarehouseId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Selecciona primero la bodega de origen')),
      );
      return;
    }

    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) => ProductSelectionScreen(
          mode: ProductSelectionMode.transfer,
          originWarehouseId: originWarehouseId,
        ),
      ),
    );

    if (result is List) {
      for (final item in result) {
        _transferItems.add(Map<String, dynamic>.from(item as Map));
      }
      setState(() {});
    } else if (result is Map) {
      setState(() => _transferItems.add(Map<String, dynamic>.from(result)));
    }
  }

  void _addTransferDraft(TransferItemDraft draft) {
    setState(() {
      _transferItems.add({
        'productId': draft.productId,
        'productVariantId': draft.productVariantId,
        'name': draft.nombre,
        'qr': draft.sku,
        'size': draft.size,
        'cost': draft.cost,
        'price': draft.price,
        'cantidad': draft.cantidad,
        'availableStock': draft.availableStock,
      });
    });
  }

  Future<void> _finalizeTransfer() async {
    final originWarehouseId = _selectedOriginWarehouseId;
    final destinationWarehouseId = _selectedDestinationWarehouseId;

    if (originWarehouseId == null || destinationWarehouseId == null) {
      return;
    }

    if (originWarehouseId == destinationWarehouseId) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La bodega origen y destino no pueden ser iguales.'),
          backgroundColor: AppColors.textWarning,
        ),
      );
      return;
    }

    final validationError = _firstTransferValidationError;
    if (validationError != null) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(validationError),
          backgroundColor: AppColors.iconDanger,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final registrarTraslado = ref.read(registrarTrasladoUseCaseProvider);

      await registrarTraslado.ejecutar(
        originWarehouseId: originWarehouseId,
        destinationWarehouseId: destinationWarehouseId,
        descripcion: 'Traslado App - ${_transferItems.length} items',
        transferItems: _transferItems,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Traslado registrado correctamente'),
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
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _inventoryErrorMessage(Object error) {
    return switch (error) {
      WarehouseNotFoundException(:final message) => message,
      InvalidTransferException(:final message) => message,
      StockInsuficienteException(:final message) => message,
      ContextoInvalidoException(:final message) => message,
      DaoException(:final message) => message,
      _ =>
        'No se pudo registrar el traslado. Verifica los datos e intenta nuevamente.',
    };
  }

  bool get _hasInvalidTransferItems => _firstTransferValidationError != null;

  String? get _firstTransferValidationError {
    for (final item in _transferItems) {
      final error = _transferQuantityError(item);
      if (error != null) return error;
    }
    return null;
  }
}

String _formatTransferQuantity(double value) {
  if (value % 1 == 0) return value.toInt().toString();
  return value.toString();
}

String? _transferQuantityError(Map<String, dynamic> item) {
  final input =
      item['quantityInput']?.toString() ?? item['cantidad']?.toString() ?? '';
  final normalizedInput = input.trim().replaceAll(',', '.');
  final quantity = double.tryParse(normalizedInput);
  final availableStock = (item['availableStock'] as num?)?.toDouble() ?? 0.0;

  if (normalizedInput.isEmpty || quantity == null || quantity <= 0) {
    return 'Ingresa una cantidad mayor que cero.';
  }

  if (quantity > availableStock) {
    return 'Máx: ${_formatTransferQuantity(availableStock)}';
  }

  return null;
}

class _RouteEnd extends StatelessWidget {
  const _RouteEnd({
    super.key,
    required this.label,
    required this.name,
    required this.onTap,
  });

  final String label;
  final String? name;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTypography.overline.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              name ?? 'Elegir bodega',
              style: AppTypography.titleSmall.copyWith(
                color: name == null ? AppColors.textBrand : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _TransferItemRow extends StatelessWidget {
  const _TransferItemRow({
    super.key,
    required this.item,
    required this.originName,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> item;
  final String? originName;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final error = _transferQuantityError(item);
    final size = item['size']?.toString().trim() ?? '';
    final name = item['name']?.toString() ?? 'Producto';
    final qty = (item['cantidad'] as num?)?.toDouble() ?? 0;
    final available = (item['availableStock'] as num?)?.toDouble() ?? 0;

    return Dismissible(
      key: ObjectKey(item),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        color: AppColors.bgDangerSubtle,
        child: const Icon(
          Icons.delete_outline_rounded,
          color: AppColors.iconDanger,
        ),
      ),
      onDismissed: (_) => onDelete(),
      child: InkWell(
        onTap: onTap,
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
                      [
                        name,
                        if (size.isNotEmpty && size != 'General') size,
                      ].join(' · '),
                      style: AppTypography.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      error ??
                          'Disponible: ${_formatTransferQuantity(available)}'
                              '${originName == null ? '' : ' en $originName'}',
                      style: AppTypography.bodySmall.copyWith(
                        color: error == null
                            ? AppColors.textSecondary
                            : AppColors.textDanger,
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
                    '× ${_formatTransferQuantity(qty)}',
                    style: AppTypography.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatTransferQuantity(qty)} und',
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
}

/// Hoja para ajustar cantidad, costo y precio de un ítem del traslado.
/// Devuelve `true` si el usuario pidió quitarlo.
class _TransferItemSheet extends StatefulWidget {
  const _TransferItemSheet({required this.item});

  final Map<String, dynamic> item;

  @override
  State<_TransferItemSheet> createState() => _TransferItemSheetState();
}

class _TransferItemSheetState extends State<_TransferItemSheet> {
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _priceCtrl;

  static String _money(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  static double? _parse(String v) =>
      double.tryParse(v.trim().replaceAll(',', '.'));

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _qtyCtrl = TextEditingController(
      text: _formatTransferQuantity(
        (item['cantidad'] as num?)?.toDouble() ?? 1,
      ),
    );
    _costCtrl = TextEditingController(
      text: _money((item['cost'] as num?)?.toDouble() ?? 0),
    );
    _priceCtrl = TextEditingController(
      text: _money((item['price'] as num?)?.toDouble() ?? 0),
    );
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _costCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  void _setQty(double qty) {
    _qtyCtrl.text = _formatTransferQuantity(qty);
    _onQty(_qtyCtrl.text);
  }

  void _onQty(String value) {
    widget.item['quantityInput'] = value;
    final qty = _parse(value);
    if (qty != null) widget.item['cantidad'] = qty;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final error = _transferQuantityError(item);
    final qty = (item['cantidad'] as num?)?.toDouble() ?? 0;
    final available = (item['availableStock'] as num?)?.toDouble() ?? 0;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item['name']?.toString() ?? 'Producto',
              style: AppTypography.h3,
            ),
            const SizedBox(height: 4),
            Text(
              'Disponible: ${_formatTransferQuantity(available)}',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                IconButton.outlined(
                  key: const Key('wt_item_menos'),
                  onPressed: qty > 1 ? () => _setQty(qty - 1) : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('wt_item_cantidad'),
                    controller: _qtyCtrl,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Cantidad',
                      errorText: error,
                    ),
                    onChanged: _onQty,
                  ),
                ),
                const SizedBox(width: 12),
                IconButton.outlined(
                  key: const Key('wt_item_mas'),
                  onPressed: qty < available ? () => _setQty(qty + 1) : null,
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('wt_item_costo'),
                    controller: _costCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Costo',
                      prefixText: 'C\$ ',
                    ),
                    onChanged: (v) {
                      final cost = _parse(v);
                      if (cost != null) item['cost'] = cost;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('wt_item_precio'),
                    controller: _priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Precio',
                      prefixText: 'C\$ ',
                    ),
                    onChanged: (v) {
                      final price = _parse(v);
                      if (price != null) item['price'] = price;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                TextButton(
                  key: const Key('wt_item_quitar'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textDanger,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Quitar'),
                ),
                const Spacer(),
                FilledButton(
                  key: const Key('wt_item_listo'),
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Listo'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
