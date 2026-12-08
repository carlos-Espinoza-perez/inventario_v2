import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/models/cash_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/inventory/data/providers/bodega_provider.dart';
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
  String _title = 'Cierre de caja';
  String? _subtitle;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: _title,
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

  void _syncHeader(String title, String subtitle) {
    if (title == _title && subtitle == _subtitle) return;
    _title = title;
    _subtitle = subtitle;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
  }

  static String _fechaHora(DateTime d) =>
      '${EsDate.corta(d)} · ${EsDate.hora(d)}';

  static String _duracion(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    if (h == 0) return '$m min';
    return '$h h $m min';
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(cashRegisterDetailProvider(widget.sessionId));
    final bodega = ref.watch(currentBodegaProvider).valueOrNull?.nombre;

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
          final cierre = sesion.fechaCierre ?? sesion.updatedAt;
          _syncHeader(
            isAbierta ? 'Turno en curso' : 'Cierre de caja',
            [
              EsDate.completa(sesion.fechaApertura),
              if (bodega != null && bodega.isNotEmpty) bodega,
            ].join(' · '),
          );

          final dif = sesion.diferencia;
          final cuadrado = dif.abs() < 0.01;
          final (bTone, bIcon, bTitle, bMsg) = isAbierta
              ? (
                  DsTone.info,
                  Icons.schedule_rounded,
                  'Turno en curso',
                  'El cuadre se calcula cuando cierres la caja.',
                )
              : cuadrado
              ? (
                  DsTone.success,
                  Icons.check_circle_outline_rounded,
                  'Cuadre perfecto',
                  'El efectivo contado coincide con el esperado.',
                )
              : dif > 0
              ? (
                  DsTone.warning,
                  Icons.info_outline_rounded,
                  estado.label,
                  'Se contó más efectivo del esperado.',
                )
              : (
                  DsTone.danger,
                  Icons.warning_amber_rounded,
                  estado.label,
                  'Se contó menos efectivo del esperado.',
                );
          final difColor = cuadrado
              ? AppColors.textSuccess
              : (dif > 0 ? AppColors.textWarning : AppColors.textDanger);
          final difBg = cuadrado
              ? AppColors.bgSuccessSubtle
              : (dif > 0
                    ? AppColors.bgWarningSubtle
                    : AppColors.bgDangerSubtle);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              DsBanner(
                key: const Key('corte_resumen'),
                tone: bTone,
                icon: bIcon,
                title: bTitle,
                message: bMsg,
              ),
              const _Overline('TURNO'),
              DsCard(
                key: const Key('corte_turno'),
                child: Column(
                  children: [
                    _InfoRow(label: 'Responsable', value: report.cajeroNombre),
                    _InfoRow(
                      label: 'Apertura',
                      value: _fechaHora(sesion.fechaApertura),
                    ),
                    if (!isAbierta)
                      _InfoRow(label: 'Cierre', value: _fechaHora(cierre)),
                    _InfoRow(
                      label: 'Duración',
                      value: _duracion(
                        (isAbierta ? DateTime.now() : cierre).difference(
                          sesion.fechaApertura,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const _Overline('EFECTIVO'),
              DsCard(
                child: Column(
                  children: [
                    _MathRow(
                      label: 'Fondo inicial',
                      amount: sesion.montoInicial,
                    ),
                    _MathRow(
                      label: 'Ventas al contado',
                      amount: report.ventasEfectivo,
                      sign: '+',
                    ),
                    _MathRow(
                      label: 'Gastos / salidas',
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
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: difBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: _MathRow(
                          key: const Key('corte_diferencia'),
                          label: 'Diferencia',
                          amount: dif,
                          strong: true,
                          color: difColor,
                          labelColor: difColor,
                          showPlus: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const _Overline('VENTAS DEL TURNO'),
              _TwoKpis(
                a: DsKpiCard(
                  label: 'Ventas totales',
                  value: Money.format(sesion.totalVentasSistema),
                  icon: Icons.payments_outlined,
                  caption: 'Contado + crédito',
                ),
                b: DsKpiCard(
                  label: 'A crédito',
                  value: Money.format(report.ventasCreditoPendiente),
                  icon: Icons.schedule_rounded,
                  tone: DsTone.warning,
                  caption: 'Pendiente · no entra a caja',
                ),
              ),
              if (report.movimientos.isNotEmpty) ...[
                _Overline('GASTOS DEL TURNO (${report.movimientos.length})'),
                for (final item in report.movimientos) ...[
                  DsListRow(
                    leading: const DsIconTile(
                      Icons.south_east_rounded,
                      tone: DsTone.danger,
                    ),
                    title: (item.motivo ?? '').trim().isEmpty
                        ? 'Salida de efectivo'
                        : item.motivo!,
                    subtitle: EsDate.hora(item.fecha),
                    trailing: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        DsAmount(
                          '−${Money.format(item.monto)}',
                          color: AppColors.textDanger,
                        ),
                        const SizedBox(height: 4),
                        const DsBadge('Gasto', tone: DsTone.neutral),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
              _Overline('VENTAS (${report.ventas.length})'),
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
                    subtitle:
                        '${item.id.startsWith('#') ? '' : '#'}${item.id} · ${EsDate.hora(item.date)}',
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

class _Overline extends StatelessWidget {
  const _Overline(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Text(
        text,
        style: AppTypography.overline.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: AppTypography.titleSmall,
            ),
          ),
        ],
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
  final Color? labelColor;

  const _MathRow({
    super.key,
    required this.label,
    required this.amount,
    this.sign,
    this.strong = false,
    this.color,
    this.showPlus = false,
    this.labelColor,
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
                  ? AppTypography.titleSmall.copyWith(color: labelColor)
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
