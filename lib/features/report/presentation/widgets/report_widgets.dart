import 'package:flutter/material.dart';
import 'package:inventario_v2/core/presentation/widgets/ds/ds.dart';
import 'package:inventario_v2/core/theme/app_colors.dart';
import 'package:inventario_v2/core/theme/app_typography.dart';

/// Paleta categórica para gráficos (marca primero, luego tonos semánticos).
const reportChartPalette = <Color>[
  AppColors.teal700,
  AppColors.iconInfo,
  AppColors.iconWarning,
  AppColors.iconSuccess,
  AppColors.iconDanger,
  AppColors.gray500,
  AppColors.teal500,
];

Color reportChartColor(int i) =>
    reportChartPalette[i % reportChartPalette.length];

/// Cuerpo estándar de un reporte: carga, error con reintento y contenido
/// con scroll y "pull to refresh".
class ReportBody extends StatelessWidget {
  const ReportBody({
    super.key,
    required this.onRefresh,
    required this.children,
  });

  final Future<void> Function() onRefresh;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: children,
      ),
    );
  }
}

class ReportError extends StatelessWidget {
  const ReportError({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DsBanner(
          title: 'No se pudo cargar el reporte',
          message: '$error',
          tone: DsTone.danger,
          icon: Icons.error_outline,
          actionLabel: 'Reintentar',
          onAction: onRetry,
        ),
      ],
    );
  }
}

/// Tarjeta con título, subtítulo opcional y un gráfico o contenido.
class ReportChartCard extends StatelessWidget {
  const ReportChartCard({
    super.key,
    required this.child,
    this.title,
    this.value,
    this.badge,
  });

  final String? title;
  final String? value;
  final Widget? badge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null || badge != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null)
                        Text(
                          title!,
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      if (value != null)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(value!, style: AppTypography.h2),
                        ),
                    ],
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: FittedBox(fit: BoxFit.scaleDown, child: badge),
                  ),
                ],
              ],
            ),
          if (title != null || badge != null) const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

/// Leyenda de un gráfico: punto de color, nombre y valor.
class ReportLegendRow extends StatelessWidget {
  const ReportLegendRow({
    super.key,
    required this.color,
    required this.label,
    required this.value,
  });

  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: AppTypography.bodyMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(value, style: AppTypography.titleSmall),
        ],
      ),
    );
  }
}

/// Fila etiqueta/monto con el monto alineado a la derecha.
class ReportValueRow extends StatelessWidget {
  const ReportValueRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor,
    this.strong = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool strong;

  @override
  Widget build(BuildContext context) {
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
                  value,
                  style:
                      (strong
                              ? AppTypography.titleMedium
                              : AppTypography.titleSmall)
                          .copyWith(color: valueColor ?? AppColors.textPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum ReportPeriod { hoy, semana, mes }

/// Inicio del periodo (inclusive) y fin (exclusivo) a partir de [now].
(DateTime, DateTime) reportPeriodRange(ReportPeriod p, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return switch (p) {
    ReportPeriod.hoy => (today, today.add(const Duration(days: 1))),
    ReportPeriod.semana => (
      today.subtract(Duration(days: today.weekday - 1)),
      today.add(const Duration(days: 1)),
    ),
    ReportPeriod.mes => (
      DateTime(now.year, now.month),
      today.add(const Duration(days: 1)),
    ),
  };
}

String reportPeriodLabel(ReportPeriod p) => switch (p) {
  ReportPeriod.hoy => 'hoy',
  ReportPeriod.semana => 'esta semana',
  ReportPeriod.mes => 'este mes',
};

/// Selector Hoy / Semana / Mes (Figma: "Segmented / Periodo").
class ReportPeriodSelector extends StatelessWidget {
  const ReportPeriodSelector({
    required this.value,
    required this.onChanged,
    this.keyPrefix = 'reports',
  });

  final String keyPrefix;

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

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
          for (final p in ReportPeriod.values)
            Expanded(
              child: Semantics(
                selected: p == value,
                button: true,
                child: Material(
                  color: p == value ? AppColors.bgSurface : Colors.transparent,
                  elevation: p == value ? 1 : 0,
                  shadowColor: const Color(0x14000000),
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    key: Key('${keyPrefix}_periodo_${p.name}'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onChanged(p),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            switch (p) {
                              ReportPeriod.hoy => 'Hoy',
                              ReportPeriod.semana => 'Semana',
                              ReportPeriod.mes => 'Mes',
                            },
                            style: AppTypography.labelLarge.copyWith(
                              color: p == value
                                  ? AppColors.textBrand
                                  : AppColors.textSecondary,
                            ),
                          ),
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
