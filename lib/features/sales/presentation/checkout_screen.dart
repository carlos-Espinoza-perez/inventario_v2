import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/exceptions/dao_exceptions.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/services/app_logger.dart';
import 'package:inventario_v2/features/sales/domain/use_cases/registrar_venta_use_case.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/utils/money.dart';

class CheckoutScreen extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> cartItems;
  final double subtotal;
  final double tax;
  final double total;

  const CheckoutScreen({
    super.key,
    required this.cartItems,
    required this.subtotal,
    required this.tax,
    required this.total,
  });

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen>
    with AppBarConfigMixin {
  String _saleType = "Contado";
  final TextEditingController _clientCtrl = TextEditingController();
  final TextEditingController _depositCtrl = TextEditingController();
  bool _saving = false;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(title: 'Cobrar', showBackButton: true);
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  double get _depositAmount => double.tryParse(_depositCtrl.text) ?? 0.0;

  double get _pendingBalance {
    if (_saleType == "Contado") return 0.0;
    final balance = widget.total - _depositAmount;
    return balance < 0 ? 0 : balance;
  }

  bool get _isFiado => _saleType == "Fiado";

  @override
  void dispose() {
    _clientCtrl.dispose();
    _depositCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final units = widget.cartItems.fold<int>(
      0,
      (s, i) => s + ((i['qty'] as num?)?.toInt() ?? 0),
    );

    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          DsSectionHeader(
            'Productos ($units)',
            padding: const EdgeInsets.only(top: 8, bottom: 8),
          ),
          DsCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < widget.cartItems.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  _CartLine(item: widget.cartItems[i]),
                ],
              ],
            ),
          ),
          const DsSectionHeader(
            'Cliente',
            padding: EdgeInsets.only(top: 24, bottom: 8),
          ),
          TextField(
            key: const Key('checkout_cliente'),
            controller: _clientCtrl,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: _isFiado ? 'Nombre del cliente' : 'Consumidor final',
              helperText: _isFiado
                  ? 'Necesario para darle seguimiento al saldo'
                  : 'Opcional',
              prefixIcon: const Icon(Icons.person_outline_rounded),
            ),
          ),
          const DsSectionHeader(
            'Forma de pago',
            padding: EdgeInsets.only(top: 24, bottom: 8),
          ),
          SegmentedButton<String>(
            key: const Key('checkout_tipo'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 'Contado',
                icon: Icon(Icons.payments_outlined),
                label: Text('Contado'),
              ),
              ButtonSegment(
                value: 'Fiado',
                icon: Icon(Icons.schedule_rounded),
                label: Text('Fiado'),
              ),
            ],
            selected: {_saleType},
            onSelectionChanged: (s) => setState(() {
              _saleType = s.first;
              if (_saleType == 'Contado') _depositCtrl.clear();
            }),
          ),
          if (_isFiado) ...[
            const SizedBox(height: 16),
            TextField(
              key: const Key('checkout_abono'),
              controller: _depositCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Abono inicial (opcional)',
                prefixText: Money.symbol,
                hintText: '0.00',
              ),
            ),
          ],
          const SizedBox(height: 24),
          DsCard(
            child: Column(
              children: [
                _SummaryRow(label: 'Subtotal', value: widget.subtotal),
                if (_isFiado) ...[
                  const SizedBox(height: 8),
                  _SummaryRow(
                    label: 'Abono inicial',
                    value: _depositAmount,
                    isNegative: true,
                  ),
                ],
                const Divider(height: 24),
                _SummaryRow(
                  label: _isFiado ? 'Saldo pendiente' : 'Total',
                  value: _isFiado ? _pendingBalance : widget.total,
                  emphasized: true,
                  key: const Key('checkout_total'),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.bgSurface,
            border: Border(top: BorderSide(color: AppColors.borderDefault)),
          ),
          child: FilledButton.icon(
            key: const Key('checkout_confirmar'),
            onPressed: _saving ? null : _processSale,
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(_isFiado ? Icons.save_outlined : Icons.check_rounded),
            label: Text(
              _isFiado
                  ? 'Registrar fiado'
                  : 'Cobrar ${Money.format(widget.total)}',
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _processSale() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final registrarVenta = ref.read(registrarVentaUseCaseProvider);

      await registrarVenta.ejecutar(
        cartItems: widget.cartItems,
        nombreCliente: _clientCtrl.text,
        saleType: _saleType,
        total: widget.total,
        depositAmount: _depositAmount,
      );

      if (!mounted) return;
      // El diálogo no se puede cerrar tocando fuera, así que no hay riesgo
      // de un segundo registro al quitar el indicador de carga.
      setState(() => _saving = false);

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          icon: DsIconTile(
            _isFiado ? Icons.schedule_rounded : Icons.check_rounded,
            tone: _isFiado ? DsTone.warning : DsTone.success,
            size: 56,
          ),
          title: Text(_isFiado ? 'Fiado registrado' : 'Venta registrada'),
          content: Text(
            _isFiado
                ? 'Saldo pendiente: ${Money.format(_pendingBalance)}'
                : 'Se cobró ${Money.format(widget.total)}.',
            textAlign: TextAlign.center,
          ),
          actions: [
            FilledButton(
              key: const Key('checkout_listo'),
              onPressed: () {
                Navigator.pop(ctx);
                context.pop(true);
              },
              child: const Text('Listo'),
            ),
          ],
        ),
      );
    } catch (e, st) {
      AppLogger.error('Error procesando venta', e, st);
      final message = switch (e) {
        CajaSesionNoActivaException(:final message) => message,
        StockInsuficienteException(:final message) => message,
        ContextoInvalidoException(:final message) => message,
        _ => "Error al guardar venta: $e",
      };
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: AppColors.bgDanger),
      );
    }
  }
}

class _CartLine extends StatelessWidget {
  const _CartLine({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final name = item['name'] as String;
    final size = item['size'] as String;
    final qty = (item['qty'] as num).toInt();
    final price = (item['price'] as num).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppTypography.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${size == 'General' ? '' : 'Talla $size · '}$qty × ${Money.format(price)}',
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
                  Money.format(price * qty),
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

class _SummaryRow extends StatelessWidget {
  final String label;
  final double value;
  final bool isNegative;
  final bool emphasized;

  const _SummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.isNegative = false,
    this.emphasized = false,
  });

  @override
  Widget build(BuildContext context) {
    final labelStyle = emphasized
        ? AppTypography.titleMedium
        : AppTypography.bodyMedium.copyWith(color: AppColors.textSecondary);
    final valueStyle = emphasized
        ? AppTypography.h3
        : AppTypography.titleSmall.copyWith(
            color: isNegative ? AppColors.textSuccess : AppColors.textPrimary,
          );
    return Row(
      children: [
        Expanded(child: Text(label, style: labelStyle)),
        const SizedBox(width: 12),
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '${isNegative ? '− ' : ''}${Money.format(value)}',
                style: valueStyle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
