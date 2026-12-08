import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/providers/supabase_provider.dart';
import 'package:inventario_v2/core/services/app_logger.dart';
import 'package:inventario_v2/core/services/image_storage_service.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/features/inventory/presentation/widgets/autocomplete_field_product_create.dart';
import 'package:inventario_v2/features/inventory/utils/magic_text_parser.dart';
import 'package:inventario_v2/features/inventory/presentation/providers/product_creation_memory_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

class ProductCreateScreen extends ConsumerStatefulWidget {
  final Producto? productToEdit;
  final String? initialBarcode;

  const ProductCreateScreen({
    super.key,
    this.productToEdit,
    this.initialBarcode,
  });

  @override
  ConsumerState<ProductCreateScreen> createState() =>
      _ProductCreateScreenState();
}

class _ProductCreateScreenState extends ConsumerState<ProductCreateScreen>
    with AppBarConfigMixin {
  final Color _primaryColor = AppColors.bgBrand;
  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();

  // Ocultos / Avanzados
  final TextEditingController _categoryCtrl = TextEditingController();
  final TextEditingController _subCategoryCtrl = TextEditingController();
  final TextEditingController _brandCtrl = TextEditingController();
  final TextEditingController _detailCtrl = TextEditingController();

  String? _selectedImagePath;
  bool _isSaving = false;
  bool _showAdvancedOptions = false;
  final Set<String> _selectedTallas = {};

  final List<String> _brands = const [
    'Anabell',
    'Apolo',
    'Aurora',
    'Azucena',
    'Azura',
    'Crocs',
    'Differ',
    'Elena',
    'Emeli Engreida',
    'GQ',
    'Gotica',
    'Happy',
    'Hot',
    'Isabella',
    'Jingo',
    'Kallua',
    "Levi's",
    'Liverpool',
    'Lovable',
    'Lucatonica',
    'Mobex',
    'NY',
    'Nike',
    'Original',
    'Penguin',
    'Piecitos',
    'Probox',
    'Rasi',
    'Roca',
    'Senador',
    'SF',
    'Tommy Hilfiger',
    'Toxica',
    'Triyons',
    'Vicio',
    'Wearwold',
    'Wrangler',
    'Yumbo',
  ];

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: widget.productToEdit != null
              ? 'Editar Producto'
              : 'Nuevo Producto',
          showBackButton: true,
          actions: [],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      configureAppBar();
      _populateFieldsForEditOrMemory();
      if (widget.productToEdit == null) {
        _nameFocusNode.requestFocus();
      }
    });

    _nameController.addListener(() {
      if (!_showAdvancedOptions) {
        _runMagicParsing();
      }
    });
  }

  void _runMagicParsing() {
    final text = _nameController.text;
    if (text.trim().isEmpty) {
      _categoryCtrl.clear();
      _subCategoryCtrl.clear();
      _brandCtrl.clear();
      _populateFieldsForEditOrMemory();
      if (mounted) setState(() {});
      return;
    }
    if (text.trim().length < 3) return;

    final categoriasAll = ref.read(listCategoriasAllProvider).value ?? [];

    // Parse Category
    final parsedCat = MagicTextParser.extractCategory(
      text: text,
      allCategories: categoriasAll,
    );
    if (parsedCat['child'] != null) {
      _subCategoryCtrl.text = parsedCat['child']!.nombre;
      if (parsedCat['parent'] != null) {
        _categoryCtrl.text = parsedCat['parent']!.nombre;
      }
    } else if (parsedCat['parent'] != null) {
      _categoryCtrl.text = parsedCat['parent']!.nombre;
      _subCategoryCtrl.text = '';
    }

    // Parse Brand
    final parsedBrand = MagicTextParser.extractBrand(
      text: text,
      knownBrands: _brands,
    );
    if (parsedBrand != null) {
      _brandCtrl.text = parsedBrand;
    }

    if (mounted) setState(() {});
  }

  void _populateFieldsForEditOrMemory() {
    if (widget.productToEdit != null) {
      final product = widget.productToEdit!;
      _nameController.text = product.nombre;
      _selectedImagePath = product.imagenLocal;
      if (product.especificacionJson != null &&
          product.especificacionJson!.isNotEmpty) {
        try {
          final specs = jsonDecode(product.especificacionJson!);
          if (specs is Map<String, dynamic>) {
            _brandCtrl.text = specs['brand']?.toString() ?? '';
            _detailCtrl.text = specs['detail']?.toString() ?? '';
            _categoryCtrl.text =
                specs['parent_category']?.toString() ??
                specs['category']?.toString() ??
                '';
            if (specs['parent_category'] != null) {
              _subCategoryCtrl.text = specs['category']?.toString() ?? '';
            }
          }
        } catch (e, st) {
          AppLogger.error('Error decodificando specs en product_create', e, st);
        }
      }
    } else {
      // Cargar de memoria "Sticky" para lote
      final memory = ref.read(productCreationMemoryProvider);
      if (memory.categoryName.isNotEmpty) {
        _categoryCtrl.text = memory.categoryName;
        _subCategoryCtrl.text = memory.subCategoryName;
        _brandCtrl.text = memory.brandName;
        if (mounted) setState(() {});
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _categoryCtrl.dispose();
    _subCategoryCtrl.dispose();
    _brandCtrl.dispose();
    _detailCtrl.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  Future<void> _openMagicCamera() async {
    final result = await context.push<Map<String, dynamic>>('/magic-camera');
    if (result == null) return;
    setState(() {
      if (result['imagePath'] != null) {
        _selectedImagePath = result['imagePath'] as String?;
      }
      if (result['categoria'] != null &&
          result['categoria'].toString().isNotEmpty) {
        _categoryCtrl.text = result['categoria'].toString();
      }
      if (result['marca'] != null && result['marca'].toString().isNotEmpty) {
        _brandCtrl.text = result['marca'].toString();
      }
      if (result['detalle'] != null &&
          result['detalle'].toString().isNotEmpty) {
        _detailCtrl.text = result['detalle'].toString();
      }

      // Armar nombre sugerido si está vacío
      if (_nameController.text.isEmpty) {
        final parts = <String>[];
        if (_categoryCtrl.text.isNotEmpty) parts.add(_categoryCtrl.text);
        if (_brandCtrl.text.isNotEmpty) parts.add(_brandCtrl.text);
        if (_detailCtrl.text.isNotEmpty) parts.add(_detailCtrl.text);
        _nameController.text = parts.join(' ');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final categorias = ref.watch(listCategoriasAllProvider).value ?? [];

    Categoria? currentSelectedCategory;
    final catName = _subCategoryCtrl.text.isNotEmpty
        ? _subCategoryCtrl.text.trim()
        : _categoryCtrl.text.trim();
    if (catName.isNotEmpty) {
      currentSelectedCategory = categorias
          .where((c) => c.nombre == catName)
          .firstOrNull;
    }

    List<String> suggestedTallas = [];
    if (currentSelectedCategory?.especificacionJson != null &&
        currentSelectedCategory!.especificacionJson!.isNotEmpty) {
      try {
        final Map<String, dynamic> spec = jsonDecode(
          currentSelectedCategory.especificacionJson!,
        );
        if (spec['tallas_permitidas'] is List) {
          suggestedTallas = (spec['tallas_permitidas'] as List)
              .map((e) => e.toString())
              .toList();
        }
      } catch (e, st) {
        AppLogger.error('Error decodificando tallas en product_create', e, st);
      }
    }

    final parentCategories = categorias
        .where((c) => c.categoriaPadreId == null)
        .map((c) => c.nombre)
        .toList();

    final selectedParent = categorias
        .where(
          (c) => c.nombre == _categoryCtrl.text && c.categoriaPadreId == null,
        )
        .firstOrNull;

    final hasChildren =
        selectedParent != null &&
        categorias.any((c) => c.categoriaPadreId == selectedParent.id);

    final childCategories = selectedParent != null
        ? categorias
              .where((c) => c.categoriaPadreId == selectedParent.id)
              .map((c) => c.nombre)
              .toList()
        : <String>[];

    final detected =
        _categoryCtrl.text.isNotEmpty || _brandCtrl.text.isNotEmpty;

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
            key: const Key('pc_guardar'),
            onPressed: _isSaving ? null : _submitProductBase,
            icon: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(
              _isSaving
                  ? 'Guardando…'
                  : widget.productToEdit == null
                  ? 'Guardar producto'
                  : 'Guardar cambios',
            ),
          ),
        ),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            DsCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('¿Qué producto es?', style: AppTypography.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Escríbelo como lo dirías; detectamos categoría y marca.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('pc_nombre'),
                    controller: _nameController,
                    focusNode: _nameFocusNode,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submitProductBase(),
                    style: AppTypography.titleMedium,
                    maxLines: 2,
                    minLines: 1,
                    decoration: InputDecoration(
                      hintText: 'Ej: Pantalón Levi\'s negro',
                      suffixIcon: _nameController.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Borrar',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () {
                                _nameController.clear();
                                if (mounted) setState(() {});
                              },
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (!detected)
                    Text(
                      'Sin categoría ni marca detectadas todavía.',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textMuted,
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_categoryCtrl.text.isNotEmpty)
                          InputChip(
                            key: const Key('pc_chip_categoria'),
                            avatar: const Icon(
                              Icons.category_outlined,
                              size: 18,
                            ),
                            label: Text(
                              _subCategoryCtrl.text.isNotEmpty
                                  ? '${_categoryCtrl.text} › ${_subCategoryCtrl.text}'
                                  : _categoryCtrl.text,
                            ),
                            onPressed: () =>
                                setState(() => _showAdvancedOptions = true),
                            deleteButtonTooltipMessage: 'Quitar categoría',
                            onDeleted: () {
                              setState(() {
                                _categoryCtrl.clear();
                                _subCategoryCtrl.clear();
                                ref
                                    .read(
                                      productCreationMemoryProvider.notifier,
                                    )
                                    .clearMemory();
                              });
                            },
                          ),
                        if (_brandCtrl.text.isNotEmpty)
                          InputChip(
                            key: const Key('pc_chip_marca'),
                            avatar: const Icon(Icons.sell_outlined, size: 18),
                            label: Text(_brandCtrl.text),
                            onPressed: () =>
                                setState(() => _showAdvancedOptions = true),
                            deleteButtonTooltipMessage: 'Quitar marca',
                            onDeleted: () {
                              setState(() {
                                _brandCtrl.clear();
                                ref
                                    .read(
                                      productCreationMemoryProvider.notifier,
                                    )
                                    .clearMemory();
                              });
                            },
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const DsSectionHeader('Foto'),
            _PhotoPicker(
              imagePath: _selectedImagePath,
              onTap: _isSaving ? null : _openMagicCamera,
            ),
            if (widget.productToEdit == null && suggestedTallas.isNotEmpty) ...[
              const DsSectionHeader('Tallas'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final talla in suggestedTallas)
                    FilterChip(
                      key: Key('pc_talla_$talla'),
                      label: Text(talla),
                      selected: _selectedTallas.contains(talla),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _selectedTallas.add(talla);
                          } else {
                            _selectedTallas.remove(talla);
                          }
                        });
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            if (!_showAdvancedOptions)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('pc_avanzado'),
                  onPressed: () => setState(() => _showAdvancedOptions = true),
                  icon: const Icon(Icons.tune_rounded),
                  label: const Text('Editar categoría, marca y modelo'),
                ),
              )
            else ...[
              const DsSectionHeader('Detalles'),
              DsCard(
                child: Column(
                  children: [
                    OpenAutocompleteField(
                      controller: _categoryCtrl,
                      label: 'Categoría',
                      options: parentCategories,
                      icon: Icons.category_outlined,
                    ),
                    if (hasChildren) ...[
                      const SizedBox(height: 16),
                      OpenAutocompleteField(
                        controller: _subCategoryCtrl,
                        label: 'Subcategoría',
                        options: childCategories,
                        icon: Icons.account_tree_outlined,
                      ),
                    ],
                    const SizedBox(height: 16),
                    OpenAutocompleteField(
                      controller: _brandCtrl,
                      label: 'Marca',
                      options: _brands,
                      icon: Icons.sell_outlined,
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const Key('pc_modelo'),
                      controller: _detailCtrl,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Modelo o detalle (opcional)',
                        hintText: 'Ej: Air Max, rayado…',
                        prefixIcon: Icon(Icons.edit_note_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _submitProductBase() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Por favor describe el producto')),
      );
      _nameFocusNode.requestFocus();
      return;
    }

    setState(() => _isSaving = true);
    try {
      final db = ref.read(driftDatabaseProvider);
      final sesion = await db.authDao.getSesionActiva();
      if (sesion == null) {
        throw Exception('No se pudo resolver la sesion activa.');
      }

      final categoriaNombre = _categoryCtrl.text.trim();
      final subCategoriaNombre = _subCategoryCtrl.text.trim();
      final marcaNombre = _brandCtrl.text.trim();

      // Guardar en memoria Sticky para el siguiente producto en lote
      ref
          .read(productCreationMemoryProvider.notifier)
          .saveMemory(
            categoryName: categoriaNombre,
            subCategoryName: subCategoriaNombre,
            brandName: marcaNombre,
          );

      final categoriasAll = ref.read(listCategoriasAllProvider).value ?? [];
      final parentCatEntity = categoriasAll
          .where(
            (c) => c.nombre == categoriaNombre && c.categoriaPadreId == null,
          )
          .firstOrNull;
      final checkHasChildren =
          parentCatEntity != null &&
          categoriasAll.any((c) => c.categoriaPadreId == parentCatEntity.id);

      if (checkHasChildren && subCategoriaNombre.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Por favor, selecciona la subcategoría específica'),
          ),
        );
        setState(() {
          _isSaving = false;
          _showAdvancedOptions = true;
        });
        return;
      }

      Categoria? parentCategoria;
      if (categoriaNombre.isNotEmpty) {
        parentCategoria = await db.inventoryDao.findCategoriaByName(
          empresaId: sesion.empresa.id,
          name: categoriaNombre,
        );
      }
      parentCategoria ??= await db.inventoryDao.saveCategoria(
        categoriaId: null,
        empresaId: sesion.empresa.id,
        nombre: categoriaNombre.isEmpty ? 'General' : categoriaNombre,
        categoriaPadreId: null,
        usuarioRegistroId: sesion.usuario.id,
      );

      Categoria? categoriaSeleccionada;
      if (subCategoriaNombre.isNotEmpty) {
        Categoria? childCategoria = await db.inventoryDao.findCategoriaByName(
          empresaId: sesion.empresa.id,
          name: subCategoriaNombre,
        );
        childCategoria ??= await db.inventoryDao.saveCategoria(
          categoriaId: null,
          empresaId: sesion.empresa.id,
          nombre: subCategoriaNombre,
          categoriaPadreId: parentCategoria.id,
          usuarioRegistroId: sesion.usuario.id,
        );
        categoriaSeleccionada = childCategoria;
      } else {
        categoriaSeleccionada = parentCategoria;
      }

      // NO SUBIR A SUPABASE AQUI. Solo copiar archivo localmente.
      String? localPathFinal = widget.productToEdit?.imagenLocal;
      String? webUrlFinal = widget.productToEdit?.imagenUrl;
      bool needsBackgroundUpload = false;

      if (_selectedImagePath != null) {
        final changedImage =
            widget.productToEdit?.imagenLocal != _selectedImagePath;
        if (changedImage) {
          final tempFile = File(_selectedImagePath!);
          if (await tempFile.exists()) {
            final appDir = await getApplicationDocumentsDirectory();
            final fileName = p.basename(tempFile.path);
            final permanentPath = '${appDir.path}/$fileName';
            final savedImage = await tempFile.copy(permanentPath);
            localPathFinal = savedImage.path;
            needsBackgroundUpload = true;
          }
        }
      }

      final bodegaIds = await db.authDao.getValidBodegasIds();
      final specs = jsonEncode({
        'brand': marcaNombre,
        'category': categoriaSeleccionada.nombre,
        'parent_category': parentCategoria.nombre,
        'detail': _detailCtrl.text.trim(),
      });

      final savedProduct = await db.inventoryDao.saveProductLifecycle(
        productId: widget.productToEdit?.id,
        empresaId: sesion.empresa.id,
        usuarioRegistroId: sesion.usuario.id,
        nombre: _nameController.text.trim(),
        categoriaId: categoriaSeleccionada.id,
        especificacionJson: specs,
        imagenLocal: localPathFinal,
        imagenUrl: webUrlFinal, // Mantenemos la antigua o null
        ultimoCosto: widget.productToEdit?.ultimoCosto ?? 0,
        precioBase: widget.productToEdit?.precioBase ?? 0,
        defaultSku: widget.initialBarcode,
        bodegaIds: bodegaIds,
        tallasSeleccionadas:
            widget.productToEdit == null && _selectedTallas.isNotEmpty
            ? _selectedTallas.toList()
            : null,
      );

      // Lanzar subida en background (Fire and Forget)
      if (needsBackgroundUpload && localPathFinal != null) {
        _uploadImageInBackground(
          productId: savedProduct.id,
          localPath: localPathFinal,
        );
      }

      if (!mounted) return;
      Navigator.pop(context, {
        'productId': savedProduct.id,
        'categoriaId': savedProduct.categoriaId,
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Guardado localmente (Instantáneo)'),
          backgroundColor: _primaryColor,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppColors.iconDanger,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _uploadImageInBackground({
    required String productId,
    required String localPath,
  }) async {
    try {
      final file = File(localPath);
      if (!await file.exists()) return;

      final storageService = ImageStorageService(
        ref.read(supabaseClientProvider),
      );
      final webUrl = await storageService.uploadProductImage(file);

      final db = ref.read(driftDatabaseProvider);
      await db.inventoryDao.updateProductImage(productId, localPath, webUrl);
      AppLogger.info(
        'Foto subida en background exitosamente para producto: $productId',
      );
    } catch (e, st) {
      AppLogger.error('Error subiendo imagen en background', e, st);
    }
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({required this.imagePath, required this.onTap});

  final String? imagePath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final has = imagePath != null;
    return DsCard(
      key: const Key('pc_foto'),
      onTap: onTap,
      semanticLabel: has ? 'Cambiar foto' : 'Añadir foto',
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 64,
              height: 64,
              color: AppColors.bgBrandSubtle,
              child: has
                  ? Image.file(File(imagePath!), fit: BoxFit.cover)
                  : const Icon(
                      Icons.photo_camera_outlined,
                      color: AppColors.iconBrand,
                    ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  has ? 'Cambiar foto' : 'Añadir foto',
                  style: AppTypography.titleSmall,
                ),
                Text(
                  has
                      ? 'Toca para tomar otra'
                      : 'Opcional · ayuda a encontrarlo rápido',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.iconMuted),
        ],
      ),
    );
  }
}
