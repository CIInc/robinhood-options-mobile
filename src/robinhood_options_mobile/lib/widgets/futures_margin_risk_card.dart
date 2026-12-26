import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/futures_margin_risk_service.dart';

/// Displays SPAN-style futures margin health, utilization, liquidation buffer,
/// risk alerts, and portfolio-level Greeks while honoring balance masking.
class FuturesMarginRiskCard extends StatelessWidget {
  static const String maskedDollar = r'$••••••';

  final FuturesPortfolioMarginRisk risk;
  final bool? showBalancesOverride;

  const FuturesMarginRiskCard({
    super.key,
    required this.risk,
    this.showBalancesOverride,
  });

  @override
  Widget build(BuildContext context) {
    if (risk.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final showBalances = showBalancesOverride ??
        context.select<AccountStore?, bool>(
          (store) => store?.showBalances ?? true,
        );

    final currency = NumberFormat.simpleCurrency();
    String fmtDollar(double value) =>
        showBalances ? currency.format(value) : maskedDollar;

    final statusColor = risk.hasAvailableEquity
        ? _statusColor(risk.status, colorScheme)
        : colorScheme.onSurfaceVariant;
    final utilPct = (risk.utilizationRatio * 100.0).clamp(0.0, 999.0);
    final progressValue =
        risk.hasAvailableEquity ? risk.utilizationRatio.clamp(0.0, 1.0) : 0.0;
    final liqPct = risk.hasAvailableEquity
        ? '${risk.liquidationDistancePercent.toStringAsFixed(1)}%'
        : '—';
    final utilLabel =
        risk.hasAvailableEquity ? '${utilPct.toStringAsFixed(1)}%' : '—';
    final statusLabel = risk.hasAvailableEquity ? risk.status.label : 'Margin';

    final semanticsLabel = 'Futures SPAN Margin & Risk. '
        'Health status: $statusLabel. '
        'Initial margin: ${showBalances ? currency.format(risk.totalInitialMargin) : "hidden"}. '
        'Maintenance margin: ${showBalances ? currency.format(risk.totalMaintenanceMargin) : "hidden"}. '
        'Margin utilization: $utilLabel. '
        'Estimated buffer to maintenance breach: $liqPct. '
        'Portfolio delta: ${risk.totalDelta.toStringAsFixed(1)}.';

    return Semantics(
      container: true,
      label: semanticsLabel,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row: title + health badge
              Row(
                children: [
                  Icon(Icons.shield_outlined, size: 18, color: statusColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'SPAN Margin & Risk',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      statusLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Utilization bar
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Margin Utilization',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Text(
                    utilLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 7,
                  backgroundColor: colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.6),
                  valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                ),
              ),
              const SizedBox(height: 12),

              // Key metrics wrap (safe down to 320px)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetricPill(
                    label: 'Initial',
                    value: fmtDollar(risk.totalInitialMargin),
                  ),
                  _MetricPill(
                    label: 'Maint.',
                    value: fmtDollar(risk.totalMaintenanceMargin),
                  ),
                  _MetricPill(
                    label: 'Excess Liq.',
                    value: risk.hasAvailableEquity
                        ? fmtDollar(risk.excessLiquidity)
                        : '—',
                  ),
                  _MetricPill(
                    label: 'Liq. Buffer',
                    value: liqPct,
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Portfolio Greeks row (wrap for 320px safety)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _GreekChip(
                      label: 'Δ', value: risk.totalDelta.toStringAsFixed(1)),
                  _GreekChip(
                      label: 'Γ', value: risk.totalGamma.toStringAsFixed(2)),
                  _GreekChip(
                      label: 'ν', value: risk.totalVega.toStringAsFixed(2)),
                  _GreekChip(
                      label: 'Θ', value: risk.totalTheta.toStringAsFixed(2)),
                ],
              ),

              // Alerts banner when caution / margin call risk
              if (risk.alerts.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final alert in risk.alerts)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 16,
                          color: statusColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                alert.title,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: statusColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                alert.message,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static Color _statusColor(
    FuturesMarginHealthStatus status,
    ColorScheme colorScheme,
  ) {
    switch (status) {
      case FuturesMarginHealthStatus.healthy:
        return Colors.green;
      case FuturesMarginHealthStatus.caution:
        return Colors.orange;
      case FuturesMarginHealthStatus.marginCallRisk:
        return colorScheme.error;
    }
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;

  const _MetricPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _GreekChip extends StatelessWidget {
  final String label;
  final String value;

  const _GreekChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label $value',
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: colorScheme.onSurface,
        ),
      ),
    );
  }
}
