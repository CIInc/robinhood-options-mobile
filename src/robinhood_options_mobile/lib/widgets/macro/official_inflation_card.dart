import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';

class OfficialInflationCard extends StatelessWidget {
  final OfficialInflationData data;
  final double? tipsBreakeven;

  const OfficialInflationCard({
    super.key,
    required this.data,
    this.tipsBreakeven,
  });

  static String formatMoM(double? mom) {
    if (mom == null) return '';
    final sign = mom >= 0 ? '+' : '';
    return '$sign${mom.toStringAsFixed(2)}% MoM';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cpiStr =
        data.cpiYoY != null ? '${data.cpiYoY!.toStringAsFixed(1)}%' : '--';
    final coreCpiStr = data.coreCpiYoY != null
        ? '${data.coreCpiYoY!.toStringAsFixed(1)}%'
        : '--';
    final corePceStr = data.corePceYoY != null
        ? '${data.corePceYoY!.toStringAsFixed(1)}%'
        : '--';
    final releaseInfo = data.latestReleaseDate != null
        ? '${data.source} · Release ${data.latestReleaseDate}'
        : data.source;
    final direction = data.directionLabel;
    final directionColor = direction == null
        ? colorScheme.onSurfaceVariant
        : (direction.startsWith('Cooling')
            ? Colors.green
            : (direction.startsWith('Heating')
                ? Colors.redAccent
                : colorScheme.onSurfaceVariant));

    final hasFedFunds = data.fedFundsRate != null;
    final fedFundsStr =
        hasFedFunds ? '${data.fedFundsRate!.toStringAsFixed(2)}%' : '--';
    final realRateStr = data.realPolicyRate != null
        ? '${data.realPolicyRate! >= 0 ? '+' : ''}${data.realPolicyRate!.toStringAsFixed(2)}%'
        : '--';
    final realRateColor =
        (data.realPolicyRate ?? 0) >= 0 ? Colors.indigo : Colors.orange;

    final effectiveBreakeven = data.tipsBreakeven10Y ?? tipsBreakeven;
    final hasComparison = data.cpiYoY != null &&
        effectiveBreakeven != null &&
        effectiveBreakeven > 0 &&
        effectiveBreakeven < 20;
    final spreadBps =
        hasComparison ? ((data.cpiYoY! - effectiveBreakeven) * 100).round() : 0;
    final spreadStr = spreadBps >= 0 ? '+$spreadBps bps' : '$spreadBps bps';

    return Semantics(
      container: true,
      label:
          'Official government inflation from ${data.source}. CPI YoY $cpiStr, '
          'Core CPI YoY $coreCpiStr, Core PCE YoY $corePceStr.'
          '${direction != null ? ' Trend $direction.' : ''}'
          '${hasFedFunds ? ' Fed Funds $fedFundsStr, Real Policy Rate $realRateStr.' : ''}'
          '${data.latestReleaseDate != null ? ' Latest release ${data.latestReleaseDate}.' : ''}',
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.account_balance_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Official Government Inflation',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (direction != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: directionColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      direction,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: directionColor,
                      ),
                    ),
                  ),
                ],
                if (data.isFallback) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'CACHED',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.amber,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              releaseInfo,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    context,
                    label: 'CPI YoY',
                    value: cpiStr,
                    sublabel: formatMoM(data.cpiMoM),
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricCard(
                    context,
                    label: 'Core CPI',
                    value: coreCpiStr,
                    sublabel: formatMoM(data.coreCpiMoM),
                    color: colorScheme.secondary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildMetricCard(
                    context,
                    label: 'Core PCE',
                    value: corePceStr,
                    sublabel: formatMoM(data.corePceMoM),
                    color: Colors.teal,
                  ),
                ),
              ],
            ),
            if (hasFedFunds) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildMetricCard(
                      context,
                      label: 'Fed Funds',
                      value: fedFundsStr,
                      sublabel: 'Effective Rate',
                      color: colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildMetricCard(
                      context,
                      label: 'Real Policy Rate',
                      value: realRateStr,
                      sublabel: (data.realPolicyRate ?? 0) >= 0
                          ? 'Restrictive'
                          : 'Accommodative',
                      color: realRateColor,
                    ),
                  ),
                ],
              ),
            ],
            if (hasComparison) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: colorScheme.outline.withValues(alpha: 0.14),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.compare_arrows_rounded,
                      size: 15,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Official ${data.cpiYoY!.toStringAsFixed(1)}% vs. '
                        '10Y Breakeven ${effectiveBreakeven.toStringAsFixed(1)}% '
                        '($spreadStr)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    required String label,
    required String value,
    required Color color,
    String? sublabel,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 9,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
              maxLines: 1,
            ),
          ),
          if (sublabel != null && sublabel.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              sublabel,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 9,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
