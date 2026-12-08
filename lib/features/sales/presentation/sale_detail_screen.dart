import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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

String _metodoLabel(String m) => switch (m.toLowerCase()) {
  'efectivo' => 'Efectivo',
  'transferencia' => 'Transferencia',
  'tarjeta' => 'Tarjeta',
  _ => m,
};

class SaleDetailScreen extends ConsumerStatefulWidget {
  final String saleId;

  const SaleDetailScreen({super.key, required this.saleId});

  @override
  ConsumerState<SaleDetailScreen> createState() => _SaleDetailScreenState();
}

class _SaleDetailScreenState extends ConsumerState<SaleDetailScreen>
    with AppBarConfigMixin {
  String? _subtitle;

  String get _title =>
      'Venta #${widget.saleId.substring(0, widget.saleId.length < 8 ? widget.saleId.length : 8).toUpperCase()}';

  @override
  void configureAppBar() {
    // Compartir e imprimir requieren plugins que la app aún no incluye;
    // se omiten para no mostrar botones sin acción.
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

  void _syncSubtitle(SaleDetailDrift sale) {
    final d = sale.venta.fechaVenta;
    final sub = '${EsDate.completa(d)} · ${EsDate.hora(d)}';
    if (sub == _subtitle) return;
    _subtitle = sub;
    Future.microtask(() {
      if (mounted) configureAppBar();
    });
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
        _syncSubtitle(sale);
        final rawBalance = sale.balancePendiente;
        final balance = rawBalance < 0 ? 0.0 : rawBalance;
        final isCredit = sale.venta.tipoVenta == 'credito';
        final isPaid = sale.estaPagada;
        final isVoid = !sale.venta.estado;
        final total = sale.venta.totalVenta;
        final progress = total <= 0
            ? 1.0
            : (sale.venta.totalPagado / total).clamp(0.0, 1.0);
        final grossSubtotal = sale.items.fold<double>(
          0,
          (sum, i) => sum + i.cantidad * i.precioUnitario,
        );
        final discount = sale.items.fold<double>(
          0,
          (sum, i) => sum + i.descuento,
        );

        final (badgeLabel, badgeTone) = isVoid
            ? ('Anulada', DsTone.danger)
            : isPaid
            ? ('Pagada', DsTone.success)
            : ('Pendiente de pago', DsTone.warning);

        return Scaffold(
          backgroundColor: AppColors.bgCanvas,
          bottomNavigationBar: (isCredit && !isPaid && !isVoid)
              ? _PayBar(
                  balance: balance,
                  onPressed: () => _showAddPaymentModal(
                    context,
                    balance,
                    sale.cliente?.nombre,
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
                            'Total de la venta',
                            style: AppTypography.labelMedium.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: DsBadge(badgeLabel, tone: badgeTone),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        Money.format(total),
                        style: AppTypography.displayAmount,
                      ),
                    ),
                    if (isCredit) ...[
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          key: const Key('sale_progreso'),
                          value: progress,
                          minHeight: 6,
                          backgroundColor: AppColors.bgSurfaceMuted,
                          valueColor: const AlwaysStoppedAnimation(
                            AppColors.bgBrand,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Abonado ${Money.format(sale.venta.totalPagado)}',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSuccess,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Saldo ${Money.format(balance)}',
                              textAlign: TextAlign.right,
                              style: AppTypography.labelMedium.copyWith(
                                color: isPaid
                                    ? AppColors.textSuccess
                                    : AppColors.textWarning,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ] else ...[
                      const SizedBox(height: 2),
                      Text(
                        'Venta de contado',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const _Overline('CLIENTE'),
              DsListRow(
                key: const Key('sale_cliente'),
                leading: const DsIconTile(
                  Icons.person_outline_rounded,
                  size: 36,
                ),
                title: sale.cliente?.nombre ?? 'Consumidor final',
                subtitle: isCredit
                    ? 'Venta a crédito · ver estado de cuenta'
                    : 'Venta de contado',
                onTap: isCredit
                    ? () => context.push('/reports/receivables')
                    : null,
              ),
              _Overline('PRODUCTOS (${sale.items.length})'),
              for (final item in sale.items) ...[
                _ItemRow(item: item),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 4),
              DsCard(
                key: const Key('sale_resumen'),
                child: Column(
                  children: [
                    _SummaryRow(
                      label: 'Subtotal',
                      value: Money.format(grossSubtotal),
                    ),
                    if (discount > 0.009) ...[
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Descuento',
                        value: '− ${Money.format(discount)}',
                      ),
                    ],
                    const Divider(height: 24),
                    _SummaryRow(
                      label: 'Total',
                      value: Money.format(total),
                      emphasized: true,
                    ),
                    if (isCredit) ...[
                      const SizedBox(height: 8),
                      _SummaryRow(
                        label: 'Abonado',
                        value: '− ${Money.format(sale.venta.totalPagado)}',
                        textColor: AppColors.textSuccess,
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: isPaid
                              ? AppColors.bgSuccessSubtle
                              : AppColors.bgWarningSubtle,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: _SummaryRow(
                          key: const Key('sale_saldo'),
                          label: 'Saldo pendiente',
                          value: Money.format(balance),
                          labelColor: isPaid
                              ? AppColors.textSuccess
                              : AppColors.textWarning,
                          textColor: isPaid
                              ? AppColors.textSuccess
                              : AppColors.textWarning,
                          emphasized: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (isCredit) ...[
                const SizedBox(height: 8),
                DsSectionHeader(
                  'Abonos (${sale.pagos.length})',
                  padding: const EdgeInsets.only(top: 16, bottom: 8),
                ),
                if (sale.pagos.isEmpty)
                  const DsCard(
                    child: Text('Todavía no hay abonos para esta venta.'),
                  )
                else
                  for (final payment in sale.pagos) ...[
                    DsListRow(
                      dense: true,
                      leading: const DsIconTile(
                        Icons.payments_outlined,
                        tone: DsTone.success,
                        size: 36,
                      ),
                      title: Money.format(payment.monto),
                      subtitle:
                          '${EsDate.completa(payment.fecha)} · ${_metodoLabel(payment.metodoPago)}',
                      trailing: const DsBadge('Aplicado', tone: DsTone.success),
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

  void _showAddPaymentModal(
    BuildContext context,
    double currentBalance,
    String? clientName,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.bgSurface,
      builder: (ctx) => _AddPaymentModalContent(
        currentBalance: currentBalance,
        clientName: clientName,
        onSave: (amount, method) async {
          final db = ref.read(driftDatabaseProvider);
          await db.salesDao.registrarAbonoVenta(
            ventaId: widget.saleId,
            monto: amount,
            metodoPago: method,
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

class _PayBar extends StatelessWidget {
  const _PayBar({required this.balance, required this.onPressed});

  final double balance;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: const BoxDecoration(
          color: AppColors.bgSurface,
          border: Border(top: BorderSide(color: AppColors.borderDefault)),
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final info = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saldo pendiente',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Money.format(balance),
                    key: const Key('sale_bar_saldo'),
                    style: AppTypography.h3,
                  ),
                ),
              ],
            );
            final button = FilledButton(
              key: const Key('sale_abonar'),
              onPressed: onPressed,
              child: const Text('Registrar abono'),
            );
            if (c.maxWidth < 340 || scale > 1.6) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [info, const SizedBox(height: 8), button],
              );
            }
            return Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: c.maxWidth * 0.55),
                  child: button,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final SaleDetailItemDrift item;

  @override
  Widget build(BuildContext context) {
    final lineTotal = item.subtotal > 0
        ? item.subtotal
        : item.cantidad * item.precioUnitario - item.descuento;
    return DsCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.bgSurfaceMuted,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.checkroom_outlined,
              size: 20,
              color: AppColors.iconMuted,
            ),
          ),
          const SizedBox(width: 12),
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
                  '${_qty(item.cantidad)} × ${Money.format(item.precioUnitario)}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    Money.format(lineTotal),
                    style: AppTypography.titleSmall,
                  ),
                ),
                if (item.sku.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.bgSurfaceMuted,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'SKU ${item.sku}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.labelSmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddPaymentModalContent extends StatefulWidget {
  final double currentBalance;
  final String? clientName;
  final Future<void> Function(double amount, String method) onSave;
  final void Function(Object e) onError;

  const _AddPaymentModalContent({
    required this.currentBalance,
    required this.clientName,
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
  String _method = 'efectivo';

  static const _quick = [500.0, 1000.0];

  @override
  void initState() {
    super.initState();
    _amountCtrl = TextEditingController()..addListener(_onAmount);
  }

  void _onAmount() => setState(() {});

  @override
  void dispose() {
    _amountCtrl.removeListener(_onAmount);
    _amountCtrl.dispose();
    super.dispose();
  }

  double get _amount =>
      double.tryParse(_amountCtrl.text.replaceAll(',', '.').trim()) ?? 0.0;

  void _setAmount(double v) {
    _amountCtrl.text = v.toStringAsFixed(2);
    _amountCtrl.selection = TextSelection.collapsed(
      offset: _amountCtrl.text.length,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = _amount;
    if (amount <= 0 || amount > widget.currentBalance + 0.001) {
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
      await widget.onSave(amount, _method);
    } catch (e) {
      widget.onError(e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = _amount;
    final valid = amount > 0 && amount <= widget.currentBalance + 0.001;
    final newBalance = (widget.currentBalance - (valid ? amount : 0)).clamp(
      0.0,
      double.infinity,
    );
    final who = widget.clientName;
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
              Text('Registrar abono', style: AppTypography.h3),
              const SizedBox(height: 4),
              Text(
                [
                  if (who != null && who.isNotEmpty) who,
                  'saldo actual ${Money.format(widget.currentBalance)}',
                ].join(' · '),
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              Text('Monto a abonar', style: AppTypography.titleSmall),
              const SizedBox(height: 8),
              TextField(
                key: const Key('abono_monto'),
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                autofocus: true,
                onSubmitted: (_) => _save(),
                style: AppTypography.titleMedium,
                decoration: InputDecoration(
                  hintText: '0.00',
                  prefixIcon: const Icon(Icons.payments_outlined),
                  prefixText: Money.symbol,
                  errorText: _error,
                  errorMaxLines: 2,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  DsFilterChip(
                    key: const Key('abono_todo'),
                    label: 'Saldo total',
                    selected:
                        valid && (amount - widget.currentBalance).abs() < 0.005,
                    onTap: () => _setAmount(widget.currentBalance),
                  ),
                  for (final q in _quick)
                    if (q < widget.currentBalance)
                      DsFilterChip(
                        key: Key('abono_rapido_${q.toInt()}'),
                        label: Money.format(q).replaceAll('.00', ''),
                        selected: (amount - q).abs() < 0.005,
                        onTap: () => _setAmount(q),
                      ),
                ],
              ),
              const SizedBox(height: 20),
              Text('Método de pago', style: AppTypography.titleSmall),
              const SizedBox(height: 8),
              _MethodSelector(
                value: _method,
                onChanged: (m) => setState(() => _method = m),
              ),
              const SizedBox(height: 6),
              Text(
                _method == 'efectivo'
                    ? 'El efectivo entra a la caja del turno.'
                    : 'Este pago no entra al efectivo de la caja.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                key: const Key('abono_nuevo_saldo'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppColors.bgSurfaceMuted,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _SummaryRow(
                  label: 'Nuevo saldo',
                  value: Money.format(newBalance),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('abono_guardar'),
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          valid
                              ? 'Guardar abono · ${Money.format(amount)}'
                              : 'Guardar abono',
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MethodSelector extends StatelessWidget {
  const _MethodSelector({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  static const _options = [
    ('efectivo', 'Efectivo'),
    ('transferencia', 'Transferencia'),
    ('tarjeta', 'Tarjeta'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.bgSurfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final (key, label) in _options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == key,
                child: InkWell(
                  key: Key('abono_metodo_$key'),
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => onChanged(key),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: value == key
                          ? AppColors.bgSurface
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: value == key
                          ? const [
                              BoxShadow(
                                color: Color(0x14000000),
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: AppTypography.labelLarge.copyWith(
                          color: value == key
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool emphasized;
  final Color? textColor;
  final Color? labelColor;

  const _SummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
    this.textColor,
    this.labelColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: emphasized
                ? AppTypography.titleSmall.copyWith(color: labelColor)
                : AppTypography.bodyMedium.copyWith(
                    color: labelColor ?? AppColors.textSecondary,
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
                    (emphasized
                            ? AppTypography.titleLarge
                            : AppTypography.titleSmall)
                        .copyWith(color: textColor ?? AppColors.textPrimary),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
