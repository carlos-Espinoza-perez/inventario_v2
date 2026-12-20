import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:inventario_v2/core/db/exceptions/dao_exceptions.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/services/app_logger.dart';
import 'package:inventario_v2/features/sales/data/repositories/sales_repository.dart';
import 'package:inventario_v2/features/sales/domain/use_cases/registrar_venta_use_case.dart';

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
  final FocusNode _clientFocusNode = FocusNode();
  final TextEditingController _depositCtrl = TextEditingController();
  String? _selectedClienteId;
  List<ExistingClientMatch> _clientSuggestions = const [];
  bool _isCheckingClient = false;

  @override
  void configureAppBar() {
    ref.read(appBarProvider.notifier).setOptions(
      title: 'Confirmar Venta',
      showBackButton: true,
    );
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

  @override
  void dispose() {
    _clientCtrl.dispose();
    _clientFocusNode.dispose();
    _depositCtrl.dispose();
    super.dispose();
  }

  Future<void> _onClientTextChanged(String value) async {
    if (_selectedClienteId != null) {
      setState(() => _selectedClienteId = null);
    }
    final query = value.trim();
    if (query.length < 2) {
      if (_clientSuggestions.isNotEmpty) {
        setState(() => _clientSuggestions = const []);
      }
      return;
    }
    final matches = await ref.read(registrarVentaUseCaseProvider).buscarClientesSimilares(query);
    if (!mounted || _clientCtrl.text.trim() != query) return;
    setState(() => _clientSuggestions = matches);
  }

  String _formatClientSubtitle(ExistingClientMatch m) {
    final parts = <String>[];
    if (m.deudaPendiente > 0) {
      final factLabel = m.facturasPendientes == 1 ? '1 factura' : '${m.facturasPendientes} facturas';
      parts.add('Debe ${NumberFormat.simpleCurrency().format(m.deudaPendiente)} · $factLabel');
    } else {
      parts.add('Sin deuda pendiente');
    }
    if (m.ultimaFechaVenta != null) {
      parts.add('Últ. ${DateFormat('dd/MM/yy').format(m.ultimaFechaVenta!)}');
    }
    if (m.celular != null) {
      parts.add('Tel ${m.celular}');
    }
    return parts.join(' · ');
  }

  static const String _createNewClientSentinel = '__CREATE_NEW_CLIENT__';

  Future<String?> _askExistingClientDialog(List<ExistingClientMatch> matches) {
    final hasExactMatch = matches.any((m) => m.esCoincidenciaExacta);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(hasExactMatch ? 'Cliente ya existente' : 'Clientes parecidos encontrados'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                hasExactMatch
                    ? '¿Es alguno de estos clientes? Si es otra persona, agrega un apellido o '
                        'descripción distinta para no duplicarlo.'
                    : 'Encontramos clientes con un nombre parecido. Puedes usar uno existente o '
                        'crear uno nuevo con el nombre que escribiste.',
              ),
              const SizedBox(height: 12),
              for (final match in matches) ...[
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: Text(match.nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(_formatClientSubtitle(match)),
                  trailing: TextButton(
                    onPressed: () => Navigator.pop(ctx, match.id),
                    child: const Text('Sí, usar'),
                  ),
                ),
                const Divider(height: 1),
              ],
            ],
          ),
        ),
        actions: [
          if (!hasExactMatch)
            TextButton(
              onPressed: () => Navigator.pop(ctx, _createNewClientSentinel),
              child: const Text('Crear nuevo'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: const Text('No, poner otro nombre'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              "Resumen del Carrito",
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: widget.cartItems.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final item = widget.cartItems[index];
                  final name = item['name'] as String;
                  final size = item['size'] as String;
                  final qty = item['qty'] as int;
                  final price = item['price'] as double;
                  return ListTile(
                    dense: true,
                    title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    subtitle: Text('Variante: $size', style: const TextStyle(fontSize: 11)),
                    trailing: Text(
                      '${qty}x ${NumberFormat.simpleCurrency().format(price)}',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              "Cliente",
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _clientCtrl,
              focusNode: _clientFocusNode,
              onChanged: _onClientTextChanged,
              decoration: InputDecoration(
                hintText: "Nombre del cliente...",
                prefixIcon: const Icon(Icons.person_outline),
                suffixIcon: _selectedClienteId != null
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : null,
                helperText: _selectedClienteId != null
                    ? "Cliente existente seleccionado (no se duplicará)"
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 16,
                ),
              ),
            ),
            if (_clientSuggestions.isNotEmpty && _selectedClienteId == null) ...[
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  color: Colors.grey[50],
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Column(
                  children: _clientSuggestions.map((m) {
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.person_search_outlined, size: 20),
                      title: Text(m.nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(_formatClientSubtitle(m), style: const TextStyle(fontSize: 12)),
                      onTap: () {
                        setState(() {
                          _selectedClienteId = m.id;
                          _clientCtrl.text = m.nombre;
                          _clientSuggestions = const [];
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: 30),
            const Text(
              "Tipo de Venta",
              style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _SaleTypeCard(
                  label: "CONTADO",
                  icon: Icons.monetization_on_outlined,
                  isSelected: _saleType == "Contado",
                  color: Colors.green,
                  onTap: () {
                    setState(() {
                      _saleType = "Contado";
                      _depositCtrl.clear();
                    });
                  },
                ),
                const SizedBox(width: 15),
                _SaleTypeCard(
                  label: "FIADO / CREDITO",
                  icon: Icons.history_edu_outlined,
                  isSelected: _saleType == "Fiado",
                  color: Colors.orange,
                  onTap: () => setState(() => _saleType = "Fiado"),
                ),
              ],
            ),
            if (_saleType == "Fiado") ...[
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Abono Inicial (Opcional)",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.brown,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _depositCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.attach_money,
                          color: Colors.orange,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        hintText: "0.00",
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 30),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  _SummaryRow(label: "Subtotal", value: widget.subtotal),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        "TOTAL VENTA",
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        NumberFormat.simpleCurrency().format(widget.total),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  if (_saleType == "Fiado") ...[
                    const SizedBox(height: 12),
                    const Divider(color: Colors.orange, thickness: 1),
                    const SizedBox(height: 8),
                    _SummaryRow(
                      label: "(-) Abono Inicial",
                      value: _depositAmount,
                      isNegative: true,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "SALDO PENDIENTE",
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: Colors.red,
                          ),
                        ),
                        Text(
                          NumberFormat.simpleCurrency().format(_pendingBalance),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 20,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed: _processSale,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _saleType == "Fiado"
                      ? Colors.orange[800]
                      : Colors.green[700],
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 4,
                ),
                icon: Icon(
                  _saleType == "Fiado"
                      ? Icons.save_as
                      : Icons.check_circle_outline,
                  color: Colors.white,
                ),
                label: Text(
                  _saleType == "Fiado" ? "REGISTRAR FIADO" : "COBRAR CONTADO",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _processSale() async {
    if (_isCheckingClient) return;
    try {
      final registrarVenta = ref.read(registrarVentaUseCaseProvider);
      final rawName = _clientCtrl.text.trim();
      String? resolvedClienteId = _selectedClienteId;

      if (rawName.isNotEmpty && resolvedClienteId == null) {
        _isCheckingClient = true;
        final List<ExistingClientMatch> matches;
        try {
          matches = await registrarVenta.buscarClientesSimilares(rawName);
        } finally {
          _isCheckingClient = false;
        }
        if (!mounted) return;
        if (matches.isNotEmpty) {
          final pickedId = await _askExistingClientDialog(matches);
          if (!mounted) return;
          if (pickedId == null) {
            _clientFocusNode.requestFocus();
            return;
          }
          if (pickedId != _createNewClientSentinel) {
            setState(() {
              _selectedClienteId = pickedId;
              _clientSuggestions = const [];
            });
            resolvedClienteId = pickedId;
          }
        }
      }

      await registrarVenta.ejecutar(
        cartItems: widget.cartItems,
        nombreCliente: rawName,
        clienteId: resolvedClienteId,
        saleType: _saleType,
        total: widget.total,
        depositAmount: _depositAmount,
      );

      if (!mounted) return;

      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _saleType == "Fiado"
                    ? Icons.pending_actions
                    : Icons.check_circle,
                color: _saleType == "Fiado" ? Colors.orange : Colors.green,
                size: 60,
              ),
              const SizedBox(height: 20),
              Text(
                _saleType == "Fiado" ? "Credito Registrado" : "Venta Exitosa",
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _saleType == "Fiado"
                    ? "Saldo pendiente: ${NumberFormat.simpleCurrency().format(_pendingBalance)}"
                    : "Cobro total realizado correctamente.",
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                context.pop(true);
              },
              child: const Text("CERRAR"),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    }
  }
}

class _SaleTypeCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;

  const _SaleTypeCard({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            color: isSelected ? color.withValues(alpha: 0.1) : Colors.white,
            border: Border.all(
              color: isSelected ? color : Colors.grey.shade300,
              width: isSelected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Icon(icon, color: isSelected ? color : Colors.grey, size: 28),
              const SizedBox(height: 8),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: isSelected ? color : Colors.grey[700],
                ),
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
  final double value;
  final bool isNegative;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.isNegative = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: Colors.grey[700])),
        Text(
          NumberFormat.simpleCurrency().format(value),
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isNegative ? Colors.red : Colors.black,
          ),
        ),
      ],
    );
  }
}
