import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
import 'package:inventario_v2/features/sales/data/repositories/caja_repository.dart';
import 'package:inventario_v2/features/sales/presentation/cash_register_detail_screen.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/utils/money.dart';

final historialCajasProvider = FutureProvider.autoDispose<List<CajaSesione>>((
  ref,
) async {
  final repo = ref.read(cajaRepositoryProvider);
  return repo.obtenerHistorialCajas();
});

/// Nombre corto (primer nombre) de cada usuario, para los responsables de
/// cada turno.
final cajaUsuariosProvider = FutureProvider.autoDispose<Map<String, String>>((
  ref,
) async {
  final db = ref.watch(driftDatabaseProvider);
  final rows = await db.select(db.usuarios).get();
  return {
    for (final u in rows)
      u.id: u.nombreCompleto.trim().split(RegExp(r'\s+')).first,
  };
});

enum CorteFiltro { todos, cuadrados, conDiferencia }

final corteFiltroProvider = StateProvider.autoDispose<CorteFiltro>(
  (ref) => CorteFiltro.todos,
);

/// Estado de un corte según la diferencia entre lo contado y lo esperado.
({String label, DsTone tone}) corteEstado(CajaSesione s) {
  if (s.estadoSesion == 'abierta') {
    return (label: 'En curso', tone: DsTone.info);
  }
  if (s.diferencia.abs() < 0.01) {
    return (label: 'Cuadrado', tone: DsTone.success);
  }
  if (s.diferencia > 0) {
    return (
      label: 'Sobrante ${Money.format(s.diferencia)}',
      tone: DsTone.warning,
    );
  }
  return (
    label: 'Faltante ${Money.format(-s.diferencia)}',
    tone: DsTone.danger,
  );
}

class CashRegisterHistoryScreen extends ConsumerStatefulWidget {
  const CashRegisterHistoryScreen({super.key});

  @override
  ConsumerState<CashRegisterHistoryScreen> createState() =>
      _CashRegisterHistoryScreenState();
}

class _CashRegisterHistoryScreenState
    extends ConsumerState<CashRegisterHistoryScreen>
    with AppBarConfigMixin {
  String? _bodega;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Historial de caja',
          subtitle: _bodega,
          showBackButton: true,
          actions: [
            IconButton(
              key: const Key('cortes_filtro'),
              tooltip: 'Filtrar cortes',
              icon: const Icon(Icons.filter_list_rounded),
              onPressed: _openFilter,
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  void _syncBodega(String? name) {
    if (name == _bodega) return;
    _bodega = name;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  void _openFilter() {
    final current = ref.read(corteFiltroProvider);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.bgSurface,
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Mostrar cortes', style: AppTypography.h4),
            ),
            for (final (f, label) in const [
              (CorteFiltro.todos, 'Todos'),
              (CorteFiltro.cuadrados, 'Solo cuadrados'),
              (CorteFiltro.conDiferencia, 'Con faltante o sobrante'),
            ])
              ListTile(
                key: Key('cortes_filtro_${f.name}'),
                title: Text(label),
                trailing: f == current
                    ? const Icon(
                        Icons.check_rounded,
                        color: AppColors.iconBrand,
                      )
                    : null,
                onTap: () {
                  ref.read(corteFiltroProvider.notifier).state = f;
                  Navigator.pop(ctx);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final historialCajasAsync = ref.watch(historialCajasProvider);
    final usuarios = ref.watch(cajaUsuariosProvider).valueOrNull ?? const {};
    final filtro = ref.watch(corteFiltroProvider);
    _syncBodega(ref.watch(currentBodegaProvider).valueOrNull?.nombre);

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(historialCajasProvider),
        child: historialCajasAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DsBanner(
                tone: DsTone.danger,
                icon: Icons.error_outline_rounded,
                title: 'No pudimos cargar los cortes',
                message: '$err',
                actionLabel: 'Reintentar',
                onAction: () => ref.invalidate(historialCajasProvider),
              ),
            ],
          ),
          data: (cajas) {
            if (cajas.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(height: 80),
                  DsEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'Aún no hay cortes',
                    description:
                        'Cuando cierres la caja, el corte aparecerá aquí.',
                  ),
                ],
              );
            }
            final abiertas = cajas
                .where((s) => s.estadoSesion == 'abierta')
                .toList();
            final cerradas = cajas.where((s) {
              if (s.estadoSesion == 'abierta') return false;
              final cuadrado = s.diferencia.abs() < 0.01;
              return switch (filtro) {
                CorteFiltro.todos => true,
                CorteFiltro.cuadrados => cuadrado,
                CorteFiltro.conDiferencia => !cuadrado,
              };
            }).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                if (abiertas.isNotEmpty) ...[
                  const _Overline('EN CURSO'),
                  for (final s in abiertas) ...[
                    _SessionItem(session: s, usuarios: usuarios),
                    const SizedBox(height: 8),
                  ],
                ],
                const _Overline('CERRADOS'),
                if (cerradas.isEmpty)
                  DsCard(
                    child: Text(
                      'No hay cortes con este filtro.',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  for (final s in cerradas) ...[
                    _SessionItem(session: s, usuarios: usuarios),
                    const SizedBox(height: 8),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Text(
        text,
        style: AppTypography.overline.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}

class _SessionItem extends StatelessWidget {
  final CajaSesione session;
  final Map<String, String> usuarios;

  const _SessionItem({required this.session, required this.usuarios});

  @override
  Widget build(BuildContext context) {
    final estado = corteEstado(session);
    final abierta = session.estadoSesion == 'abierta';
    final cierre = session.fechaCierre;
    final quien = usuarios[session.usuarioAperturaId];
    final horario = abierta
        ? 'Desde ${EsDate.hora(session.fechaApertura)}'
        : '${EsDate.hora(session.fechaApertura)} → ${EsDate.hora(cierre ?? session.updatedAt)}';
    final title = abierta
        ? 'Turno abierto'
        : '${Money.format(session.totalEfectivoReal)} contado';
    final d = session.fechaApertura;
    final mes = EsDate.corta(d).split(' ').last.toUpperCase();

    return DsCard(
      key: Key('corte_${session.id}'),
      padding: const EdgeInsets.all(14),
      borderColor: abierta ? AppColors.bgBrand : AppColors.borderDefault,
      borderWidth: abierta ? 1.5 : 1,
      semanticLabel: '$title, ${estado.label}',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CashRegisterDetailScreen(sessionId: session.id),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: abierta
                  ? AppColors.bgBrandSubtle
                  : AppColors.bgSurfaceMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text(
                  '${d.day}',
                  style: AppTypography.h3.copyWith(
                    color: abierta
                        ? AppColors.textBrand
                        : AppColors.textPrimary,
                    height: 1.1,
                  ),
                ),
                Text(
                  mes,
                  style: AppTypography.labelSmall.copyWith(
                    color: abierta
                        ? AppColors.textBrand
                        : AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.titleMedium,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  [horario, if (quien != null) quien].join(' · '),
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  'Ventas ${Money.format(session.totalVentasSistema)}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: DsBadge(estado.label, tone: estado.tone),
            ),
          ),
        ],
      ),
    );
  }
}
