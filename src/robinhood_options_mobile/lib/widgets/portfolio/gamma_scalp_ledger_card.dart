import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/gamma_scalping_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/metric_presentation.dart';

/// Displays options gamma scalping status, net delta gauge, and cumulative
/// realized scalp P&L vs. ongoing theta decay.
class GammaScalpLedgerCard extends StatelessWidget {
  final GammaScalpEvaluation evaluation;
  final VoidCallback? onRecordScalp;
  final VoidCallback? onUndoLast;

  const GammaScalpLedgerCard({
    super.key,
    required this.evaluation,
    this.onRecordScalp,
    this.onUndoLast,
  });

  static const String _maskedValue = r'$••••';

  bool _getShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
      // Fail closed outside an AccountStore scope.
      return false;
    }
  }

  String _fmtSignedCurrency(double value, bool showBalances) {
    if (!showBalances) return _maskedValue;
    final prefix = value > 0 ? '+' : (value < 0 ? '-' : '');
    return '$prefix${formatCurrency.format(value.abs())}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final showBalances = _getShowBalances(context);

    final (Color badgeColor, Color badgeBg) = switch (evaluation.action) {
      GammaScalpAction.buyShares => (
          isDark ? Colors.green.shade300 : Colors.green.shade800,
          Colors.green.withValues(alpha: 0.14),
        ),
      GammaScalpAction.sellShares => (
          isDark ? Colors.red.shade300 : theme.colorScheme.error,
          theme.colorScheme.error.withValues(alpha: 0.14),
        ),
      GammaScalpAction.blocked => (
          isDark ? Colors.amber.shade300 : Colors.amber.shade900,
          Colors.amber.withValues(alpha: 0.14),
        ),
      GammaScalpAction.hold => (
          theme.colorScheme.onSurfaceVariant,
          theme.colorScheme.surfaceContainerHighest,
        ),
    };

    final carryColor = evaluation.netVolatilityCarry >= 0
        ? (isDark ? Colors.green.shade300 : Colors.green.shade700)
        : (isDark ? Colors.red.shade300 : theme.colorScheme.error);

    final progress =
        (evaluation.currentNetDelta.abs() / evaluation.rebalanceThreshold)
            .clamp(0.0, 1.0);
    final deltaText =
        '${evaluation.currentNetDelta >= 0 ? '+' : ''}${evaluation.currentNetDelta.toStringAsFixed(1)} Δ';
    final scalpText =
        _fmtSignedCurrency(evaluation.cumulativeScalpPnl, showBalances);
    final carryText =
        _fmtSignedCurrency(evaluation.netVolatilityCarry, showBalances);
    final thetaText = showBalances
        ? (evaluation.cumulativeThetaDecay.abs() > 0
            ? '-${formatCurrency.format(evaluation.cumulativeThetaDecay.abs())}'
            : formatCurrency.format(0))
        : _maskedValue;

    return AnalyticsStyleCard(
      child: Semantics(
        container: true,
        excludeSemantics: true,
        label: showBalances
            ? 'Gamma Scalp Ledger: ${evaluation.action.label}, net delta $deltaText, scalped $scalpText, theta $thetaText, net carry $carryText, round trips ${evaluation.roundTripsToday} of ${evaluation.maxRoundTripsPerDay}'
            : 'Gamma Scalp Ledger: ${evaluation.action.label}, net delta $deltaText, balances hidden, round trips ${evaluation.roundTripsToday} of ${evaluation.maxRoundTripsPerDay}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.sync_alt_outlined,
                      size: 20,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Gamma Scalp Ledger',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        evaluation.action.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: badgeColor,
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(),
                      padding: const EdgeInsets.only(left: 6),
                      icon: const Icon(Icons.info_outline, size: 18),
                      tooltip: 'Gamma Scalp Ledger Guide',
                      onPressed: () => MetricPresentation.showDefinitionDialog(
                        context,
                        'Gamma Scalp Ledger',
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 2,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Net Delta Drift',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  '$deltaText / ±${evaluation.rebalanceThreshold.toStringAsFixed(0)} Δ',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(
                  progress >= 1.0 ? badgeColor : theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 14,
              runSpacing: 8,
              children: [
                _metric(context, 'Scalped P&L', scalpText, null),
                _metric(context, 'Theta Decay', thetaText, null),
                _metric(context, 'Net Carry', carryText, carryColor),
                _metric(
                  context,
                  'Round Trips',
                  '${evaluation.roundTripsToday}/${evaluation.maxRoundTripsPerDay}',
                  null,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              evaluation.rationale,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (evaluation.recentEntries.isNotEmpty) ...[
              const Divider(height: 16),
              for (final entry in evaluation.recentEntries.reversed.take(3))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${entry.side.label} ${entry.shares} ${entry.symbol}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        _fmtSignedCurrency(
                          entry.realizedScalpPnl,
                          showBalances,
                        ),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: entry.realizedScalpPnl >= 0
                              ? (isDark
                                  ? Colors.green.shade300
                                  : Colors.green.shade700)
                              : (isDark
                                  ? Colors.red.shade300
                                  : theme.colorScheme.error),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            if ((onRecordScalp != null &&
                    (evaluation.action == GammaScalpAction.buyShares ||
                        evaluation.action == GammaScalpAction.sellShares) &&
                    evaluation.sharesToTrade > 0) ||
                (onUndoLast != null &&
                    evaluation.recentEntries.isNotEmpty)) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.end,
                children: [
                  if (onUndoLast != null && evaluation.recentEntries.isNotEmpty)
                    TextButton.icon(
                      onPressed: onUndoLast,
                      icon: const Icon(Icons.undo, size: 16),
                      label: const Text('Undo last'),
                    ),
                  if (onRecordScalp != null &&
                      (evaluation.action == GammaScalpAction.buyShares ||
                          evaluation.action == GammaScalpAction.sellShares) &&
                      evaluation.sharesToTrade > 0)
                    FilledButton.tonalIcon(
                      onPressed: onRecordScalp,
                      icon: const Icon(Icons.add_task, size: 16),
                      label: Text(
                        'Log ${evaluation.action == GammaScalpAction.buyShares ? 'BUY' : 'SELL'} ${evaluation.sharesToTrade} ${evaluation.symbol}',
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Text(
              'Advisory delta monitor only — PDT & circuit-breaker guarded.',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(
    BuildContext context,
    String label,
    String value,
    Color? color,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}
