import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/sales/data/repositories/caja_repository.dart';
import 'package:inventario_v2/features/sales/presentation/cash_register_detail_screen.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/utils/money.dart';

final historialCajasProvider = FutureProvider.autoDispose<List<CajaSesione>>((
  ref,
) async {
  final repo = ref.read(cajaRepositoryProvider);
  return repo.obtenerHistorialCajas();
});

/// Estado de un corte según la diferencia entre lo contado y lo esperado.
({String label, DsTone tone}) corteEstado(CajaSesione s) {
  if (s.estadoSesion == 'abierta')
    return (label: 'En curso', tone: DsTone.info);
  if (s.diferencia.abs() < 0.01)
    return (label: 'Cuadrada', tone: DsTone.success);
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
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Cortes de caja', showBackButton: true, actions: []);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final historialCajasAsync = ref.watch(historialCajasProvider);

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
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: cajas.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) =>
                  _SessionItem(session: cajas[index]),
            );
          },
        ),
      ),
    );
  }
}

class _SessionItem extends StatelessWidget {
  final CajaSesione session;

  const _SessionItem({required this.session});

  @override
  Widget build(BuildContext context) {
    final estado = corteEstado(session);
    final closeDate = session.fechaCierre;
    final horario = closeDate == null
        ? 'Abierta ${EsDate.cortaHora(session.fechaApertura)}'
        : '${EsDate.cortaHora(session.fechaApertura)} – ${EsDate.hora(closeDate)}';

    return DsListRow(
      key: Key('corte_${session.id}'),
      leading: DsIconTile(
        session.estadoSesion == 'abierta'
            ? Icons.lock_open_rounded
            : Icons.lock_outline_rounded,
        tone: estado.tone,
      ),
      title: 'Ventas ${Money.format(session.totalVentasSistema)}',
      subtitle: '$horario · Inicial ${Money.format(session.montoInicial)}',
      trailing: DsBadge(estado.label, tone: estado.tone),
      showChevron: true,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => CashRegisterDetailScreen(sessionId: session.id),
        ),
      ),
    );
  }
}
