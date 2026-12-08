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
      if (data['tipo'] == 'COMPRA') title = "Entrada";
      if (data['tipo'] == 'VENTA') title = "Venta";
      if (data['tipo'] == 'TRASLADO') title = "Traslado";
      final shortId = widget.movementId.length > 8
          ? widget.movementId.substring(0, 8).toUpperCase()
          : widget.movementId.toUpperCase();
      final fecha = data['fecha'];

      ref
          .read(appBarProvider.notifier)
          .setOptions(
            title: '$title #$shortId',
            subtitle: fecha is DateTime
                ? '${EsDate.completa(fecha)} · ${EsDate.hora(fecha)}'
                : null,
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

          final items = (data['items'] as List).cast<Map>();
          final lineas = _flatLines(items);
          final unidades = lineas.fold<num>(0, (s, l) => s + l.qty);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              _buildStatusHeader(data),
              if (type == 'VENTA') ...[
                const SizedBox(height: 12),
                _buildClientInfoCard(data),
              ] else if (type != 'TRASLADO') ...[
                const SizedBox(height: 12),
                _buildSupplierInfoCard(data),
              ],
              if (type == 'TRASLADO' && flete > 0) ...[
                const DsSectionHeader('Costos de envío'),
                _buildLogisticsCostCard(data),
              ],
              DsSectionHeader('Productos (${lineas.length})'),
              DsCard(
                key: const Key('md_productos'),
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < lineas.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      _LineRow(line: lineas[i]),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              DsCard(
                key: const Key('md_pie'),
                child: Column(
                  children: [
                    // El usuario se pierde al sincronizar; si no se conoce, no
                    // se muestra un nombre inventado.
                    if (data['usuario'] != null)
                      _buildCostRow('Registrado por', '${data['usuario']}'),
                    _buildCostRow('Unidades', _formatQuantity(unidades)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Una línea por variante (talla/color) con su cantidad y costo.
  List<_Line> _flatLines(List<Map> items) {
    final out = <_Line>[];
    for (final item in items) {
      final nombre = '${item['nombre']}';
      final unit = _readNum(item['precio_compra'] ?? item['precio_unitario']);
      final grouped = _groupVariantRows(item['variantes'] ?? const []);
      if (grouped.isEmpty) {
        final qty = _readNum(item['cantidad']) ?? 0;
        out.add(
          _Line(
            title: nombre,
            sku: item['sku']?.toString(),
            qty: qty,
            unit: unit,
            total: _readNum(item['subtotal']) ?? (unit ?? 0) * qty,
          ),
        );
        continue;
      }
      for (final v in grouped) {
        final talla = _displaySize(v['talla']);
        final color = v['color']?.toString().trim() ?? '';
        final variant = [
          if (talla != 'Sin talla especifica') talla,
          if (color.isNotEmpty) color,
        ].join(' / ');
        final qty = _readNum(v['cantidad']) ?? 0;
        // El traslado se valora al costo, no al precio de venta.
        final price = unit ?? _readNum(v['precio']);
        out.add(
          _Line(
            title: variant.isEmpty ? nombre : '$nombre · $variant',
            sku: v['sku']?.toString(),
            qty: qty,
            unit: price,
            total: (price ?? 0) * qty,
          ),
        );
      }
    }
    return out;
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
                  data['tipo'] == 'TRASLADO'
                      ? 'Valor trasladado (al costo)'
                      : 'Total',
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
          if (data['tipo'] == 'TRASLADO') ...[
            const Divider(height: 24),
            _buildRoute(data),
          ] else if (fecha is DateTime)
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

  Widget _buildRoute(Map<String, dynamic> data) {
    Widget end(String label, String value, CrossAxisAlignment align) => Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: AppTypography.overline.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTypography.titleSmall,
          textAlign: align == CrossAxisAlignment.end
              ? TextAlign.right
              : TextAlign.left,
        ),
      ],
    );
    return Row(
      key: const Key('md_ruta'),
      children: [
        Expanded(
          child: end(
            'DESDE',
            '${data['origen'] ?? '—'}',
            CrossAxisAlignment.start,
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Icon(Icons.chevron_right_rounded, color: AppColors.iconMuted),
        ),
        Expanded(
          child: end(
            'HACIA',
            '${data['destino'] ?? '—'}',
            CrossAxisAlignment.end,
          ),
        ),
      ],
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
}

class _Line {
  const _Line({
    required this.title,
    required this.sku,
    required this.qty,
    required this.unit,
    required this.total,
  });

  final String title;
  final String? sku;
  final num qty;
  final num? unit;
  final num total;
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line});

  final _Line line;

  @override
  Widget build(BuildContext context) {
    final q = line.qty.truncateToDouble() == line.qty
        ? line.qty.toStringAsFixed(0)
        : line.qty.toStringAsFixed(1);
    final sku = (line.sku ?? '').trim();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.title,
                  style: AppTypography.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (sku.isNotEmpty)
                  Text(
                    'SKU $sku',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    Money.format(line.total),
                    style: AppTypography.titleSmall,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '$q × ${line.unit != null ? Money.format(line.unit!) : '—'}',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
