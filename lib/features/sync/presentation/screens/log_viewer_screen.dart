import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/services/app_logger.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/features/sync/presentation/providers/log_entries_provider.dart';

enum _LogFilter { todos, errores, info }

enum _LogMenu { recargar, borrar }

class LogViewerScreen extends ConsumerStatefulWidget {
  const LogViewerScreen({super.key});

  @override
  ConsumerState<LogViewerScreen> createState() => _LogViewerScreenState();
}

class _LogViewerScreenState extends ConsumerState<LogViewerScreen>
    with AppBarConfigMixin {
  String _query = '';
  _LogFilter _filter = _LogFilter.todos;
  String? _subtitle;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Registro del sistema',
          subtitle: _subtitle,
          showBackButton: true,
          actions: [
            IconButton(
              key: const ValueKey('lv_copiar'),
              icon: const Icon(Icons.copy_all_outlined),
              onPressed: _copyToClipboard,
              tooltip: 'Copiar registro',
            ),
            PopupMenuButton<_LogMenu>(
              key: const ValueKey('lv_mas'),
              tooltip: 'Más opciones',
              icon: const Icon(Icons.more_vert),
              onSelected: (v) => switch (v) {
                _LogMenu.recargar => ref.invalidate(logEntriesProvider),
                _LogMenu.borrar => _clearLogs(),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _LogMenu.recargar,
                  child: ListTile(
                    leading: Icon(Icons.refresh),
                    title: Text('Recargar'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: _LogMenu.borrar,
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Borrar registro'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  Future<void> _copyToClipboard() async {
    final data = ref.read(logEntriesProvider).value;
    if (data == null) return;
    await Clipboard.setData(ClipboardData(text: data.rawText));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Registro copiado')));
    }
  }

  Future<void> _clearLogs() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Borrar registro'),
        content: const Text(
          'Se borrará el historial del registro en este dispositivo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bgDanger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await AppLogger().clearLogs();
      ref.invalidate(logEntriesProvider);
    }
  }

  void _syncSubtitle(LogEntries data) {
    final s = '${data.total} ${data.total == 1 ? 'evento' : 'eventos'}';
    if (s == _subtitle) return;
    _subtitle = s;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(logEntriesProvider);

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            title: 'No se pudo leer el registro',
            message: '$err',
            tone: DsTone.danger,
            icon: Icons.error_outline,
            actionLabel: 'Reintentar',
            onAction: () => ref.invalidate(logEntriesProvider),
          ),
        ),
        data: (data) {
          _syncSubtitle(data);
          final q = _query.trim().toLowerCase();
          final visible = data.entries.where((e) {
            if (_filter == _LogFilter.errores && !e.isError) return false;
            if (_filter == _LogFilter.info && e.isError) return false;
            if (q.isEmpty) return true;
            return e.title.toLowerCase().contains(q) ||
                (e.description?.toLowerCase().contains(q) ?? false);
          }).toList();
          final infoCount = data.total - data.errors;

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(logEntriesProvider),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  sliver: SliverList.list(
                    children: [
                      TextField(
                        key: const ValueKey('lv_buscar'),
                        decoration: InputDecoration(
                          hintText: 'Buscar en el registro',
                          prefixIcon: const Icon(Icons.search),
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
                        onChanged: (v) => setState(() => _query = v),
                      ),
                      const SizedBox(height: 12),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _chip(
                              const ValueKey('lv_todos'),
                              'Todos',
                              _LogFilter.todos,
                            ),
                            const SizedBox(width: 8),
                            _chip(
                              const ValueKey('lv_errores'),
                              'Errores · ${data.errors}',
                              _LogFilter.errores,
                            ),
                            const SizedBox(width: 8),
                            _chip(
                              const ValueKey('lv_info'),
                              'Información · $infoCount',
                              _LogFilter.info,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: DsEmptyState(
                      title: data.entries.isEmpty
                          ? 'El registro está vacío'
                          : 'Sin coincidencias',
                      description: data.entries.isEmpty
                          ? 'Aquí verás lo que pasa en la aplicación.'
                          : 'Prueba con otro texto o filtro.',
                      icon: Icons.receipt_long_outlined,
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) =>
                          _LogCard(entry: visible[i], index: i),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _chip(Key key, String label, _LogFilter value) {
    final selected = _filter == value;
    return FilterChip(
      key: key,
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
      onSelected: (_) => setState(() => _filter = value),
    );
  }
}

class _LogCard extends StatefulWidget {
  const _LogCard({required this.entry, required this.index});

  final LogEntry entry;
  final int index;

  @override
  State<_LogCard> createState() => _LogCardState();
}

class _LogCardState extends State<_LogCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final (label, tone) = switch (e.level) {
      LogEntryLevel.error => ('Error', DsTone.danger),
      LogEntryLevel.warning => ('Aviso', DsTone.warning),
      LogEntryLevel.info => ('Info', DsTone.info),
    };
    final hasDetail = e.raw.contains('\n') || e.description != null;

    return DsCard(
      key: ValueKey('lv_evento_${widget.index}'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              DsBadge(label, tone: tone),
              if (e.count > 1) ...[
                const SizedBox(width: 6),
                DsBadge('${e.count} veces', tone: DsTone.neutral),
              ],
              const Spacer(),
              if (e.time != null)
                Text(
                  EsDate.hora(e.time!),
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            e.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.titleSmall.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          if (e.description != null) ...[
            const SizedBox(height: 4),
            Text(
              e.description!,
              maxLines: _expanded ? null : 3,
              overflow: _expanded ? null : TextOverflow.ellipsis,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (hasDetail) ...[
            const SizedBox(height: 4),
            TextButton(
              key: ValueKey('lv_detalle_${widget.index}'),
              onPressed: () => setState(() => _expanded = !_expanded),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _expanded
                        ? 'Ocultar detalle técnico'
                        : 'Ver detalle técnico',
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    _expanded ? Icons.expand_less : Icons.chevron_right,
                    size: 18,
                  ),
                ],
              ),
            ),
            if (_expanded)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.bgSurfaceMuted,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  e.raw,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    height: 1.4,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
