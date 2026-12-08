import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/services/app_logger.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

class LogViewerScreen extends ConsumerStatefulWidget {
  const LogViewerScreen({super.key});

  @override
  ConsumerState<LogViewerScreen> createState() => _LogViewerScreenState();
}

class _LogViewerScreenState extends ConsumerState<LogViewerScreen>
    with AppBarConfigMixin {
  String _logContent = "";
  String _filterKeyword = "";
  bool _onlyErrors = false;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Registro del sistema',
          showBackButton: true,
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loadLogs,
              tooltip: 'Recargar',
            ),
            IconButton(
              icon: const Icon(Icons.copy),
              onPressed: _copyToClipboard,
              tooltip: 'Copiar registro',
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: _clearLogs,
              tooltip: 'Borrar registro',
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    final logs = await AppLogger().getLogs();
    if (mounted) {
      setState(() {
        _logContent = logs;
      });
    }
  }

  Future<void> _copyToClipboard() async {
    await Clipboard.setData(ClipboardData(text: _logContent));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Registro copiado")));
    }
  }

  Future<void> _clearLogs() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Borrar registro"),
        content: const Text(
          "Se borrará el historial del registro en este dispositivo.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Cancelar"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.bgDanger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text("Borrar"),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AppLogger().clearLogs();
      await _loadLogs();
    }
  }

  List<String> _getFilteredLines() {
    final lines = _logContent.split('\n');
    return lines.where((line) {
      if (line.trim().isEmpty) return false;
      if (_onlyErrors && !line.contains('[ERROR]')) return false;
      if (_filterKeyword.isNotEmpty &&
          !line.toLowerCase().contains(_filterKeyword.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filteredLines = _getFilteredLines();

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: BoxDecoration(
              color: AppColors.bgSurface,
              border: Border(
                bottom: BorderSide(color: AppColors.borderDefault),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('lv_buscar'),
                    decoration: const InputDecoration(
                      hintText: 'Filtrar por texto',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (val) => setState(() => _filterKeyword = val),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  key: const ValueKey('lv_errores'),
                  label: const Text('Solo errores'),
                  selected: _onlyErrors,
                  onSelected: (val) => setState(() => _onlyErrors = val),
                ),
              ],
            ),
          ),
          Expanded(
            child: filteredLines.isEmpty
                ? const Center(
                    child: DsEmptyState(
                      title: 'Sin registros',
                      description: 'No hay líneas que coincidan con el filtro.',
                      icon: Icons.receipt_long_outlined,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: filteredLines.length,
                    separatorBuilder: (context, index) =>
                        Divider(color: AppColors.borderDefault, height: 1),
                    itemBuilder: (context, index) {
                      final line = filteredLines[index];
                      final isError = line.contains('[ERROR]');
                      final isWarn = line.contains('[WARN]');
                      final textColor = isError
                          ? AppColors.textDanger
                          : isWarn
                          ? AppColors.textWarning
                          : AppColors.textPrimary;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: SelectableText(
                          line,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            height: 1.4,
                            color: textColor,
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.bgSurface,
                border: Border(top: BorderSide(color: AppColors.borderDefault)),
              ),
              child: Text(
                '${filteredLines.length} líneas',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
