import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/models/cash_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/sales/data/repositories/caja_repository.dart';
import 'package:inventario_v2/features/sales/presentation/cash_register_history_screen.dart'
    show corteEstado;
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/utils/money.dart';

final cashRegisterDetailProvider = FutureProvider.family
    .autoDispose<CashSessionDetailDrift, String>((ref, sessionId) async {
      final repo = ref.read(cajaRepositoryProvider);
      return repo.obtenerDetalleSesion(sessionId);
    });

class CashRegisterDetailScreen extends ConsumerStatefulWidget {
  final String sessionId;

  const CashRegisterDetailScreen({super.key, required this.sessionId});

  @override
  ConsumerState<CashRegisterDetailScreen> createState() =>
      _CashRegisterDetailScreenState();
}

class _CashRegisterDetailScreenState
    extends ConsumerState<CashRegisterDetailScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Corte de caja', showBackButton: true, actions: []);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(cashRegisterDetailProvider(widget.sessionId));

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            tone: DsTone.danger,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar el corte',
            message: '$err',
            actionLabel: 'Reintentar',
            onAction: () =>
                ref.invalidate(cashRegisterDetailProvider(widget.sessionId)),
          ),
        ),
        data: (report) {
          final sesion = report.sesion;
          final estado = corteEstado(sesion);
          final isAbierta = sesion.estadoSesion == 'abierta';

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              DsCard(
                key: const Key('corte_resumen'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Efectivo contado',
                            style: AppTypography.labelMedium.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 200),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: DsBadge(estado.label, tone: estado.tone),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        isAbierta
                            ? '—'
                            : Money.format(sesion.totalEfectivoReal),
                        style: AppTypography.displayAmount,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${report.cajeroNombre} · ${EsDate.cortaHora(sesion.fechaApertura)} – ${isAbierta ? 'en curso' : EsDate.cortaHora(sesion.fechaCierre ?? sesion.updatedAt)}',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const DsSectionHeader(
                'Cuadre de efectivo',
                padding: EdgeInsets.only(top: 24, bottom: 8),
              ),
              DsCard(
                child: Column(
                  children: [
                    _MathRow(
                      label: 'Fondo inicial',
                      amount: sesion.montoInicial,
                    ),
                    _MathRow(
                      label: 'Ventas en efectivo',
                      amount: report.ventasEfectivo,
                      sign: '+',
                    ),
                    _MathRow(
                      label: 'Gastos',
                      amount: report.gastosTotales,
                      sign: '−',
                    ),
                    const Divider(height: 20),
                    _MathRow(
                      label: 'Efectivo esperado',
                      amount: report.efectivoEsperado,
                      strong: true,
                    ),
                    if (!isAbierta) ...[
                      _MathRow(
                        label: 'Efectivo contado',
                        amount: sesion.totalEfectivoReal,
                        strong: true,
                      ),
                      const Divider(height: 20),
                      _MathRow(
                        key: const Key('corte_diferencia'),
                        label: 'Diferencia',
                        amount: sesion.diferencia,
                        strong: true,
                        color: sesion.diferencia.abs() < 0.01
                            ? AppColors.textSuccess
                            : (sesion.diferencia > 0
                                  ? AppColors.textWarning
                                  : AppColors.textDanger),
                        showPlus: true,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _TwoKpis(
                a: DsKpiCard(
                  label: 'Fiado pendiente',
                  value: Money.format(report.ventasCreditoPendiente),
                  icon: Icons.schedule_rounded,
                  tone: DsTone.warning,
                ),
                b: DsKpiCard(
                  label: 'Ganancia',
                  value: Money.format(report.gananciaEstimada),
                  icon: Icons.trending_up_rounded,
                  tone: DsTone.success,
                ),
              ),
              DsSectionHeader(
                'Gastos (${report.movimientos.length})',
                padding: const EdgeInsets.only(top: 24, bottom: 8),
              ),
              if (report.movimientos.isEmpty)
                const DsCard(child: Text('No hubo gastos en este turno.'))
              else
                for (final item in report.movimientos) ...[
                  DsListRow(
                    leading: const DsIconTile(
                      Icons.south_rounded,
                      tone: DsTone.danger,
                    ),
                    title: item.motivo ?? 'Sin motivo',
                    subtitle: EsDate.hora(item.fecha),
                    trailing: DsAmount(
                      '− ${Money.format(item.monto)}',
                      color: AppColors.textDanger,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              DsSectionHeader(
                'Ventas (${report.ventas.length})',
                padding: const EdgeInsets.only(top: 16, bottom: 8),
              ),
              if (report.ventas.isEmpty)
                const DsCard(child: Text('No hubo ventas en este turno.'))
              else
                for (final item in report.ventas) ...[
                  DsListRow(
                    leading: const DsIconTile(
                      Icons.receipt_long_rounded,
                      tone: DsTone.neutral,
                    ),
                    title: item.client,
                    subtitle: '${item.id} · ${EsDate.hora(item.date)}',
                    trailing: DsAmount(Money.format(item.total)),
                    showChevron: true,
                    onTap: () => context.push('/sales-detail/${item.fullId}'),
                  ),
                  const SizedBox(height: 8),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _TwoKpis extends StatelessWidget {
  const _TwoKpis({required this.a, required this.b});
  final Widget a;
  final Widget b;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        if (c.maxWidth < 340 || scale > 1.6) {
          return Column(children: [a, const SizedBox(height: 12), b]);
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          ),
        );
      },
    );
  }
}

class _MathRow extends StatelessWidget {
  final String label;
  final double amount;
  final String? sign;
  final bool strong;
  final Color? color;
  final bool showPlus;

  const _MathRow({
    super.key,
    required this.label,
    required this.amount,
    this.sign,
    this.strong = false,
    this.color,
    this.showPlus = false,
  });

  @override
  Widget build(BuildContext context) {
    final prefix = sign != null
        ? '$sign '
        : (showPlus && amount > 0 ? '+' : '');
    final valueColor =
        color ??
        switch (sign) {
          '+' => AppColors.textSuccess,
          '−' => AppColors.textDanger,
          _ => AppColors.textPrimary,
        };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: strong
                  ? AppTypography.titleSmall
                  : AppTypography.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  '$prefix${Money.format(amount)}',
                  style:
                      (strong
                              ? AppTypography.titleMedium
                              : AppTypography.titleSmall)
                          .copyWith(color: valueColor),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
