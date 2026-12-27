import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/custom_alert.dart';

/// Grouping category for curated multi-condition alert preset templates.
enum AlertTemplateCategory {
  technical,
  volatility,
  options,
  catalysts;

  String get label {
    switch (this) {
      case AlertTemplateCategory.technical:
        return 'Technical';
      case AlertTemplateCategory.volatility:
        return 'Volatility';
      case AlertTemplateCategory.options:
        return 'Options';
      case AlertTemplateCategory.catalysts:
        return 'Catalysts';
    }
  }
}

/// Curated, strictly descriptive monitoring rule preset that pre-populates
/// [CustomAlert] forms without placing orders or giving investment advice.
class AlertTemplate {
  final String id;
  final String title;
  final String subtitle;
  final String triggerExplanation;
  final String dataSourceLabel;
  final AlertTemplateCategory category;
  final AlertLogic logic;
  final List<SmartAlertRule> rules;
  final String defaultPriority;
  final int defaultCooldownMinutes;
  final String defaultSound;
  final List<String> defaultChannels;
  final IconData icon;

  const AlertTemplate({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.triggerExplanation,
    required this.dataSourceLabel,
    required this.category,
    required this.logic,
    required this.rules,
    this.defaultPriority = 'high',
    this.defaultCooldownMinutes = 60,
    this.defaultSound = 'default',
    this.defaultChannels = const ['push', 'in_app'],
    this.icon = Icons.notifications_active_outlined,
  });

  /// Verifies that every rule has a finite, non-negative threshold and valid
  /// optional indicator period.
  bool get hasValidThresholds {
    if (rules.isEmpty) return false;
    for (final rule in rules) {
      if (!rule.value.isFinite || rule.value < 0) return false;
      if (rule.period != null && rule.period! <= 0) return false;
    }
    return true;
  }

  /// Concise human-readable badge summarizing rule count and logic combinator.
  String get ruleSummaryBadge {
    final count = rules.length;
    final combinator = logic == AlertLogic.all ? 'ALL' : 'ANY';
    return '$count ${count == 1 ? "rule" : "rules"} · $combinator';
  }

  /// Builds an editable [CustomAlert] hydrated with this template's rules and
  /// defaults. Throws [ArgumentError] if thresholds are invalid.
  CustomAlert toCustomAlert({
    required String userId,
    required String symbol,
    DateTime? createdAt,
  }) {
    if (!hasValidThresholds) {
      throw ArgumentError('Alert template "$id" contains invalid thresholds.');
    }
    final normalizedSymbol = symbol.trim().toUpperCase();
    final primary = rules.first;
    return CustomAlert(
      id: '',
      userId: userId,
      symbol: normalizedSymbol,
      type: primary.type,
      condition: primary.condition,
      value: primary.value,
      period: primary.period,
      logic: logic,
      rules: List<SmartAlertRule>.from(rules),
      active: true,
      createdAt: createdAt ?? DateTime.now(),
      priority: defaultPriority,
      sound: defaultSound,
      channels: List<String>.from(defaultChannels),
      cooldownMinutes: defaultCooldownMinutes,
    );
  }
}

/// Built-in library of editable multi-condition monitoring templates.
class AlertTemplateCatalog {
  const AlertTemplateCatalog._();

  static const List<AlertTemplate> defaults = [
    AlertTemplate(
      id: 'oversold_support_bounce',
      title: 'Oversold Support Bounce',
      subtitle: 'RSI momentum exhaustion near lower volatility band',
      triggerExplanation:
          'Notifies when 14-period RSI drops below 30 AND price trades below '
          'the 2.0× ATR lower dynamic band.',
      dataSourceLabel: 'OHLCV + RSI',
      category: AlertTemplateCategory.technical,
      logic: AlertLogic.all,
      defaultPriority: 'standard',
      defaultCooldownMinutes: 60,
      icon: Icons.show_chart_rounded,
      rules: [
        SmartAlertRule(
          type: AlertType.rsi,
          condition: AlertCondition.below,
          value: 30,
          period: 14,
        ),
        SmartAlertRule(
          type: AlertType.dynamic_threshold,
          condition: AlertCondition.below_band,
          value: 2.0,
          period: 14,
        ),
      ],
    ),
    AlertTemplate(
      id: 'pre_earnings_iv_surge',
      title: 'Pre-Earnings IV Surge',
      subtitle: 'Elevated implied volatility ahead of earnings window',
      triggerExplanation:
          'Notifies when earnings are within 7 days AND implied volatility '
          'rises above 50%.',
      dataSourceLabel: 'Earnings + Options IV',
      category: AlertTemplateCategory.volatility,
      logic: AlertLogic.all,
      defaultPriority: 'high',
      defaultCooldownMinutes: 240,
      icon: Icons.event_note_rounded,
      rules: [
        SmartAlertRule(
          type: AlertType.earnings_calendar,
          condition: AlertCondition.days_until_earnings,
          value: 7,
        ),
        SmartAlertRule(
          type: AlertType.volatility,
          condition: AlertCondition.above,
          value: 50,
        ),
      ],
    ),
    AlertTemplate(
      id: 'short_option_pin_proximity',
      title: 'Short-Option Tested / Pin Proximity',
      subtitle: 'Elevated gamma squeeze probability or call-wall test',
      triggerExplanation:
          'Notifies when gamma squeeze probability exceeds 65% OR spot tests '
          'above the dealer call wall.',
      dataSourceLabel: 'GEX + Options Flow',
      category: AlertTemplateCategory.options,
      logic: AlertLogic.any,
      defaultPriority: 'high',
      defaultCooldownMinutes: 60,
      icon: Icons.track_changes_rounded,
      rules: [
        SmartAlertRule(
          type: AlertType.gamma_squeeze,
          condition: AlertCondition.above,
          value: 65,
        ),
        SmartAlertRule(
          type: AlertType.gex,
          condition: AlertCondition.above_call_wall,
          value: 0,
        ),
      ],
    ),
    AlertTemplate(
      id: 'ex_dividend_assignment_check',
      title: 'Ex-Dividend Assignment Check',
      subtitle: 'Approaching ex-div date with heightened options activity',
      triggerExplanation:
          'Notifies when the ex-dividend date is within 2 days AND unusual '
          'options volume reaches 2.0× average.',
      dataSourceLabel: 'Dividends + Options Flow',
      category: AlertTemplateCategory.catalysts,
      logic: AlertLogic.all,
      defaultPriority: 'high',
      defaultCooldownMinutes: 240,
      icon: Icons.payments_outlined,
      rules: [
        SmartAlertRule(
          type: AlertType.dividend_payment,
          condition: AlertCondition.days_until_ex_dividend,
          value: 2,
        ),
        SmartAlertRule(
          type: AlertType.unusual_activity,
          condition: AlertCondition.unusual_options_volume,
          value: 2.0,
        ),
      ],
    ),
    AlertTemplate(
      id: 'unusual_put_call_skew',
      title: 'Unusual Put/Call Skew',
      subtitle: 'Steep options surface skew alongside heavy flow',
      triggerExplanation:
          'Notifies when IV surface skew exceeds 10% AND unusual options '
          'volume reaches 2.5× average.',
      dataSourceLabel: 'IV Surface + Volume',
      category: AlertTemplateCategory.options,
      logic: AlertLogic.all,
      defaultPriority: 'standard',
      defaultCooldownMinutes: 60,
      icon: Icons.equalizer_rounded,
      rules: [
        SmartAlertRule(
          type: AlertType.iv_surface,
          condition: AlertCondition.above_surface_skew,
          value: 10,
        ),
        SmartAlertRule(
          type: AlertType.unusual_activity,
          condition: AlertCondition.unusual_options_volume,
          value: 2.5,
        ),
      ],
    ),
  ];

  /// Returns templates optionally filtered by [category].
  static List<AlertTemplate> filtered(AlertTemplateCategory? category) {
    if (category == null) return defaults;
    return defaults.where((t) => t.category == category).toList();
  }
}
