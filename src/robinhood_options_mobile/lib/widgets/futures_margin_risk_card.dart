import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/futures_margin_risk_service.dart';

/// Displays SPAN-style futures margin health, utilization, liquidation buffer,
/// risk alerts, and portfolio-level Greeks while honoring balance masking.
class FuturesMarginRiskCard extends StatefulWidget {
  static const String maskedDollar = r'$••••••';

  final FuturesPortfolioMarginRisk risk;
  final bool? showBalancesOverride;

  const FuturesMarginRiskCard({
    super.key,
    required this.risk,
    this.showBalancesOverride,
  });

  @override
  State<FuturesMarginRiskCard> createState() => _FuturesMarginRiskCardState();
}

class _FuturesMarginRiskCardState extends State<FuturesMarginRiskCard> {
  bool _showAllContracts = false;

  @override
  Widget build(BuildContext context) {
    final risk = widget.risk;
    if (risk.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final showBalances = widget.showBalancesOverride ??
        context.select<AccountStore?, bool>(
          (store) => store?.showBalances ?? true,
        );

    final currency = NumberFormat.simpleCurrency();
    final deltaFmt = NumberFormat('#,##0.0');
    final greekFmt = NumberFormat('#,##0.00');
    String fmtDollar(double value) => showBalances
        ? currency.format(value)
        : FuturesMarginRiskCard.maskedDollar;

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
    final leverageLabel = risk.hasAvailableEquity && risk.effectiveLeverage > 0
        ? '${risk.effectiveLeverage.toStringAsFixed(1)}×'
        : '—';

    final semanticsLabel = 'Futures SPAN Margin & Risk. '
        'Health status: $statusLabel. '
        'Initial margin: ${showBalances ? currency.format(risk.totalInitialMargin) : "hidden"}. '
        'Maintenance margin: ${showBalances ? currency.format(risk.totalMaintenanceMargin) : "hidden"}. '
        'Margin utilization: $utilLabel. '
        'Effective leverage: $leverageLabel. '
        '95% 1-day VaR: ${showBalances ? currency.format(risk.portfolioVar95) : "hidden"}. '
        '95% Expected Shortfall: ${showBalances ? currency.format(risk.portfolioExpectedShortfall95) : "hidden"}. '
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
                  IconButton(
                    icon: const Icon(Icons.info_outline, size: 18),
                    tooltip: 'About SPAN Margin & Risk',
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.only(left: 4),
                    constraints: const BoxConstraints(),
                    onPressed: () => _showInfoDialog(context),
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
                  _MetricPill(
                    label: 'Leverage',
                    value: leverageLabel,
                  ),
                  _MetricPill(
                    label: '95% VaR',
                    value: fmtDollar(risk.portfolioVar95),
                  ),
                  _MetricPill(
                    label: '95% CVaR',
                    value: fmtDollar(risk.portfolioExpectedShortfall95),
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
                      label: 'Δ', value: deltaFmt.format(risk.totalDelta)),
                  _GreekChip(
                      label: 'Γ', value: greekFmt.format(risk.totalGamma)),
                  _GreekChip(
                      label: 'ν', value: greekFmt.format(risk.totalVega)),
                  _GreekChip(
                      label: 'Θ', value: greekFmt.format(risk.totalTheta)),
                ],
              ),

              if (risk.positions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Contracts & Seasonality',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                for (final pos in (_showAllContracts
                    ? risk.positions
                    : risk.positions.take(3)))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${pos.contractId} (${pos.signedQuantity > 0 ? '+' : ''}${pos.signedQuantity.toStringAsFixed(0)})',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (pos.estimatedLiquidationPrice != null)
                          Text(
                            'Est. Liq. ${showBalances ? currency.format(pos.estimatedLiquidationPrice!) : FuturesMarginRiskCard.maskedDollar}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        if (pos.seasonality != null)
                          Text(
                            '${pos.seasonality!.bias.label} · ${pos.seasonality!.volatilityTier} vol',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (risk.positions.length > 3)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () {
                        setState(() => _showAllContracts = !_showAllContracts);
                      },
                      child: Text(
                        _showAllContracts
                            ? 'Show less'
                            : 'Show all ${risk.positions.length}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],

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

  static void _showInfoDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('SPAN Margin & Risk'),
        content: const Text(
          '• Initial / Maintenance Margin: Uses broker requirements when available, or CME/ICE scan-range approximations.\n\n'
          '• Effective Leverage: Total notional exposure divided by available equity.\n\n'
          '• 95% VaR / CVaR: Conservative 1-day parametric Value at Risk and Expected Shortfall derived from scan-range 3σ shocks.\n\n'
          '• Est. Liq.: Approximate per-contract price move exhausting that position\'s initial-to-maintenance buffer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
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
