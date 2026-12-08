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
import 'package:inventario_v2/features/inventory/data/providers/producto_provider.dart';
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
  String? _subtitle;
  final Set<String> _expanded = {};
  final Set<String> _expandedGroups = {};

  @override
  void configureAppBar() {
    final canCreate =
        ref
            .read(authorizationStateProvider)
            .value
            ?.can(PermissionCode.categoryCreate) ??
        false;
    final cats = ref.read(listCategoriasAllProvider).value;
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Categorías',
          subtitle: _subtitle ?? 'Organiza tu catálogo',
          showBackButton: true,
          actions: [
            if (canCreate && cats != null)
              IconButton(
                key: const ValueKey('cm_nueva'),
                tooltip: 'Nueva categoría',
                icon: const Icon(Icons.add),
                onPressed: () => _showCategoryDialog(cats),
              ),
          ],
        );
  }

  void _syncAppBar(int roots, int subs) {
    final s =
        '$roots ${roots == 1 ? 'principal' : 'principales'} · '
        '$subs ${subs == 1 ? 'subcategoría' : 'subcategorías'}';
    if (s == _subtitle) return;
    _subtitle = s;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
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

    // Tallas sugeridas: las usadas en otras categorías más las comunes.
    final sugeridas = <String>{'S', 'M', 'L', 'XL'};
    for (final c in categorias) {
      final raw = c.especificacionJson;
      if (raw == null || raw.isEmpty) continue;
      try {
        final spec = jsonDecode(raw);
        if (spec is Map && spec['tallas_permitidas'] is List) {
          for (final t in spec['tallas_permitidas'] as List) {
            final v = '$t'.trim();
            if (v.isNotEmpty) sugeridas.add(v);
          }
        }
      } catch (_) {}
    }
    final seleccionadas = _tallasCtrl.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    sugeridas.addAll(seleccionadas);
    final opciones = sugeridas.toList();
    final padres = categorias
        .where((item) => category == null || item.id != category.id)
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.bgSurface,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setLocalState) {
            void syncTallas() => _tallasCtrl.text = seleccionadas.join(', ');
            Future<void> agregarTalla() async {
              final ctrl = TextEditingController();
              final nueva = await showDialog<String>(
                context: context,
                builder: (dctx) => AlertDialog(
                  title: const Text('Nueva talla'),
                  content: TextField(
                    key: const ValueKey('cm_talla_nueva'),
                    controller: ctrl,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(hintText: 'Ej. XXL o 34'),
                    onSubmitted: (v) => Navigator.pop(dctx, v),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dctx),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dctx, ctrl.text),
                      child: const Text('Agregar'),
                    ),
                  ],
                ),
              );
              ctrl.dispose();
              final v = (nueva ?? '').trim();
              if (v.isEmpty) return;
              setLocalState(() {
                if (!opciones.contains(v)) opciones.add(v);
                if (!seleccionadas.contains(v)) seleccionadas.add(v);
                syncTallas();
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        category == null
                            ? 'Nueva categoría'
                            : 'Editar categoría',
                        style: AppTypography.h3,
                      ),
                      const SizedBox(height: 20),
                      Text('Nombre', style: AppTypography.titleSmall),
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('cm_nombre'),
                        controller: _nameCtrl,
                        autofocus: category == null,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Ej. Camisetas, Deportivo…',
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Dentro de', style: AppTypography.titleSmall),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                        key: const ValueKey('cm_padre'),
                        initialValue: _parentId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.account_tree_outlined),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Ninguna (categoría principal)'),
                          ),
                          for (final item in padres)
                            DropdownMenuItem<String?>(
                              value: item.id,
                              child: Text(
                                item.nombre,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (value) =>
                            setLocalState(() => _parentId = value),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Tallas permitidas',
                        style: AppTypography.titleSmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Se usan al crear variantes de productos de esta categoría.',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final t in opciones)
                            DsFilterChip(
                              key: ValueKey('cm_talla_$t'),
                              label: t,
                              selected: seleccionadas.contains(t),
                              onTap: () => setLocalState(() {
                                seleccionadas.contains(t)
                                    ? seleccionadas.remove(t)
                                    : seleccionadas.add(t);
                                syncTallas();
                              }),
                            ),
                          ActionChip(
                            key: const ValueKey('cm_talla_agregar'),
                            avatar: const Icon(Icons.add, size: 18),
                            label: const Text('Talla'),
                            onPressed: agregarTalla,
                            backgroundColor: AppColors.bgSurface,
                            shape: const StadiumBorder(
                              side: BorderSide(color: AppColors.borderDefault),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        key: const ValueKey('cm_guardar'),
                        onPressed: () => _saveCategory(category),
                        child: Text(
                          category == null
                              ? 'Crear categoría'
                              : 'Guardar cambios',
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

    final productos = ref.read(listaProductosProvider).value ?? const [];
    final nProductos = productos
        .where((p) => p.categoriaId == category.id)
        .length;
    final padre = categorias
        .where((c) => c.id == category.categoriaPadreId)
        .firstOrNull;
    final esSub = padre != null;
    final destino = esSub ? 'a «${padre.nombre}»' : 'a «Sin categoría»';
    final mensaje = [
      if (nProductos > 0)
        'Tiene ${nProductos == 1 ? '1 producto. Se moverá' : '$nProductos productos. Se moverán'} $destino y esta ${esSub ? 'subcategoría' : 'categoría'} se eliminará.',
      'Esta acción no se puede deshacer.',
    ].join(' ');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Align(
          alignment: Alignment.centerLeft,
          child: DsIconTile(
            Icons.delete_outline_rounded,
            tone: DsTone.danger,
            size: 44,
          ),
        ),
        iconPadding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
        title: Text(
          '¿Eliminar «${category.nombre}»?',
          textAlign: TextAlign.left,
        ),
        content: Text(
          mensaje,
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const ValueKey('cm_eliminar_cancelar'),
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const ValueKey('cm_eliminar_confirmar'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.bgDanger,
                  ),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Eliminar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (confirm == true) {
      final db = ref.read(driftDatabaseProvider);
      if (nProductos > 0) {
        await db.inventoryDao.moverProductosDeCategoria(category.id, padre?.id);
      }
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
    final productos = ref.watch(listaProductosProvider).value ?? const [];
    final authorization = ref.watch(authorizationStateProvider).value;
    final canUpdate =
        authorization?.can(PermissionCode.categoryUpdate) ?? false;
    final canDelete =
        authorization?.can(PermissionCode.categoryDelete) ?? false;

    final productsByCat = <String, int>{};
    for (final p in productos) {
      final id = p.categoriaId;
      if (id != null) productsByCat[id] = (productsByCat[id] ?? 0) + 1;
    }

    String n(int v, String one, String many) => '$v ${v == 1 ? one : many}';

    Widget menu(List<Categoria> categorias, Categoria item) {
      if (!canUpdate && !canDelete) return const SizedBox(width: 8);
      return PopupMenuButton<String>(
        key: ValueKey('cm_menu_${item.id}'),
        tooltip: 'Opciones de ${item.nombre}',
        icon: Icon(Icons.more_vert, color: AppColors.iconMuted),
        onSelected: (v) => v == 'editar'
            ? _showCategoryDialog(categorias, category: item)
            : _deleteCategory(item),
        itemBuilder: (_) => [
          if (canUpdate)
            PopupMenuItem(
              key: ValueKey('cm_editar_${item.id}'),
              value: 'editar',
              child: const ListTile(
                leading: Icon(Icons.edit_outlined),
                title: Text('Editar'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          if (canDelete)
            PopupMenuItem(
              key: ValueKey('cm_eliminar_${item.id}'),
              value: 'eliminar',
              child: ListTile(
                leading: Icon(
                  Icons.delete_outline,
                  color: AppColors.iconDanger,
                ),
                title: Text(
                  'Eliminar',
                  style: TextStyle(color: AppColors.textDanger),
                ),
                contentPadding: EdgeInsets.zero,
              ),
            ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: asyncCategorias.when(
        data: (categorias) {
          if (categorias.isEmpty) {
            return const Center(
              child: DsEmptyState(
                title: 'Sin categorías',
                description:
                    'Toca + para crear tu primera categoría y organizar los productos.',
                icon: Icons.category_outlined,
              ),
            );
          }

          final roots =
              categorias.where((c) => c.categoriaPadreId == null).toList()
                ..sort((a, b) => a.nombre.compareTo(b.nombre));
          _syncAppBar(roots.length, categorias.length - roots.length);

          // Subcategorías agrupadas por nombre dentro de cada principal.
          final groupsByRoot = <String, List<List<Categoria>>>{};
          final dupes = <(Categoria root, String name, int count)>[];
          for (final root in roots) {
            final byName = <String, List<Categoria>>{};
            for (final c in categorias.where(
              (c) => c.categoriaPadreId == root.id,
            )) {
              byName
                  .putIfAbsent(c.nombre.trim().toLowerCase(), () => [])
                  .add(c);
            }
            final groups = byName.values.toList()
              ..sort((a, b) => a.first.nombre.compareTo(b.first.nombre));
            groupsByRoot[root.id] = groups;
            for (final g in groups.where((g) => g.length > 1)) {
              dupes.add((root, g.first.nombre, g.length));
            }
          }

          int countTree(Categoria root) =>
              (productsByCat[root.id] ?? 0) +
              categorias
                  .where((c) => c.categoriaPadreId == root.id)
                  .fold(0, (a, c) => a + (productsByCat[c.id] ?? 0));

          Widget subRow(Categoria c, {int dup = 1, String? groupKey}) {
            final count = dup > 1
                ? groupsByRoot[c.categoriaPadreId]!
                      .firstWhere((g) => g.first.id == c.id)
                      .fold(0, (a, x) => a + (productsByCat[x.id] ?? 0))
                : (productsByCat[c.id] ?? 0);
            final open = groupKey != null && _expandedGroups.contains(groupKey);
            return InkWell(
              key: ValueKey('cm_sub_${c.id}'),
              onTap: groupKey == null
                  ? null
                  : () => setState(
                      () => open
                          ? _expandedGroups.remove(groupKey)
                          : _expandedGroups.add(groupKey),
                    ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 0, 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: groupKey == null
                          ? null
                          : Icon(
                              open ? Icons.expand_more : Icons.chevron_right,
                              size: 18,
                              color: AppColors.iconMuted,
                            ),
                    ),
                    const SizedBox(width: 4),
                    const DsIconTile(
                      Icons.category_outlined,
                      tone: DsTone.neutral,
                      size: 36,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.nombre,
                            style: AppTypography.titleSmall.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            n(count, 'producto', 'productos'),
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (dup > 1) DsBadge('×$dup', tone: DsTone.warning),
                    if (dup > 1)
                      const SizedBox(width: 48)
                    else
                      menu(categorias, c),
                  ],
                ),
              ),
            );
          }

          final rows = <Widget>[];
          for (var i = 0; i < roots.length; i++) {
            final root = roots[i];
            final groups = groupsByRoot[root.id]!;
            final subCount = groups.fold(0, (a, g) => a + g.length);
            final open = _expanded.contains(root.id);
            if (i > 0) {
              rows.add(Divider(height: 1, color: AppColors.borderDefault));
            }
            rows.add(
              InkWell(
                key: ValueKey('cm_cat_${root.id}'),
                onTap: subCount == 0
                    ? null
                    : () => setState(
                        () => open
                            ? _expanded.remove(root.id)
                            : _expanded.add(root.id),
                      ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 0, 12),
                  child: Row(
                    children: [
                      const DsIconTile(
                        Icons.category_outlined,
                        tone: DsTone.brand,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              root.nombre,
                              style: AppTypography.titleMedium.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              [
                                if (subCount > 0)
                                  n(subCount, 'subcategoría', 'subcategorías'),
                                n(countTree(root), 'producto', 'productos'),
                              ].join(' · '),
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (subCount > 0)
                        Icon(
                          open ? Icons.expand_less : Icons.expand_more,
                          color: AppColors.iconMuted,
                        ),
                      menu(categorias, root),
                    ],
                  ),
                ),
              ),
            );
            if (open) {
              for (final g in groups) {
                rows.add(
                  Divider(
                    height: 1,
                    indent: 16,
                    color: AppColors.borderDefault,
                  ),
                );
                if (g.length == 1) {
                  rows.add(subRow(g.first));
                } else {
                  final key = '${root.id}/${g.first.nombre.toLowerCase()}';
                  rows.add(subRow(g.first, dup: g.length, groupKey: key));
                  if (_expandedGroups.contains(key)) {
                    for (final c in g) {
                      rows.add(
                        Padding(
                          padding: const EdgeInsets.only(left: 28),
                          child: subRow(c),
                        ),
                      );
                    }
                  }
                }
              }
            }
          }

          final top = dupes.isEmpty
              ? null
              : dupes.reduce((a, b) => a.$3 >= b.$3 ? a : b);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              if (top != null) ...[
                DsBanner(
                  key: const ValueKey('cm_duplicados'),
                  title: '${top.$3} subcategorías se llaman «${top.$2}»',
                  message:
                      'Tienen el mismo nombre dentro de «${top.$1.nombre}», '
                      'por eso los filtros se repiten. Edita o elimina las que sobran.',
                  tone: DsTone.warning,
                  icon: Icons.warning_amber_rounded,
                  actionLabel: 'Ver',
                  onAction: () => setState(() {
                    _expanded.add(top.$1.id);
                    _expandedGroups.add('${top.$1.id}/${top.$2.toLowerCase()}');
                  }),
                ),
                const SizedBox(height: 12),
              ],
              DsCard(
                padding: EdgeInsets.zero,
                child: Column(children: rows),
              ),
            ],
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
