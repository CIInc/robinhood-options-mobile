import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/extended_hours_liquidity_guard.dart';

/// Compact inline pill displaying relative bid-ask spread width for option rows
/// and order summaries.
class SpreadLiquidityBadge extends StatelessWidget {
  final SpreadLiquidityAssessment assessment;
  final double fontSize;

  const SpreadLiquidityBadge({
    super.key,
    required this.assessment,
    this.fontSize = 11,
  });

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (assessment.level) {
      SpreadLiquidityLevel.wide => (Colors.red, Icons.warning_amber_rounded),
      SpreadLiquidityLevel.caution => (Colors.orange, Icons.waves),
      SpreadLiquidityLevel.tight => (Colors.teal, Icons.check_circle_outline),
      SpreadLiquidityLevel.unavailable => (Colors.grey, Icons.help_outline),
    };

    return Semantics(
      label: assessment.semanticsLabel,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: fontSize + 1, color: color),
              const SizedBox(width: 3),
              Text(
                assessment.badgeLabel,
                style: TextStyle(
                  fontSize: fontSize,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Prominent banner displayed on order tickets when extended-hours liquidity,
/// overnight gap risk, or wide bid-ask spreads require trader attention.
class ExtendedHoursLiquidityBanner extends StatelessWidget {
  final SpreadLiquidityAssessment assessment;
  final String? orderType;
  final VoidCallback? onSwitchToLimit;
  final String? suggestedLimitLabel;

  const ExtendedHoursLiquidityBanner({
    super.key,
    required this.assessment,
    this.orderType,
    this.onSwitchToLimit,
    this.suggestedLimitLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final (Color accent, IconData icon) = assessment.blocked
        ? (colorScheme.error, Icons.block)
        : assessment.isPaperBypass
            ? (Colors.amber.shade800, Icons.school_outlined)
            : assessment.level == SpreadLiquidityLevel.wide
                ? (Colors.deepOrange, Icons.warning_amber_rounded)
                : (Colors.orange.shade700, Icons.schedule);

    final showMarketOrderHint = orderType == 'Market' &&
        (assessment.exceedsMaxSpread ||
            assessment.isExtendedHours ||
            assessment.isClosed);
    final hasSpreadCost = assessment.estimatedSpreadCost != null &&
        assessment.estimatedSpreadCost! >= 0.01;
    final canSwitchToLimit = !assessment.blocked &&
        showMarketOrderHint &&
        assessment.midpoint != null &&
        onSwitchToLimit != null;

    return Semantics(
      label: '${assessment.title}. ${assessment.warningMessage ?? ''}',
      container: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.10),
          border: Border.all(color: accent.withValues(alpha: 0.55)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    assessment.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  if (assessment.warningMessage != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      assessment.warningMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                  if (hasSpreadCost) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Est. half-spread cost: ~\$${assessment.estimatedSpreadCost!.toStringAsFixed(2)} vs. midpoint',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                  if (canSwitchToLimit) ...[
                    const SizedBox(height: 6),
                    TextButton.icon(
                      key: const ValueKey('liquidity-switch-to-limit-btn'),
                      onPressed: onSwitchToLimit,
                      icon: Icon(Icons.price_check, size: 16, color: accent),
                      label: Text(
                        suggestedLimitLabel ??
                            'Set Limit @ \$${ExtendedHoursLiquidityGuard.formatPriceForTick(assessment.midpoint!)}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: accent.withValues(alpha: 0.12),
                      ),
                    ),
                  ] else if (showMarketOrderHint && !assessment.blocked) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Tip: Switch from Market to Limit order to cap execution price.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
