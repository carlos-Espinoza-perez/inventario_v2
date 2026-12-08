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

  /// true cuando el usuario escribió el nombre a mano; si no, se genera.
  bool _nameEdited = false;
  bool _editingName = false;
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
    });

    for (final c in [
      _categoryCtrl,
      _subCategoryCtrl,
      _brandCtrl,
      _detailCtrl,
    ]) {
      c.addListener(_regenerateName);
    }
  }

  /// Nombre sugerido: subcategoría (o categoría) + marca + modelo.
  String get _generatedName {
    final base = _subCategoryCtrl.text.trim().isNotEmpty
        ? _subCategoryCtrl.text.trim()
        : _categoryCtrl.text.trim();
    var detail = _detailCtrl.text.trim();
    if (detail.isNotEmpty) {
      detail = detail[0].toLowerCase() + detail.substring(1);
    }
    return [
      base,
      _brandCtrl.text.trim(),
      detail,
    ].where((e) => e.isNotEmpty).join(' ');
  }

  void _regenerateName() {
    if (_nameEdited) return;
    final name = _generatedName;
    if (_nameController.text != name) _nameController.text = name;
    if (mounted) setState(() {});
  }

  void _populateFieldsForEditOrMemory() {
    if (widget.productToEdit != null) {
      final product = widget.productToEdit!;
      _nameController.text = product.nombre;
      _nameEdited = true;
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
        .toSet()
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
              .toSet()
              .toList()
        : <String>[];

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.bgSurface,
            border: Border(top: BorderSide(color: AppColors.borderDefault)),
          ),
          child: FilledButton(
            key: const Key('pc_guardar'),
            onPressed: _isSaving ? null : _submitProductBase,
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    widget.productToEdit == null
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
            _AiScanCard(
              imagePath: _selectedImagePath,
              onTap: _isSaving ? null : _openMagicCamera,
            ),
            const DsSectionHeader('Clasificación'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: OpenAutocompleteField(
                    key: const Key('pc_categoria'),
                    controller: _categoryCtrl,
                    label: 'Categoría',
                    options: parentCategories,
                    icon: Icons.category_outlined,
                    onSelectedAction: () => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OpenAutocompleteField(
                    key: const Key('pc_subcategoria'),
                    controller: _subCategoryCtrl,
                    label: 'Subcategoría',
                    options: childCategories,
                    icon: Icons.account_tree_outlined,
                  ),
                ),
              ],
            ),
            if (hasChildren && _subCategoryCtrl.text.trim().isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4),
                child: Text(
                  'Elige una subcategoría de ${_categoryCtrl.text}.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            OpenAutocompleteField(
              key: const Key('pc_marca'),
              controller: _brandCtrl,
              label: 'Marca',
              options: _brands,
              icon: Icons.sell_outlined,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('pc_modelo'),
              controller: _detailCtrl,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Modelo / rasgos (opcional)',
                hintText: 'Ej: Manga corta, rayado…',
              ),
            ),
            const SizedBox(height: 16),
            _buildNamePreview(),
            if (widget.productToEdit == null && suggestedTallas.isNotEmpty) ...[
              const DsSectionHeader('Tallas'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final talla in suggestedTallas)
                    DsFilterChip(
                      key: Key('pc_talla_$talla'),
                      label: talla,
                      selected: _selectedTallas.contains(talla),
                      onTap: () {
                        setState(() {
                          if (!_selectedTallas.contains(talla)) {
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
          ],
        ),
      ),
    );
  }

  /// Vista previa del nombre generado; el lápiz permite escribirlo a mano.
  Widget _buildNamePreview() {
    final name = _nameController.text.trim();
    return Container(
      key: const Key('pc_nombre_preview'),
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      decoration: BoxDecoration(
        color: AppColors.bgSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Nombre del producto',
                  style: AppTypography.labelSmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                if (_editingName)
                  TextField(
                    key: const Key('pc_nombre'),
                    controller: _nameController,
                    focusNode: _nameFocusNode,
                    autofocus: true,
                    style: AppTypography.titleSmall,
                    decoration: const InputDecoration.collapsed(
                      hintText: 'Escribe el nombre',
                    ),
                    onChanged: (_) => _nameEdited = true,
                    onSubmitted: (_) => setState(() => _editingName = false),
                  )
                else
                  Text(
                    name.isEmpty ? 'Se arma con la categoría y la marca' : name,
                    style: name.isEmpty
                        ? AppTypography.bodyMedium.copyWith(
                            color: AppColors.textMuted,
                          )
                        : AppTypography.titleSmall,
                  ),
              ],
            ),
          ),
          IconButton(
            key: const Key('pc_nombre_editar'),
            tooltip: _editingName ? 'Listo' : 'Editar nombre',
            icon: Icon(
              _editingName ? Icons.check_rounded : Icons.edit_outlined,
              color: AppColors.iconBrand,
            ),
            onPressed: () => setState(() => _editingName = !_editingName),
          ),
        ],
      ),
    );
  }

  Future<void> _submitProductBase() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Elige la categoría o escribe el nombre del producto'),
        ),
      );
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
        setState(() => _isSaving = false);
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

class _AiScanCard extends StatelessWidget {
  const _AiScanCard({required this.imagePath, required this.onTap});

  final String? imagePath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final has = imagePath != null;
    return Material(
      key: const Key('pc_foto'),
      color: AppColors.bgBrandSubtle,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.bgSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderStrong),
                ),
                clipBehavior: Clip.antiAlias,
                child: has
                    ? Image.file(File(imagePath!), fit: BoxFit.cover)
                    : const Icon(
                        Icons.photo_camera_outlined,
                        color: AppColors.iconBrand,
                      ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 18,
                          color: AppColors.textBrand,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          has ? 'Volver a escanear' : 'Escanear con IA',
                          style: AppTypography.titleSmall.copyWith(
                            color: AppColors.textBrand,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Toma una foto de la etiqueta y completamos los campos por ti.',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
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
}
