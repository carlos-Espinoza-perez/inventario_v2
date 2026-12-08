import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/constants/permission_codes.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/core/services/app_logger.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/authorization_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/categoria_provider.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

class CategoryManageScreen extends ConsumerStatefulWidget {
  const CategoryManageScreen({super.key});

  @override
  ConsumerState<CategoryManageScreen> createState() =>
      _CategoryManageScreenState();
}

class _CategoryManageScreenState extends ConsumerState<CategoryManageScreen>
    with AppBarConfigMixin {
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _tallasCtrl = TextEditingController();
  String? _parentId;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Categorías',
          subtitle: 'Organiza tu catálogo',
          showBackButton: true,
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _tallasCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCategoryDialog(
    List<Categoria> categorias, {
    Categoria? category,
  }) async {
    _nameCtrl.text = category?.nombre ?? '';
    _parentId = category?.categoriaPadreId;

    _tallasCtrl.text = '';
    if (category?.especificacionJson != null &&
        category!.especificacionJson!.isNotEmpty) {
      try {
        final Map<String, dynamic> spec = jsonDecode(
          category.especificacionJson!,
        );
        if (spec.containsKey('tallas_permitidas')) {
          final List<dynamic> tallas = spec['tallas_permitidas'];
          _tallasCtrl.text = tallas.join(', ');
        }
      } catch (e, st) {
        AppLogger.error('Error decodificando tallas permitidas', e, st);
      }
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setLocalState) => AlertDialog(
            title: Text(
              category == null ? 'Nueva categoría' : 'Editar categoría',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la categoría',
                      hintText: 'Ej. Camisetas, Deportivo...',
                    ),
                    autofocus: true,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _tallasCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tallas permitidas (opcional)',
                      hintText: 'Ej. S, M, L o 32, 34, 36',
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String?>(
                    initialValue: _parentId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Categoría padre',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Ninguna (principal)'),
                      ),
                      ...categorias
                          .where(
                            (item) =>
                                category == null || item.id != category.id,
                          )
                          .map(
                            (item) => DropdownMenuItem<String?>(
                              value: item.id,
                              child: Text(item.nombre),
                            ),
                          ),
                    ],
                    onChanged: (value) {
                      setLocalState(() {
                        _parentId = value;
                      });
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                key: const ValueKey('cm_guardar'),
                onPressed: () => _saveCategory(category),
                child: const Text('Guardar'),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _saveCategory(Categoria? existing) async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Escribe el nombre de la categoría')),
      );
      return;
    }

    try {
      final auth = ref.read(authControllerProvider.notifier);
      final user = auth.usuarioActual ?? await auth.getUser();
      if (user == null) return;

      final db = ref.read(driftDatabaseProvider);
      final duplicated = await db.inventoryDao.findCategoriaByName(
        empresaId: user.empresaId,
        name: name,
        categoriaPadreId: _parentId,
        excludeCategoriaId: existing?.id,
      );

      if (duplicated != null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ya existe una categoría con ese nombre en ese nivel',
            ),
          ),
        );
        return;
      }

      String? especificacionJson = existing?.especificacionJson;
      final tallasStr = _tallasCtrl.text.trim();

      Map<String, dynamic> spec = {};
      if (especificacionJson != null && especificacionJson.isNotEmpty) {
        try {
          spec = jsonDecode(especificacionJson);
        } catch (e, st) {
          AppLogger.error('Error decodificando especificacionJson', e, st);
        }
      }

      if (tallasStr.isNotEmpty) {
        final tallasList = tallasStr
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        spec['tallas_permitidas'] = tallasList;
        especificacionJson = jsonEncode(spec);
      } else {
        spec.remove('tallas_permitidas');
        especificacionJson = spec.isEmpty ? null : jsonEncode(spec);
      }

      await db.inventoryDao.saveCategoria(
        categoriaId: existing?.id,
        empresaId: user.empresaId,
        nombre: name,
        categoriaPadreId: _parentId,
        usuarioRegistroId: user.serverId,
        especificacionJson: especificacionJson,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Categoría guardada')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.iconDanger,
          ),
        );
      }
    }
  }

  Future<void> _deleteCategory(Categoria category) async {
    final categorias = ref.read(listCategoriasAllProvider).value ?? [];
    final children = categorias
        .where((c) => c.categoriaPadreId == category.id)
        .toList();

    if (children.isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se puede eliminar una categoría que tiene subcategorías',
          ),
        ),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar categoría'),
        content: Text('¿Eliminar "${category.nombre}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bgDanger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final db = ref.read(driftDatabaseProvider);
      await db.inventoryDao.deactivateCategoria(category.id);

      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Categoría eliminada')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncCategorias = ref.watch(listCategoriasAllProvider);
    final authorization = ref.watch(authorizationStateProvider).value;
    final canCreate =
        authorization?.can(PermissionCode.categoryCreate) ?? false;
    final canUpdate =
        authorization?.can(PermissionCode.categoryUpdate) ?? false;
    final canDelete =
        authorization?.can(PermissionCode.categoryDelete) ?? false;
    final categoriasData = asyncCategorias.value;

    Widget actions(List<Categoria> categorias, Categoria item) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (canUpdate)
          IconButton(
            key: ValueKey('cm_editar_${item.id}'),
            tooltip: 'Editar ${item.nombre}',
            icon: Icon(Icons.edit_outlined, color: AppColors.iconDefault),
            onPressed: () => _showCategoryDialog(categorias, category: item),
          ),
        if (canDelete)
          IconButton(
            key: ValueKey('cm_eliminar_${item.id}'),
            tooltip: 'Eliminar ${item.nombre}',
            icon: Icon(Icons.delete_outline, color: AppColors.iconDanger),
            onPressed: () => _deleteCategory(item),
          ),
      ],
    );

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      bottomNavigationBar: canCreate && categoriasData != null
          ? SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: AppColors.bgSurface,
                  border: Border(
                    top: BorderSide(color: AppColors.borderDefault),
                  ),
                ),
                child: FilledButton.icon(
                  key: const ValueKey('cm_nueva'),
                  onPressed: () => _showCategoryDialog(categoriasData),
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva categoría'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                  ),
                ),
              ),
            )
          : null,
      body: asyncCategorias.when(
        data: (categorias) {
          if (categorias.isEmpty) {
            return const Center(
              child: DsEmptyState(
                title: 'Sin categorías',
                description:
                    'Crea tu primera categoría para organizar los productos.',
                icon: Icons.category_outlined,
              ),
            );
          }

          final rootCategories =
              categorias.where((item) => item.categoriaPadreId == null).toList()
                ..sort((a, b) => a.nombre.compareTo(b.nombre));

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            itemCount: rootCategories.length,
            itemBuilder: (context, index) {
              final root = rootCategories[index];
              final children =
                  categorias
                      .where((item) => item.categoriaPadreId == root.id)
                      .toList()
                    ..sort((a, b) => a.nombre.compareTo(b.nombre));

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DsCard(
                  key: ValueKey('cm_cat_${root.id}'),
                  padding: EdgeInsets.zero,
                  child: Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.only(left: 14, right: 4),
                      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 4, 8),
                      leading: const DsIconTile(
                        Icons.category_outlined,
                        tone: DsTone.brand,
                      ),
                      title: Text(
                        root.nombre,
                        style: AppTypography.titleMedium.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        children.isEmpty
                            ? 'Sin subcategorías'
                            : '${children.length} subcategorías',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      trailing: actions(categorias, root),
                      children: [
                        for (final child in children)
                          Container(
                            key: ValueKey('cm_sub_${child.id}'),
                            margin: const EdgeInsets.only(top: 4),
                            padding: const EdgeInsets.only(left: 8),
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color: AppColors.borderStrong,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    child.nombre,
                                    style: AppTypography.bodyMedium.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                actions(categorias, child),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudieron cargar las categorías',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
          ),
        ),
      ),
    );
  }
}
