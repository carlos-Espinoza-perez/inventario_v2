import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/movement_detail_provider.dart';
import '../../utils/pdf_generator.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/utils/money.dart';

class MovementDetailScreen extends ConsumerStatefulWidget {
  final String movementId;
  // En la vida real, con el ID buscas en la DB.
  // Aquí pasamos el tipo simulado para ver el ejemplo visual.
  final String type; // 'COMPRA', 'VENTA', 'TRASLADO'

  const MovementDetailScreen({
    super.key,
    required this.movementId,
    this.type = 'TRASLADO', // Cambia esto para probar las vistas
  });

  @override
  ConsumerState<MovementDetailScreen> createState() =>
      _MovementDetailScreenState();
}

class _MovementDetailScreenState extends ConsumerState<MovementDetailScreen>
    with AppBarConfigMixin {
  Map<String, dynamic>? _currentData;

  @override
  void configureAppBar() {
    if (_currentData != null) {
      _setupHeader(_currentData!);
    }
  }

  void _setupHeader(Map<String, dynamic> data) {
    Future.microtask(() {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      String title = "Movimiento";
      if (data['tipo'] == 'COMPRA') title = "Entrada de mercadería";
      if (data['tipo'] == 'VENTA') title = "Venta";
      if (data['tipo'] == 'TRASLADO') title = "Traslado";

      ref
          .read(appBarProvider.notifier)
          .setOptions(
            title: title,
            subtitle:
                "#${widget.movementId.length > 8 ? widget.movementId.substring(0, 8).toUpperCase() : widget.movementId}",
            showBackButton: true,
            actions: [
              IconButton(
                tooltip: 'Imprimir PDF',
                icon: const Icon(Icons.print_outlined),
                onPressed: () {
                  if (_currentData != null) {
                    PdfGenerator.generateMovementPdf(_currentData!);
                  }
                }, // Imprimir PDF
              ),
            ],
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final movementAsync = ref.watch(movementDetailProvider(widget.movementId));

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: movementAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudo cargar el movimiento',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
          ),
        ),
        data: (data) {
          if (data == null) {
            return const DsEmptyState(
              icon: Icons.search_off_rounded,
              title: 'Movimiento no encontrado',
            );
          }

          if (_currentData == null) {
            _currentData = data;
            _setupHeader(data);
          }

          final String type = data['tipo'];
          final flete = _readNum(data['costo_flete']) ?? 0;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _buildStatusHeader(data),
              const SizedBox(height: 12),
              if (type == 'TRASLADO')
                _buildTransferRouteCard(data)
              else if (type == 'VENTA')
                _buildClientInfoCard(data)
              else
                _buildSupplierInfoCard(data),
              if (type == 'TRASLADO' && flete > 0) ...[
                const DsSectionHeader('Costos de envío'),
                _buildLogisticsCostCard(data),
              ],
              DsSectionHeader('Productos (${(data['items'] as List).length})'),
              _buildProductList(data),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatusHeader(Map<String, dynamic> data) {
    final num total;
    if (data['tipo'] == 'TRASLADO') {
      total =
          (_readNum(data['costo_productos']) ?? 0) +
          (_readNum(data['costo_flete']) ?? 0);
    } else {
      total = (data['items'] as List).fold<num>(
        0,
        (sum, item) => sum + (_readNum(item['subtotal']) ?? 0),
      );
    }
    final fecha = data['fecha'];
    final estado = data['estado']?.toString() ?? '';
    final pendiente = estado.toUpperCase().contains('PENDIENTE');

    return DsCard(
      key: const Key('md_header'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  data['tipo'] == 'TRASLADO' ? 'Valor trasladado' : 'Total',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (estado.isNotEmpty)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: DsBadge(
                      estado[0] + estado.substring(1).toLowerCase(),
                      tone: pendiente ? DsTone.warning : DsTone.success,
                    ),
                  ),
                ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              Money.format(total),
              style: AppTypography.displayAmount,
            ),
          ),
          if (fecha is DateTime)
            Text(
              '${_typeLabel(data['tipo'])} · ${EsDate.completa(fecha)}, ${EsDate.hora(fecha)}',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTransferRouteCard(Map<String, dynamic> data) {
    Widget place(String label, String value, IconData icon) => Row(
      children: [
        DsIconTile(icon, tone: DsTone.info, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Text(value, style: AppTypography.titleSmall),
            ],
          ),
        ),
      ],
    );
    return DsCard(
      key: const Key('md_ruta'),
      child: Column(
        children: [
          place('Desde', '${data['origen'] ?? '—'}', Icons.warehouse_outlined),
          const Padding(
            padding: EdgeInsets.only(left: 8, top: 4, bottom: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Icon(
                Icons.arrow_downward_rounded,
                color: AppColors.iconMuted,
              ),
            ),
          ),
          place(
            'Hacia',
            '${data['destino'] ?? '—'}',
            Icons.store_mall_directory_outlined,
          ),
        ],
      ),
    );
  }

  Widget _buildClientInfoCard(Map<String, dynamic> data) {
    return DsListRow(
      key: const Key('md_cliente'),
      title: '${data['cliente'] ?? 'Consumidor final'}',
      subtitle: 'Pago: ${data['metodo_pago'] ?? '—'}',
      leading: const DsIconTile(Icons.person_outline_rounded),
      showChevron: false,
    );
  }

  Widget _buildSupplierInfoCard(Map<String, dynamic> data) {
    return DsListRow(
      key: const Key('md_proveedor'),
      title: '${data['proveedor'] ?? 'Sin proveedor'}',
      subtitle: 'Referencia: ${data['referencia_externa'] ?? '—'}',
      leading: const DsIconTile(
        Icons.local_shipping_outlined,
        tone: DsTone.success,
      ),
      showChevron: false,
    );
  }

  Widget _buildLogisticsCostCard(Map<String, dynamic> data) {
    final costoProd = _readNum(data['costo_productos']) ?? 0;
    final costoFlete = _readNum(data['costo_flete']) ?? 0;
    final total = costoProd + costoFlete;
    final incremento = costoProd > 0 ? (costoFlete / costoProd) * 100 : 0;

    return DsCard(
      key: const Key('md_flete'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCostRow('Valor de la mercadería', Money.format(costoProd)),
          _buildCostRow('Envío', '+ ${Money.format(costoFlete)}'),
          const Divider(height: 20),
          _buildCostRow(
            'Costo puesto en bodega',
            Money.format(total),
            isTotal: true,
          ),
          const SizedBox(height: 8),
          Text(
            'El envío sube el costo ${incremento.toStringAsFixed(1)}%, repartido entre los productos.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCostRow(String label, String value, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: isTotal
                  ? AppTypography.titleSmall
                  : AppTypography.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: isTotal
                ? AppTypography.titleMedium
                : AppTypography.titleSmall,
          ),
        ],
      ),
    );
  }

  Widget _buildProductList(Map<String, dynamic> data) {
    final items = data['items'] as List;
    return Column(
      children: [
        for (final item in items) ...[
          _buildProductCard(item as Map),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildProductCard(Map item) {
    final List variaciones = item['variantes'] ?? [];
    final groupedVariations = _groupVariantRows(variaciones);
    final qty = _readNum(item['cantidad']) ?? 0;
    final unit = _readNum(item['precio_compra'] ?? item['precio_unitario']);
    final sizeLabel = _productSizeLabel(groupedVariations);

    return DsCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DsIconTile(
                Icons.inventory_2_outlined,
                tone: DsTone.neutral,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item['nombre']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.titleSmall,
                    ),
                    Text(
                      [
                        '${_formatQuantity(qty)} × ${unit != null ? Money.format(unit) : '—'}',
                        sizeLabel,
                      ].join(' · '),
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Money.format(_readNum(item['subtotal']) ?? 0),
                style: AppTypography.titleSmall,
              ),
            ],
          ),
          if (groupedVariations.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 8),
            for (final variant in groupedVariations)
              _buildVariantLine(variant, item),
          ],
        ],
      ),
    );
  }

  Widget _buildVariantLine(Map<String, dynamic> variant, Map item) {
    final tallaStr = _displaySize(variant['talla'] ?? variant['size']);
    final colorStr = variant['color']?.toString().trim() ?? '';
    final codeStr = _displayCode(variant['sku'] ?? variant['qr']);
    final qty = _readNum(variant['cantidad']) ?? 0;
    final precioEsp = _readNum(variant['precio'] ?? variant['price']);
    final compra = _readNum(item['precio_compra']);
    final precioStr = precioEsp != null
        ? Money.format(precioEsp)
        : compra != null
        ? '${Money.format(compra)} (est.)'
        : '—';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${_formatQuantity(qty)} × ${[tallaStr, if (colorStr.isNotEmpty) colorStr].join(' · ')} · $codeStr',
              style: AppTypography.bodySmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            precioStr,
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  String _typeLabel(Object? type) => switch (type) {
    'COMPRA' => 'Entrada',
    'VENTA' => 'Venta',
    'TRASLADO' => 'Traslado',
    _ => 'Movimiento',
  };

  String _displaySize(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty || text.toLowerCase() == 'general') {
      return 'Sin talla especifica';
    }
    return text;
  }

  String _formatQuantity(num value) {
    return value.truncateToDouble() == value
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
  }

  String _displayCode(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return 'Sin código';
    if (text.length <= 22) return text;
    return '${text.substring(0, 18)}...';
  }

  num? _readNum(Object? value) {
    if (value is num) return value;
    if (value is String) return num.tryParse(value);
    return null;
  }

  List<Map<String, dynamic>> _groupVariantRows(List rows) {
    final grouped = <String, Map<String, dynamic>>{};

    for (final raw in rows) {
      if (raw is! Map) continue;

      final row = Map<String, dynamic>.from(raw);
      final talla = _displaySize(row['talla'] ?? row['size']);
      final color = row['color']?.toString().trim() ?? '';
      final price = _readNum(row['precio'] ?? row['price']);
      final qty = _readNum(row['cantidad'] ?? row['quantity']) ?? 1;
      final sku = (row['sku'] ?? row['qr'])?.toString().trim();
      final key = '$talla|$color|${price ?? ''}';

      final current = grouped.putIfAbsent(
        key,
        () => {
          'talla': talla,
          'color': color.isEmpty ? null : color,
          'sku': sku,
          'precio': price,
          'cantidad': 0.0,
          'skus': <String>{},
        },
      );

      current['cantidad'] = (current['cantidad'] as double) + qty.toDouble();
      if (sku != null && sku.isNotEmpty) {
        (current['skus'] as Set<String>).add(sku);
      }
    }

    return grouped.values.map((item) {
      final skus = item['skus'] as Set<String>;
      final singleSku = skus.isEmpty ? item['sku'] : skus.first;
      return {...item, 'sku': skus.length <= 1 ? singleSku : 'Varios codigos'};
    }).toList();
  }

  String _productSizeLabel(List<Map<String, dynamic>> variants) {
    final sizes =
        variants
            .map((variant) => _displaySize(variant['talla'] ?? variant['size']))
            .where((size) => size != 'Sin talla especifica')
            .toSet()
            .toList()
          ..sort();

    if (sizes.isEmpty) return 'Sin talla especifica';
    if (sizes.length == 1) return 'Talla ${sizes.first}';
    if (sizes.length <= 3) return 'Tallas ${sizes.join(', ')}';
    return '${sizes.length} tallas';
  }
}
