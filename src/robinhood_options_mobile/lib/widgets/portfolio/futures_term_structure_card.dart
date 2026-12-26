import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/futures_term_structure_service.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/metric_presentation.dart';

/// Displays front-to-back futures term structure, contango/backwardation
/// roll yield, First Notice countdown, and guided calendar roll plan.
class FuturesTermStructureCard extends StatelessWidget {
  final FuturesRollPlan plan;

  const FuturesTermStructureCard({
    super.key,
    required this.plan,
  });

  static const String _maskedValue = r'$••••';

  bool _getShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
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

    final (Color regimeColor, Color regimeBg) = switch (plan.regime) {
      FuturesCurveRegime.backwardation => (
          isDark ? Colors.green.shade300 : Colors.green.shade800,
          Colors.green.withValues(alpha: 0.14),
        ),
      FuturesCurveRegime.contango => (
          isDark ? Colors.amber.shade300 : Colors.amber.shade900,
          Colors.amber.withValues(alpha: 0.14),
        ),
      FuturesCurveRegime.flat => (
          theme.colorScheme.onSurfaceVariant,
          theme.colorScheme.surfaceContainerHighest,
        ),
    };

    final urgencyColor = switch (plan.urgency) {
      FuturesRollUrgency.critical =>
        isDark ? Colors.red.shade300 : theme.colorScheme.error,
      FuturesRollUrgency.soon =>
        isDark ? Colors.amber.shade300 : Colors.amber.shade900,
      FuturesRollUrgency.normal => theme.colorScheme.onSurfaceVariant,
    };

    final maxPrice = plan.sortedContracts.isEmpty
        ? 1.0
        : plan.sortedContracts.map((c) => c.price).reduce(math.max);
    final minPrice = plan.sortedContracts.isEmpty
        ? 0.0
        : plan.sortedContracts.map((c) => c.price).reduce(math.min);
    final priceRange = math.max(1e-6, maxPrice - minPrice);

    final yieldText =
        '${plan.annualizedRollYieldPercent >= 0 ? '+' : ''}${plan.annualizedRollYieldPercent.toStringAsFixed(1)}%';
    final fndDays = plan.daysToFirstNotice ?? plan.daysToExpiration;

    return AnalyticsStyleCard(
      child: Semantics(
        container: true,
        label:
            'Futures Roll Assistant for ${plan.root}: ${plan.regime.label}, roll yield $yieldText, ${plan.rollAction}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.timeline_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Futures Roll (${plan.root})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Term structure & calendar roll yield',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.info_outline, size: 20),
                  tooltip: 'Futures Roll Assistant Guide',
                  onPressed: () => MetricPresentation.showDefinitionDialog(
                    context,
                    'Futures Roll Assistant',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: regimeBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    plan.regime.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: regimeColor,
                    ),
                  ),
                ),
                if (fndDays != null)
                  Text(
                    '${plan.urgency.label} · ${fndDays}d',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: urgencyColor,
                    ),
                  ),
              ],
            ),
            if (plan.hasCurve) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _metric(
                    context,
                    'Front-to-Back',
                    showBalances
                        ? '${plan.spreadDollars >= 0 ? '+' : ''}${_fmtCurrency(plan.spreadDollars, true)}'
                        : _maskedValue,
                    null,
                  ),
                  _metric(
                    context,
                    'Roll Yield (Ann.)',
                    yieldText,
                    regimeColor,
                  ),
                  _metric(
                    context,
                    'Guided Roll',
                    plan.rollAction,
                    null,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final c in plan.sortedContracts) ...[
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            height:
                                10 + (((c.price - minPrice) / priceRange) * 18),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: c == plan.frontContract
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.primary
                                      .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            c.symbol,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(
              plan.rationale,
              style: theme.textTheme.labelSmall?.copyWith(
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
