import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/smart_order_router_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/metric_presentation.dart';

/// Displays deterministic Smart Order Routing (SOR) comparison across
/// connected brokerages for margin rate, borrow fee, and sweep cash yield.
class SmartOrderRouterCard extends StatelessWidget {
  final SorRoutingDecision decision;

  const SmartOrderRouterCard({
    super.key,
    required this.decision,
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
    final rec = decision.recommended;

    final badgeColor = decision.isPinnedOverride
        ? (isDark ? Colors.amber.shade300 : Colors.amber.shade900)
        : (rec != null
            ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
            : theme.colorScheme.onSurfaceVariant);
    final badgeBg = decision.isPinnedOverride
        ? Colors.amber.withValues(alpha: 0.14)
        : (rec != null
            ? Colors.green.withValues(alpha: 0.14)
            : theme.colorScheme.surfaceContainerHighest);

    final savingsText =
        _fmtCurrency(decision.annualizedSavingsDollars, showBalances);

    return AnalyticsStyleCard(
      child: Semantics(
        container: true,
        label: rec != null
            ? (showBalances
                ? 'Smart Order Router: recommended ${rec.profile.brokerLabel}, estimated annual savings $savingsText'
                : 'Smart Order Router: recommended ${rec.profile.brokerLabel}, savings hidden')
            : 'Smart Order Router: no eligible brokerage',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.alt_route_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Smart Order Router',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Cross-broker margin, borrow & yield',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.info_outline, size: 20),
                  tooltip: 'Smart Order Router Guide',
                  onPressed: () => MetricPresentation.showDefinitionDialog(
                    context,
                    'Smart Order Router',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (rec != null) ...[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      decision.isPinnedOverride
                          ? 'Pinned: ${rec.profile.brokerLabel}'
                          : 'Best: ${rec.profile.brokerLabel}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: badgeColor,
                      ),
                    ),
                  ),
                  if (decision.annualizedSavingsDollars > 0)
                    Text(
                      'Est. $savingsText/yr savings',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: badgeColor,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            for (final score in decision.rankedScores)
              _brokerRow(context, score, rec, showBalances),
            const SizedBox(height: 6),
            Text(
              decision.rationale,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Advisory routing comparison only — liveAccountPin overrides cost optimization.',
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

  Widget _brokerRow(
    BuildContext context,
    SorBrokerScore score,
    SorBrokerScore? recommended,
    bool showBalances,
  ) {
    final theme = Theme.of(context);
    final isBest = recommended?.profile.brokerId == score.profile.brokerId;
    final p = score.profile;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(
            isBest
                ? Icons.check_circle
                : (score.isEligible
                    ? Icons.circle_outlined
                    : Icons.block_outlined),
            size: 16,
            color: isBest
                ? (theme.brightness == Brightness.dark
                    ? Colors.green.shade300
                    : Colors.green.shade700)
                : theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.brokerLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: isBest ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
                Text(
                  score.isEligible
                      ? 'Margin ${p.marginAprPercent.toStringAsFixed(2)}% · Yield ${p.cashYieldAprPercent.toStringAsFixed(2)}%'
                      : (score.disqualificationReason ?? 'Ineligible'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (score.isEligible)
            Text(
              _fmtCurrency(score.holdingPeriodNetCost, showBalances),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
        ],
      ),
    );
  }
}
