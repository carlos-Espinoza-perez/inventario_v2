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
        .setOptions(
          title: 'Nuevo traslado',
          subtitle: 'Entre bodegas',
          showBackButton: true,
        );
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

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.bgSurface,
            border: Border(top: BorderSide(color: AppColors.borderDefault)),
          ),
          child: FilledButton.icon(
            key: const Key('wt_finalizar'),
            onPressed:
                (_transferItems.isEmpty ||
                    _hasInvalidTransferItems ||
                    _isLoading)
                ? null
                : _finalizeTransfer,
            icon: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.swap_horiz_rounded),
            label: Text(
              _isLoading
                  ? 'Trasladando…'
                  : _transferItems.isEmpty
                  ? 'Agrega productos para trasladar'
                  : 'Trasladar ${units.toStringAsFixed(0)} ${units == 1 ? 'unidad' : 'unidades'}',
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              DsCard(
                child: bodegasAsync.when(
                  loading: () => const LinearProgressIndicator(minHeight: 2),
                  error: (err, _) => DsBanner(
                    title: 'No se pudieron cargar las bodegas',
                    message: '$err',
                    tone: DsTone.danger,
                  ),
                  data: (bodegas) {
                    final destinationBodegas = _destinationWarehouses(bodegas);
                    _syncDestinationSelection(destinationBodegas);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButtonFormField<String>(
                          key: const Key('wt_origen'),
                          initialValue: _selectedOriginWarehouseId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Desde',
                            prefixIcon: Icon(Icons.warehouse_outlined),
                          ),
                          items: [
                            for (final b in bodegas)
                              DropdownMenuItem(
                                value: b.serverId,
                                child: Text(
                                  b.nombre,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (val) {
                            setState(() {
                              _selectedOriginWarehouseId = val;
                              _transferItems.clear();
                            });
                          },
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 4),
                          child: Icon(
                            Icons.arrow_downward_rounded,
                            color: AppColors.iconMuted,
                          ),
                        ),
                        DropdownButtonFormField<String>(
                          key: const Key('wt_destino'),
                          initialValue: _selectedDestinationWarehouseId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Hacia',
                            prefixIcon: Icon(
                              Icons.store_mall_directory_outlined,
                            ),
                          ),
                          items: [
                            for (final b in destinationBodegas)
                              DropdownMenuItem(
                                value: b.serverId,
                                child: Text(
                                  b.nombre,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: destinationBodegas.isEmpty
                              ? null
                              : (val) => setState(
                                  () => _selectedDestinationWarehouseId = val,
                                ),
                        ),
                        if (destinationBodegas.isEmpty) ...[
                          const SizedBox(height: 12),
                          const DsBanner(
                            title: 'No hay otra bodega a la cual trasladar',
                            tone: DsTone.warning,
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('wt_escanear'),
                      onPressed: _scanSingleProduct,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      label: const Text('Escanear'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('wt_seleccionar'),
                      onPressed: _selectProductFromList,
                      icon: const Icon(Icons.grid_view_rounded),
                      label: const Text('Elegir'),
                    ),
                  ),
                ],
              ),
              DsSectionHeader(
                _transferItems.isEmpty
                    ? 'Productos'
                    : 'Productos (${_transferItems.length})',
              ),
              if (_transferItems.isEmpty)
                _buildEmptyState()
              else
                for (var index = 0; index < _transferItems.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _TransferItemCard(
                      key: ObjectKey(_transferItems[index]),
                      item: _transferItems[index],
                      onDelete: () =>
                          setState(() => _transferItems.removeAt(index)),
                      onChanged: () => setState(() {}),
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

  Widget _buildEmptyState() {
    return const DsEmptyState(
      icon: Icons.move_down_rounded,
      title: 'Sin productos en el traslado',
      description: 'Elige la bodega de origen y agrega lo que vas a mover.',
    );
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

    final scannedCode = await Navigator.push(
      context,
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

    final result = await Navigator.push(
      context,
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

class _TransferItemCard extends StatefulWidget {
  final Map<String, dynamic> item;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  const _TransferItemCard({
    super.key,
    required this.item,
    required this.onDelete,
    required this.onChanged,
  });

  @override
  State<_TransferItemCard> createState() => _TransferItemCardState();
}

class _TransferItemCardState extends State<_TransferItemCard> {
  late final TextEditingController _qtyCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _priceCtrl;

  String _formatMoneyInput(double value) {
    if (value % 1 == 0) {
      return value.toInt().toString();
    }

    return value.toStringAsFixed(2);
  }

  double? _parseDecimalInput(String value) {
    return double.tryParse(value.trim().replaceAll(',', '.'));
  }

  @override
  void initState() {
    super.initState();
    _qtyCtrl = TextEditingController(
      text: ((widget.item['cantidad'] as num?)?.toDouble() ?? 1.0)
          .toStringAsFixed(0),
    );
    final double cost = (widget.item['cost'] as num?)?.toDouble() ?? 0.0;
    final double price = (widget.item['price'] as num?)?.toDouble() ?? 0.0;
    _costCtrl = TextEditingController(text: _formatMoneyInput(cost));
    _priceCtrl = TextEditingController(text: _formatMoneyInput(price));
  }

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _costCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quantityError = _transferQuantityError(widget.item);
    final size = widget.item['size']?.toString().trim() ?? '';
    final available = ((widget.item['availableStock'] as num?)?.toDouble() ?? 0)
        .toStringAsFixed(0);

    return DsCard(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const DsIconTile(Icons.inventory_2_outlined, tone: DsTone.info),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.item['name']?.toString() ?? 'Producto',
                      style: AppTypography.titleSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      [
                        if (size.isNotEmpty && size != 'General') 'Talla $size',
                        '$available disponibles',
                      ].join(' · '),
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Quitar',
                onPressed: widget.onDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.iconDanger,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _FieldCell(
                  label: 'Cantidad',
                  controller: _qtyCtrl,
                  errorText: quantityError,
                  onChanged: (value) {
                    widget.item['quantityInput'] = value;
                    final qty = double.tryParse(
                      value.trim().replaceAll(',', '.'),
                    );
                    if (qty != null) {
                      widget.item['cantidad'] = qty;
                    }
                    widget.onChanged();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FieldCell(
                  label: 'Costo',
                  controller: _costCtrl,
                  onChanged: (value) {
                    final cost = _parseDecimalInput(value);
                    if (cost != null) {
                      widget.item['cost'] = cost;
                    }
                    widget.onChanged();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FieldCell(
                  label: 'Precio',
                  controller: _priceCtrl,
                  onChanged: (value) {
                    final price = _parseDecimalInput(value);
                    if (price != null) {
                      widget.item['price'] = price;
                    }
                    widget.onChanged();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FieldCell extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String> onChanged;

  const _FieldCell({
    required this.label,
    required this.controller,
    this.errorText,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        errorText: errorText,
        errorMaxLines: 3,
      ),
      onChanged: onChanged,
    );
  }
}
