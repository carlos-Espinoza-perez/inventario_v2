import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/inventory/data/repositories/inventario_repository.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/inventory/presentation/widgets/categoria_filter_list.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/warehouse_inventory_provider.dart';
import 'package:inventario_v2/core/global_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

class WarehouseInventoryScreen extends ConsumerStatefulWidget {
  final String warehouseId;
  const WarehouseInventoryScreen({super.key, required this.warehouseId});

  @override
  ConsumerState<WarehouseInventoryScreen> createState() =>
      _WarehouseInventoryScreenState();
}

class _WarehouseInventoryScreenState
    extends ConsumerState<WarehouseInventoryScreen>
    with AppBarConfigMixin {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = "";
  String _subtitle = "Inventario actual";

  @override
  void initState() {
    super.initState();

    // Escuchar cambios en el buscador para filtrar localmente
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void configureAppBar() {
    _updateAppBarTitle();
  }

  // Método para actualizar el título del AppBar reactivamente
  void _updateAppBarTitle() {
    final bodegaAsync = ref.watch(bodegaByIdProvider(widget.warehouseId));

    bodegaAsync.when(
      data: (bodega) {
        Future.microtask(() {
          if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
          ref
              .read(appBarProvider.notifier)
              .setOptions(
                title: bodega?.nombre ?? "Bodega",
                subtitle: _subtitle,
                showBackButton: true,
                actions: [
                  IconButton(
                    onPressed: () {
                      context.push('/warehouse-history/${widget.warehouseId}');
                    },
                    icon: const Icon(
                      Icons.history,
                      color: AppColors.textPrimary,
                    ),
                    tooltip: "Historial de movimientos",
                  ),
                ],
              );
        });
      },
      loading: () {
        Future.microtask(() {
          if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
          ref
              .read(appBarProvider.notifier)
              .setOptions(
                title: "Cargando...",
                subtitle: _subtitle,
                showBackButton: true,
                actions: [
                  IconButton(
                    onPressed: () {
                      context.push('/warehouse-history/${widget.warehouseId}');
                    },
                    icon: const Icon(
                      Icons.history,
                      color: AppColors.textPrimary,
                    ),
                    tooltip: "Historial de movimientos",
                  ),
                ],
              );
        });
      },
      error: (error, stack) {
        Future.microtask(() {
          if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
          ref
              .read(appBarProvider.notifier)
              .setOptions(
                title: "Bodega",
                subtitle: _subtitle,
                showBackButton: true,
                actions: [
                  IconButton(
                    onPressed: () {
                      context.push('/warehouse-history/${widget.warehouseId}');
                    },
                    icon: const Icon(
                      Icons.history,
                      color: AppColors.textPrimary,
                    ),
                    tooltip: "Historial de movimientos",
                  ),
                ],
              );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // Actualizar el AppBar con el nombre de la bodega
    _updateAppBarTitle();

    // Escuchar el provider
    final inventoryAsync = ref.watch(
      warehouseInventoryProvider(widget.warehouseId),
    );

    final selectedFilter = ref.watch(filtroCategoriaSeleccionadoProvider);
    final categoriesAsync = ref.watch(listCategoriasAllProvider);
    final categories = categoriesAsync.value ?? const [];

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('wi_search'),
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Buscar producto o SKU',
                      prefixIcon: const Icon(Icons.search_rounded),
                      filled: true,
                      fillColor: AppColors.bgSurfaceMuted,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const Key('wi_escanear'),
                  tooltip: 'Escanear código',
                  style: IconButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  onPressed: () => context.push(
                    '/barcode-scanner?bodegaId=${widget.warehouseId}',
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 8, bottom: 4),
            child: CategoriaFilterList(),
          ),
          Expanded(
            child: inventoryAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, stack) => Padding(
                padding: const EdgeInsets.all(16),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: DsBanner(
                    tone: DsTone.danger,
                    icon: Icons.error_outline_rounded,
                    title: 'No pudimos cargar el inventario',
                    message: '$err',
                    actionLabel: 'Reintentar',
                    onAction: () => ref.invalidate(
                      warehouseInventoryProvider(widget.warehouseId),
                    ),
                  ),
                ),
              ),
              data: (products) {
                final groupedProducts = _groupProducts(products);
                final unidades = groupedProducts.fold<double>(
                  0,
                  (a, p) => a + (p.stock > 0 ? p.stock : 0),
                );
                final conStock = groupedProducts
                    .where((p) => p.stock >= 1)
                    .length;
                final u = unidades.truncateToDouble() == unidades
                    ? unidades.toStringAsFixed(0)
                    : unidades.toStringAsFixed(1);
                final sub =
                    '$u ${unidades == 1 ? 'unidad' : 'unidades'} · '
                    '$conStock ${conStock == 1 ? 'producto' : 'productos'}';
                if (sub != _subtitle) {
                  _subtitle = sub;
                  Future.microtask(() {
                    if (mounted) setState(() {});
                  });
                }

                // Categorías dependientes (subcategorías) si hay filtro activo
                final Set<String> targetCategoryIds = {};
                if (selectedFilter != null &&
                    selectedFilter != kFiltroBajoStock) {
                  targetCategoryIds.add(selectedFilter);
                  for (final cat in categories) {
                    if (cat.categoriaPadreId == selectedFilter) {
                      targetCategoryIds.add(cat.id);
                    }
                  }
                }

                final filteredProducts =
                    groupedProducts.where((p) {
                      final matchesSearch =
                          p.nombre.toLowerCase().contains(_searchQuery) ||
                          p.sku.toLowerCase().contains(_searchQuery) ||
                          p.tallasDisponibles.any(
                            (size) => size.toLowerCase().contains(_searchQuery),
                          );
                      if (!matchesSearch) return false;
                      if (selectedFilter == kFiltroBajoStock) {
                        return p.stock <= 3.0 && p.stock >= 1.0;
                      } else if (selectedFilter != null) {
                        return targetCategoryIds.contains(p.categoria) &&
                            p.stock >= 1.0;
                      }
                      return true;
                    }).toList()..sort((a, b) {
                      final ao = a.stock >= 1 ? 0 : 1;
                      final bo = b.stock >= 1 ? 0 : 1;
                      return ao != bo ? ao - bo : a.nombre.compareTo(b.nombre);
                    });

                if (filteredProducts.isEmpty) {
                  return DsEmptyState(
                    icon: _searchQuery.isEmpty
                        ? Icons.inventory_2_outlined
                        : Icons.search_off_rounded,
                    title: _searchQuery.isEmpty
                        ? (selectedFilter == kFiltroBajoStock
                              ? 'Nada con stock bajo'
                              : selectedFilter != null
                              ? 'Sin productos en esta categoría'
                              : 'Esta bodega está vacía')
                        : 'Sin coincidencias',
                    description: _searchQuery.isEmpty
                        ? 'Registra una entrada para agregar productos.'
                        : 'Prueba con otro nombre, SKU o talla.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  itemCount: filteredProducts.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final prod = filteredProducts[index];
                    return _ProductCard(
                      productId: prod.productoId,
                      nombre: prod.nombre,
                      sku: prod.sku,
                      stock: prod.stock,
                      precioLabel: prod.precioLabel,
                      costo: prod.costo,
                      categoria: prod.categoria,
                      imageUrl: prod.imagen,
                      warehouseId: widget.warehouseId,
                      tallaActual: prod.talla,
                      tallasDisponibles: prod.tallasDisponibles,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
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
                child: FilledButton.icon(
                  key: const Key('wi_entrada'),
                  onPressed: () =>
                      context.push('/batch-entry/${widget.warehouseId}'),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('Entrada'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.tonalIcon(
                  key: const Key('wi_traslado'),
                  onPressed: () =>
                      context.push('/warehouse-transfer/${widget.warehouseId}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.bgBrandSubtle,
                    foregroundColor: AppColors.textBrand,
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded),
                  label: const Text('Traslado'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_GroupedInventoryProduct> _groupProducts(List<InventarioDTO> products) {
    final grouped = <String, _GroupedInventoryProduct>{};

    for (final product in products) {
      grouped.update(
        product.productoId,
        (current) => current.add(product),
        ifAbsent: () => _GroupedInventoryProduct.from(product),
      );
    }

    return grouped.values.toList()
      ..sort((a, b) => a.nombre.compareTo(b.nombre));
  }
}

class _GroupedInventoryProduct {
  final String productoId;
  final String nombre;
  final String sku;
  final String talla;
  final String categoria;
  final double stock;
  final double costo;
  final String? imagen;
  final List<String> tallasDisponibles;
  final List<double> precios;

  const _GroupedInventoryProduct({
    required this.productoId,
    required this.nombre,
    required this.sku,
    required this.talla,
    required this.categoria,
    required this.stock,
    required this.costo,
    required this.imagen,
    required this.tallasDisponibles,
    required this.precios,
  });

  factory _GroupedInventoryProduct.from(InventarioDTO product) {
    final talla = product.talla.trim();
    return _GroupedInventoryProduct(
      productoId: product.productoId,
      nombre: product.nombre,
      sku: product.sku,
      talla: _isRealSize(talla) ? talla : 'General',
      categoria: product.categoria,
      stock: product.stock,
      costo: product.costo,
      imagen: product.imagen,
      tallasDisponibles: (_isRealSize(talla) && product.stock > 0)
          ? <String>[talla]
          : <String>[],
      precios: product.precio > 0 ? <double>[product.precio] : <double>[],
    );
  }

  _GroupedInventoryProduct add(InventarioDTO product) {
    final talla = product.talla.trim();
    final nextTallas = {...tallasDisponibles};
    if (_isRealSize(talla) && product.stock > 0) {
      nextTallas.add(talla);
    }

    final nextPrecios = [...precios];
    if (product.precio > 0) {
      nextPrecios.add(product.precio);
    }

    final nextSku = sku == product.sku ? sku : 'Varios códigos';
    final sortedTallas = nextTallas.toList()..sort();

    return _GroupedInventoryProduct(
      productoId: productoId,
      nombre: nombre,
      sku: nextSku,
      talla: sortedTallas.length == 1 ? sortedTallas.first : 'General',
      categoria: categoria,
      stock: stock + product.stock,
      costo: costo > 0 ? costo : product.costo,
      imagen: imagen ?? product.imagen,
      tallasDisponibles: sortedTallas,
      precios: nextPrecios,
    );
  }

  String get precioLabel {
    if (precios.isEmpty) return 'Sin precio';

    String n(double v) =>
        v.truncateToDouble() == v ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    final sorted = [...precios]..sort();
    final min = sorted.first;
    final max = sorted.last;
    if (min == max) return 'C\$ ${n(min)}';
    return 'C\$ ${n(min)}–${n(max)}';
  }

  static bool _isRealSize(String value) {
    return value.isNotEmpty && value.toLowerCase() != 'general';
  }
}

// ------------------------------------------------------------------
// WIDGETS AUXILIARES (COMPONENTES UI)
// ------------------------------------------------------------------

class _ProductCard extends StatelessWidget {
  final String productId;
  final String nombre;
  final String sku;
  final double stock;
  final String precioLabel;
  final double costo;
  final String categoria;
  final String? imageUrl;
  final String warehouseId;
  final String tallaActual;
  final List<String> tallasDisponibles;

  const _ProductCard({
    required this.productId,
    required this.nombre,
    required this.sku,
    required this.stock,
    required this.precioLabel,
    required this.costo,
    required this.categoria,
    this.imageUrl,
    required this.warehouseId,
    required this.tallaActual,
    required this.tallasDisponibles,
  });

  String _formatTallas(List<String> tallas) => tallas.length <= 3
      ? tallas.join(' · ')
      : '${tallas.take(3).join(' · ')} +${tallas.length - 3}';

  @override
  Widget build(BuildContext context) {
    final agotado = stock < 1;
    final isLowStock = !agotado && stock <= 3;
    final stockLabel = stock.truncateToDouble() == stock
        ? stock.toStringAsFixed(0)
        : stock.toStringAsFixed(1);
    final meta = agotado
        ? 'Sin variantes con stock'
        : [
            if (tallasDisponibles.isNotEmpty)
              '${tallasDisponibles.length == 1 ? 'Talla' : 'Tallas'} '
                  '${_formatTallas(tallasDisponibles)}',
            precioLabel,
          ].join(' · ');
    final (badge, tone) = agotado
        ? ('Agotado', DsTone.danger)
        : isLowStock
        ? ('Stock bajo', DsTone.warning)
        : ('En stock', DsTone.success);

    return Opacity(
      opacity: agotado ? 0.6 : 1,
      child: DsCard(
        key: Key('wi_product_$productId'),
        padding: const EdgeInsets.all(12),
        semanticLabel: '$nombre, $stockLabel unidades, $badge, $precioLabel',
        onTap: () =>
            context.push('/product-detail/$productId?bodegaId=$warehouseId'),
        child: Row(
          children: [
            _ProductImage(imageUrl: imageUrl, categoria: categoria),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nombre,
                    style: AppTypography.titleSmall.copyWith(
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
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
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$stockLabel und',
                  style: AppTypography.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                DsBadge(badge, tone: tone),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductImage extends StatelessWidget {
  final String? imageUrl;
  final String categoria;

  const _ProductImage({required this.imageUrl, required this.categoria});

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 56,
        height: 56,
        color: AppColors.bgSurfaceMuted,
        child: hasImage
            ? Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  _getCategoryIcon(categoria),
                  color: AppColors.iconMuted,
                ),
              )
            : Icon(_getCategoryIcon(categoria), color: AppColors.iconMuted),
      ),
    );
  }

  IconData _getCategoryIcon(String categoria) {
    final cat = categoria.toLowerCase();
    if (cat.contains('ropa') ||
        cat.contains('camisa') ||
        cat.contains('pantal')) {
      return Icons.checkroom_rounded;
    } else if (cat.contains('calzado') || cat.contains('zapato')) {
      return Icons.hiking_rounded;
    } else if (cat.contains('hogar')) {
      return Icons.coffee_rounded;
    } else if (cat.contains('accesorio') || cat.contains('gorra')) {
      return Icons.backpack_outlined;
    }
    return Icons.inventory_2_outlined;
  }
}
