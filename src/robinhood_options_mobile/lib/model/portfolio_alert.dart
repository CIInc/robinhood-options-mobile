import 'package:material_ui/material_ui.dart';

/// Where an alert sends the user when tapped.
enum PortfolioAlertTarget {
  positions,
  optionPositions,
  performance,
  risk,
  insights,
  taxes,
  strategies,
  rebalance,
  zeroDteRadar,
  earningsIvCrush,
  volatilityCone,
  ivSurface,
  deltaNeutral,
  congressionalTrading,
  newsIntelligence,
  pdtMonitor,
  dripSettings,
  dividends,
  instrument,
  optionDefense,
  riskCopilot,
  search,
  none,
}

/// Ranked highest to lowest so alerts can be sorted by `index`.
enum PortfolioAlertSeverity { critical, warning, info, positive }

extension PortfolioAlertSeverityDisplay on PortfolioAlertSeverity {
  Color color(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    switch (this) {
      case PortfolioAlertSeverity.critical:
        return scheme.error;
      case PortfolioAlertSeverity.warning:
        return Colors.orange;
      case PortfolioAlertSeverity.info:
        return scheme.primary;
      case PortfolioAlertSeverity.positive:
        return Colors.green;
    }
  }

  String get label {
    switch (this) {
      case PortfolioAlertSeverity.critical:
        return 'CRITICAL';
      case PortfolioAlertSeverity.warning:
        return 'WARNING';
      case PortfolioAlertSeverity.info:
        return 'INFO';
      case PortfolioAlertSeverity.positive:
        return 'OPPORTUNITY';
    }
  }
}

/// A single "what should I do today?" item rendered by the Action Center.
///
/// Alerts are produced by [PortfolioAlertService] from the position stores and,
/// when available, the computed analytics metrics. Keeping them as data rather
/// than widgets lets the Overview rank, cap, and summarize them.
class PortfolioAlert {
  /// Stable identifier, used for dedupe and dismissal.
  final String id;
  final PortfolioAlertSeverity severity;
  final IconData icon;
  final String title;
  final String detail;

  /// Optional headline figure shown on the trailing edge, already formatted.
  final String? metric;
  final PortfolioAlertTarget target;

  /// Underlying ticker symbol associated with this alert, if any (e.g. 'AAPL', 'NVDA').
  final String? symbol;

  /// Category tag for grouping and filtering in Action Center
  /// (e.g. 'Options', 'Positions', 'Earnings', 'Risk', 'Taxes', 'Income', 'News', 'Congress').
  final String? category;

  /// Call-to-action button label for direct context action (e.g. 'View AAPL', 'Roll Options', 'PDT Monitor').
  final String? actionLabel;

  /// Contextual data payload (e.g. position model, analysis model).
  final dynamic payload;

  const PortfolioAlert({
    required this.id,
    required this.severity,
    required this.icon,
    required this.title,
    required this.detail,
    this.metric,
    this.target = PortfolioAlertTarget.none,
    this.symbol,
    this.category,
    this.actionLabel,
    this.payload,
  });

  /// Whether this alert represents an urgent condition or action item
  /// (critical, warning, or informative) rather than a purely positive status.
  bool get isActionable => severity != PortfolioAlertSeverity.positive;
}
