import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
  static const _todos = 'Todos';
  static const _sinCategoria = 'Sin categoría';
  static const _atencion = 'Necesitan atención';

  String _searchQuery = '';
  String _selected = _todos;
  String? _subtitle;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Productos',
          subtitle: _subtitle,
          showBackButton: true,
          actions: [],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  void _syncSubtitle(int total) {
    final s = '$total en el catálogo';
    if (s == _subtitle) return;
    _subtitle = s;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final productosAsync = ref.watch(listaProductosProvider);
    final categorias = ref.watch(listCategoriasAllProvider).value ?? [];
    final byId = {for (final c in categorias) c.id: c};

    String? path(String? id) {
      final c = byId[id];
      if (c == null) return null;
      final parent = byId[c.categoriaPadreId];
      return parent == null ? c.nombre : '${parent.nombre} › ${c.nombre}';
    }

    bool inCategory(ProductCatalogItemDrift p, String name) {
      final c = byId[p.categoriaId];
      if (c == null) return false;
      return c.nombre == name || byId[c.categoriaPadreId]?.nombre == name;
    }

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: productosAsync.when(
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
          _syncSubtitle(productos.length);
          bool noCat(ProductCatalogItemDrift p) => byId[p.categoriaId] == null;
          bool noPrice(ProductCatalogItemDrift p) => p.precioVenta <= 0;
          final sinCat = productos.where(noCat).length;
          final sinPrecio = productos.where(noPrice).length;
          final atencion = productos
              .where((p) => noCat(p) || noPrice(p))
              .length;

          // Chips sin duplicados: categorías raíz usadas por algún producto.
          final names = <String>{};
          for (final p in productos) {
            final c = byId[p.categoriaId];
            if (c == null) continue;
            names.add(byId[c.categoriaPadreId]?.nombre ?? c.nombre);
          }
          final chips = [
            _todos,
            ...(names.toList()..sort()),
            if (sinCat > 0) _sinCategoria,
          ];

          final query = _searchQuery.trim().toLowerCase();
          final filtered = productos.where((p) {
            final okCat = switch (_selected) {
              _todos => true,
              _sinCategoria => noCat(p),
              _atencion => noCat(p) || noPrice(p),
              final name => inCategory(p, name),
            };
            if (!okCat) return false;
            if (query.isEmpty) return true;
            return p.nombre.toLowerCase().contains(query) ||
                p.sku.toLowerCase().contains(query) ||
                (path(p.categoriaId)?.toLowerCase().contains(query) ?? false);
          }).toList();

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                sliver: SliverList.list(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('pl_search'),
                            onChanged: (val) =>
                                setState(() => _searchQuery = val),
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
                          key: const Key('pl_escanear'),
                          tooltip: 'Escanear código',
                          style: IconButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => context.push('/barcode-scanner'),
                          icon: const Icon(Icons.qr_code_scanner),
                        ),
                      ],
                    ),
                    if (atencion > 0) ...[
                      const SizedBox(height: 12),
                      DsBanner(
                        key: const Key('pl_atencion'),
                        title: atencion == 1
                            ? '1 producto necesita atención'
                            : '$atencion productos necesitan atención',
                        message: [
                          if (sinCat > 0) '$sinCat sin categoría',
                          if (sinPrecio > 0) '$sinPrecio sin precio',
                        ].join(' · '),
                        tone: DsTone.warning,
                        icon: Icons.warning_amber_rounded,
                        actionLabel: 'Revisar',
                        onAction: () => setState(() => _selected = _atencion),
                      ),
                    ],
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          if (_selected == _atencion)
                            _chip(_atencion, 'atencion'),
                          for (final c in chips) _chip(c, c),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(hasProducts: productos.isNotEmpty),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, i) {
                      final p = filtered[i];
                      return _buildProductRow(
                        p,
                        path(p.categoriaId),
                        noPrice(p),
                      );
                    },
                  ),
                ),
            ],
          );
        },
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

  Widget _chip(String label, String id) {
    final selected = _selected == label;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        key: Key('pl_cat_$id'),
        label: Text(label),
        selected: selected,
        showCheckmark: true,
        checkmarkColor: AppColors.textOnBrand,
        selectedColor: AppColors.bgBrand,
        backgroundColor: AppColors.bgSurface,
        labelStyle: AppTypography.labelLarge.copyWith(
          color: selected ? AppColors.textOnBrand : AppColors.textPrimary,
        ),
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? AppColors.bgBrand : AppColors.borderDefault,
          ),
        ),
        onSelected: (_) => setState(() => _selected = label),
      ),
    );
  }

  Widget _buildProductRow(
    ProductCatalogItemDrift product,
    String? categoryPath,
    bool noPrice,
  ) {
    final hasImage =
        (product.imagenLocal != null &&
            File(product.imagenLocal!).existsSync()) ||
        (product.imagenUrl?.isNotEmpty ?? false);
    final subtitle = categoryPath ?? 'Sin categoría';
    final price = noPrice ? r'C$ —' : Money.format(product.precioVenta);

    return DsCard(
      key: Key('pl_product_${product.id}'),
      onTap: () => _navigateToAddEditProduct(existingProduct: product),
      semanticLabel: '${product.nombre}, $subtitle, $price',
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          GestureDetector(
            onTap: hasImage ? () => _openFullScreenImage(product) : null,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox.square(
                dimension: 48,
                child: ColoredBox(
                  color: AppColors.bgSurfaceMuted,
                  child: hasImage
                      ? _buildImageWidget(product)
                      : const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.nombre,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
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
                price,
                style: AppTypography.titleSmall.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
              if (noPrice || categoryPath == null) ...[
                const SizedBox(height: 4),
                DsBadge(
                  noPrice ? 'Sin precio' : 'Sin categoría',
                  tone: DsTone.warning,
                ),
              ],
            ],
          ),
        ],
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
    Navigator.of(context, rootNavigator: true).push(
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
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (context) =>
            ProductCreateScreen(productToEdit: existingProduct?.producto),
      ),
    );
  }
}
