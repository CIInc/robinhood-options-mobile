import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/portfolio_tail_risk_hedger_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/metric_presentation.dart';

/// Compact Tail-Risk Armor protection status panel embedded inside [PortfolioGreeksCard].
class TailRiskArmorStatusCard extends StatelessWidget {
  final TailRiskHedgeProposal proposal;
  final TailRiskArmorConfig config;

  const TailRiskArmorStatusCard({
    super.key,
    required this.proposal,
    this.config = const TailRiskArmorConfig(),
  });

  static const String _maskedValue = r'$••••';

  bool _getShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
      // Fail closed outside an AccountStore provider scope.
      return false;
    }
  }

  String _fmtCurrency(double value, bool showBalances) =>
      showBalances ? formatCurrency.format(value) : _maskedValue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final showBalances = _getShowBalances(context);

    final Color badgeColor = switch (proposal.state) {
      TailRiskProtectionState.hedgeRecommended ||
      TailRiskProtectionState.inverseFallback =>
        isDark ? Colors.amber.shade300 : Colors.amber.shade900,
      TailRiskProtectionState.unwindReady =>
        isDark ? Colors.green.shade300 : Colors.green.shade800,
      TailRiskProtectionState.cooldown =>
        isDark ? Colors.blue.shade300 : Colors.blue.shade800,
      TailRiskProtectionState.standby => theme.colorScheme.onSurfaceVariant,
    };

    final Color badgeBg = switch (proposal.state) {
      TailRiskProtectionState.hedgeRecommended ||
      TailRiskProtectionState.inverseFallback =>
        Colors.amber.withValues(alpha: 0.14),
      TailRiskProtectionState.unwindReady =>
        Colors.green.withValues(alpha: 0.14),
      TailRiskProtectionState.cooldown => Colors.blue.withValues(alpha: 0.14),
      TailRiskProtectionState.standby =>
        theme.colorScheme.surfaceContainerHighest,
    };

    final budgetText = _fmtCurrency(proposal.maxBudgetDollars, showBalances);
    final costText = _fmtCurrency(proposal.estimatedCostDollars, showBalances);
    final safeBudgetPct = (config.maxHedgingBudgetPercent.isFinite
            ? config.maxHedgingBudgetPercent
            : 1.5)
        .clamp(0.5, 5.0);
    final safeCoveragePct = (config.targetDeltaCoverage.isFinite
                ? config.targetDeltaCoverage
                : 0.50)
            .clamp(0.0, 1.0) *
        100.0;
    final deltaText =
        '${proposal.currentNetDeltaSpy >= 0 ? '+' : ''}${proposal.currentNetDeltaSpy.toStringAsFixed(1)}';
    final postDeltaText =
        '${proposal.postHedgeDeltaSpy >= 0 ? '+' : ''}${proposal.postHedgeDeltaSpy.toStringAsFixed(1)}';

    final actionSummary = proposal.suggestedQuantity > 0
        ? ', suggested ${proposal.suggestedQuantity} ${proposal.symbol} cost ${showBalances ? costText : 'hidden'}, post-hedge delta $postDeltaText'
        : '';

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: showBalances
          ? 'Tail-Risk Armor: ${proposal.state.label}, max budget $budgetText, delta SPY $deltaText$actionSummary'
          : 'Tail-Risk Armor: ${proposal.state.label}, budget hidden, delta SPY $deltaText$actionSummary',
      child: Padding(
        padding: EdgeInsets.zero,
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
                      Icons.health_and_safety_outlined,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Tail-Risk Armor',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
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
                        proposal.state.label,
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
                      tooltip: 'Tail-Risk Armor Guide',
                      onPressed: () => MetricPresentation.showDefinitionDialog(
                        context,
                        'Tail-Risk Armor',
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                _chipMetric(
                  context,
                  'Budget Cap (${safeBudgetPct.toStringAsFixed(1)}%)',
                  budgetText,
                ),
                _chipMetric(
                  context,
                  'Δ Coverage',
                  '${safeCoveragePct.toStringAsFixed(0)}%',
                ),
                if (proposal.suggestedQuantity > 0)
                  _chipMetric(
                    context,
                    'Suggested ${proposal.symbol}',
                    '${proposal.suggestedQuantity} · $costText',
                  ),
                if (proposal.suggestedQuantity > 0)
                  _chipMetric(
                    context,
                    'Post-Hedge Δ_SPY',
                    postDeltaText,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              proposal.rationale,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Defined-risk advisory proposal only — naked short options blocked by RiskGuard.',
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

  Widget _chipMetric(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
