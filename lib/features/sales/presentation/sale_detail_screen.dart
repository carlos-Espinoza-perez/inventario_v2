import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inventario_v2/core/db/models/report_models.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/sales/presentation/sales_dashboard_screen.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/utils/money.dart';

final saleDetailProvider = FutureProvider.autoDispose
    .family<SaleDetailDrift, String>((ref, saleId) async {
      final db = ref.watch(driftDatabaseProvider);
      return db.salesDao.getSaleDetail(saleId);
    });

String _qty(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 2);

class SaleDetailScreen extends ConsumerStatefulWidget {
  final String saleId;

  const SaleDetailScreen({super.key, required this.saleId});

  @override
  ConsumerState<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends ConsumerState<SaleDetailScreen>
    with AppBarConfigMixin {
  @override
  void configureAppBar() {
    // Compartir e imprimir no estaban implementados (botones sin acción);
    // se retiran hasta que exista esa funcionalidad.
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Detalle de venta',
          showBackButton: true,
          actions: [],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  Widget build(BuildContext context) {
    final saleAsync = ref.watch(saleDetailProvider(widget.saleId));

    return saleAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (err, _) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            tone: DsTone.danger,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar la venta',
            message: '$err',
            actionLabel: 'Reintentar',
            onAction: () => ref.invalidate(saleDetailProvider(widget.saleId)),
          ),
        ),
      ),
      data: (sale) {
        final balance = sale.balancePendiente;
        final isCredit = sale.venta.tipoVenta == 'credito';
        final isPaid = sale.estaPagada;
        final ticket = sale.venta.id.substring(0, 8).toUpperCase();

        return Scaffold(
          backgroundColor: AppColors.bgCanvas,
          bottomNavigationBar: (isCredit && !isPaid)
              ? SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: const BoxDecoration(
                      color: AppColors.bgSurface,
                      border: Border(
                        top: BorderSide(color: AppColors.borderDefault),
                      ),
                    ),
                    child: FilledButton.icon(
                      key: const Key('sale_abonar'),
                      onPressed: () => _showAddPaymentModal(context, balance),
                      icon: const Icon(Icons.add_card_rounded),
                      label: const Text('Registrar abono'),
                    ),
                  ),
                )
              : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              DsCard(
                key: const Key('sale_header'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Ticket $ticket',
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
                            child: DsBadge(
                              isPaid ? 'Pagada' : 'Saldo pendiente',
                              tone: isPaid ? DsTone.success : DsTone.warning,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money.format(sale.venta.totalVenta),
                        style: AppTypography.displayAmount,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${EsDate.completa(sale.venta.fechaVenta)}, ${EsDate.hora(sale.venta.fechaVenta)} · ${isCredit ? 'Fiado' : 'Contado'}',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const Divider(height: 28),
                    Row(
                      children: [
                        const DsIconTile(
                          Icons.person_outline_rounded,
                          tone: DsTone.neutral,
                          size: 36,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            sale.cliente?.nombre ?? 'Consumidor final',
                            style: AppTypography.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              DsSectionHeader(
                'Productos (${sale.items.length})',
                padding: const EdgeInsets.only(top: 24, bottom: 8),
              ),
              DsCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    for (var i = 0; i < sale.items.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, indent: 16, endIndent: 16),
                      _ItemLine(item: sale.items[i]),
                    ],
                  ],
                ),
              ),
              const DsSectionHeader(
                'Resumen',
                padding: EdgeInsets.only(top: 24, bottom: 8),
              ),
              DsCard(
                child: Column(
                  children: [
                    _SummaryRow(
                      label: 'Total',
                      value: Money.format(sale.venta.totalVenta),
                      emphasized: !isCredit,
                    ),
                    if (isCredit) ...[
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Abonado',
                        value: '− ${Money.format(sale.venta.totalPagado)}',
                        textColor: AppColors.textSuccess,
                      ),
                      const Divider(height: 24),
                      _SummaryRow(
                        key: const Key('sale_saldo'),
                        label: 'Saldo pendiente',
                        value: Money.format(balance < 0 ? 0 : balance),
                        emphasized: true,
                        textColor: isPaid
                            ? AppColors.textSuccess
                            : AppColors.textDanger,
                      ),
                    ],
                  ],
                ),
              ),
              if (isCredit) ...[
                DsSectionHeader(
                  'Abonos (${sale.pagos.length})',
                  padding: const EdgeInsets.only(top: 24, bottom: 8),
                ),
                if (sale.pagos.isEmpty)
                  const DsCard(
                    child: Text('Todavía no hay abonos para esta venta.'),
                  )
                else
                  for (final payment in sale.pagos) ...[
                    DsListRow(
                      leading: const DsIconTile(
                        Icons.check_rounded,
                        tone: DsTone.success,
                      ),
                      title: Money.format(payment.monto),
                      subtitle:
                          '${EsDate.completa(payment.fecha)} · ${payment.metodoPago}',
                    ),
                    const SizedBox(height: 8),
                  ],
              ],
            ],
          ),
        );
      },
    );
  }

  void _showAddPaymentModal(BuildContext context, double currentBalance) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _AddPaymentModalContent(
        currentBalance: currentBalance,
        onSave: (amount) async {
          final db = ref.read(driftDatabaseProvider);
          await db.salesDao.registrarAbonoVenta(
            ventaId: widget.saleId,
            monto: amount,
          );
          if (!context.mounted) return;
          Navigator.pop(ctx);
          ref.invalidate(saleDetailProvider(widget.saleId));
          ref.invalidate(salesListProvider);
          ref.invalidate(dashboardProvider);
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Abono registrado')));
        },
        onError: (e) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('No se pudo registrar el abono: $e'),
              backgroundColor: AppColors.bgDanger,
            ),
          );
        },
      ),
    );
  }
}

class _ItemLine extends StatelessWidget {
  const _ItemLine({required this.item});

  final SaleDetailItemDrift item;

  @override
  Widget build(BuildContext context) {
    final meta = [
      '${_qty(item.cantidad)} × ${Money.format(item.precioUnitario)}',
      if (item.sku.isNotEmpty) 'SKU ${item.sku}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.nombre,
                  style: AppTypography.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  meta,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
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
                  Money.format(item.cantidad * item.precioUnitario),
                  style: AppTypography.titleSmall,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddPaymentModalContent extends StatefulWidget {
  final double currentBalance;
  final Future<void> Function(double amount) onSave;
  final void Function(Object e) onError;

  const _AddPaymentModalContent({
    required this.currentBalance,
    required this.onSave,
    required this.onError,
  });

  @override
  State<_AddPaymentModalContent> createState() =>
      _AddPaymentModalContentState();
}

class _AddPaymentModalContentState extends State<_AddPaymentModalContent> {
  late final TextEditingController _amountCtrl;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount =
        double.tryParse(_amountCtrl.text.replaceAll(',', '.')) ?? 0.0;
    if (amount <= 0 || amount > widget.currentBalance) {
      setState(
        () => _error =
            'Escribe un monto mayor a 0 y hasta ${Money.format(widget.currentBalance)}',
      );
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await widget.onSave(amount);
    } catch (e) {
      widget.onError(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Registrar abono', style: AppTypography.h3),
              const SizedBox(height: 4),
              Text(
                'Saldo actual: ${Money.format(widget.currentBalance)}',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                key: const Key('abono_monto'),
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                autofocus: true,
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: 'Monto a abonar',
                  prefixText: Money.symbol,
                  errorText: _error,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('abono_todo'),
                  onPressed: () => _amountCtrl.text = widget.currentBalance
                      .toStringAsFixed(2),
                  child: const Text('Pagar todo el saldo'),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const Key('abono_guardar'),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Guardar abono'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;
  final Color? textColor;

  const _SummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: emphasized
                ? AppTypography.titleMedium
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
                value,
                style:
                    (emphasized ? AppTypography.h3 : AppTypography.titleSmall)
                        .copyWith(color: textColor ?? AppColors.textPrimary),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
