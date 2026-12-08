import 'package:flutter/material.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/inventario_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/utils/money.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/features/inventory/presentation/screens/product_create_screen.dart';

final productDetailProvider = FutureProvider.autoDispose
    .family<Producto?, String>((ref, id) async {
      final db = ref.watch(driftDatabaseProvider);
      return db.inventoryDao.getProductoById(id);
    });

final productHistoryProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, ({String id, String? bodegaId})>((
      ref,
      args,
    ) async {
      final db = ref.watch(driftDatabaseProvider);
      return db.inventoryDao.getHistorialProducto(
        args.id,
        bodegaId: args.bodegaId,
      );
    });

final productVariantsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, ({String id, String? bodegaId})>((
      ref,
      args,
    ) async {
      final repo = ref.watch(inventarioRepositoryProvider);
      return repo.getVariantsWithStock(args.id, args.bodegaId ?? '');
    });

final productPriceHistoryProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, ({String id, String? bodegaId})>((
      ref,
      args,
    ) async {
      if (args.bodegaId == null || args.bodegaId!.isEmpty) {
        return <Map<String, dynamic>>[];
      }
      final db = ref.watch(driftDatabaseProvider);
      return db.inventoryDao.getHistorialPreciosProductoEnBodega(
        productoId: args.id,
        bodegaId: args.bodegaId!,
      );
    });

class ProductDetailScreen extends ConsumerStatefulWidget {
  final String productId;
  final String? bodegaId;

  const ProductDetailScreen({
    super.key,
    required this.productId,
    this.bodegaId,
  });

  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen>
    with SingleTickerProviderStateMixin, AppBarConfigMixin {
  String _title = 'Producto';
  String? _subtitle = 'Detalle e inventario';
  Producto? _product;

  @override
  void configureAppBar() {
    final canEdit =
        ref
            .read(authorizationStateProvider)
            .value
            ?.can(PermissionCode.productUpdate) ??
        false;
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: _title,
          subtitle: _subtitle,
          showBackButton: true,
          actions: [
            if (canEdit && _product != null)
              IconButton(
                key: const Key('pd_editar'),
                tooltip: 'Editar producto',
                icon: const Icon(Icons.edit_outlined),
                onPressed: _editProduct,
              ),
          ],
        );
  }

  void _editProduct() {
    final product = _product;
    if (product == null) return;
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => ProductCreateScreen(productToEdit: product),
      ),
    );
  }

  void _syncAppBar(Producto product, String? path) {
    if (_title == product.nombre &&
        _subtitle == path &&
        identical(_product, product)) {
      return;
    }
    _title = product.nombre;
    _subtitle = path;
    _product = product;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  late final TabController _tabController;
  int _kardexFilter = 0;
  final Map<String, double> _editedPrices = {};
  final Map<String, double> _editedCosts = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productAsync = ref.watch(productDetailProvider(widget.productId));

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: productAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudo cargar el producto',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
          ),
        ),
        data: (product) {
          if (product == null) {
            return const DsEmptyState(
              icon: Icons.search_off_rounded,
              title: 'Producto no encontrado',
              description:
                  'Puede que se haya eliminado o aún no se sincroniza.',
            );
          }

          final categorias = ref.watch(listCategoriasAllProvider).value ?? [];
          final byId = {for (final c in categorias) c.id: c};
          final cat = byId[product.categoriaId];
          final parent = byId[cat?.categoriaPadreId];
          final path = cat == null
              ? 'Sin categoría'
              : parent == null
              ? cat.nombre
              : '${parent.nombre} › ${cat.nombre}';
          _syncAppBar(product, path);

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.bgSurfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TabBar(
                    key: const Key('pd_tabs'),
                    controller: _tabController,
                    labelColor: AppColors.textPrimary,
                    unselectedLabelColor: AppColors.textSecondary,
                    labelStyle: AppTypography.titleSmall,
                    unselectedLabelStyle: AppTypography.bodyMedium,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      color: AppColors.bgSurface,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    tabs: const [
                      Tab(text: 'Información'),
                      Tab(text: 'Precios'),
                      Tab(text: 'Kardex'),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildGeneralInfo(product),
                    _buildPriceHistory(),
                    _buildHistoryTab(),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGeneralInfo(Producto product) {
    final variantsAsync = ref.watch(
      productVariantsProvider((
        id: widget.productId,
        bodegaId: widget.bodegaId,
      )),
    );
    final authorizationAsync = ref.watch(authorizationStateProvider);
    final canEditPrice = authorizationAsync.maybeWhen(
      data: (authorization) => authorization.can(PermissionCode.productUpdate),
      orElse: () => false,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        variantsAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (variants) => _ProductSummaryCard(
            product: product,
            variants: _groupVariantRows(_applyEditedValues(variants)),
          ),
        ),
        Builder(
          builder: (_) {
            final bodegaId = widget.bodegaId;
            final bodega = bodegaId == null || bodegaId.isEmpty
                ? null
                : ref.watch(bodegaByIdProvider(bodegaId)).value;
            return Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Stock por talla',
                      style: AppTypography.titleMedium.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  if (bodega != null)
                    Text(
                      bodega.nombre,
                      style: AppTypography.labelLarge.copyWith(
                        color: AppColors.textBrand,
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        variantsAsync.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => DsBanner(
            title: 'No se pudieron cargar las variantes',
            message: '$e',
            tone: DsTone.danger,
          ),
          data: (variants) {
            final groupedVariants = _groupVariantRows(
              _applyEditedValues(variants),
            );
            if (groupedVariants.isEmpty) {
              return const DsEmptyState(
                icon: Icons.category_outlined,
                title: 'Sin variantes registradas',
              );
            }
            final sinCodigo = (product.codigoPersonalizado ?? '')
                .trim()
                .isEmpty;
            return Column(
              children: [
                for (final variant in groupedVariants)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _VariantStockCard(
                      variant: variant,
                      onEditPrice: canEditPrice ? _showEditPriceSheet : null,
                    ),
                  ),
                if (sinCodigo) ...[
                  const SizedBox(height: 4),
                  DsBanner(
                    key: const Key('pd_sin_codigo'),
                    title: 'El producto no tiene código de barras',
                    message: 'Asígnalo para venderlo escaneando.',
                    tone: DsTone.info,
                    icon: Icons.info_outline,
                    actionLabel: canEditPrice ? 'Asignar' : null,
                    onAction: canEditPrice ? _editProduct : null,
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildPriceHistory() {
    final pricesAsync = ref.watch(
      productPriceHistoryProvider((
        id: widget.productId,
        bodegaId: widget.bodegaId,
      )),
    );

    return pricesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: DsBanner(
          title: 'No se pudo cargar el historial',
          message: '$e',
          tone: DsTone.danger,
        ),
      ),
      data: (rows) {
        if (widget.bodegaId == null || widget.bodegaId!.isEmpty) {
          return const DsEmptyState(
            icon: Icons.warehouse_outlined,
            title: 'Elige una bodega',
            description:
                'Abre el producto desde una bodega para ver sus precios.',
          );
        }
        if (rows.isEmpty) {
          return const DsEmptyState(
            icon: Icons.sell_outlined,
            title: 'Sin precios registrados',
            description: 'Esta bodega aún no tiene precios para el producto.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) => _PriceHistoryCard(row: rows[index]),
        );
      },
    );
  }

  Widget _buildHistoryTab() {
    final historyAsync = ref.watch(
      productHistoryProvider((id: widget.productId, bodegaId: widget.bodegaId)),
    );
    final variants =
        ref
            .watch(
              productVariantsProvider((
                id: widget.productId,
                bodegaId: widget.bodegaId,
              )),
            )
            .valueOrNull ??
        const <Map<String, dynamic>>[];
    final product = _product;

    return historyAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: DsBanner(
          title: 'No se pudo cargar el historial',
          message: '$e',
          tone: DsTone.danger,
        ),
      ),
      data: (history) {
        final all = _kardexEntries(history, variants);
        final entradas = all.where((e) => e.qty > 0).length;
        final salidas = all.where((e) => e.qty < 0).length;
        final shown = switch (_kardexFilter) {
          1 => all.where((e) => e.qty > 0).toList(),
          2 => all.where((e) => e.qty < 0).toList(),
          _ => all,
        };
        final children = <Widget>[
          if (product != null)
            _ProductSummaryCard(
              product: product,
              variants: _groupVariantRows(_applyEditedValues(variants)),
            ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                DsFilterChip(
                  key: const Key('kx_todos'),
                  label: 'Todos · ${all.length}',
                  selected: _kardexFilter == 0,
                  onTap: () => setState(() => _kardexFilter = 0),
                ),
                const SizedBox(width: 8),
                DsFilterChip(
                  key: const Key('kx_entradas'),
                  label: 'Entradas · $entradas',
                  selected: _kardexFilter == 1,
                  onTap: () => setState(() => _kardexFilter = 1),
                ),
                const SizedBox(width: 8),
                DsFilterChip(
                  key: const Key('kx_salidas'),
                  label: 'Salidas · $salidas',
                  selected: _kardexFilter == 2,
                  onTap: () => setState(() => _kardexFilter = 2),
                ),
              ],
            ),
          ),
        ];
        if (shown.isEmpty) {
          children.add(
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: DsEmptyState(
                icon: Icons.swap_vert_rounded,
                title: 'Sin movimientos',
                description:
                    'Las entradas, salidas y traslados aparecerán aquí.',
              ),
            ),
          );
        } else {
          DateTime? day;
          for (var i = 0; i < shown.length; i++) {
            final e = shown[i];
            final d = DateTime(e.fecha.year, e.fecha.month, e.fecha.day);
            if (day == null || d != day) {
              day = d;
              final net = shown
                  .where(
                    (x) =>
                        x.fecha.year == d.year &&
                        x.fecha.month == d.month &&
                        x.fecha.day == d.day,
                  )
                  .fold<double>(0, (s, x) => s + x.qty);
              children.add(
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                  child: Text(
                    '${EsDate.completa(d).toUpperCase()} · ${net >= 0 ? '+' : '−'}${_formatQuantity(net.abs())} UND',
                    style: AppTypography.overline.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              );
            }
            children.add(
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _KardexRow(entry: e),
              ),
            );
          }
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: children,
        );
      },
    );
  }

  /// Aplana el historial a una línea por talla, de la más reciente a la más
  /// antigua, con el saldo resultante calculado hacia atrás desde el stock
  /// actual de cada talla.
  List<_KardexEntry> _kardexEntries(
    List<Map<String, dynamic>> history,
    List<Map<String, dynamic>> variants,
  ) {
    final saldo = <String, double>{};
    for (final v in variants) {
      final t = _displaySize(v['talla']);
      saldo[t] = (saldo[t] ?? 0) + (_asDouble(v['stock']) ?? 0);
    }
    final out = <_KardexEntry>[];
    for (final mov in history) {
      final fecha = mov['fecha'];
      if (fecha is! DateTime) continue;
      final signo = (mov['signo'] as num?)?.toInt() ?? 1;
      final kind = _movementKind(mov['tipo']);
      final desc = mov['descripcion']?.toString().trim() ?? '';
      final rows = _groupMovementVariantRows(
        (mov['variantes'] as List?) ?? const [],
      );
      final lines = rows.isEmpty
          ? [
              {
                'talla': 'Sin talla especifica',
                'cantidad': _asDouble(mov['cantidad']) ?? 0,
                'precio': _asDouble(mov['costo']) ?? 0,
              },
            ]
          : rows;
      for (final r in lines) {
        final talla = _displaySize(r['talla']);
        final qty = (_asDouble(r['cantidad']) ?? 0) * signo;
        final after = saldo[talla];
        if (after != null) saldo[talla] = after - qty;
        out.add(
          _KardexEntry(
            route: mov['ventaId'] != null
                ? '/sales-detail/${mov['ventaId']}'
                : (mov['id'] == null ? null : '/movement-detail/${mov['id']}'),
            fecha: fecha,
            label: kind.label,
            icon: kind.icon,
            talla: talla,
            qty: qty,
            precio: _asDouble(r['precio']) ?? 0,
            desc: desc,
            saldo: after,
          ),
        );
      }
    }
    return out;
  }

  Future<void> _showEditPriceSheet(Map<String, dynamic> variant) async {
    final variantId = variant['varianteId']?.toString();
    if (variantId == null || variantId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Esta fila agrupa varias variantes. Edita una variante individual.',
          ),
        ),
      );
      return;
    }

    final currentPrice = _asDouble(variant['precio']) ?? 0;
    final currentCost = _asDouble(variant['costo']) ?? 0;

    final authorizationAsync = ref.read(authorizationStateProvider);
    final canEditCost = authorizationAsync.maybeWhen(
      data: (authorization) => authorization.isAdmin,
      orElse: () => false,
    );

    final result = await showModalBottomSheet<Map<String, double>>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return _EditPriceSheet(
          productId: widget.productId,
          variant: variant,
          bodegaId: widget.bodegaId,
          currentPrice: currentPrice,
          currentCost: currentCost,
          canEditCost: canEditCost,
        );
      },
    );

    if (result != null) {
      final savedPrice = result['precio'];
      final savedCost = result['costo'];
      setState(() {
        if (savedPrice != null) {
          _editedPrices[variantId] = savedPrice;
        }
        if (savedCost != null) {
          _editedCosts[variantId] = savedCost;
        }
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Valores actualizados correctamente')),
      );
    }
  }

  List<Map<String, dynamic>> _applyEditedValues(
    List<Map<String, dynamic>> variants,
  ) {
    if (_editedPrices.isEmpty && _editedCosts.isEmpty) return variants;
    return variants.map((variant) {
      final variantId = variant['varianteId']?.toString();
      if (variantId == null) return variant;

      var updatedVariant = {...variant};

      final editedPrice = _editedPrices[variantId];
      if (editedPrice != null) {
        updatedVariant['precio'] = editedPrice;
      }

      final editedCost = _editedCosts[variantId];
      if (editedCost != null) {
        updatedVariant['costo'] = editedCost;
      }

      return updatedVariant;
    }).toList();
  }
}

class _EditPriceSheet extends ConsumerStatefulWidget {
  final String productId;
  final Map<String, dynamic> variant;
  final String? bodegaId;
  final double currentPrice;
  final double currentCost;
  final bool canEditCost;

  const _EditPriceSheet({
    required this.productId,
    required this.variant,
    required this.bodegaId,
    required this.currentPrice,
    required this.currentCost,
    required this.canEditCost,
  });

  @override
  ConsumerState<_EditPriceSheet> createState() => _EditPriceSheetState();
}

class _EditPriceSheetState extends ConsumerState<_EditPriceSheet> {
  late final TextEditingController _priceController;
  late final TextEditingController _costController;
  String? _priceErrorText;
  String? _costErrorText;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _priceController = TextEditingController(
      text: _formatPriceInput(widget.currentPrice),
    );
    _costController = TextEditingController(
      text: _formatPriceInput(widget.currentCost),
    );
  }

  @override
  void dispose() {
    _priceController.dispose();
    _costController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final parsedPrice = _parseMoneyInput(_priceController.text);
    if (parsedPrice == null || parsedPrice < 0) {
      setState(() {
        _priceErrorText = 'Ingresa un precio válido mayor o igual a 0';
      });
      return;
    }

    double? parsedCost;
    if (widget.canEditCost) {
      parsedCost = _parseMoneyInput(_costController.text);
      if (parsedCost == null || parsedCost < 0) {
        setState(() {
          _costErrorText = 'Ingresa un costo válido mayor o igual a 0';
        });
        return;
      }
    }

    setState(() {
      _isSaving = true;
    });

    try {
      final variantId = widget.variant['varianteId']?.toString();

      // 1. Guardar precio de venta
      await ref
          .read(inventarioRepositoryProvider)
          .actualizarPrecioVentaVariante(
            productId: widget.productId,
            productVariantId: variantId!,
            bodegaId: widget.bodegaId,
            precioVenta: parsedPrice,
          );

      // 2. Guardar costo si tiene permiso
      if (widget.canEditCost && parsedCost != null) {
        await ref
            .read(inventarioRepositoryProvider)
            .actualizarCostoVariante(
              productId: widget.productId,
              productVariantId: variantId,
              bodegaId: widget.bodegaId,
              costo: parsedCost,
            );
      }

      // Invalida los providers correspondientes para refrescar reactivamente
      ref.invalidate(
        productVariantsProvider((
          id: widget.productId,
          bodegaId: widget.bodegaId,
        )),
      );
      ref.invalidate(productDetailProvider(widget.productId));
      ref.invalidate(
        productPriceHistoryProvider((
          id: widget.productId,
          bodegaId: widget.bodegaId,
        )),
      );

      if (mounted) {
        Navigator.pop(context, {
          'precio': parsedPrice,
          if (parsedCost != null) 'costo': parsedCost,
        });
      }
    } catch (_) {
      setState(() {
        _isSaving = false;
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo actualizar los valores. Intenta nuevamente.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.canEditCost
                  ? 'Editar precio y costo'
                  : 'Editar precio de venta',
              style: AppTypography.h3,
            ),
            const SizedBox(height: 4),
            Text(
              [
                _displaySize(widget.variant['talla']),
                _displayCode(widget.variant['sku']),
              ].join(' · '),
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              key: const Key('pd_precio'),
              controller: _priceController,
              autofocus: !widget.canEditCost,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Precio de venta',
                prefixText: Money.symbol,
                errorText: _priceErrorText,
              ),
              onChanged: (_) {
                if (_priceErrorText != null) {
                  setState(() => _priceErrorText = null);
                }
              },
            ),
            if (widget.canEditCost) ...[
              const SizedBox(height: 16),
              TextField(
                key: const Key('pd_costo'),
                controller: _costController,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Costo',
                  prefixText: Money.symbol,
                  errorText: _costErrorText,
                ),
                onChanged: (_) {
                  if (_costErrorText != null) {
                    setState(() => _costErrorText = null);
                  }
                },
                onSubmitted: _isSaving ? null : (_) => _save(),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('pd_guardar'),
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Guardar'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _isSaving ? null : () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductSummaryCard extends StatelessWidget {
  final Producto product;
  final List<Map<String, dynamic>> variants;

  const _ProductSummaryCard({required this.product, required this.variants});

  @override
  Widget build(BuildContext context) {
    final firstVariant = variants.isNotEmpty ? variants.first : null;
    final variantPriceLabel = _priceLabel(variants);
    final priceLabel = variants.isNotEmpty && variantPriceLabel != _money(0)
        ? variantPriceLabel
        : (product.precioBase ?? 0) > 0
        ? _money(product.precioBase!)
        : _money(product.ultimoPrecioVenta);
    final cost = product.ultimoCosto > 0
        ? product.ultimoCosto
        : (_asDouble(firstVariant?['costo']) ?? 0);
    final stock = variants.fold<double>(
      0,
      (s, v) => s + (_asDouble(v['stock']) ?? 0),
    );
    final hasImage = product.imagenUrl != null && product.imagenUrl!.isNotEmpty;

    return DsCard(
      key: const Key('pd_resumen'),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 56,
              height: 56,
              color: AppColors.bgSurfaceMuted,
              child: hasImage
                  ? Image.network(
                      product.imagenUrl!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    )
                  : null,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _Metric(
              label: 'Stock',
              value: '${_formatQuantity(stock)} und',
            ),
          ),
          Expanded(
            child: _Metric(
              key: const Key('pd_precio_label'),
              label: r'Precio C$',
              value: _compactPrice(priceLabel),
            ),
          ),
          Expanded(
            child: _Metric(label: 'Costo', value: _compactPrice(_money(cost))),
          ),
        ],
      ),
    );
  }
}

/// "C\$ 380.00 - C\$ 400.00" → "380–400"; "C\$ 200.00" → "C\$ 200".
String _compactPrice(String label) {
  final nums = RegExp(r'[\d,]+(?:\.\d+)?')
      .allMatches(label)
      .map((m) => double.tryParse(m.group(0)!.replaceAll(',', '')))
      .whereType<double>()
      .toList();
  String f(double v) =>
      v.truncateToDouble() == v ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  if (nums.isEmpty) return label;
  if (nums.length >= 2 && nums.first != nums.last) {
    return '${f(nums.first)}–${f(nums.last)}';
  }
  return f(nums.first);
}

class _Metric extends StatelessWidget {
  const _Metric({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.bodySmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: AppTypography.titleMedium),
        ),
      ],
    );
  }
}

class _VariantStockCard extends StatelessWidget {
  final Map<String, dynamic> variant;
  final ValueChanged<Map<String, dynamic>>? onEditPrice;

  const _VariantStockCard({required this.variant, this.onEditPrice});

  @override
  Widget build(BuildContext context) {
    final stock = _asDouble(variant['stock']) ?? 0;
    final price = _asDouble(variant['precio']) ?? 0;
    final priceLabel = variant['precioLabel']?.toString() ?? _money(price);
    final tone = stock <= 0
        ? DsTone.danger
        : stock <= 3
        ? DsTone.warning
        : DsTone.success;
    final size = _displaySize(variant['talla']);
    return DsCard(
      key: Key('pd_variante_${variant['talla']}'),
      onTap: onEditPrice == null ? null : () => onEditPrice!(variant),
      semanticLabel:
          '$size, $priceLabel, ${stock <= 0 ? 'agotada' : '${_formatQuantity(stock)} en stock'}',
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  size.toLowerCase().startsWith('talla') || size == 'General'
                      ? size
                      : 'Talla $size',
                  style: AppTypography.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'SKU ${_displayCode(variant['sku'])}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                priceLabel,
                style: AppTypography.titleSmall.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              DsBadge(
                stock <= 0 ? 'Agotada' : '${_formatQuantity(stock)} en stock',
                tone: tone,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PriceHistoryCard extends StatelessWidget {
  final Map<String, dynamic> row;

  const _PriceHistoryCard({required this.row});

  @override
  Widget build(BuildContext context) {
    final date = row['fecha'] as DateTime?;
    final price = _asDouble(row['precio']) ?? 0;
    final qty = _asDouble(row['cantidad']) ?? 0;
    final desc = row['descripcion']?.toString().trim() ?? '';
    return DsListRow(
      title: _displaySize(row['talla']),
      subtitle: [
        _displayCode(row['sku']),
        if (date != null) EsDate.cortaHora(date),
        if (desc.isNotEmpty) desc,
      ].join(' · '),
      leading: const DsIconTile(Icons.sell_outlined, tone: DsTone.success),
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_money(price), style: AppTypography.titleSmall),
          Text(
            '${_formatQuantity(qty)} uds',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      showChevron: false,
    );
  }
}

/// Tipo de movimiento → etiqueta, icono y tono.
({String label, IconData icon, DsTone tone}) _movementKind(Object? tipo) {
  final t = tipo?.toString().toLowerCase() ?? '';
  if (t.contains('entrada') || t.contains('ingreso') || t.contains('compra')) {
    return (
      label: 'Entrada',
      icon: Icons.south_west_rounded,
      tone: DsTone.success,
    );
  }
  if (t.contains('venta')) {
    return (
      label: 'Venta',
      icon: Icons.shopping_bag_outlined,
      tone: DsTone.brand,
    );
  }
  if (t.contains('traslado') || t.contains('transfer')) {
    return (
      label: 'Traslado',
      icon: Icons.swap_horiz_rounded,
      tone: DsTone.info,
    );
  }
  if (t.contains('salida') || t.contains('ajuste') || t.contains('baja')) {
    return (
      label: 'Salida',
      icon: Icons.north_east_rounded,
      tone: DsTone.warning,
    );
  }
  final pretty = t.isEmpty
      ? 'Movimiento'
      : '${t[0].toUpperCase()}${t.substring(1)}';
  return (label: pretty, icon: Icons.swap_vert_rounded, tone: DsTone.neutral);
}

String _money(double value) => Money.format(value);

String _formatPriceInput(double value) {
  if (value.truncateToDouble() == value) return value.toStringAsFixed(0);
  return value.toStringAsFixed(2);
}

double? _parseMoneyInput(String value) {
  final normalized = value.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  return double.tryParse(normalized);
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

String _displaySize(Object? value) {
  final text = value?.toString().trim();
  if (text == null || text.isEmpty || text.toLowerCase() == 'general') {
    return 'Sin talla especifica';
  }
  return text;
}

String _displayCode(Object? value, {String fallback = 'Sin código'}) {
  final text = value?.toString().trim();
  if (text == null || text.isEmpty) return fallback;
  if (text.length <= 22) return text;
  return '${text.substring(0, 18)}...';
}

String _formatQuantity(double value) {
  return value.truncateToDouble() == value
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
}

List<Map<String, dynamic>> _groupVariantRows(List<Map<String, dynamic>> rows) {
  final grouped = <String, Map<String, dynamic>>{};

  for (final row in rows) {
    final talla = _displaySize(row['talla']);
    final color = row['color']?.toString().trim() ?? '';
    final key = '$talla|$color';
    final stock = _asDouble(row['stock']) ?? 0;
    final price = _asDouble(row['precio']) ?? 0;
    final cost = _asDouble(row['costo']) ?? 0;
    final sku = row['sku']?.toString().trim();
    final variantId = row['varianteId']?.toString().trim();

    final current = grouped.putIfAbsent(
      key,
      () => {
        'talla': talla,
        'color': color.isEmpty ? null : color,
        'sku': sku,
        'stock': 0.0,
        'precio': price,
        'costo': cost,
        'precios': <double>[],
        'skus': <String>{},
        'varianteIds': <String>{},
      },
    );

    current['stock'] = (current['stock'] as double) + stock;
    if (price > 0) (current['precios'] as List<double>).add(price);
    if (sku != null && sku.isNotEmpty) {
      (current['skus'] as Set<String>).add(sku);
    }
    if (variantId != null && variantId.isNotEmpty) {
      (current['varianteIds'] as Set<String>).add(variantId);
    }
  }

  final result =
      grouped.values
          .where((item) {
            final stock = item['stock'] as double;
            final talla = item['talla'] as String;
            if (talla == 'Sin talla especifica' && stock <= 0) return false;
            return true;
          })
          .map((item) {
            final skus = item['skus'] as Set<String>;
            final variantIds = item['varianteIds'] as Set<String>;
            final prices = item['precios'] as List<double>;
            final singleSku = skus.isEmpty ? item['sku'] : skus.first;
            return {
              ...item,
              'sku': skus.length <= 1 ? singleSku : 'Varios códigos',
              'varianteId': variantIds.length == 1 ? variantIds.first : null,
              'precioLabel': _priceLabelFromPrices(prices),
            };
          })
          .toList()
        ..sort(
          (a, b) =>
              _displaySize(a['talla']).compareTo(_displaySize(b['talla'])),
        );

  return result;
}

List<Map<String, dynamic>> _groupMovementVariantRows(List rows) {
  final grouped = <String, Map<String, dynamic>>{};

  for (final raw in rows) {
    if (raw is! Map) continue;

    final row = Map<String, dynamic>.from(raw);
    final talla = _displaySize(row['talla'] ?? row['size']);
    final color = row['color']?.toString().trim() ?? '';
    final price = _asDouble(row['precio'] ?? row['price']) ?? 0;
    final qty = _asDouble(row['cantidad'] ?? row['quantity']) ?? 1;
    final sku = (row['sku'] ?? row['qr'])?.toString().trim();
    final key = '$talla|$color|$price';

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

    current['cantidad'] = (current['cantidad'] as double) + qty;
    if (sku != null && sku.isNotEmpty) {
      (current['skus'] as Set<String>).add(sku);
    }
  }

  final result =
      grouped.values.map((item) {
        final skus = item['skus'] as Set<String>;
        final singleSku = skus.isEmpty ? item['sku'] : skus.first;
        return {
          ...item,
          'sku': skus.length <= 1 ? singleSku : 'Varios codigos',
        };
      }).toList()..sort((a, b) {
        final sizeCompare = _displaySize(
          a['talla'],
        ).compareTo(_displaySize(b['talla']));
        if (sizeCompare != 0) return sizeCompare;

        final colorCompare = (a['color'] ?? '').toString().compareTo(
          (b['color'] ?? '').toString(),
        );
        if (colorCompare != 0) return colorCompare;

        return (_asDouble(a['precio']) ?? 0).compareTo(
          _asDouble(b['precio']) ?? 0,
        );
      });

  return result;
}

String _priceLabel(List<Map<String, dynamic>> rows) {
  return _priceLabelFromPrices(
    rows
        .map((row) => _asDouble(row['precio']) ?? 0)
        .where((price) => price > 0)
        .toList(),
  );
}

String _priceLabelFromPrices(List<double> prices) {
  if (prices.isEmpty) return 'C\$ 0.00';
  prices.sort();
  final min = prices.first;
  final max = prices.last;
  if (min == max) return _money(min);
  return '${_money(min)} - ${_money(max)}';
}

class _KardexEntry {
  const _KardexEntry({
    required this.route,
    required this.fecha,
    required this.label,
    required this.icon,
    required this.talla,
    required this.qty,
    required this.precio,
    required this.desc,
    required this.saldo,
  });

  final String? route;
  final DateTime fecha;
  final String label;
  final IconData icon;
  final String talla;
  final double qty;
  final double precio;
  final String desc;
  final double? saldo;
}

class _KardexRow extends StatelessWidget {
  const _KardexRow({required this.entry});

  final _KardexEntry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final entra = e.qty >= 0;
    final tone = entra ? DsTone.success : DsTone.danger;
    final talla = e.talla == 'Sin talla especifica' ? null : 'Talla ${e.talla}';
    final canOpen = e.route != null;
    return DsCard(
      padding: const EdgeInsets.all(12),
      onTap: canOpen ? () => context.push(e.route!) : null,
      child: Row(
        children: [
          DsIconTile(
            entra ? Icons.south_rounded : Icons.north_east_rounded,
            tone: tone,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [e.label, ?talla].join(' · '),
                  style: AppTypography.titleSmall,
                ),
                Text(
                  [
                    EsDate.hora(e.fecha),
                    if (e.desc.isNotEmpty) e.desc,
                    if (e.precio > 0) _money(e.precio),
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${entra ? '+' : '−'}${_formatQuantity(e.qty.abs())}',
                style: AppTypography.titleMedium.copyWith(
                  color: entra ? AppColors.textSuccess : AppColors.textDanger,
                ),
              ),
              if (e.saldo != null) ...[
                const SizedBox(height: 4),
                DsBadge(
                  'Saldo ${_formatQuantity(e.saldo!)}',
                  tone: DsTone.neutral,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
