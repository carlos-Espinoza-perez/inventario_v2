import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/models/product_catalog_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/producto_provider.dart';

import 'product_create_screen.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/utils/money.dart';

class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen>
    with AppBarConfigMixin {
  String _searchQuery = '';
  String _selectedCategoryId = 'Todos';

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Catálogo', showBackButton: true, actions: []);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final productosAsync = ref.watch(listaProductosProvider);
    final categoriasAsync = ref.watch(listCategoriasAllProvider);
    final categorias = categoriasAsync.value ?? [];
    final categoriaMap = {for (final c in categorias) c.id: c.nombre};

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Column(
        children: [
          Container(
            color: AppColors.bgSurface,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                TextField(
                  key: const Key('pl_search'),
                  onChanged: (val) => setState(() => _searchQuery = val),
                  decoration: const InputDecoration(
                    hintText: 'Buscar por nombre o SKU',
                    prefixIcon: Icon(Icons.search_rounded),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 48,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      _buildCategoryChip('Todos', 'Todos'),
                      for (final cat in categorias)
                        _buildCategoryChip(cat.nombre, cat.id),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: productosAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Padding(
                padding: const EdgeInsets.all(16),
                child: DsBanner(
                  title: 'No se pudo cargar el catálogo',
                  message: '$err',
                  tone: DsTone.danger,
                  icon: Icons.error_outline,
                  actionLabel: 'Reintentar',
                  onAction: () => ref.invalidate(listaProductosProvider),
                ),
              ),
              data: (productos) {
                final query = _searchQuery.trim().toLowerCase();
                final filteredProducts = productos.where((p) {
                  final matchesCategory =
                      _selectedCategoryId == 'Todos' ||
                      p.categoriaId == _selectedCategoryId;
                  final matchesSearch =
                      p.nombre.toLowerCase().contains(query) ||
                      p.sku.toLowerCase().contains(query);
                  return matchesCategory && matchesSearch;
                }).toList();

                if (filteredProducts.isEmpty) {
                  return _buildEmptyState(hasProducts: productos.isNotEmpty);
                }

                return LayoutBuilder(
                  builder: (context, c) {
                    final scale = MediaQuery.textScalerOf(context).scale(1);
                    final columns = (c.maxWidth / 180).floor().clamp(1, 4);
                    return GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisExtent: 150 + 70 * scale,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: filteredProducts.length,
                      itemBuilder: (context, index) {
                        final product = filteredProducts[index];
                        final categoryName =
                            categoriaMap[product.categoriaId] ??
                            'Sin categoría';
                        return _buildProductGridCard(product, categoryName);
                      },
                    );
                  },
                );
              },
            ),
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
          child: FilledButton.icon(
            key: const Key('pl_nuevo'),
            onPressed: () => _navigateToAddEditProduct(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Nuevo producto'),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryChip(String label, String id) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        key: Key('pl_cat_$id'),
        label: Text(label),
        selected: _selectedCategoryId == id,
        onSelected: (_) => setState(() => _selectedCategoryId = id),
      ),
    );
  }

  Widget _buildProductGridCard(
    ProductCatalogItemDrift product,
    String categoryName,
  ) {
    return Semantics(
      key: Key('pl_product_${product.id}'),
      button: true,
      label: '${product.nombre}, ${Money.format(product.precioVenta)}',
      child: Material(
        color: AppColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.borderDefault),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _navigateToAddEditProduct(existingProduct: product),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: AppColors.bgSurfaceMuted,
                      child: _buildImageWidget(product),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IconButton(
                        tooltip: 'Ver foto',
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.bgSurface.withValues(
                            alpha: 0.9,
                          ),
                        ),
                        icon: const Icon(
                          Icons.zoom_out_map_rounded,
                          size: 18,
                          color: AppColors.iconDefault,
                        ),
                        onPressed: () => _openFullScreenImage(product),
                      ),
                    ),
                  ],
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
                    const SizedBox(height: 4),
                    Text(
                      Money.format(product.precioVenta),
                      style: AppTypography.labelLarge.copyWith(
                        color: AppColors.textBrand,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

  Widget _buildImageWidget(
    ProductCatalogItemDrift product, {
    BoxFit fit = BoxFit.cover,
  }) {
    if (product.imagenLocal != null &&
        File(product.imagenLocal!).existsSync()) {
      return Image.file(
        File(product.imagenLocal!),
        fit: fit,
        width: double.infinity,
        height: double.infinity,
      );
    }

    if (product.imagenUrl != null && product.imagenUrl!.isNotEmpty) {
      return CachedNetworkImage(
        imageUrl: product.imagenUrl!,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        placeholder: (context, url) => Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.teal100,
            ),
          ),
        ),
        errorWidget: (context, url, error) => _buildPlaceholder(),
        fadeInDuration: const Duration(milliseconds: 300),
      );
    }

    return _buildPlaceholder();
  }

  void _openFullScreenImage(ProductCatalogItemDrift product) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          backgroundColor: AppColors.textPrimary,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.close, color: Colors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          body: Center(
            child: InteractiveViewer(
              panEnabled: true,
              minScale: 0.5,
              maxScale: 4,
              child: SizedBox(
                width: double.infinity,
                height: double.infinity,
                child: _buildImageWidget(product, fit: BoxFit.contain),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlaceholder() {
    return Center(
      child: Icon(
        Icons.checkroom,
        size: 50,
        color: AppColors.bgBrand.withValues(alpha: 0.3),
      ),
    );
  }

  Widget _buildEmptyState({required bool hasProducts}) {
    return hasProducts
        ? const DsEmptyState(
            icon: Icons.search_off_rounded,
            title: 'Sin resultados',
            description: 'Prueba con otro nombre, SKU o categoría.',
          )
        : DsEmptyState(
            icon: Icons.checkroom_outlined,
            title: 'Aún no tienes productos',
            description: 'Crea tu primer producto para empezar a vender.',
            actionLabel: 'Nuevo producto',
            onAction: () => _navigateToAddEditProduct(),
          );
  }

  void _navigateToAddEditProduct({ProductCatalogItemDrift? existingProduct}) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            ProductCreateScreen(productToEdit: existingProduct?.producto),
      ),
    );
  }
}
