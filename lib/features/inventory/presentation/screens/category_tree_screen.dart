import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/db/models/product_catalog_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/producto_provider.dart';

class CategoryTreeScreen extends ConsumerStatefulWidget {
  const CategoryTreeScreen({super.key});

  @override
  ConsumerState<CategoryTreeScreen> createState() => _CategoryTreeScreenState();
}

class _CategoryTreeScreenState extends ConsumerState<CategoryTreeScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Árbol del catálogo',
          subtitle: 'Categorías, marcas y productos',
          showBackButton: true,
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final categoriasAsync = ref.watch(listCategoriasAllProvider);
    final productosAsync = ref.watch(listaProductosProvider);

    Widget error(Object err) => Padding(
      padding: const EdgeInsets.all(16),
      child: DsBanner(
        title: 'No se pudo cargar el catálogo',
        message: '$err',
        tone: DsTone.danger,
        icon: Icons.error_outline,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: productosAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => error(err),
        data: (productos) => categoriasAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => error(err),
          data: (categorias) =>
              _CategoryTreeBody(categorias: categorias, productos: productos),
        ),
      ),
    );
  }
}

class _CategoryTreeBody extends StatelessWidget {
  final List<Categoria> categorias;
  final List<ProductCatalogItemDrift> productos;

  const _CategoryTreeBody({required this.categorias, required this.productos});

  @override
  Widget build(BuildContext context) {
    if (categorias.isEmpty) {
      return const Center(
        child: DsEmptyState(
          title: 'Sin categorías',
          description: 'Crea categorías para organizar tu catálogo.',
          icon: Icons.account_tree_outlined,
        ),
      );
    }

    final rootCategories =
        categorias.where((cat) => cat.categoriaPadreId == null).toList()
          ..sort((a, b) => a.nombre.compareTo(b.nombre));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: DsKpiCard(
                key: const ValueKey('ct_kpi_categorias'),
                label: 'Categorías',
                value: '${rootCategories.length}',
                icon: Icons.category_outlined,
                caption: '${categorias.length} en total',
                tone: DsTone.brand,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DsKpiCard(
                key: const ValueKey('ct_kpi_productos'),
                label: 'Productos',
                value: '${productos.length}',
                icon: Icons.inventory_2_outlined,
                tone: DsTone.info,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const DsSectionHeader('Categorías principales'),
        const SizedBox(height: 8),
        ...rootCategories.map(
          (root) => _CategoryNode(
            category: root,
            allCategories: categorias,
            products: productos,
            depth: 0,
          ),
        ),
      ],
    );
  }
}

class _CategoryNode extends StatelessWidget {
  final Categoria category;
  final List<Categoria> allCategories;
  final List<ProductCatalogItemDrift> products;
  final int depth;

  const _CategoryNode({
    required this.category,
    required this.allCategories,
    required this.products,
    required this.depth,
  });

  @override
  Widget build(BuildContext context) {
    final directChildren =
        allCategories
            .where((item) => item.categoriaPadreId == category.id)
            .toList()
          ..sort((a, b) => a.nombre.compareTo(b.nombre));
    final matchingProducts =
        products.where((product) => product.categoriaId == category.id).toList()
          ..sort((a, b) => a.nombre.compareTo(b.nombre));

    final subtitle = directChildren.isEmpty
        ? '${matchingProducts.length} productos'
        : '${directChildren.length} subcategorías · ${matchingProducts.length} productos';

    return Padding(
      padding: EdgeInsets.only(left: depth == 0 ? 0 : 8, bottom: 8),
      child: DsCard(
        key: ValueKey('ct_cat_${category.id}'),
        padding: EdgeInsets.zero,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            leading: DsIconTile(
              depth == 0
                  ? Icons.category_outlined
                  : Icons.subdirectory_arrow_right,
              tone: DsTone.brand,
            ),
            title: Text(
              category.nombre,
              style: AppTypography.titleMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
            subtitle: Text(
              subtitle,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            children: [
              ...directChildren.map(
                (child) => _CategoryNode(
                  category: child,
                  allCategories: allCategories,
                  products: products,
                  depth: depth + 1,
                ),
              ),
              if (matchingProducts.isNotEmpty)
                _BrandSection(products: matchingProducts),
              if (directChildren.isEmpty && matchingProducts.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.bgSurfaceMuted,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Esta categoría aún no tiene productos.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BrandSection extends StatelessWidget {
  final List<ProductCatalogItemDrift> products;

  const _BrandSection({required this.products});

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<ProductCatalogItemDrift>>{};
    for (final product in products) {
      final specs = _decodeSpecs(product.producto.especificacionJson);
      final brand = (specs['brand'] ?? 'Sin marca').toString();
      grouped.putIfAbsent(brand, () => []).add(product);
    }

    final brands = grouped.keys.toList()..sort();
    return Column(
      children: brands.map((brand) {
        final items = grouped[brand]!;
        return Container(
          margin: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
            color: AppColors.bgSurfaceMuted,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.borderDefault),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              leading: const DsIconTile(Icons.sell_outlined, tone: DsTone.info),
              title: Text(
                brand,
                style: AppTypography.titleSmall.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              subtitle: Text(
                '${items.length} productos',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              children: items
                  .map(
                    (product) => Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: DsListRow(
                        key: ValueKey('ct_prod_${product.id}'),
                        title: product.nombre,
                        subtitle: product.sku.isNotEmpty
                            ? 'SKU ${product.sku}'
                            : 'Sin SKU',
                        leading: const DsIconTile(
                          Icons.inventory_2_outlined,
                          tone: DsTone.neutral,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        );
      }).toList(),
    );
  }

  Map<String, dynamic> _decodeSpecs(String? value) {
    if (value == null || value.isEmpty) return const {};
    try {
      final decoded = jsonDecode(value);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } catch (_) {
      return const {};
    }
  }
}
