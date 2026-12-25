import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/thesis_outcome_tracker_service.dart';

/// Compact, privacy-safe (`%`-only) outcome benchmark panel for Investor Group
/// thesis cards, with an independently focusable `Test in Backtest` CTA.
class ThesisOutcomeTrackerCard extends StatelessWidget {
  final String symbol;
  final ThesisOutcomeResult? outcome;
  final bool hasStrategyTemplate;
  final VoidCallback? onTestInBacktest;
  final DateTime? now;

  const ThesisOutcomeTrackerCard({
    super.key,
    required this.symbol,
    this.outcome,
    this.hasStrategyTemplate = false,
    this.onTestInBacktest,
    this.now,
  });

  Color _statusColor(ThemeData theme, ThesisOutcomeStatus status) {
    final isDark = theme.brightness == Brightness.dark;
    switch (status) {
      case ThesisOutcomeStatus.active:
        return isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700;
      case ThesisOutcomeStatus.targetReached:
        return isDark ? Colors.green.shade400 : Colors.green.shade700;
      case ThesisOutcomeStatus.invalidated:
        return theme.colorScheme.error;
      case ThesisOutcomeStatus.expired:
        return theme.colorScheme.onSurfaceVariant;
    }
  }

  Color _returnColor(ThemeData theme, double pct) {
    final rounded = double.parse(pct.toStringAsFixed(1));
    if (rounded == 0.0) return theme.colorScheme.onSurfaceVariant;
    final isDark = theme.brightness == Brightness.dark;
    return rounded > 0
        ? (isDark ? Colors.green.shade400 : Colors.green.shade700)
        : theme.colorScheme.error;
  }

  @override
  Widget build(BuildContext context) {
    final result = outcome;
    if (result == null && !hasStrategyTemplate) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color:
            theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (result != null)
            Semantics(
              label: result.semanticsLabel(symbol, now: now),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _chip(
                        theme,
                        result.status.label,
                        _statusColor(theme, result.status),
                      ),
                      _chip(
                        theme,
                        result.formattedReturn,
                        _returnColor(theme, result.returnPercent),
                      ),
                      if (result.formattedAlphaVsSpy != null)
                        _chip(
                          theme,
                          result.formattedAlphaVsSpy!,
                          _returnColor(theme, result.alphaVsSpyPercent!),
                        ),
                      if (result.targetPercent != null)
                        _chip(
                          theme,
                          'Target ${ThesisOutcomeResult.formatSignedPercent(result.targetPercent!.abs())}',
                          isDark
                              ? Colors.green.shade300
                              : Colors.green.shade700,
                        ),
                      if (result.invalidationPercent != null)
                        _chip(
                          theme,
                          'Stop ${ThesisOutcomeResult.formatSignedPercent(-result.invalidationPercent!.abs())}',
                          theme.colorScheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            result.isStaleQuote
                                ? Icons.schedule_outlined
                                : Icons.verified_outlined,
                            size: 13,
                            color: result.isStaleQuote
                                ? (isDark
                                    ? Colors.amber.shade400
                                    : Colors.amber.shade800)
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            result.provenanceLabel(now: now),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: result.isStaleQuote
                                  ? (isDark
                                      ? Colors.amber.shade400
                                      : Colors.amber.shade800)
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Non-advisory · %-only benchmark',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (hasStrategyTemplate && onTestInBacktest != null) ...[
            if (result != null) const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonalIcon(
                onPressed: onTestInBacktest,
                icon: const Icon(Icons.science_outlined, size: 16),
                label: const Text(
                  'Test in Backtest',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chip(ThemeData theme, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
