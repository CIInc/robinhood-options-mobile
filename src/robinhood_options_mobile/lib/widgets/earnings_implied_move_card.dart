import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';

/// Compact, accessible card displaying upcoming earnings ATM straddle implied
/// move (`0.84 × straddle price`), expected price range, historical realized
/// 1-day moves, crush frequency, and straddle Expected Value (EV) indicator.
class EarningsImpliedMoveCard extends StatelessWidget {
  final EarningsMoveAnalysis analysis;
  final bool hideDollarValues;
  final bool showWhenOutsideWindow;
  final VoidCallback? onTap;

  const EarningsImpliedMoveCard({
    super.key,
    required this.analysis,
    this.hideDollarValues = false,
    this.showWhenOutsideWindow = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final days = analysis.daysToEarnings;
    if (!showWhenOutsideWindow && (days == null || days > 30)) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final straddle = analysis.straddleEstimate;
    final summary = analysis.summary;
    final currencyFormat = NumberFormat.currency(locale: 'en_US', symbol: '\$');
    final dateFormat = DateFormat('MMM d');

    final impliedPct = straddle?.impliedMovePct ?? 0.0;
    final impliedDollars = straddle?.impliedMoveDollars ?? 0.0;
    final straddleCost = straddle?.straddleCost ?? 0.0;
    final lowPrice = straddle?.expectedLowerPrice ?? 0.0;
    final highPrice = straddle?.expectedUpperPrice ?? 0.0;
    final hasRealized = summary.quartersWithRealizedMoves > 0;

    final String rangeText = hideDollarValues
        ? '•••• – ••••'
        : '${currencyFormat.format(lowPrice)} – ${currencyFormat.format(highPrice)}';
    final String straddleText = hideDollarValues
        ? '••••'
        : '${currencyFormat.format(straddleCost)}${straddle?.isEstimatedFromIv == true ? ' (est.)' : ''}';
    final String impliedDollarText = hideDollarValues
        ? '±••••'
        : '±${currencyFormat.format(impliedDollars)}';

    final String evLabel;
    final Color evColor;
    if (straddle == null || straddle.sampleSize == 0) {
      evLabel = 'Insufficient History';
      evColor = theme.colorScheme.onSurfaceVariant;
    } else if (straddle.recommendedStrategy ==
        StraddleStrategyRecommendation.sellStraddleOrSpread) {
      evLabel =
          'Short Straddle +EV (${hideDollarValues ? "••••" : "+${currencyFormat.format(straddle.shortStraddleEv)}"})';
      evColor = Colors.purple;
    } else if (straddle.recommendedStrategy ==
        StraddleStrategyRecommendation.buyStraddleOrStrangle) {
      evLabel =
          'Long Straddle +EV (${hideDollarValues ? "••••" : "+${currencyFormat.format(straddle.longStraddleEv)}"})';
      evColor = Colors.teal;
    } else {
      evLabel = 'Fairly Priced (Neutral EV)';
      evColor = theme.colorScheme.primary;
    }

    final String countdownLabel = days == null
        ? 'Upcoming'
        : days == 0
            ? 'Today'
            : 'In ${days}d';
    final String dateText = analysis.nextEarningsDate != null
        ? dateFormat.format(analysis.nextEarningsDate!)
        : '';

    final semanticSummary = StringBuffer()
      ..write('${analysis.symbol} Earnings Implied Move $countdownLabel. ')
      ..write(
          'Implied move plus or minus ${impliedPct.toStringAsFixed(1)} percent. ')
      ..write(hideDollarValues
          ? 'Expected range hidden. '
          : 'Expected range $rangeText. ')
      ..write(hasRealized
          ? 'Historical average 1-day move plus or minus ${summary.averageActualMovePct.toStringAsFixed(1)} percent over ${summary.quartersWithRealizedMoves} quarters, crush frequency ${summary.overpricingRatePct.toStringAsFixed(0)} percent. '
          : 'Historical realized move data unavailable. ')
      ..write('EV indicator: $evLabel.');

    return Semantics(
      container: true,
      button: onTap != null,
      label: semanticSummary.toString(),
      child: ExcludeSemantics(
        child: Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          color:
              theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.28),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
            ),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(14.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7.0),
                        decoration: BoxDecoration(
                          color: Colors.deepOrange.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.bolt_rounded,
                          color: Colors.deepOrange,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Earnings Implied Move',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              dateText.isNotEmpty
                                  ? 'Earnings $dateText · $countdownLabel'
                                  : 'Earnings $countdownLabel',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.deepOrange.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '±${impliedPct.toStringAsFixed(1)}%',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: Colors.deepOrange,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (onTap != null) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _MetricPill(
                        label: 'ATM Straddle',
                        value: straddleText,
                      ),
                      _MetricPill(
                        label: '0.84× Implied',
                        value: impliedDollarText,
                      ),
                      _MetricPill(
                        label: 'Expected Range',
                        value: rangeText,
                      ),
                      _MetricPill(
                        label: hasRealized
                            ? 'Avg 1D Move (${summary.quartersWithRealizedMoves}Q)'
                            : 'Avg 1D Move',
                        value: hasRealized
                            ? '±${summary.averageActualMovePct.toStringAsFixed(1)}%'
                            : 'N/A',
                      ),
                      _MetricPill(
                        label: 'Max 1D Move',
                        value: hasRealized
                            ? '±${summary.maxHistoricalMovePct.toStringAsFixed(1)}%'
                            : 'N/A',
                      ),
                      _MetricPill(
                        label: 'Crush Freq.',
                        value: hasRealized
                            ? '${summary.overpricingRatePct.toStringAsFixed(0)}%'
                            : 'N/A',
                      ),
                      _MetricPill(
                        label: 'Hist. IV Crush',
                        value: summary.hasIvCrushData
                            ? '-${summary.averageIvCrushPct.toStringAsFixed(0)}%'
                            : 'N/A',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: evColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'EV Indicator: $evLabel',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: evColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Descriptive only — past realized moves do not guarantee future results.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;

  const _MetricPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
