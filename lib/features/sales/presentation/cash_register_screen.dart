import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:inventario_v2/core/db/app_database.dart';
import 'package:inventario_v2/core/presentation/mixins/app_bar_config_mixin.dart';
import 'package:inventario_v2/core/providers/app_bar_provider.dart';
import 'package:inventario_v2/core/providers/drift_provider.dart';
import 'package:inventario_v2/features/auth/presentation/providers/auth_provider.dart';
import 'package:inventario_v2/features/dashboard/presentation/providers/dashboard_provider.dart';
import 'package:inventario_v2/features/sales/data/repositories/caja_repository.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/utils/money.dart';
import 'package:inventario_v2/core/utils/es_date.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';

final gastosActivosProvider = FutureProvider.autoDispose
    .family<List<CajaMovimientosExtra>, String>((ref, cajaSesionId) async {
      final repo = ref.read(cajaRepositoryProvider);
      return repo.obtenerMovimientosExtras(cajaSesionId);
    });

final ventasEfectivoProvider = FutureProvider.autoDispose
    .family<double, String>((ref, cajaSesionId) async {
      final repo = ref.read(cajaRepositoryProvider);
      return repo.obtenerVentasEfectivo(cajaSesionId);
    });

final ventasCreditoProvider = FutureProvider.autoDispose.family<double, String>(
  (ref, cajaSesionId) async {
    final repo = ref.read(cajaRepositoryProvider);
    return repo.obtenerVentasCredito(cajaSesionId);
  },
);

final costoVentasProvider = FutureProvider.autoDispose.family<double, String>((
  ref,
  cajaSesionId,
) async {
  final db = ref.read(driftDatabaseProvider);
  return db.salesDao.getCostoSesion(cajaSesionId);
});

class CashRegisterScreen extends ConsumerStatefulWidget {
  const CashRegisterScreen({super.key});

  @override
  ConsumerState<CashRegisterScreen> createState() => _CashRegisterScreenState();
}

class _CashRegisterScreenState extends ConsumerState<CashRegisterScreen>
    with AppBarConfigMixin {
  final TextEditingController _expenseAmountCtrl = TextEditingController();
  final TextEditingController _expenseReasonCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void configureAppBar() {
    ref
        .read(appBarProvider.notifier)
        .setOptions(
          title: 'Caja',
          showBackButton: true,
          actions: [
            IconButton(
              tooltip: 'Cortes anteriores',
              onPressed: () => context.push('/cash-register-history'),
              icon: const Icon(Icons.history_rounded),
            ),
          ],
        );
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(configureAppBar);
  }

  @override
  void dispose() {
    _expenseAmountCtrl.dispose();
    _expenseReasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(dashboardProvider);

    return dashboardAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, st) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: DsBanner(
            tone: DsTone.danger,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar la caja',
            message: '$e',
          ),
        ),
      ),
      data: (dashboardState) {
        final isRegisterOpen = dashboardState.cajaAbierta != null;
        final cajaSesionId = dashboardState.cajaAbierta?.id ?? '';
        final openingDate = dashboardState.cajaAbierta?.fechaApertura;
        final initialCash = dashboardState.cajaAbierta?.montoInicial ?? 0.0;

        return Scaffold(
          backgroundColor: AppColors.bgCanvas,
          bottomNavigationBar: isRegisterOpen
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
                    child: OutlinedButton.icon(
                      key: const Key('cash_corte'),
                      onPressed: _showCloseRegisterDialog,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textDanger,
                        side: const BorderSide(color: AppColors.borderDanger),
                      ),
                      icon: const Icon(Icons.lock_outline_rounded),
                      label: const Text('Hacer corte y cerrar caja'),
                    ),
                  ),
                )
              : null,
          body: isRegisterOpen
              ? _buildOpenRegisterView(cajaSesionId, openingDate, initialCash)
              : _buildClosedRegisterView(),
        );
      },
    );
  }

  Widget _buildClosedRegisterView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const DsIconTile(Icons.point_of_sale_rounded, size: 72),
            const SizedBox(height: 20),
            Text(
              'La caja está cerrada',
              style: AppTypography.h2,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Abre un turno para registrar ventas, gastos y hacer el corte al final del día.',
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('cash_abrir'),
                onPressed: _isSubmitting ? null : _openRegister,
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Abrir caja'),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              key: const Key('cash_historial'),
              onPressed: () => context.push('/cash-register-history'),
              icon: const Icon(Icons.history_rounded),
              label: const Text('Ver cortes anteriores'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOpenRegisterView(
    String cajaSesionId,
    DateTime? openingDate,
    double initialCash,
  ) {
    final gastosAsync = ref.watch(gastosActivosProvider(cajaSesionId));
    final ventasEfectivoAsync = ref.watch(ventasEfectivoProvider(cajaSesionId));
    final ventasCreditoAsync = ref.watch(ventasCreditoProvider(cajaSesionId));
    final costoVentasAsync = ref.watch(costoVentasProvider(cajaSesionId));
    final gananciasEsperadas =
        ref.watch(dashboardProvider).value?.gananciasEsperadas ?? 0.0;

    final gastos = gastosAsync.value ?? const <CajaMovimientosExtra>[];
    final totalGastos = gastos.fold(0.0, (sum, g) => sum + g.monto);
    final salesCash = ventasEfectivoAsync.value ?? 0.0;
    final balance = (initialCash + salesCash) - totalGastos;
    final ready = gastosAsync.hasValue && ventasEfectivoAsync.hasValue;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        DsCard(
          key: const Key('cash_balance'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Efectivo esperado en caja',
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
                      child: const DsBadge('Abierta', tone: DsTone.success),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  ready ? Money.format(balance) : '—',
                  style: AppTypography.displayAmount,
                ),
              ),
              if (openingDate != null)
                Text(
                  'Desde ${EsDate.cortaHora(openingDate)}',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              const Divider(height: 28),
              _Line(label: 'Monto inicial', value: initialCash),
              const SizedBox(height: 8),
              _Line(label: 'Ventas en efectivo', value: salesCash, sign: '+'),
              const SizedBox(height: 8),
              _Line(label: 'Gastos', value: totalGastos, sign: '−'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _MetricsGrid(
          fiado: ventasCreditoAsync.value,
          gananciaBruta: gananciasEsperadas,
          costo: costoVentasAsync.value,
          gananciaNeta: gananciasEsperadas - totalGastos,
        ),
        const DsSectionHeader(
          'Registrar gasto',
          padding: EdgeInsets.only(top: 24, bottom: 8),
        ),
        DsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('cash_gasto_monto'),
                controller: _expenseAmountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Monto',
                  prefixText: Money.symbol,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('cash_gasto_motivo'),
                controller: _expenseReasonCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Motivo',
                  hintText: 'Ej. almuerzo, transporte',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('cash_gasto_guardar'),
                onPressed: _isSubmitting
                    ? null
                    : () => _addExpense(cajaSesionId),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.remove_circle_outline_rounded),
                label: const Text('Registrar gasto'),
              ),
            ],
          ),
        ),
        DsSectionHeader(
          'Gastos del turno${gastos.isEmpty ? '' : ' (${gastos.length})'}',
          padding: const EdgeInsets.only(top: 24, bottom: 8),
        ),
        if (gastosAsync.hasError)
          DsBanner(
            tone: DsTone.danger,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar los gastos',
            message: '${gastosAsync.error}',
          )
        else if (gastos.isEmpty)
          const DsCard(
            child: Row(
              children: [
                DsIconTile(Icons.receipt_long_outlined, tone: DsTone.neutral),
                SizedBox(width: 12),
                Expanded(child: Text('Aún no hay gastos en este turno')),
              ],
            ),
          )
        else
          for (final expense in gastos) ...[
            DsListRow(
              leading: const DsIconTile(
                Icons.south_rounded,
                tone: DsTone.danger,
              ),
              title: expense.motivo ?? 'Sin motivo',
              subtitle: EsDate.hora(expense.createdAt),
              trailing: DsAmount(
                '− ${Money.format(expense.monto)}',
                color: AppColors.textDanger,
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Future<void> _openRegister() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(cajaRepositoryProvider);
      await repo.abrirCaja();
      ref.invalidate(dashboardProvider);
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Turno abierto correctamente'),
            backgroundColor: AppColors.bgInverse,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al abrir caja: $e'),
            backgroundColor: AppColors.bgDanger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _addExpense(String cajaSesionId) async {
    final amount = double.tryParse(_expenseAmountCtrl.text);
    final reason = _expenseReasonCtrl.text.trim();

    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Ingresa un monto valido')));
      return;
    }
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa el motivo del gasto')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final repo = ref.read(cajaRepositoryProvider);
      await repo.registrarGasto(
        cajaSesionId: cajaSesionId,
        amount: amount,
        reason: reason,
      );

      _expenseAmountCtrl.clear();
      _expenseReasonCtrl.clear();
      FocusManager.instance.primaryFocus?.unfocus();

      ref.invalidate(gastosActivosProvider(cajaSesionId));
      ref.invalidate(dashboardProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Gasto registrado'),
            backgroundColor: AppColors.bgInverse,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: AppColors.bgDanger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showCloseRegisterDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cerrar la caja?'),
        content: const Text(
          'Se hará el corte con el balance final y no podrás registrar más ventas en este turno.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final cajaAbierta = ref
                  .read(dashboardProvider)
                  .value
                  ?.cajaAbierta;
              final user = ref
                  .read(authControllerProvider.notifier)
                  .usuarioActual;
              final repo = ref.read(cajaRepositoryProvider);

              if (cajaAbierta != null && user != null) {
                await repo.cerrarCaja(
                  cajaSesionId: cajaAbierta.id,
                  usuarioCierreId: user.serverId,
                );
                ref.invalidate(dashboardProvider);
              }

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Turno cerrado correctamente')),
                );
              }
            },
            child: const Text(
              'Cerrar caja',
              style: TextStyle(
                color: AppColors.textDanger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value, this.sign});

  final String label;
  final double value;
  final String? sign;

  @override
  Widget build(BuildContext context) {
    final color = switch (sign) {
      '+' => AppColors.textSuccess,
      '−' => AppColors.textDanger,
      _ => AppColors.textPrimary,
    };
    return Row(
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
        Flexible(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '${sign == null ? '' : '$sign '}${Money.format(value)}',
                style: AppTypography.titleSmall.copyWith(color: color),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({
    required this.fiado,
    required this.gananciaBruta,
    required this.costo,
    required this.gananciaNeta,
  });

  final double? fiado;
  final double gananciaBruta;
  final double? costo;
  final double gananciaNeta;

  String _v(double? v) => v == null ? '—' : Money.format(v);

  @override
  Widget build(BuildContext context) {
    final cards = [
      DsKpiCard(
        label: 'Fiado del turno',
        value: _v(fiado),
        icon: Icons.schedule_rounded,
        tone: DsTone.warning,
      ),
      DsKpiCard(
        label: 'Costo vendido',
        value: _v(costo),
        icon: Icons.inventory_2_outlined,
        tone: DsTone.neutral,
      ),
      DsKpiCard(
        label: 'Ganancia bruta',
        value: _v(gananciaBruta),
        icon: Icons.trending_up_rounded,
        tone: DsTone.success,
      ),
      DsKpiCard(
        label: 'Ganancia neta',
        value: _v(gananciaNeta),
        caption: 'Después de gastos',
        icon: Icons.savings_outlined,
        tone: DsTone.brand,
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        if (c.maxWidth < 340 || scale > 1.6) {
          return Column(
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                cards[i],
              ],
            ],
          );
        }
        Widget row(Widget a, Widget b) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          ),
        );
        return Column(
          children: [
            row(cards[0], cards[1]),
            const SizedBox(height: 12),
            row(cards[2], cards[3]),
          ],
        );
      },
    );
  }
}
