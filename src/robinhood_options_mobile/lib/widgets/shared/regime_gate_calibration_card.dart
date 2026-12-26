import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/backtesting_models.dart';

/// Compact toggle section for enabling GEX Gamma Flip, Smart Money
/// Accumulation, and Earnings Blackout regime-gate calibration (#377).
class RegimeGateTogglesSection extends StatelessWidget {
  final bool enableGexGammaFlipGate;
  final bool enableSmartMoneyGate;
  final bool enableEarningsBlackoutGate;
  final ValueChanged<bool> onGexGammaFlipChanged;
  final ValueChanged<bool> onSmartMoneyChanged;
  final ValueChanged<bool> onEarningsBlackoutChanged;

  const RegimeGateTogglesSection({
    super.key,
    required this.enableGexGammaFlipGate,
    required this.enableSmartMoneyGate,
    required this.enableEarningsBlackoutGate,
    required this.onGexGammaFlipChanged,
    required this.onSmartMoneyChanged,
    required this.onEarningsBlackoutChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.tune_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Regime Gate Calibration',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Compare gated entries against the ungated baseline.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              title: const Text(
                'GEX Gamma Flip Gate',
                style: TextStyle(fontWeight: FontWeight.normal, fontSize: 14),
              ),
              subtitle: const Text(
                'Skip BUYs during negative-gamma high-vol',
                style: TextStyle(fontSize: 12),
              ),
              value: enableGexGammaFlipGate,
              onChanged: onGexGammaFlipChanged,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              title: const Text(
                'Smart Money Accumulation Gate',
                style: TextStyle(fontWeight: FontWeight.normal, fontSize: 14),
              ),
              subtitle: const Text(
                'Require CMF / OBV non-selling flow',
                style: TextStyle(fontSize: 12),
              ),
              value: enableSmartMoneyGate,
              onChanged: onSmartMoneyChanged,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              title: const Text(
                'Earnings Blackout Gate',
                style: TextStyle(fontWeight: FontWeight.normal, fontSize: 14),
              ),
              subtitle: const Text(
                'Skip BUYs inside ±3d earnings window',
                style: TextStyle(fontSize: 12),
              ),
              value: enableEarningsBlackoutGate,
              onChanged: onEarningsBlackoutChanged,
            ),
          ],
        ),
      ),
    );
  }
}

/// Surfaces calibrated delta attribution (gated vs. ungated baseline) on the
/// backtest results screen (#377).
class RegimeGateCalibrationCard extends StatelessWidget {
  final RegimeGateCalibration calibration;

  const RegimeGateCalibrationCard({
    super.key,
    required this.calibration,
  });

  String _fmtSigned(double value, {String suffix = ''}) {
    final sign = value > 0 ? '+' : '';
    return '$sign${value.toStringAsFixed(2)}$suffix';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ddImproved = calibration.maxDrawdownDeltaPercent <= 0;

    return Semantics(
      excludeSemantics: true,
      label: 'Regime gate calibration: '
          '${calibration.totalSkippedSignals} signals skipped. '
          'Win rate delta ${_fmtSigned(calibration.winRateDelta, suffix: " percent")}, '
          'profit factor delta ${_fmtSigned(calibration.profitFactorDelta)}, '
          'Sharpe delta ${_fmtSigned(calibration.sharpeDelta)}, '
          'max drawdown delta ${_fmtSigned(calibration.maxDrawdownDeltaPercent, suffix: " percent")}.',
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 8),
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.compare_arrows_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Regime Gate Calibration',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${calibration.totalSkippedSignals} skipped',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _DeltaPill(
                    label: 'Win Rate',
                    value: _fmtSigned(calibration.winRateDelta, suffix: '%'),
                    isPositive: calibration.winRateDelta >= 0,
                  ),
                  _DeltaPill(
                    label: 'Profit Factor',
                    value: _fmtSigned(calibration.profitFactorDelta),
                    isPositive: calibration.profitFactorDelta >= 0,
                  ),
                  _DeltaPill(
                    label: 'Sharpe',
                    value: _fmtSigned(calibration.sharpeDelta),
                    isPositive: calibration.sharpeDelta >= 0,
                  ),
                  _DeltaPill(
                    label: 'Max DD',
                    value: _fmtSigned(
                      calibration.maxDrawdownDeltaPercent,
                      suffix: '%',
                    ),
                    isPositive: ddImproved,
                  ),
                ],
              ),
              if (calibration.totalSkippedSignals > 0) ...[
                const SizedBox(height: 10),
                Text(
                  'Skipped — GEX: ${calibration.skippedByGex}, '
                  'Smart Money: ${calibration.skippedBySmartMoney}, '
                  'Earnings: ${calibration.skippedByEarningsBlackout}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DeltaPill extends StatelessWidget {
  final String label;
  final String value;
  final bool isPositive;

  const _DeltaPill({
    required this.label,
    required this.value,
    required this.isPositive,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isPositive
        ? (isDark ? Colors.green.shade300 : Colors.green.shade700)
        : (isDark ? Colors.red.shade300 : Colors.red.shade700);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.bold,
                ),
          ),
        ],
      ),
    );
  }
}
