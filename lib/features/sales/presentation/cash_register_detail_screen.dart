import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inventario_v2/core/db/models/cash_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/features/sales/data/repositories/caja_repository.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';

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
    extends ConsumerState<CashRegisterDetailScreen> with AppBarConfigMixin {
  @override
  void configureAppBar() {
    ref.read(appBarProvider.notifier).setOptions(
      title: 'Reporte de Cerrado',
      showBackButton: true,
    );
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
      backgroundColor: AppColors.gray50,
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => Center(child: Text('Error: $err')),
        data: (report) {
          final sesion = report.sesion;
          final diff = sesion.diferencia;
          late Color statusColor;
          late String statusText;
          late IconData statusIcon;
          final isAbierta = sesion.estadoSesion == 'abierta';

          if (isAbierta) {
            statusColor = AppColors.iconWarning;
            statusText = 'TURNO EN CURSO';
            statusIcon = Icons.lock_open;
          } else if (diff == 0) {
            statusColor = AppColors.iconSuccess;
            statusText = 'CUADRE PERFECTO';
            statusIcon = Icons.check_circle_outline;
          } else if (diff > 0) {
            statusColor = AppColors.iconInfo;
            statusText = 'SOBRANTE DE CAJA';
            statusIcon = Icons.arrow_circle_up;
          } else {
            statusColor = AppColors.iconDanger;
            statusText = 'FALTANTE DE CAJA';
            statusIcon = Icons.error_outline;
          }

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    children: [
                      Icon(statusIcon, size: 40, color: statusColor),
                      const SizedBox(height: 10),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      if (diff != 0) ...[
                        const SizedBox(height: 5),
                        Text(
                          '${diff > 0 ? '+' : ''}${NumberFormat.simpleCurrency().format(diff)}',
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w900,
                            fontSize: 24,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                _SectionHeader(title: 'Detalles del Turno'),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      _InfoRow('Cajero Responsable', report.cajeroNombre),
                      const Divider(),
                      _InfoRow(
                        'Apertura',
                        DateFormat(
                          'dd MMM yyyy - hh:mm a',
                        ).format(sesion.fechaApertura),
                      ),
                      _InfoRow(
                        'Cierre',
                        DateFormat(
                          'dd MMM yyyy - hh:mm a',
                        ).format(sesion.fechaCierre ?? sesion.updatedAt),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                _SectionHeader(title: 'Balance de Efectivo'),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      _MathRow(
                        label: 'Fondo Inicial',
                        amount: sesion.montoInicial,
                        operator: '+',
                      ),
                      _MathRow(
                        label: 'Ventas Efectivo',
                        amount: report.ventasEfectivo,
                        operator: '+',
                      ),
                      _MathRow(
                        label: 'Gastos / Salidas',
                        amount: report.gastosTotales,
                        operator: '-',
                        isNegative: true,
                      ),
                      const Divider(thickness: 1.5),
                      _MathRow(
                        label: 'Efectivo Esperado',
                        amount: report.efectivoEsperado,
                        isResult: true,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.gray100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: _MathRow(
                          label: 'Efectivo Contado (Real)',
                          amount: sesion.totalEfectivoReal,
                          isBold: true,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 25),
                _SectionHeader(title: 'Metricas del Negocio'),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        label: 'Ventas a Credito',
                        amount: report.ventasCreditoPendiente,
                        icon: Icons.credit_score,
                        color: AppColors.iconWarning,
                      ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: _StatCard(
                        label: 'Ganancia Neta',
                        amount: report.gananciaEstimada,
                        icon: Icons.trending_up,
                        color: AppColors.iconSuccess,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 25),
                _SectionHeader(title: 'Gastos / Salidas'),
                if (report.movimientos.isEmpty)
                  const Text(
                    'No hubo gastos en este turno.',
                    style: TextStyle(color: AppColors.gray500),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: report.movimientos.length,
                      separatorBuilder: (c, i) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = report.movimientos[index];
                        return ListTile(
                          dense: true,
                          leading: const Icon(
                            Icons.arrow_downward,
                            color: AppColors.iconDanger,
                            size: 18,
                          ),
                          title: Text(
                            item.motivo ?? 'Desconocido',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            DateFormat('hh:mm a').format(item.fecha),
                          ),
                          trailing: Text(
                            '- ${NumberFormat.simpleCurrency().format(item.monto)}',
                            style: const TextStyle(
                              color: AppColors.iconDanger,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 25),
                _SectionHeader(title: 'Ventas Realizadas'),
                if (report.ventas.isEmpty)
                  const Text(
                    'No hubo ventas en este turno.',
                    style: TextStyle(color: AppColors.gray500),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: report.ventas.length,
                      separatorBuilder: (c, i) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = report.ventas[index];
                        return ListTile(
                          onTap: () => context.push('/sales-detail/${item.fullId}'),
                          dense: true,
                          leading: CircleAvatar(
                            backgroundColor: AppColors.bgInfoSubtle,
                            radius: 14,
                            child: const Icon(
                              Icons.receipt_long,
                              color: AppColors.iconInfo,
                              size: 14,
                            ),
                          ),
                          title: Text(
                            item.client,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${item.id} - ${DateFormat('hh:mm a').format(item.date)}',
                          ),
                          trailing: Text(
                            NumberFormat.simpleCurrency().format(item.total),
                            style: const TextStyle(
                              color: AppColors.iconSuccess,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 4),
      child: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 14,
          color: AppColors.gray700,
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppColors.gray500)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _MathRow extends StatelessWidget {
  final String label;
  final double amount;
  final String? operator;
  final bool isResult;
  final bool isNegative;
  final bool isBold;

  const _MathRow({
    required this.label,
    required this.amount,
    this.operator,
    this.isResult = false,
    this.isNegative = false,
    this.isBold = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (operator != null)
            SizedBox(
              width: 20,
              child: Text(
                operator!,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.gray500,
                ),
              ),
            ),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: (isResult || isBold)
                    ? FontWeight.bold
                    : FontWeight.normal,
                fontSize: isResult ? 16 : 14,
              ),
            ),
          ),
          Text(
            NumberFormat.simpleCurrency().format(amount),
            style: TextStyle(
              fontWeight: (isResult || isBold)
                  ? FontWeight.bold
                  : FontWeight.w500,
              fontSize: isResult ? 16 : 14,
              color: isNegative ? AppColors.iconDanger : AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final double amount;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.gray200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 10),
          Text(label, style: TextStyle(fontSize: 12, color: AppColors.gray600)),
          const SizedBox(height: 4),
          Text(
            NumberFormat.compactSimpleCurrency().format(amount),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
