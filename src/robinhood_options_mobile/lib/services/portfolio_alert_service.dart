import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/day_trade.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/margin_call.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/portfolio_alert.dart';
import 'package:robinhood_options_mobile/model/unified_account.dart';
import 'package:robinhood_options_mobile/model/wash_sale_record.dart';
import 'package:robinhood_options_mobile/model/custom_alert.dart';
import 'package:robinhood_options_mobile/model/dividend_payment_event.dart';
import 'package:robinhood_options_mobile/model/earnings_calendar_event.dart';
import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';
import 'package:robinhood_options_mobile/model/volatility_cone_model.dart';
import 'package:robinhood_options_mobile/model/iv_surface_model.dart';
import 'package:robinhood_options_mobile/model/delta_neutral_model.dart';
import 'package:robinhood_options_mobile/model/risk_circuit_breaker_config.dart';
import 'package:robinhood_options_mobile/model/automated_drip_config.dart';
import 'package:robinhood_options_mobile/model/zero_dte_squeeze_radar_model.dart';
import 'package:robinhood_options_mobile/model/news_intelligence.dart';
import 'package:robinhood_options_mobile/model/congress_trade.dart';
import 'package:robinhood_options_mobile/model/sec_disclosure.dart';
import 'package:robinhood_options_mobile/model/risk_copilot_model.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/futures_margin_risk_service.dart';
import 'package:robinhood_options_mobile/services/macro_event_blackout_service.dart';
import 'package:robinhood_options_mobile/services/pairs_trading_service.dart';
import 'package:robinhood_options_mobile/services/pin_cliff_simulator_service.dart';
import 'package:robinhood_options_mobile/services/risk_copilot_service.dart';
import 'package:robinhood_options_mobile/services/smart_money_convergence_service.dart';
import 'package:robinhood_options_mobile/services/tax_optimization_service.dart';

/// Builds the Action Center feed: the ranked list of things worth acting on
/// today.
///
/// Every rule degrades gracefully. Analytics-derived alerts are skipped when
/// [analytics] is null (the metrics have not been computed yet), so the Overview
/// can render immediately from the position stores alone.
class PortfolioAlertService {
  static final _currency = NumberFormat.simpleCurrency(decimalDigits: 0);
  static final _percent = NumberFormat.percentPattern()
    ..maximumFractionDigits = 1;
  static final _compact = NumberFormat.compact();

  /// Formats a number with compact notation (e.g., 1.2M, 500K).
  static String _compactNumber(double val) => _compact.format(val);

  /// Weight above which a single holding is called out as concentrated.
  static const _concentrationWarning = 0.20;
  static const _concentrationCritical = 0.30;

  /// Cash weight above which the portfolio is flagged as under-deployed.
  static const _highCashWeight = 0.30;

  /// Daily move that makes a position worth surfacing on its own.
  static const _notableDailyMove = 0.05;

  /// Minimum contract volume required for options unusual volume evaluation.
  static const _minOptionVolumeThreshold = 500;

  static List<PortfolioAlert> buildAlerts({
    required List<InstrumentPosition> instrumentPositions,
    required List<OptionAggregatePosition> optionPositions,
    Account? account,
    double? totalEquity,
    Map<String, dynamic>? analytics,
    String benchmarkSymbol = 'SPY',
    DayTradeSummary? dayTradeSummary,
    UnifiedAccount? unifiedAccount,
    List<MarginCall>? marginCalls,
    List<WashSaleRecord>? washSales,
    RiskCircuitBreakerConfig? riskCircuitBreakerConfig,
    AutomatedDripConfig? automatedDripConfig,
    List<ZeroDteSqueezeRadarResult>? squeezeRadarResults,
    List<EarningsCalendarEvent>? earningsCalendarEvents,
    List<EarningsIvCrushAnalysis>? earningsCrushAnalyses,
    List<VolatilityConeAnalysis>? volatilityConeAnalyses,
    List<IvSurfaceAnalysis>? ivSurfaceAnalyses,
    List<DeltaNeutralAnalysis>? deltaNeutralAnalyses,
    List<dynamic>? dividendItems,
    List<DividendPaymentEvent>? dividendEvents,
    List<NewsIntelligence>? newsIntelligence,
    Map<String, NewsIntelligence>? newsIntelligenceBySymbol,
    List<CongressTrade>? congressTrades,
    List<SecDisclosure>? secDisclosures,
    Map<String, SecDisclosureSnapshot>? secDisclosuresBySymbol,
    double? dayPnL,
    double? dayPnLPercent,
    RiskCopilotReport? riskCopilotReport,
    MacroBlackoutResult? macroBlackoutResult,
    List<SmartMoneyConvergenceResult>? smartMoneyDivergences,
    List<dynamic>? futuresPositions,
    bool showBalances = true,
    DateTime? now,
  }) {
    final alerts = <PortfolioAlert>[];
    final effectiveNow = now ?? DateTime.now();

    alerts.addAll(
        _circuitBreakerAlerts(riskCircuitBreakerConfig, dayPnL, dayPnLPercent));
    alerts.addAll(_futuresMarginAlerts(futuresPositions, account: account));
    alerts.addAll(_macroCatalystAlerts(macroBlackoutResult));
    alerts.addAll(_smartMoneyDivergenceAlerts(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
      divergences: smartMoneyDivergences,
    ));
    final copilotReport = riskCopilotReport ??
        ((instrumentPositions.isNotEmpty || optionPositions.isNotEmpty)
            ? RiskCopilotService.evaluateRiskReport(
                instrumentPositions: instrumentPositions,
                optionPositions: optionPositions,
                totalEquity: totalEquity,
                earningsCalendarEvents: earningsCalendarEvents,
                earningsCrushAnalyses: earningsCrushAnalyses,
                deltaNeutralAnalyses: deltaNeutralAnalyses,
                now: effectiveNow,
              )
            : null);
    alerts.addAll(_riskCopilotAlerts(copilotReport));
    alerts.addAll(_zeroDteSqueezeAlerts(squeezeRadarResults));
    alerts.addAll(_optionExpirationAlerts(
      optionPositions,
      effectiveNow,
      account: account,
      unifiedAccount: unifiedAccount,
      dividendEvents: dividendEvents,
      showBalances: showBalances,
    ));
    alerts.addAll(_earningsCalendarAlerts(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
      earningsCalendarEvents: earningsCalendarEvents,
      earningsCrushAnalyses: earningsCrushAnalyses,
      now: effectiveNow,
    ));
    alerts.addAll(_dividendAlerts(
      instrumentPositions: instrumentPositions,
      dividendItems: dividendItems,
      dividendEvents: dividendEvents,
      now: effectiveNow,
    ));
    alerts.addAll(_newsAlerts(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
      newsIntelligence: newsIntelligence,
      newsIntelligenceBySymbol: newsIntelligenceBySymbol,
    ));
    alerts.addAll(_congressTradingAlerts(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
      congressTrades: congressTrades,
      now: effectiveNow,
    ));
    alerts.addAll(_secDisclosureAlerts(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
      secDisclosures: secDisclosures,
      secDisclosuresBySymbol: secDisclosuresBySymbol,
      now: effectiveNow,
    ));
    alerts.addAll(_earningsCrushAlerts(earningsCrushAnalyses));
    alerts.addAll(_volatilityConeAlerts(volatilityConeAnalyses));
    alerts.addAll(_ivSurfaceAlerts(ivSurfaceAnalyses));
    alerts.addAll(_deltaNeutralAlerts(deltaNeutralAnalyses));
    alerts.addAll(_dripAlerts(automatedDripConfig));
    alerts.addAll(
        _marginHealthAlerts(account, unifiedAccount, totalEquity, marginCalls));
    alerts.addAll(_pdtAlerts(account, totalEquity, dayTradeSummary));
    final isPaper = account?.type == 'Paper Account' ||
        account?.accountNumber == 'paper_account' ||
        (account?.url.contains('paper') ?? false);
    if (!isPaper) {
      alerts.addAll(_taxAlerts(
        instrumentPositions,
        optionPositions,
        washSales,
        effectiveNow,
      ));
    }
    final isAccountToolsEnabled =
        FeatureAccessService.instance.isFeatureEnabled(
      FeatureBundle.accountTools,
    );
    alerts.addAll(_concentrationAlerts(
      instrumentPositions,
      optionPositions,
      isAccountToolsEnabled: isAccountToolsEnabled,
    ));
    alerts.addAll(_cashAlerts(account, totalEquity));
    alerts.addAll(_unusualActivityAlerts(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
    ));
    alerts.addAll(_moverAlerts(instrumentPositions));
    if (analytics != null && analytics.isNotEmpty) {
      alerts.addAll(_analyticsAlerts(analytics, benchmarkSymbol));
    }

    alerts.sort((a, b) => a.severity.index.compareTo(b.severity.index));
    return alerts;
  }

  static List<PortfolioAlert> _smartMoneyDivergenceAlerts({
    required List<InstrumentPosition> instrumentPositions,
    required List<OptionAggregatePosition> optionPositions,
    List<SmartMoneyConvergenceResult>? divergences,
  }) {
    if (divergences == null || divergences.isEmpty) return const [];
    final heldSymbols = <String>{
      for (final p in instrumentPositions)
        if ((p.quantity ?? 0) > 0 && p.instrumentObj?.symbol != null)
          p.instrumentObj!.symbol.toUpperCase(),
      for (final o in optionPositions)
        if ((o.quantity ?? 0) > 0) o.symbol.toUpperCase(),
    };
    if (heldSymbols.isEmpty) return const [];

    final alerts = <PortfolioAlert>[];
    for (final div in divergences) {
      if (!div.hasMultiSignalConvergence ||
          !heldSymbols.contains(div.symbol.toUpperCase())) {
        continue;
      }
      if (div.quadrant == PositioningQuadrant.retailExitDivergence) {
        alerts.add(
          PortfolioAlert(
            id: 'smart-money-exit-${div.symbol}',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.hub_outlined,
            title: '${div.symbol}: Smart Money Distribution vs. Retail Buying',
            detail:
                '${div.alignedDatasetCount} institutional datasets show distribution '
                '(Conv ${div.convergenceScore}/100) while retail flow is net positive.',
            target: PortfolioAlertTarget.insights,
            symbol: div.symbol,
            category: 'Smart Money',
            actionLabel: 'Inspect Flow',
          ),
        );
      } else if (div.quadrant == PositioningQuadrant.smartMoneyAccumulation) {
        alerts.add(
          PortfolioAlert(
            id: 'smart-money-accum-${div.symbol}',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.hub_outlined,
            title: '${div.symbol}: Multi-Signal Institutional Accumulation',
            detail:
                '${div.alignedDatasetCount} institutional datasets aligned bullish '
                '(Conv ${div.convergenceScore}/100) while retail flow is net selling.',
            target: PortfolioAlertTarget.insights,
            symbol: div.symbol,
            category: 'Smart Money',
            actionLabel: 'Inspect Flow',
          ),
        );
      }
    }
    return alerts;
  }

  static List<PortfolioAlert> _macroCatalystAlerts(
      MacroBlackoutResult? result) {
    final event = result?.highlightEvent;
    if (result == null ||
        event == null ||
        (!result.isBlackoutActive && !result.isApproaching)) {
      return const [];
    }
    final isBlocked = result.isBlackoutActive;
    final countdown = result.countdownLabel;
    return [
      PortfolioAlert(
        id: 'macro-catalyst-${event.type.name}-${event.scheduledAtUtc.millisecondsSinceEpoch}',
        severity: isBlocked
            ? PortfolioAlertSeverity.warning
            : PortfolioAlertSeverity.info,
        icon: isBlocked ? Icons.shield_outlined : Icons.schedule_rounded,
        title: isBlocked
            ? 'Macro Blackout Active: ${event.type.code}'
            : 'Upcoming Tier-1 Catalyst: ${event.type.code}'
                '${countdown.isNotEmpty ? " ($countdown)" : ""}',
        detail:
            '${event.label} at ${event.easternTimeLabel}. Source: ${result.provenanceLabel}.',
        target: PortfolioAlertTarget.risk,
        category: 'Macro',
        actionLabel: 'Macro Radar',
      ),
    ];
  }

  static List<PortfolioAlert> _futuresMarginAlerts(
    List<dynamic>? futuresPositions, {
    Account? account,
  }) {
    if (futuresPositions == null || futuresPositions.isEmpty) {
      return const [];
    }
    final equity = account?.buyingPower ?? account?.portfolioCash;
    final risk = FuturesMarginRiskService.calculatePortfolioRisk(
      futuresPositions,
      availableEquity: equity,
    );
    if (!risk.hasAvailableEquity || risk.alerts.isEmpty) {
      return const [];
    }
    return [
      for (final alert in risk.alerts)
        PortfolioAlert(
          id: 'futures_margin_${alert.severity.name}',
          title: alert.title,
          detail: alert.message,
          severity: alert.severity == FuturesMarginHealthStatus.marginCallRisk
              ? PortfolioAlertSeverity.critical
              : PortfolioAlertSeverity.warning,
          category: 'Risk',
          target: PortfolioAlertTarget.risk,
          actionLabel: 'View Risk',
          icon: Icons.warning_amber_rounded,
        ),
    ];
  }

  static List<PortfolioAlert> _circuitBreakerAlerts(
    RiskCircuitBreakerConfig? config,
    double? dayPnL,
    double? dayPnLPercent,
  ) {
    final alerts = <PortfolioAlert>[];
    if (config == null || !config.enabled) return alerts;

    if (config.isInCoolingOff) {
      final rem = config.remainingCoolingOff;
      final remStr = rem != null ? '${rem.inMinutes}m remaining' : 'active';
      alerts.add(
        PortfolioAlert(
          id: 'risk-circuit-breaker-cooling-off',
          severity: PortfolioAlertSeverity.critical,
          icon: Icons.shield_outlined,
          title: 'Trading Suspended ($remStr)',
          detail: config.tripReason ??
              'Risk circuit breaker cooling-off period active. Orders are temporarily blocked to protect capital.',
          target: PortfolioAlertTarget.risk,
          category: 'Risk',
          actionLabel: 'Risk Controls',
        ),
      );
    } else if (config.isTripped) {
      alerts.add(
        PortfolioAlert(
          id: 'risk-circuit-breaker-tripped',
          severity: PortfolioAlertSeverity.critical,
          icon: Icons.shield_outlined,
          title: 'Circuit Breaker Tripped',
          detail: config.tripReason ??
              'Trading execution locked by autonomous risk guardrails.',
          target: PortfolioAlertTarget.risk,
          category: 'Risk',
          actionLabel: 'Risk Controls',
        ),
      );
    } else if (dayPnL != null &&
        dayPnL < 0 &&
        config.maxDailyLossAmount != null &&
        config.maxDailyLossAmount! > 0) {
      final loss = dayPnL.abs();
      final ratio = loss / config.maxDailyLossAmount!;
      if (ratio >= 0.8) {
        alerts.add(
          PortfolioAlert(
            id: 'risk-circuit-breaker-near-daily-loss',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.warning_amber_rounded,
            title:
                'Approaching Daily Loss Limit (${(ratio * 100).toStringAsFixed(0)}%)',
            detail:
                'Current day loss of -\$${loss.toStringAsFixed(2)} is near your \$${config.maxDailyLossAmount!.toStringAsFixed(2)} circuit breaker threshold.',
            metric: '-\$${loss.toStringAsFixed(0)}',
            target: PortfolioAlertTarget.risk,
            category: 'Risk',
            actionLabel: 'Risk Controls',
          ),
        );
      }
    }

    // Behavioral Tilt & Overtrading alerts
    if (!config.isExecutionBlocked && config.enableTiltSafeguards) {
      // 1. Approaching rapid cancel/replace loop limit
      if (config.maxRapidCancels != null && config.maxRapidCancels! > 1) {
        final activeCancels = config.activeRapidCancelCount;
        if (activeCancels >= config.maxRapidCancels! - 1 && activeCancels > 0) {
          alerts.add(
            PortfolioAlert(
              id: 'risk-tilt-rapid-cancels-near',
              severity: PortfolioAlertSeverity.warning,
              icon: Icons.warning_amber_rounded,
              title:
                  'Approaching Rapid Cancel Limit ($activeCancels/${config.maxRapidCancels})',
              detail:
                  'Frequent order cancellations detected in the last ${config.rapidCancelWindowMinutes}m. Slow down execution to prevent automated cooling-off suspension.',
              metric: '$activeCancels/${config.maxRapidCancels}',
              target: PortfolioAlertTarget.risk,
              category: 'Risk',
              actionLabel: 'Risk Controls',
            ),
          );
        }
      }

      // 2. Elevated tilt risk from consecutive losses
      if (config.currentConsecutiveLosses >= 2 &&
          config.baselineTradeSize != null) {
        alerts.add(
          PortfolioAlert(
            id: 'risk-tilt-revenge-trading-risk',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.psychology_outlined,
            title:
                'Elevated Tilt Risk (${config.currentConsecutiveLosses} Losses)',
            detail:
                'Maintain disciplined position sizing (\$${config.baselineTradeSize!.toStringAsFixed(0)} baseline). Avoid sizing up to recover losses.',
            metric: '${config.currentConsecutiveLosses}L',
            target: PortfolioAlertTarget.insights,
            category: 'Risk',
            actionLabel: 'Trading Coach',
          ),
        );
      }
    }

    return alerts;
  }

  static List<PortfolioAlert> _marginHealthAlerts(
    Account? account,
    UnifiedAccount? unifiedAccount,
    double? totalEquity, [
    List<MarginCall>? marginCalls,
  ]) {
    final alerts = <PortfolioAlert>[];

    // Surface discrete margin call demands first if present
    if (marginCalls != null && marginCalls.any((c) => c.isOpen)) {
      for (final call in marginCalls.where((c) => c.isOpen)) {
        final dueStr = call.formattedDueDate != null
            ? ' due ${call.formattedDueDate}'
            : '';
        alerts.add(
          PortfolioAlert(
            id: 'margin-call-${call.id}',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.error_rounded,
            title: '${call.displayType} active (${call.formattedAmount})',
            detail:
                'Immediate deposit or liquidation required$dueStr. ${call.reason ?? call.description ?? "Deposit cash or sell marginable positions to meet margin requirement."}',
            metric: call.formattedAmount,
            target: PortfolioAlertTarget.risk,
            category: 'Margin',
            actionLabel: 'Margin Health',
            payload: call,
          ),
        );
      }
    }

    if (unifiedAccount == null && account == null) return alerts;

    final marginHealth = unifiedAccount?.marginHealth;
    final borrowed =
        marginHealth?.borrowedAmount ?? account?.settledAmountBorrowed ?? 0.0;

    // Only accounts utilizing borrowed margin require margin health buffer alerts
    if (borrowed <= 0.001) return alerts;

    if (marginHealth != null) {
      if ((marginHealth.status == MarginHealthStatus.marginCall ||
              marginHealth.marginCallAmount > 0) &&
          alerts.isEmpty) {
        final deficitAmt = marginHealth.marginCallAmount > 0
            ? marginHealth.marginCallAmount
            : borrowed;
        alerts.add(
          PortfolioAlert(
            id: 'margin-call-deficit',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.error_rounded,
            title: 'Margin call active (${_currency.format(deficitAmt)})',
            detail:
                'Immediate deposit or position liquidation is required to meet margin maintenance.',
            metric: _currency.format(deficitAmt),
            target: PortfolioAlertTarget.risk,
            category: 'Margin',
            actionLabel: 'Margin Health',
            payload: marginHealth,
          ),
        );
      } else if (marginHealth.status == MarginHealthStatus.critical ||
          marginHealth.marginBufferPercentage < 0.10) {
        alerts.add(
          PortfolioAlert(
            id: 'margin-buffer-critical',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.warning_amber_rounded,
            title:
                'Critical margin buffer (${_percent.format(marginHealth.marginBufferPercentage)})',
            detail:
                'Only ${_currency.format(marginHealth.marginBuffer)} buffer remains before maintenance liquidation triggers.',
            metric: _percent.format(marginHealth.marginBufferPercentage),
            target: PortfolioAlertTarget.risk,
            category: 'Margin',
            actionLabel: 'Margin Health',
            payload: marginHealth,
          ),
        );
      } else if (marginHealth.status == MarginHealthStatus.warning ||
          marginHealth.marginBufferPercentage < 0.25) {
        alerts.add(
          PortfolioAlert(
            id: 'margin-buffer-warning',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.info_outline_rounded,
            title:
                'Low margin buffer (${_percent.format(marginHealth.marginBufferPercentage)})',
            detail:
                'Margin buffer is ${_currency.format(marginHealth.marginBuffer)}. Market pullbacks could trigger a margin call.',
            metric: _percent.format(marginHealth.marginBufferPercentage),
            target: PortfolioAlertTarget.risk,
            category: 'Margin',
            actionLabel: 'Margin Health',
            payload: marginHealth,
          ),
        );
      }
    }
    return alerts;
  }

  static List<PortfolioAlert> _pdtAlerts(
    Account? account,
    double? totalEquity,
    DayTradeSummary? dayTradeSummary,
  ) {
    if (account == null) return const [];
    final isCash = account.type.toLowerCase().contains('cash');
    if (isCash) return const [];

    final equity = totalEquity ?? account.portfolioCash ?? 0.0;
    if (equity >= 25000.0) return const [];

    if (account.markedPatternDayTraderDate != null ||
        (dayTradeSummary != null &&
            dayTradeSummary.riskLevel == PdtRiskLevel.flagged)) {
      return [
        PortfolioAlert(
          id: 'pdt-flagged',
          severity: PortfolioAlertSeverity.critical,
          icon: Icons.gavel_outlined,
          title: 'Pattern Day Trader restriction active',
          detail:
              'Account is flagged as PDT with equity under \$25,000. Day trading is restricted.',
          metric: _currency.format(equity),
          target: PortfolioAlertTarget.risk,
          category: 'PDT',
          actionLabel: 'PDT Monitor',
          payload: dayTradeSummary,
        ),
      ];
    }

    if (dayTradeSummary != null) {
      if (dayTradeSummary.riskLevel == PdtRiskLevel.danger) {
        return [
          PortfolioAlert(
            id: 'pdt-limit-reached',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.warning_amber_rounded,
            title: 'PDT limit reached (0 remaining)',
            detail:
                'Executing another day trade will designate your account as a Pattern Day Trader under FINRA Rule 4210.',
            metric: '${dayTradeSummary.activeDayTradeCount} / 3 used',
            target: PortfolioAlertTarget.risk,
            category: 'PDT',
            actionLabel: 'PDT Monitor',
            payload: dayTradeSummary,
          ),
        ];
      } else if (dayTradeSummary.riskLevel == PdtRiskLevel.warning) {
        return [
          PortfolioAlert(
            id: 'pdt-warning',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.shield_outlined,
            title: '1 day trade remaining',
            detail:
                'You have 1 day trade available before reaching the FINRA PDT threshold.',
            metric: '${dayTradeSummary.activeDayTradeCount} / 3 used',
            target: PortfolioAlertTarget.risk,
            category: 'PDT',
            actionLabel: 'PDT Monitor',
            payload: dayTradeSummary,
          ),
        ];
      }
    }

    return const [];
  }

  static List<PortfolioAlert> _taxAlerts(
    List<InstrumentPosition> instrumentPositions,
    List<OptionAggregatePosition> optionPositions, [
    List<WashSaleRecord>? washSales,
    DateTime? now,
  ]) {
    final effectiveNow = now ?? DateTime.now();
    final alerts = <PortfolioAlert>[];

    // 1. Wash Sale Disallowed loss alert (Critical)
    if (washSales != null) {
      final permanentIra =
          washSales.where((w) => w.isPermanentIraDisallowance).toList();
      if (permanentIra.isNotEmpty) {
        final totalPermanent = permanentIra.fold<double>(
            0.0, (sum, w) => sum + (w.disallowedLoss ?? w.realizedLoss.abs()));
        final symbols = permanentIra.map((w) => w.symbol).toSet().toList();
        alerts.add(
          PortfolioAlert(
            id: 'wash-sale-permanent-ira',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.error_outline,
            title:
                '${permanentIra.length} Permanent IRA Wash ${permanentIra.length == 1 ? 'Sale' : 'Sales'}',
            detail:
                '${symbols.join(', ')} tax deduction permanently forfeited under IRS Rev. Rul. 2008-5. Basis cannot adjust in IRA.',
            metric: _currency.format(totalPermanent),
            target: PortfolioAlertTarget.taxes,
            category: 'Taxes',
            actionLabel: 'Review Wash Sales',
            symbol: symbols.isNotEmpty ? symbols.first : null,
            payload: permanentIra,
          ),
        );
      }

      final disallowed = washSales
          .where((w) => w.isDisallowed && !w.isPermanentIraDisallowance)
          .toList();
      if (disallowed.isNotEmpty) {
        final totalDisallowed = disallowed.fold<double>(
            0.0, (sum, w) => sum + (w.disallowedLoss ?? w.realizedLoss.abs()));
        final symbols = disallowed.map((w) => w.symbol).toSet().toList();
        alerts.add(
          PortfolioAlert(
            id: 'wash-sale-disallowed',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.warning_amber_rounded,
            title:
                '${disallowed.length} disallowed wash ${disallowed.length == 1 ? 'sale' : 'sales'}',
            detail:
                '${symbols.join(', ')} loss disallowed by IRS Rule 1091 and deferred to cost basis.',
            metric: _currency.format(totalDisallowed),
            target: PortfolioAlertTarget.taxes,
            category: 'Taxes',
            actionLabel: 'Tax Lots',
            symbol: symbols.isNotEmpty ? symbols.first : null,
            payload: disallowed,
          ),
        );
      }

      // 2. Active Wash Sale Window warning alert
      final activeWindows =
          washSales.where((w) => w.isWindowActive(effectiveNow)).toList();
      if (activeWindows.isNotEmpty) {
        final minDays = activeWindows
            .map((w) => w.getDaysRemaining(effectiveNow))
            .reduce(min);
        final symbols = activeWindows.map((w) => w.symbol).toSet().toList();
        alerts.add(
          PortfolioAlert(
            id: 'wash-sale-window',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.schedule,
            title:
                '${activeWindows.length} active wash sale ${activeWindows.length == 1 ? 'window' : 'windows'}',
            detail:
                'Avoid repurchasing ${symbols.join(', ')} to preserve tax loss deductions.',
            metric: '${minDays}d left',
            target: PortfolioAlertTarget.taxes,
            category: 'Taxes',
            actionLabel: 'Tax Lots',
            symbol: symbols.isNotEmpty ? symbols.first : null,
            payload: activeWindows,
          ),
        );
      }
    }

    final suggestions =
        TaxOptimizationService.calculateTaxHarvestingOpportunities(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
    );
    if (suggestions.isNotEmpty) {
      final totalLoss = suggestions.fold<double>(
          0, (sum, suggestion) => sum + suggestion.estimatedLoss);
      final urgency = TaxOptimizationService.getSeasonalityUrgency();

      // Match the existing card's smart-visibility thresholds so the Action
      // Center and the Taxes section never disagree about whether there is an
      // opportunity worth mentioning.
      final threshold = urgency > 0 ? -100.0 : -1000.0;
      if (totalLoss <= threshold) {
        alerts.add(
          PortfolioAlert(
            id: 'tax-loss-harvesting',
            severity: urgency == 2
                ? PortfolioAlertSeverity.critical
                : PortfolioAlertSeverity.warning,
            icon: Icons.savings_outlined,
            title: '${suggestions.length} tax-loss '
                '${suggestions.length == 1 ? 'opportunity' : 'opportunities'}',
            detail: urgency > 0
                ? 'Harvest before year-end to offset realized gains.'
                : 'Harvestable losses detected across your holdings.',
            metric: _currency.format(totalLoss.abs()),
            target: PortfolioAlertTarget.taxes,
            category: 'Taxes',
            actionLabel: 'Harvest Loss',
            symbol: suggestions.isNotEmpty ? suggestions.first.symbol : null,
            payload: suggestions,
          ),
        );
      }
    }

    // 4. Capital Gains: Approaching Long-Term preferential rate alert
    final capitalGains = TaxOptimizationService.analyzeCapitalGains(
      instrumentPositions: instrumentPositions,
      optionPositions: optionPositions,
    );
    if (capitalGains.approachingLongTermPositions.isNotEmpty) {
      final topApproaching = capitalGains.approachingLongTermPositions.first;
      final totalSavings = capitalGains.potentialTaxSavingsFromHolding;
      if (totalSavings >= 25.0) {
        alerts.add(
          PortfolioAlert(
            id: 'capital-gains-approaching',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.timer_outlined,
            title: '${capitalGains.approachingLongTermPositions.length} '
                '${capitalGains.approachingLongTermPositions.length == 1 ? 'position' : 'positions'} nearing Long-Term status',
            detail:
                'Hold ${topApproaching.symbol} for ${topApproaching.daysUntilLongTerm}d to unlock preferential long-term capital gains tax rates.',
            metric: '+${_currency.format(totalSavings)} savings',
            target: PortfolioAlertTarget.taxes,
            category: 'Taxes',
            actionLabel: 'Tax Lots',
            symbol: topApproaching.symbol,
            payload: topApproaching,
          ),
        );
      }
    }

    return alerts;
  }

  static List<PortfolioAlert> _concentrationAlerts(
    List<InstrumentPosition> instrumentPositions,
    List<OptionAggregatePosition> optionPositions, {
    bool isAccountToolsEnabled = true,
  }) {
    final weights = <String, double>{};
    for (final position in instrumentPositions) {
      final symbol = position.instrumentObj?.symbol;
      if (symbol == null || position.marketValue <= 0) continue;
      weights[symbol] = (weights[symbol] ?? 0) + position.marketValue;
    }
    for (final position in optionPositions) {
      if (position.marketValue <= 0) continue;
      weights[position.symbol] =
          (weights[position.symbol] ?? 0) + position.marketValue;
    }
    if (weights.isEmpty) return const [];

    final total = weights.values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return const [];

    final ranked = weights.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final topWeight = ranked.first.value / total;
    if (topWeight < _concentrationWarning) return const [];

    final topSymbol = ranked.first.key;
    return [
      PortfolioAlert(
        id: 'concentration-$topSymbol',
        severity: topWeight >= _concentrationCritical
            ? PortfolioAlertSeverity.critical
            : PortfolioAlertSeverity.warning,
        icon: Icons.pie_chart_outline,
        title: 'Concentration risk in $topSymbol',
        detail: 'A single holding drives an outsized share of your returns.',
        metric: _percent.format(topWeight),
        target: isAccountToolsEnabled
            ? PortfolioAlertTarget.rebalance
            : PortfolioAlertTarget.instrument,
        category: 'Allocation',
        actionLabel: isAccountToolsEnabled ? 'Rebalance' : 'View $topSymbol',
        symbol: topSymbol,
        payload: {
          'symbol': topSymbol,
          'weight': topWeight,
        },
      ),
    ];
  }

  static List<PortfolioAlert> _cashAlerts(
      Account? account, double? totalEquity) {
    final cash = account?.portfolioCash;
    if (cash == null || totalEquity == null || totalEquity <= 0) {
      return const [];
    }

    final weight = cash / totalEquity;
    if (weight < _highCashWeight) return const [];

    return [
      PortfolioAlert(
        id: 'high-cash',
        severity: PortfolioAlertSeverity.info,
        icon: Icons.account_balance_wallet_outlined,
        title: '${_percent.format(weight)} of assets in cash',
        detail: 'Uninvested cash is not tracking the market. Rebalance?',
        metric: _currency.format(cash),
        target: PortfolioAlertTarget.search,
        category: 'Allocation',
        actionLabel: 'Deploy Cash',
        payload: cash,
      ),
    ];
  }

  static List<PortfolioAlert> _moverAlerts(
      List<InstrumentPosition> instrumentPositions) {
    final movers = instrumentPositions
        .where((position) =>
            position.instrumentObj?.quoteObj?.adjustedPreviousClose != null &&
            position.marketValue > 0 &&
            position.gainLossPercentToday.abs() >= _notableDailyMove)
        .toList()
      ..sort((a, b) => b.gainLossToday.abs().compareTo(a.gainLossToday.abs()));

    if (movers.isEmpty) return const [];

    final mover = movers.first;
    final isGain = mover.gainLossToday >= 0;
    final sym = mover.instrumentObj!.symbol;
    return [
      PortfolioAlert(
        id: 'mover-$sym',
        severity: isGain
            ? PortfolioAlertSeverity.positive
            : PortfolioAlertSeverity.warning,
        icon: isGain ? Icons.trending_up : Icons.trending_down,
        title: '$sym ${isGain ? 'moved up' : 'fell'} '
            '${_percent.format(mover.gainLossPercentToday.abs())} today',
        detail: isGain
            ? 'Your largest contributor to today\'s gain.'
            : 'Your largest detractor from today\'s return.',
        metric: _currency.format(mover.gainLossToday),
        target: PortfolioAlertTarget.positions,
        category: 'Movers',
        actionLabel: 'View $sym',
        symbol: sym,
        payload: mover,
      ),
    ];
  }

  static List<PortfolioAlert> _analyticsAlerts(
      Map<String, dynamic> analytics, String benchmarkSymbol) {
    final alerts = <PortfolioAlert>[];

    final excessReturn = analytics['excessReturn'] as double?;
    if (excessReturn != null && excessReturn.abs() >= 0.02) {
      final trailing = excessReturn < 0;
      alerts.add(PortfolioAlert(
        id: 'benchmark-delta',
        severity: trailing
            ? PortfolioAlertSeverity.warning
            : PortfolioAlertSeverity.positive,
        icon: trailing ? Icons.south_east : Icons.north_east,
        title: '${trailing ? 'Trailing' : 'Beating'} $benchmarkSymbol by '
            '${_percent.format(excessReturn.abs())}',
        detail: trailing
            ? 'Review which positions are dragging on relative return.'
            : 'Your allocation is outperforming the benchmark.',
        target: PortfolioAlertTarget.performance,
        category: 'Performance',
        actionLabel: 'Performance',
      ));
    }

    final currentDrawdown = analytics['currentDrawdown'] as double?;
    if (currentDrawdown != null && currentDrawdown.abs() >= 0.10) {
      alerts.add(PortfolioAlert(
        id: 'drawdown',
        severity: currentDrawdown.abs() >= 0.20
            ? PortfolioAlertSeverity.critical
            : PortfolioAlertSeverity.warning,
        icon: Icons.waterfall_chart,
        title: 'Down ${_percent.format(currentDrawdown.abs())} from peak',
        detail: 'The portfolio has not recovered its previous high.',
        target: PortfolioAlertTarget.risk,
        category: 'Performance',
        actionLabel: 'Risk Score',
      ));
    }

    final volatility = analytics['volatility'] as double?;
    final benchmarkVolatility = analytics['benchmarkVolatility'] as double?;
    if (volatility != null &&
        benchmarkVolatility != null &&
        benchmarkVolatility > 0 &&
        volatility / benchmarkVolatility >= 1.5) {
      alerts.add(PortfolioAlert(
        id: 'volatility',
        severity: PortfolioAlertSeverity.warning,
        icon: Icons.show_chart,
        title: 'Volatility is '
            '${(volatility / benchmarkVolatility).toStringAsFixed(1)}× '
            '$benchmarkSymbol',
        detail: 'Swings are materially wider than the benchmark.',
        metric: _percent.format(volatility),
        target: PortfolioAlertTarget.risk,
        category: 'Performance',
        actionLabel: 'Volatility',
      ));
    }

    return alerts;
  }

  static List<PortfolioAlert> _dripAlerts(AutomatedDripConfig? config) {
    final alerts = <PortfolioAlert>[];
    if (config == null || !config.enabled) return alerts;

    final recentExecuted =
        config.transactions.where((t) => t.status == 'executed').take(1);
    for (final tx in recentExecuted) {
      alerts.add(PortfolioAlert(
        id: 'drip_exec_${tx.id}',
        severity: PortfolioAlertSeverity.positive,
        icon: Icons.autorenew,
        title: 'DRIP Reinvested: ${tx.symbol}',
        detail:
            'Reinvested \$${tx.dividendAmount.toStringAsFixed(2)} for ${tx.sharesPurchased.toStringAsFixed(3)} shares at \$${tx.executionPrice.toStringAsFixed(2)}.',
        metric: '\$${tx.dividendAmount.toStringAsFixed(2)}',
        target: PortfolioAlertTarget.positions,
        category: 'Income',
        actionLabel: 'DRIP Setup',
        symbol: tx.symbol,
        payload: tx,
      ));
    }

    final recentHeld =
        config.transactions.where((t) => t.status == 'threshold_unmet').take(1);
    for (final tx in recentHeld) {
      alerts.add(PortfolioAlert(
        id: 'drip_held_${tx.id}',
        severity: PortfolioAlertSeverity.info,
        icon: Icons.hourglass_top_outlined,
        title: 'DRIP Paused: ${tx.symbol}',
        detail:
            'Price \$${tx.executionPrice.toStringAsFixed(2)} is above threshold (\$${tx.thresholdPrice?.toStringAsFixed(2) ?? 'Target'}). \$${tx.dividendAmount.toStringAsFixed(2)} held in cash.',
        metric: '\$${tx.dividendAmount.toStringAsFixed(2)}',
        target: PortfolioAlertTarget.rebalance,
        category: 'Income',
        actionLabel: 'DRIP Setup',
        symbol: tx.symbol,
        payload: tx,
      ));
    }

    return alerts;
  }

  static List<PortfolioAlert> _zeroDteSqueezeAlerts(
      List<ZeroDteSqueezeRadarResult>? results) {
    final alerts = <PortfolioAlert>[];
    if (results == null || results.isEmpty) return alerts;

    for (final radar in results) {
      if (radar.riskLevel == GammaSqueezeRiskLevel.extreme) {
        alerts.add(
          PortfolioAlert(
            id: 'squeeze_extreme_${radar.symbol}',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.bolt_rounded,
            title: '${radar.symbol} Critical 0DTE Squeeze Imminent',
            detail: radar.summary,
            metric: '${radar.squeezeProbability.toStringAsFixed(0)}%',
            target: PortfolioAlertTarget.zeroDteRadar,
            symbol: radar.symbol,
            category: '0DTE Squeeze',
            actionLabel: 'Analyze Radar',
            payload: {'symbol': radar.symbol, 'result': radar},
          ),
        );
      } else if (radar.riskLevel == GammaSqueezeRiskLevel.high) {
        alerts.add(
          PortfolioAlert(
            id: 'squeeze_high_${radar.symbol}',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.radar_rounded,
            title: '${radar.symbol} High Gamma Squeeze Probability',
            detail: radar.summary,
            metric: '${radar.squeezeProbability.toStringAsFixed(0)}%',
            target: PortfolioAlertTarget.zeroDteRadar,
            symbol: radar.symbol,
            category: '0DTE Squeeze',
            actionLabel: 'Analyze Radar',
            payload: {'symbol': radar.symbol, 'result': radar},
          ),
        );
      }
    }
    return alerts;
  }

  static List<PortfolioAlert> _earningsCrushAlerts(
      List<EarningsIvCrushAnalysis>? analyses) {
    final alerts = <PortfolioAlert>[];
    if (analyses == null || analyses.isEmpty) return alerts;

    for (final analysis in analyses) {
      final summary = analysis.summary;
      final days = analysis.daysToEarnings;
      final countdown = days != null ? ' in $days days' : '';

      if (summary.riskTier == EarningsIvCrushRiskTier.extreme) {
        alerts.add(
          PortfolioAlert(
            id: 'earnings_crush_extreme_${analysis.symbol}',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.compress_rounded,
            title: '${analysis.symbol} Extreme IV Crush Risk$countdown',
            detail:
                'Options pricing implies a ±${summary.averageImpliedMovePct}% move vs. historical actual of ±${summary.averageActualMovePct}%. Historical post-earnings IV drops ${summary.averageIvCrushPct}%. Protect long unhedged options.',
            metric: '${summary.crushProbabilityScore.toStringAsFixed(0)}%',
            target: PortfolioAlertTarget.earningsIvCrush,
            symbol: analysis.symbol,
            category: 'Earnings',
            actionLabel: 'IV Crush Analysis',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      } else if (summary.riskTier == EarningsIvCrushRiskTier.high) {
        alerts.add(
          PortfolioAlert(
            id: 'earnings_crush_high_${analysis.symbol}',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.event_note_rounded,
            title: '${analysis.symbol} Elevated Earnings IV Crush$countdown',
            detail:
                'Options historically overpriced in ${summary.overpricingRatePct}% of past quarters. Historical seller win rate favors straddle/condor selling over unhedged buying.',
            metric: '${summary.crushProbabilityScore.toStringAsFixed(0)}%',
            target: PortfolioAlertTarget.earningsIvCrush,
            symbol: analysis.symbol,
            category: 'Earnings',
            actionLabel: 'IV Crush Analysis',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      }
    }
    return alerts;
  }

  /// Evaluates a SmartAlertRule against an EarningsIvCrushAnalysis.
  static bool evaluateEarningsCrushAlert({
    required SmartAlertRule rule,
    required EarningsIvCrushAnalysis analysis,
  }) {
    if (rule.type != AlertType.earnings_iv_crush) return false;

    switch (rule.condition) {
      case AlertCondition.above_crush_probability:
      case AlertCondition.above:
        return analysis.summary.crushProbabilityScore >= rule.value;
      case AlertCondition.below:
        return analysis.summary.crushProbabilityScore <= rule.value;
      case AlertCondition.above_implied_move:
        return (analysis.straddleEstimate?.impliedMovePct ??
                analysis.summary.averageImpliedMovePct) >=
            rule.value;
      default:
        return analysis.summary.crushProbabilityScore >= rule.value;
    }
  }

  /// Generates Action Center alerts for upcoming earnings dates across portfolio holdings.
  static List<PortfolioAlert> _earningsCalendarAlerts({
    required List<InstrumentPosition> instrumentPositions,
    required List<OptionAggregatePosition> optionPositions,
    List<EarningsCalendarEvent>? earningsCalendarEvents,
    List<EarningsIvCrushAnalysis>? earningsCrushAnalyses,
    required DateTime now,
  }) {
    final alerts = <PortfolioAlert>[];
    final eventsBySymbol = <String, EarningsCalendarEvent>{};

    // 1. Incorporate explicitly supplied earnings calendar events
    if (earningsCalendarEvents != null) {
      for (final event in earningsCalendarEvents) {
        if (event.symbol.isNotEmpty) {
          eventsBySymbol[event.symbol] = event;
        }
      }
    }

    // 2. Scan equity positions for attached earnings objects
    for (final pos in instrumentPositions) {
      final symbol = pos.instrumentObj?.symbol ?? '';
      if (symbol.isEmpty) continue;
      final shares = pos.quantity ?? 0.0;
      if (shares <= 0) continue;

      final earningsList = pos.instrumentObj?.earningsObj;
      if (earningsList != null && earningsList.isNotEmpty) {
        EarningsCalendarEvent? nextEvent;
        for (final item in earningsList) {
          if (item is Map) {
            try {
              final event = EarningsCalendarEvent.fromRobinhoodJson(
                item,
                defaultSymbol: symbol,
                sharesHeld: shares,
              );
              final days = event.daysUntil(now);
              if (days >= 0 && days <= 7) {
                if (nextEvent == null || days < nextEvent.daysUntil(now)) {
                  nextEvent = event;
                }
              }
            } catch (_) {}
          }
        }
        if (nextEvent != null) {
          final existing = eventsBySymbol[symbol];
          if (existing == null) {
            eventsBySymbol[symbol] = nextEvent;
          } else {
            eventsBySymbol[symbol] = existing.copyWith(
              sharesHeld: (existing.sharesHeld ?? 0.0) + shares,
            );
          }
        } else if (eventsBySymbol.containsKey(symbol)) {
          final existing = eventsBySymbol[symbol]!;
          eventsBySymbol[symbol] = existing.copyWith(
            sharesHeld: (existing.sharesHeld ?? 0.0) + shares,
          );
        }
      } else if (eventsBySymbol.containsKey(symbol)) {
        final existing = eventsBySymbol[symbol]!;
        eventsBySymbol[symbol] = existing.copyWith(
          sharesHeld: (existing.sharesHeld ?? 0.0) + shares,
        );
      }
    }

    // 3. Scan option positions for underlying earnings objects
    for (final pos in optionPositions) {
      final symbol = pos.symbol.isNotEmpty
          ? pos.symbol
          : (pos.optionInstrument?.chainSymbol ?? '');
      if (symbol.isEmpty) continue;
      final contracts = (pos.quantity ?? 0.0).round();
      if (contracts <= 0) continue;

      if (eventsBySymbol.containsKey(symbol)) {
        final existing = eventsBySymbol[symbol]!;
        eventsBySymbol[symbol] = existing.copyWith(
          contractsHeld: (existing.contractsHeld ?? 0) + contracts,
        );
      } else {
        final earningsList = pos.instrumentObj?.earningsObj;
        if (earningsList != null && earningsList.isNotEmpty) {
          EarningsCalendarEvent? nextEvent;
          for (final item in earningsList) {
            if (item is Map) {
              try {
                final event = EarningsCalendarEvent.fromRobinhoodJson(
                  item,
                  defaultSymbol: symbol,
                  contractsHeld: contracts,
                );
                final days = event.daysUntil(now);
                if (days >= 0 && days <= 7) {
                  if (nextEvent == null || days < nextEvent.daysUntil(now)) {
                    nextEvent = event;
                  }
                }
              } catch (_) {}
            }
          }
          if (nextEvent != null) {
            eventsBySymbol[symbol] = nextEvent;
          }
        }
      }
    }

    // 4. Fallback to next earnings dates from EarningsIvCrushAnalysis if not already populated
    if (earningsCrushAnalyses != null) {
      for (final analysis in earningsCrushAnalyses) {
        if (!eventsBySymbol.containsKey(analysis.symbol)) {
          final days = analysis.daysToEarnings;
          if (days != null && days >= 0 && days <= 7) {
            eventsBySymbol[analysis.symbol] = EarningsCalendarEvent(
              symbol: analysis.symbol,
              date: analysis.nextEarningsDate ?? now.add(Duration(days: days)),
              epsEstimate: analysis.quarters.isNotEmpty
                  ? analysis.quarters.first.epsEstimate
                  : null,
            );
          }
        }
      }
    }

    // 5. Generate action center alerts for upcoming reports
    for (final event in eventsBySymbol.values) {
      final days = event.daysUntil(now);
      if (days < 0 || days > 7) continue;

      final symbol = event.symbol;
      final timingDesc =
          event.timingDisplay.isNotEmpty ? ' (${event.timingDisplay})' : '';
      final timingDetail = event.timingDisplay.isNotEmpty
          ? ' ${event.timingDisplay.toLowerCase()}'
          : '';

      final List<String> holdings = [];
      if (event.sharesHeld != null && event.sharesHeld! > 0) {
        final sharesStr = event.sharesHeld!.toStringAsFixed(
            event.sharesHeld!.truncateToDouble() == event.sharesHeld ? 0 : 2);
        holdings.add('$sharesStr shares');
      }
      if (event.contractsHeld != null && event.contractsHeld! > 0) {
        holdings.add(
            '${event.contractsHeld} option contract${event.contractsHeld! > 1 ? 's' : ''}');
      }
      final holdingStr =
          holdings.isNotEmpty ? 'You hold ${holdings.join(' and ')}. ' : '';
      final estimateStr = event.epsEstimate != null
          ? ' (Consensus EPS: ${event.formattedEstimate})'
          : '';

      if (days == 0) {
        // 0 DTE: Reports Today
        alerts.add(PortfolioAlert(
          id: 'earnings-today-$symbol',
          severity: PortfolioAlertSeverity.critical,
          icon: Icons.campaign_rounded,
          title: '$symbol Reports Earnings Today$timingDesc',
          detail:
              '${holdingStr}Scheduled to announce earnings today$timingDetail$estimateStr. High binary risk of price gap and IV crush at the release.',
          metric: 'Today',
          target: PortfolioAlertTarget.earningsIvCrush,
          symbol: symbol,
          category: 'Earnings',
          actionLabel: 'IV Crush Analysis',
          payload: {'symbol': symbol, 'event': event},
        ));
      } else if (days == 1) {
        // 1 DTE: Reports Tomorrow
        alerts.add(PortfolioAlert(
          id: 'earnings-tomorrow-$symbol',
          severity: PortfolioAlertSeverity.warning,
          icon: Icons.event_note_rounded,
          title: '$symbol Reports Earnings Tomorrow$timingDesc',
          detail:
              '${holdingStr}Scheduled to report earnings tomorrow$timingDetail$estimateStr. Review unhedged exposure or consider delta-neutral and IV crush strategies.',
          metric: '1d',
          target: PortfolioAlertTarget.earningsIvCrush,
          symbol: symbol,
          category: 'Earnings',
          actionLabel: 'IV Crush Analysis',
          payload: {'symbol': symbol, 'event': event},
        ));
      } else {
        // 2 to 7 Days: Reporting Soon
        final dateStr = DateFormat.MMMd().format(event.date);
        alerts.add(PortfolioAlert(
          id: 'earnings-upcoming-$symbol-$days',
          severity: PortfolioAlertSeverity.info,
          icon: Icons.event_outlined,
          title: '$symbol Earnings in $days Days ($dateStr)',
          detail:
              '${holdingStr}Scheduled announcement on $dateStr$timingDetail$estimateStr. Volatility and options extrinsic value typically expand ahead of earnings.',
          metric: '${days}d',
          target: PortfolioAlertTarget.earningsIvCrush,
          symbol: symbol,
          category: 'Earnings',
          actionLabel: 'IV Crush Analysis',
          payload: {'symbol': symbol, 'event': event},
        ));
      }
    }

    return alerts;
  }

  /// Evaluates a SmartAlertRule against an EarningsCalendarEvent or days-to-earnings.
  static bool evaluateEarningsCalendarAlert({
    required SmartAlertRule rule,
    required EarningsCalendarEvent event,
    DateTime? now,
  }) {
    if (rule.type != AlertType.earnings_calendar) return false;
    final current = now ?? DateTime.now();
    final days = event.daysUntil(current);

    switch (rule.condition) {
      case AlertCondition.earnings_today:
        return days == 0;
      case AlertCondition.earnings_tomorrow:
        return days == 1;
      case AlertCondition.earnings_imminent:
        return days >= 0 && days <= (rule.value > 0 ? rule.value.round() : 3);
      case AlertCondition.days_until_earnings:
      case AlertCondition.below:
        return days >= 0 && days <= rule.value;
      case AlertCondition.above:
        return days >= rule.value;
      default:
        return days >= 0 && days <= rule.value;
    }
  }

  /// Generates Action Center alerts for upcoming ex-dividend dates and dividend payments.
  static List<PortfolioAlert> _dividendAlerts({
    required List<InstrumentPosition> instrumentPositions,
    List<dynamic>? dividendItems,
    List<DividendPaymentEvent>? dividendEvents,
    required DateTime now,
  }) {
    final alerts = <PortfolioAlert>[];
    final eventsBySymbol = <String, DividendPaymentEvent>{};

    // 1. Build map of held equity quantities by symbol
    final sharesBySymbol = <String, double>{};
    for (final pos in instrumentPositions) {
      final sym = pos.instrumentObj?.symbol ?? '';
      final shares = pos.quantity ?? 0.0;
      if (sym.isNotEmpty && shares > 0) {
        sharesBySymbol[sym] = (sharesBySymbol[sym] ?? 0.0) + shares;
      }
    }

    // 2. Ingest explicitly passed dividendEvents
    if (dividendEvents != null) {
      for (final event in dividendEvents) {
        if (event.symbol.isNotEmpty) {
          final heldShares = sharesBySymbol[event.symbol] ?? event.sharesHeld;
          eventsBySymbol[event.symbol] = event.copyWith(sharesHeld: heldShares);
        }
      }
    }

    // 3. Parse dividend items (from DividendStore / transactions)
    if (dividendItems != null) {
      for (final item in dividendItems) {
        if (item is Map) {
          try {
            final parsed = DividendPaymentEvent.fromDividendMap(item);
            final sym = parsed.symbol;
            if (sym.isEmpty) continue;

            final heldShares = sharesBySymbol[sym] ?? parsed.sharesHeld;
            final updated = parsed.copyWith(sharesHeld: heldShares);

            if (!eventsBySymbol.containsKey(sym)) {
              eventsBySymbol[sym] = updated;
            } else {
              final existing = eventsBySymbol[sym]!;
              final existingPayDays = existing.daysUntilPayable(now);
              final updatedPayDays = updated.daysUntilPayable(now);
              final existingExDays = existing.daysUntilExDividend(now);
              final updatedExDays = updated.daysUntilExDividend(now);

              bool shouldReplace = false;
              if (existingPayDays == null && updatedPayDays != null) {
                shouldReplace = true;
              } else if (updatedPayDays != null && existingPayDays != null) {
                if (updatedPayDays >= 0 &&
                    (existingPayDays < 0 || updatedPayDays < existingPayDays)) {
                  shouldReplace = true;
                }
              } else if (existingExDays == null && updatedExDays != null) {
                shouldReplace = true;
              } else if (updatedExDays != null && existingExDays != null) {
                if (updatedExDays >= 0 &&
                    (existingExDays < 0 || updatedExDays < existingExDays)) {
                  shouldReplace = true;
                }
              }

              if (shouldReplace) {
                eventsBySymbol[sym] = updated;
              }
            }
          } catch (_) {}
        }
      }
    }

    // 4. Generate Action Center alerts
    for (final entry in eventsBySymbol.entries) {
      final sym = entry.key;
      final event = entry.value;

      final shares = event.sharesHeld ?? sharesBySymbol[sym];
      final sharesStr = shares != null && shares > 0
          ? '${shares % 1 == 0 ? shares.toInt() : shares.toStringAsFixed(2)} shares'
          : null;

      final payoutAmount = event.amount ??
          (event.rate != null && shares != null && shares > 0
              ? event.rate! * shares
              : null);
      final payoutStr = payoutAmount != null
          ? '\$${payoutAmount.toStringAsFixed(2)}'
          : (event.formattedRate ?? '');

      // Ex-Dividend Date Reminders
      final exDays = event.daysUntilExDividend(now);
      if (exDays != null) {
        if (exDays == 0) {
          // 0 DTE: Ex-Dividend Today (Warning: Last chance to be eligible)
          final detailParts = <String>[];
          if (sharesStr != null) {
            detailParts.add(
                'Must hold $sharesStr before market close to receive upcoming dividend.');
          } else {
            detailParts.add('Must hold shares before market close to qualify.');
          }
          if (event.rate != null) {
            detailParts.add('Rate: ${event.formattedRate}.');
          }
          if (payoutAmount != null) {
            detailParts
                .add('Estimated payout: \$${payoutAmount.toStringAsFixed(2)}.');
          }

          alerts.add(PortfolioAlert(
            id: 'dividend_ex_date_today_$sym',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.event_available_outlined,
            title: '$sym Ex-Dividend Date Today',
            detail: detailParts.join(' '),
            metric: payoutAmount != null
                ? '\$${payoutAmount.toStringAsFixed(2)}'
                : 'Ex-Div Today',
            target: PortfolioAlertTarget.performance,
            symbol: sym,
            category: 'Dividends',
            actionLabel: 'View Dividends',
            payload: {'symbol': sym, 'event': event},
          ));
        } else if (exDays == 1) {
          // 1 DTE: Ex-Dividend Tomorrow
          alerts.add(PortfolioAlert(
            id: 'dividend_ex_date_tomorrow_$sym',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.event_outlined,
            title: '$sym Ex-Dividend Tomorrow',
            detail:
                'Ex-dividend date is tomorrow. Hold through today\'s close to qualify for the ${event.formattedRate ?? 'upcoming'} dividend.',
            metric: 'Tomorrow',
            target: PortfolioAlertTarget.performance,
            symbol: sym,
            category: 'Dividends',
            actionLabel: 'View Dividends',
            payload: {'symbol': sym, 'event': event},
          ));
        } else if (exDays >= 2 && exDays <= 7) {
          // 2-7 DTE: Upcoming Ex-Dividend
          final dateStr = DateFormat.MMMd().format(event.exDividendDate!);
          alerts.add(PortfolioAlert(
            id: 'dividend_ex_date_upcoming_${sym}_$exDays',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.date_range_outlined,
            title: '$sym Ex-Dividend in $exDays days',
            detail:
                'Ex-dividend date on $dateStr${event.formattedRate != null ? ' (${event.formattedRate})' : ''}. Hold shares to ensure dividend eligibility.',
            metric: '${exDays}d',
            target: PortfolioAlertTarget.performance,
            symbol: sym,
            category: 'Dividends',
            actionLabel: 'View Dividends',
            payload: {'symbol': sym, 'event': event},
          ));
        }
      }

      // Dividend Payment Date Reminders
      final payDays = event.daysUntilPayable(now);
      if (payDays != null) {
        if (payDays == 0) {
          // 0 DTE: Payable Today
          final isPaid = event.isPaid;
          final title = isPaid
              ? '$sym Dividend Paid ($payoutStr)'
              : '$sym Dividend Payable Today';
          final actionWord = isPaid ? 'credited' : 'payable today';
          final reinvestStr = event.isReinvested ? ' (DRIP enabled)' : '';

          alerts.add(PortfolioAlert(
            id: 'dividend_payable_today_$sym',
            severity: PortfolioAlertSeverity.positive,
            icon: Icons.payments_outlined,
            title: title,
            detail: sharesStr != null
                ? '$payoutStr $actionWord for your $sharesStr$reinvestStr.'
                : '$payoutStr $actionWord$reinvestStr.',
            metric: payoutStr,
            target: PortfolioAlertTarget.performance,
            symbol: sym,
            category: 'Dividends',
            actionLabel: 'View Dividends',
            payload: {'symbol': sym, 'event': event},
          ));
        } else if (payDays >= 1 && payDays <= 7) {
          // 1-7 DTE: Upcoming Scheduled Payment
          final dateStr = DateFormat.MMMd().format(event.payableDate!);
          alerts.add(PortfolioAlert(
            id: 'dividend_payable_upcoming_${sym}_$payDays',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.schedule_outlined,
            title: '$sym Dividend in $payDays ${payDays == 1 ? 'day' : 'days'}',
            detail:
                'Scheduled payout of $payoutStr on $dateStr${sharesStr != null ? ' for $sharesStr' : ''}.',
            metric: payoutStr,
            target: PortfolioAlertTarget.performance,
            symbol: sym,
            category: 'Dividends',
            actionLabel: 'View Dividends',
            payload: {'symbol': sym, 'event': event},
          ));
        } else if (payDays >= -2 && payDays < 0 && event.isPaid) {
          // Paid within last 48 hours
          alerts.add(PortfolioAlert(
            id: 'dividend_recently_paid_$sym',
            severity: PortfolioAlertSeverity.positive,
            icon: Icons.check_circle_outline,
            title: '$sym Dividend Paid ($payoutStr)',
            detail:
                '$payoutStr paid${sharesStr != null ? ' for your $sharesStr' : ''}${event.isReinvested ? ' (DRIP reinvested)' : ''}.',
            metric: payoutStr,
            target: PortfolioAlertTarget.performance,
            symbol: sym,
            category: 'Dividends',
            actionLabel: 'View Dividends',
            payload: {'symbol': sym, 'event': event},
          ));
        }
      }
    }

    return alerts;
  }

  /// Evaluates a SmartAlertRule against a DividendPaymentEvent.
  static bool evaluateDividendAlert({
    required SmartAlertRule rule,
    required DividendPaymentEvent event,
    DateTime? now,
  }) {
    if (rule.type != AlertType.dividend_payment) return false;
    final effectiveNow = now ?? DateTime.now();

    switch (rule.condition) {
      case AlertCondition.ex_dividend_today:
        return event.daysUntilExDividend(effectiveNow) == 0;
      case AlertCondition.ex_dividend_tomorrow:
        return event.daysUntilExDividend(effectiveNow) == 1;
      case AlertCondition.ex_dividend_imminent:
        final days = event.daysUntilExDividend(effectiveNow);
        return days != null &&
            days >= 0 &&
            days <= (rule.value > 0 ? rule.value.round() : 3);
      case AlertCondition.days_until_ex_dividend:
        final days = event.daysUntilExDividend(effectiveNow);
        return days != null && days <= rule.value;
      case AlertCondition.dividend_payable_today:
        return event.daysUntilPayable(effectiveNow) == 0;
      case AlertCondition.dividend_payable_upcoming:
        final days = event.daysUntilPayable(effectiveNow);
        return days != null &&
            days >= 0 &&
            days <= (rule.value > 0 ? rule.value.round() : 7);
      case AlertCondition.days_until_dividend_payable:
        final days = event.daysUntilPayable(effectiveNow);
        return days != null && days <= rule.value;
      case AlertCondition.above:
        return (event.amount ?? 0) >= rule.value;
      case AlertCondition.below:
        return (event.amount ?? 0) <= rule.value;
      default:
        return (event.amount ?? 0) >= rule.value;
    }
  }

  /// Builds news alerts for held equity and option positions.
  static List<PortfolioAlert> _newsAlerts({
    required List<InstrumentPosition> instrumentPositions,
    required List<OptionAggregatePosition> optionPositions,
    List<NewsIntelligence>? newsIntelligence,
    Map<String, NewsIntelligence>? newsIntelligenceBySymbol,
  }) {
    final alerts = <PortfolioAlert>[];
    if (newsIntelligence == null && newsIntelligenceBySymbol == null) {
      return alerts;
    }

    // 1. Gather held positions by symbol (stocks + options)
    final sharesBySymbol = <String, double>{};
    for (final pos in instrumentPositions) {
      final sym = pos.instrumentObj?.symbol ?? '';
      final shares = pos.quantity ?? 0.0;
      if (sym.isNotEmpty && shares > 0) {
        sharesBySymbol[sym] = (sharesBySymbol[sym] ?? 0.0) + shares;
      }
    }

    final optionsBySymbol = <String, int>{};
    for (final op in optionPositions) {
      final sym = op.symbol.isNotEmpty
          ? op.symbol
          : (op.optionInstrument?.chainSymbol ?? '');
      final contracts = (op.quantity ?? 0.0).round();
      if (sym.isNotEmpty && contracts > 0) {
        optionsBySymbol[sym] = (optionsBySymbol[sym] ?? 0) + contracts;
      }
    }

    // Combined held symbols
    final heldSymbols = {...sharesBySymbol.keys, ...optionsBySymbol.keys};
    if (heldSymbols.isEmpty) return alerts;

    // 2. Consolidate news items by symbol
    final itemsBySymbol = <String, NewsIntelligence>{};
    if (newsIntelligenceBySymbol != null) {
      for (final entry in newsIntelligenceBySymbol.entries) {
        final sym = entry.key.toUpperCase();
        if (heldSymbols.contains(sym)) {
          itemsBySymbol[sym] = entry.value;
        }
      }
    }
    if (newsIntelligence != null) {
      for (final item in newsIntelligence) {
        final sym = item.symbol.toUpperCase();
        if (heldSymbols.contains(sym)) {
          if (!itemsBySymbol.containsKey(sym) ||
              item.updatedAt.isAfter(itemsBySymbol[sym]!.updatedAt)) {
            itemsBySymbol[sym] = item;
          }
        }
      }
    }

    // 3. Generate alerts for held symbols
    for (final entry in itemsBySymbol.entries) {
      final sym = entry.key;
      final intel = entry.value;

      final shares = sharesBySymbol[sym];
      final contracts = optionsBySymbol[sym];
      final holdingParts = <String>[];
      if (shares != null && shares > 0) {
        holdingParts.add(
            '${shares % 1 == 0 ? shares.toInt() : shares.toStringAsFixed(2)} shares');
      }
      if (contracts != null && contracts > 0) {
        holdingParts.add(
            '$contracts ${contracts == 1 ? 'option contract' : 'option contracts'}');
      }
      final holdingStr = holdingParts.join(', ');

      PortfolioAlert? candidate;

      // Check 1: High-impact news catalyst
      if (intel.impactRating == NewsImpact.high) {
        final isBearish = intel.sentimentLabel == NewsSentimentLabel.bearish ||
            intel.sentimentLabel == NewsSentimentLabel.veryBearish ||
            intel.overallSentiment < 45.0 ||
            intel.sentimentScoreChange24h <= -10.0;
        final isBullish = intel.sentimentLabel == NewsSentimentLabel.bullish ||
            intel.sentimentLabel == NewsSentimentLabel.veryBullish ||
            intel.overallSentiment > 55.0 ||
            intel.sentimentScoreChange24h >= 10.0;

        final severity = isBearish
            ? (intel.sentimentLabel == NewsSentimentLabel.veryBearish ||
                    intel.overallSentiment < 30.0
                ? PortfolioAlertSeverity.critical
                : PortfolioAlertSeverity.warning)
            : (isBullish
                ? PortfolioAlertSeverity.positive
                : PortfolioAlertSeverity.info);

        final icon = isBearish
            ? Icons.announcement
            : (isBullish ? Icons.campaign : Icons.article);

        final catalyst = intel.bearishCatalysts.isNotEmpty
            ? intel.bearishCatalysts.first
            : (intel.bullishCatalysts.isNotEmpty
                ? intel.bullishCatalysts.first
                : (intel.articles.isNotEmpty
                    ? intel.articles.first.title
                    : intel.headlineSummary));

        final title = isBearish
            ? '$sym: High-impact negative news catalyst'
            : (isBullish
                ? '$sym: High-impact bullish news catalyst'
                : '$sym: High-impact breaking news');

        final detail = holdingStr.isNotEmpty
            ? 'Held in portfolio ($holdingStr). $catalyst'
            : catalyst;

        candidate = PortfolioAlert(
          id: 'news-impact-$sym',
          severity: severity,
          icon: icon,
          title: title,
          detail: detail,
          metric: '${intel.overallSentiment.toStringAsFixed(0)}/100',
          target: PortfolioAlertTarget.insights,
          symbol: sym,
          category: 'News',
          actionLabel: 'News Intel',
          payload: {'symbol': sym, 'intel': intel},
        );
      }

      // Check 2: Rapid 24h sentiment shift
      if (candidate == null && intel.sentimentScoreChange24h.abs() >= 15.0) {
        final isDrop = intel.sentimentScoreChange24h < 0;
        final changeStr =
            '${isDrop ? '' : '+'}${intel.sentimentScoreChange24h.toStringAsFixed(1)} pts';

        final severity = isDrop
            ? (intel.sentimentScoreChange24h <= -25.0
                ? PortfolioAlertSeverity.critical
                : PortfolioAlertSeverity.warning)
            : PortfolioAlertSeverity.positive;

        final title = isDrop
            ? '$sym: News sentiment dropped $changeStr in 24h'
            : '$sym: News sentiment surged $changeStr in 24h';

        final topHeadline = intel.articles.isNotEmpty
            ? intel.articles.first.title
            : intel.headlineSummary;
        final detail = holdingStr.isNotEmpty
            ? 'Holding $holdingStr. $topHeadline'
            : topHeadline;

        candidate = PortfolioAlert(
          id: 'news-shift-$sym',
          severity: severity,
          icon: isDrop ? Icons.trending_down : Icons.trending_up,
          title: title,
          detail: detail,
          metric: '${intel.overallSentiment.toStringAsFixed(0)}/100',
          target: PortfolioAlertTarget.insights,
          symbol: sym,
          category: 'News',
          actionLabel: 'News Intel',
          payload: {'symbol': sym, 'intel': intel},
        );
      }

      // Check 3: Extreme sentiment regime
      if (candidate == null) {
        if (intel.sentimentLabel == NewsSentimentLabel.veryBearish ||
            intel.overallSentiment < 30.0) {
          final topHeadline = intel.bearishCatalysts.isNotEmpty
              ? intel.bearishCatalysts.first
              : (intel.articles.isNotEmpty
                  ? intel.articles.first.title
                  : intel.headlineSummary);
          final detail = holdingStr.isNotEmpty
              ? 'Held in portfolio ($holdingStr). $topHeadline'
              : topHeadline;

          candidate = PortfolioAlert(
            id: 'news-regime-bearish-$sym',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.mood_bad,
            title: '$sym: Very bearish news sentiment',
            detail: detail,
            metric: '${intel.overallSentiment.toStringAsFixed(0)}/100',
            target: PortfolioAlertTarget.insights,
            symbol: sym,
            category: 'News',
            actionLabel: 'News Intel',
            payload: {'symbol': sym, 'intel': intel},
          );
        } else if (intel.sentimentLabel == NewsSentimentLabel.veryBullish ||
            intel.overallSentiment > 80.0) {
          final topHeadline = intel.bullishCatalysts.isNotEmpty
              ? intel.bullishCatalysts.first
              : (intel.articles.isNotEmpty
                  ? intel.articles.first.title
                  : intel.headlineSummary);
          final detail = holdingStr.isNotEmpty
              ? 'Held in portfolio ($holdingStr). $topHeadline'
              : topHeadline;

          candidate = PortfolioAlert(
            id: 'news-regime-bullish-$sym',
            severity: PortfolioAlertSeverity.positive,
            icon: Icons.sentiment_very_satisfied,
            title: '$sym: Very bullish news sentiment',
            detail: detail,
            metric: '${intel.overallSentiment.toStringAsFixed(0)}/100',
            target: PortfolioAlertTarget.insights,
            symbol: sym,
            category: 'News',
            actionLabel: 'News Intel',
            payload: {'symbol': sym, 'intel': intel},
          );
        }
      }

      if (candidate != null) {
        alerts.add(candidate);
      }
    }

    return alerts;
  }

  /// Builds alerts for congressional stock disclosures that overlap with held positions.
  static List<PortfolioAlert> _congressTradingAlerts({
    required List<InstrumentPosition> instrumentPositions,
    required List<OptionAggregatePosition> optionPositions,
    List<CongressTrade>? congressTrades,
    DateTime? now,
  }) {
    final alerts = <PortfolioAlert>[];
    if (congressTrades == null || congressTrades.isEmpty) {
      return alerts;
    }

    // 1. Gather held positions by symbol
    final sharesBySymbol = <String, double>{};
    for (final pos in instrumentPositions) {
      final sym = pos.instrumentObj?.symbol ?? '';
      final shares = pos.quantity ?? 0.0;
      if (sym.isNotEmpty && shares > 0) {
        sharesBySymbol[sym.toUpperCase()] =
            (sharesBySymbol[sym.toUpperCase()] ?? 0.0) + shares;
      }
    }

    final optionsBySymbol = <String, int>{};
    for (final op in optionPositions) {
      final sym = op.symbol.isNotEmpty
          ? op.symbol
          : (op.optionInstrument?.chainSymbol ?? '');
      final contracts = (op.quantity ?? 0.0).round();
      if (sym.isNotEmpty && contracts > 0) {
        optionsBySymbol[sym.toUpperCase()] =
            (optionsBySymbol[sym.toUpperCase()] ?? 0) + contracts;
      }
    }

    final heldSymbols = {...sharesBySymbol.keys, ...optionsBySymbol.keys};
    if (heldSymbols.isEmpty) return alerts;

    final effectiveNow = now ?? DateTime.now();

    for (final trade in congressTrades) {
      final sym = trade.symbol.toUpperCase();
      if (!heldSymbols.contains(sym)) continue;

      // Alert on trades disclosed within 90 days
      final ageDays = effectiveNow.difference(trade.disclosureDate).inDays;
      if (ageDays > 90) continue;

      final isBuy = trade.transactionType.isPurchase;
      final isLarge = trade.amountMin >= 250000;

      final PortfolioAlertSeverity severity;
      if (trade.transactionType.isSale) {
        severity = isLarge
            ? PortfolioAlertSeverity.warning
            : PortfolioAlertSeverity.info;
      } else if (isBuy) {
        severity = isLarge
            ? PortfolioAlertSeverity.positive
            : PortfolioAlertSeverity.info;
      } else {
        severity = PortfolioAlertSeverity.info;
      }

      final actionStr = trade.transactionType.displayName;
      final politician = trade.politicianTitle;
      final affiliation = trade.politicalAffiliation;

      alerts.add(
        PortfolioAlert(
          id: 'congress-trade-${trade.id}',
          severity: severity,
          icon: Icons.account_balance,
          title: 'Congress Trade: $politician ($sym)',
          detail:
              '$politician ($affiliation) disclosed a $actionStr (${trade.amount}) in $sym, which is held in your portfolio.',
          metric: '$actionStr ${trade.amount}',
          target: PortfolioAlertTarget.congressionalTrading,
          symbol: sym,
          category: 'Congress',
          actionLabel: 'Congress Trades',
          payload: {'symbol': sym, 'trade': trade},
        ),
      );
    }

    return alerts;
  }

  /// Evaluates a SmartAlertRule against a CongressTrade disclosure.
  static bool evaluateCongressTradingAlert({
    required SmartAlertRule rule,
    required CongressTrade trade,
  }) {
    if (rule.type != AlertType.congress_trading) return false;

    switch (rule.condition) {
      case AlertCondition.congress_trade_purchase:
        if (!trade.transactionType.isPurchase) return false;
        return rule.value <= 0 || trade.amountMin >= rule.value;
      case AlertCondition.congress_trade_sale:
        if (!trade.transactionType.isSale) return false;
        return rule.value <= 0 || trade.amountMin >= rule.value;
      case AlertCondition.congress_trade_any:
        return rule.value <= 0 || trade.amountMin >= rule.value;
      default:
        return rule.value <= 0 || trade.amountMin >= rule.value;
    }
  }

  /// Builds Action Center alerts for SEC EDGAR filings (8-K material events,
  /// Form 4 insider buy/sell clusters, and 10-K/10-Q periodic financial statements)
  /// that overlap with held stock or option positions.
  static List<PortfolioAlert> _secDisclosureAlerts({
    required List<InstrumentPosition> instrumentPositions,
    required List<OptionAggregatePosition> optionPositions,
    List<SecDisclosure>? secDisclosures,
    Map<String, SecDisclosureSnapshot>? secDisclosuresBySymbol,
    DateTime? now,
  }) {
    final alerts = <PortfolioAlert>[];
    if ((secDisclosures == null || secDisclosures.isEmpty) &&
        (secDisclosuresBySymbol == null || secDisclosuresBySymbol.isEmpty)) {
      return alerts;
    }

    final heldSymbols = <String>{};
    for (final pos in instrumentPositions) {
      final sym = pos.instrumentObj?.symbol ?? '';
      final shares = pos.quantity ?? 0.0;
      if (sym.isNotEmpty && shares > 0) {
        heldSymbols.add(sym.toUpperCase());
      }
    }
    for (final op in optionPositions) {
      final sym = op.symbol.isNotEmpty
          ? op.symbol
          : (op.optionInstrument?.chainSymbol ?? '');
      final contracts = (op.quantity ?? 0.0).round();
      if (sym.isNotEmpty && contracts > 0) {
        heldSymbols.add(sym.toUpperCase());
      }
    }
    if (heldSymbols.isEmpty) return alerts;

    final effectiveNow = now ?? DateTime.now();
    final combined = <SecDisclosure>[
      ...?secDisclosures,
      if (secDisclosuresBySymbol != null)
        ...secDisclosuresBySymbol.values.expand((s) => s.disclosures),
    ];

    final seenIds = <String>{};
    for (final disclosure in combined) {
      final matchingSymbols = disclosure.symbols
          .map((s) => s.toUpperCase())
          .where(heldSymbols.contains)
          .toList();
      if (matchingSymbols.isEmpty) continue;
      final sym = matchingSymbols.first;
      final dedupeKey = '$sym-${disclosure.accessionNumber}';
      if (!seenIds.add(dedupeKey)) continue;

      final ageDays = effectiveNow.difference(disclosure.filedAt).inDays;
      if (disclosure.form == '8-K') {
        if (ageDays > 30) continue;
        final isCritical = disclosure.materialEventSeverity == 'critical' ||
            disclosure.itemCodes.any(
              (c) => c == '1.03' || c == '3.01' || c == '4.02',
            );
        final isWarning = !isCritical &&
            (disclosure.materialEventSeverity == 'warning' ||
                disclosure.itemCodes.any(
                  (c) =>
                      c == '1.02' ||
                      c == '2.04' ||
                      c == '2.05' ||
                      c == '2.06' ||
                      c == '4.01' ||
                      c == '5.02',
                ));
        final severity = isCritical
            ? PortfolioAlertSeverity.critical
            : (isWarning
                ? PortfolioAlertSeverity.warning
                : PortfolioAlertSeverity.info);
        final itemsMetric = disclosure.itemCodes.isNotEmpty
            ? 'Items ${disclosure.itemCodes.join(", ")}'
            : 'Form 8-K';
        final desc = disclosure.itemDescriptions.isNotEmpty
            ? disclosure.itemDescriptions.join(' · ')
            : disclosure.summary;
        alerts.add(
          PortfolioAlert(
            id: 'sec-8k-$sym-${disclosure.accessionNumber}',
            severity: severity,
            icon: Icons.gavel_outlined,
            title: 'SEC 8-K Material Event ($sym)',
            detail: '${disclosure.companyName} filed Form 8-K ($desc).',
            metric: itemsMetric,
            target: PortfolioAlertTarget.instrument,
            symbol: sym,
            category: 'SEC Filings',
            actionLabel: 'View $sym',
            payload: {'symbol': sym, 'disclosure': disclosure},
          ),
        );
      } else if (disclosure.form == '4') {
        if (ageDays > 30) continue;
        final buyCount = disclosure.openMarketBuyCount ?? 0;
        final sellCount = disclosure.openMarketSellCount ?? 0;
        final buyCluster = disclosure.insiderClusterCount ?? 0;
        final sellCluster = disclosure.insiderSellClusterCount ?? 0;
        final netValue = disclosure.netTransactionValue ?? 0.0;

        if (buyCount > 0) {
          final isClusterOrLarge = buyCluster >= 2 || netValue >= 100000;
          final severity = isClusterOrLarge
              ? PortfolioAlertSeverity.positive
              : PortfolioAlertSeverity.info;
          final metricStr = buyCluster >= 2
              ? '$buyCluster Insiders Buying'
              : (netValue > 0
                  ? '+${_currency.format(netValue)}'
                  : '$buyCount Buy${buyCount == 1 ? "" : "s"}');
          alerts.add(
            PortfolioAlert(
              id: 'sec-form4-buy-$sym-${disclosure.accessionNumber}',
              severity: severity,
              icon: Icons.person_add_alt_1_outlined,
              title: buyCluster >= 2
                  ? 'Insider Buy Cluster ($sym)'
                  : 'Form 4 Insider Buy ($sym)',
              detail: '${disclosure.title}: ${disclosure.summary}'
                  '${buyCluster >= 2 ? " ($buyCluster unique insiders bought in 30d)." : "."}',
              metric: metricStr,
              target: PortfolioAlertTarget.instrument,
              symbol: sym,
              category: 'SEC Filings',
              actionLabel: 'View $sym',
              payload: {'symbol': sym, 'disclosure': disclosure},
            ),
          );
        } else if (sellCluster >= 2 || sellCount >= 2 || netValue <= -250000) {
          final metricStr = sellCluster >= 2
              ? '$sellCluster Insiders Selling'
              : (netValue < 0
                  ? _currency.format(netValue)
                  : '$sellCount Sales');
          alerts.add(
            PortfolioAlert(
              id: 'sec-form4-sell-$sym-${disclosure.accessionNumber}',
              severity: PortfolioAlertSeverity.warning,
              icon: Icons.person_remove_outlined,
              title: sellCluster >= 2
                  ? 'Insider Selling Cluster ($sym)'
                  : 'Form 4 Insider Sale ($sym)',
              detail: '${disclosure.title}: ${disclosure.summary}'
                  '${sellCluster >= 2 ? " ($sellCluster unique insiders sold in 30d)." : "."}',
              metric: metricStr,
              target: PortfolioAlertTarget.instrument,
              symbol: sym,
              category: 'SEC Filings',
              actionLabel: 'View $sym',
              payload: {'symbol': sym, 'disclosure': disclosure},
            ),
          );
        }
      } else if (disclosure.form == '10-K' || disclosure.form == '10-Q') {
        if (ageDays > 60) continue;
        final snapshot = secDisclosuresBySymbol?[sym];
        final financials = snapshot?.financials;
        final growth = financials?.revenueGrowthYoY;
        final netInc = financials?.netIncome;
        final hasRisk = disclosure.riskHighlights.isNotEmpty ||
            (netInc != null && netInc < 0) ||
            (growth != null && growth < -5);
        final isStrong = !hasRisk &&
            growth != null &&
            growth >= 12 &&
            (netInc == null || netInc > 0);
        final severity = hasRisk
            ? PortfolioAlertSeverity.warning
            : (isStrong
                ? PortfolioAlertSeverity.positive
                : PortfolioAlertSeverity.info);
        final metricStr = growth != null
            ? 'Rev ${growth >= 0 ? "+" : ""}${growth.toStringAsFixed(1)}% YoY'
            : 'Form ${disclosure.form}';
        alerts.add(
          PortfolioAlert(
            id: 'sec-periodic-$sym-${disclosure.accessionNumber}',
            severity: severity,
            icon: Icons.description_outlined,
            title: 'SEC Form ${disclosure.form} Filed ($sym)',
            detail: '${disclosure.summary}'
                '${disclosure.riskHighlights.isNotEmpty ? " · ${disclosure.riskHighlights.first}" : ""}',
            metric: metricStr,
            target: PortfolioAlertTarget.instrument,
            symbol: sym,
            category: 'SEC Filings',
            actionLabel: 'View $sym',
            payload: {'symbol': sym, 'disclosure': disclosure},
          ),
        );
      }
    }

    return alerts;
  }

  /// Evaluates a SmartAlertRule against an SEC EDGAR [SecDisclosure].
  static bool evaluateSecDisclosureAlert({
    required SmartAlertRule rule,
    required SecDisclosure disclosure,
  }) {
    if (rule.type != AlertType.sec_filing) return false;

    switch (rule.condition) {
      case AlertCondition.sec_form4_insider_buy:
        if (disclosure.form != '4') return false;
        final buys = disclosure.openMarketBuyCount ?? 0;
        if (buys <= 0) return false;
        if (rule.value <= 0) return true;
        final cluster = disclosure.insiderClusterCount ?? 1;
        final netVal = (disclosure.netTransactionValue ?? 0).abs();
        return cluster >= rule.value ||
            buys >= rule.value ||
            netVal >= rule.value;
      case AlertCondition.sec_form4_insider_sell:
        if (disclosure.form != '4') return false;
        final sells = disclosure.openMarketSellCount ?? 0;
        if (sells <= 0) return false;
        if (rule.value <= 0) return true;
        final cluster = disclosure.insiderSellClusterCount ?? 1;
        final netVal = (disclosure.netTransactionValue ?? 0).abs();
        return cluster >= rule.value ||
            sells >= rule.value ||
            netVal >= rule.value;
      case AlertCondition.sec_8k_material_event:
        return disclosure.form == '8-K';
      case AlertCondition.sec_13f_institutional:
        if (disclosure.form != '13F-HR') return false;
        if (rule.value <= 0) return true;
        final totalValUsd = disclosure.holdings.fold<double>(
          0,
          (sum, h) => sum + h.valueThousands * 1000,
        );
        return totalValUsd >= rule.value;
      case AlertCondition.sec_10k_10q_filing:
        return disclosure.form == '10-K' || disclosure.form == '10-Q';
      default:
        return false;
    }
  }

  /// Evaluates a SmartAlertRule against a NewsIntelligence object.
  static bool evaluateNewsAlert({
    required SmartAlertRule rule,
    required NewsIntelligence intelligence,
  }) {
    if (rule.type != AlertType.news) return false;

    switch (rule.condition) {
      case AlertCondition.high_impact_news:
        return intelligence.impactRating == NewsImpact.high;
      case AlertCondition.sentiment_bearish:
        if (rule.value > 0) {
          return intelligence.overallSentiment <= rule.value;
        }
        return intelligence.overallSentiment <= 40.0 ||
            intelligence.sentimentLabel == NewsSentimentLabel.bearish ||
            intelligence.sentimentLabel == NewsSentimentLabel.veryBearish;
      case AlertCondition.sentiment_bullish:
        if (rule.value > 0) {
          return intelligence.overallSentiment >= rule.value;
        }
        return intelligence.overallSentiment >= 60.0 ||
            intelligence.sentimentLabel == NewsSentimentLabel.bullish ||
            intelligence.sentimentLabel == NewsSentimentLabel.veryBullish;
      case AlertCondition.sentiment_drop_24h:
        final threshold = rule.value > 0
            ? -rule.value
            : (rule.value != 0 ? rule.value : -15.0);
        return intelligence.sentimentScoreChange24h <= threshold;
      case AlertCondition.sentiment_surge_24h:
        final threshold = rule.value > 0 ? rule.value : 15.0;
        return intelligence.sentimentScoreChange24h >= threshold;
      case AlertCondition.above:
        return intelligence.overallSentiment >= rule.value;
      case AlertCondition.below:
        return intelligence.overallSentiment <= rule.value;
      default:
        return intelligence.overallSentiment >= rule.value;
    }
  }

  /// Generates Action Center alerts for unusual volume surges and abnormal price movements
  /// across held equity and option positions.
  static List<PortfolioAlert> _unusualActivityAlerts({
    required List<InstrumentPosition> instrumentPositions,
    List<OptionAggregatePosition>? optionPositions,
  }) {
    final alerts = <PortfolioAlert>[];

    // 1. Scan equity positions for unusual volume and abnormal price action
    for (final pos in instrumentPositions) {
      final sym = pos.instrumentObj?.symbol;
      if (sym == null || sym.isEmpty) continue;
      final qty = pos.quantity ?? 0.0;
      if (qty <= 0 || pos.marketValue <= 0) continue;

      final fundamentals = pos.instrumentObj?.fundamentalsObj;
      final currentVol = fundamentals?.volume;
      final avgVol = fundamentals?.averageVolume30Days ??
          fundamentals?.averageVolume ??
          fundamentals?.averageVolume2Weeks;
      final gainLossPct = pos.gainLossPercentToday;
      final gainLossToday = pos.gainLossToday;
      final sharesStr =
          '${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 2)} shares';

      PortfolioAlert? candidate;

      if (currentVol != null && avgVol != null && avgVol > 0) {
        final volMultiple = currentVol / avgVol;

        // Confluence: Heavy-volume selloff
        if (volMultiple >= 2.0 && gainLossPct <= -0.04) {
          final isCritical = volMultiple >= 3.0 || gainLossPct <= -0.07;
          candidate = PortfolioAlert(
            id: 'unusual-activity-$sym',
            severity: isCritical
                ? PortfolioAlertSeverity.critical
                : PortfolioAlertSeverity.warning,
            icon: Icons.trending_down,
            title:
                '$sym: Heavy-volume selloff (${_percent.format(gainLossPct.abs())} on ${volMultiple.toStringAsFixed(1)}x vol)',
            detail:
                'Held in portfolio ($sharesStr). Elevated trading volume combined with a sharp decline signals strong institutional distribution.',
            metric: '${volMultiple.toStringAsFixed(1)}x vol',
            target: PortfolioAlertTarget.positions,
            symbol: sym,
            category: 'Activity',
            actionLabel: 'View $sym',
            payload: {
              'symbol': sym,
              'instrument': pos.instrumentObj,
              'position': pos
            },
          );
        }
        // Confluence: High-volume breakout
        else if (volMultiple >= 2.0 && gainLossPct >= 0.04) {
          candidate = PortfolioAlert(
            id: 'unusual-activity-$sym',
            severity: PortfolioAlertSeverity.positive,
            icon: Icons.trending_up,
            title:
                '$sym: High-volume breakout (+${_percent.format(gainLossPct)} on ${volMultiple.toStringAsFixed(1)}x vol)',
            detail:
                'Held in portfolio ($sharesStr). Strong volume expansion validates upward price momentum.',
            metric: '${volMultiple.toStringAsFixed(1)}x vol',
            target: PortfolioAlertTarget.positions,
            symbol: sym,
            category: 'Activity',
            actionLabel: 'View $sym',
            payload: {
              'symbol': sym,
              'instrument': pos.instrumentObj,
              'position': pos
            },
          );
        }
        // Extreme Unusual Volume (standalone volume multiple >= 2.5x without heavy directional move)
        else if (volMultiple >= 2.5) {
          candidate = PortfolioAlert(
            id: 'unusual-activity-$sym',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.flash_on,
            title:
                '$sym: Extreme unusual volume (${volMultiple.toStringAsFixed(1)}x 30d avg)',
            detail:
                'Held in portfolio ($sharesStr). Trading volume of ${_compactNumber(currentVol)} is ${volMultiple.toStringAsFixed(1)}x typical daily volume (${_compactNumber(avgVol)}), signaling upcoming catalyst or heavy repositioning.',
            metric: '${volMultiple.toStringAsFixed(1)}x vol',
            target: PortfolioAlertTarget.positions,
            symbol: sym,
            category: 'Activity',
            actionLabel: 'View $sym',
            payload: {
              'symbol': sym,
              'instrument': pos.instrumentObj,
              'position': pos
            },
          );
        }
      }

      // Standalone sharp price movement (if not already captured by volume confluence)
      if (candidate == null) {
        if (gainLossPct <= -0.06) {
          candidate = PortfolioAlert(
            id: 'unusual-activity-$sym',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.warning_amber_rounded,
            title:
                '$sym: Sharp intraday drop (-${_percent.format(gainLossPct.abs())})',
            detail:
                'Held in portfolio ($sharesStr). Price fell sharply today with ${_currency.format(gainLossToday.abs())} unrealized decline. Review position stop-losses.',
            metric: '-${_percent.format(gainLossPct.abs())}',
            target: PortfolioAlertTarget.positions,
            symbol: sym,
            category: 'Activity',
            actionLabel: 'View $sym',
            payload: {
              'symbol': sym,
              'instrument': pos.instrumentObj,
              'position': pos
            },
          );
        } else if (gainLossPct >= 0.06) {
          candidate = PortfolioAlert(
            id: 'unusual-activity-$sym',
            severity: PortfolioAlertSeverity.positive,
            icon: Icons.arrow_upward,
            title:
                '$sym: Sharp intraday rally (+${_percent.format(gainLossPct)})',
            detail:
                'Held in portfolio ($sharesStr). Price rallied significantly today with +${_currency.format(gainLossToday.abs())} unrealized gain.',
            metric: '+${_percent.format(gainLossPct)}',
            target: PortfolioAlertTarget.positions,
            symbol: sym,
            category: 'Activity',
            actionLabel: 'View $sym',
            payload: {
              'symbol': sym,
              'instrument': pos.instrumentObj,
              'position': pos
            },
          );
        }
      }

      if (candidate != null) {
        alerts.add(candidate);
      }
    }

    // 2. Scan options positions for unusual option contract activity (Volume / Open Interest spike)
    if (optionPositions != null) {
      for (final pos in optionPositions) {
        final qty = (pos.quantity ?? 0.0).abs();
        if (qty <= 0) continue;

        final mkt = pos.optionInstrument?.optionMarketData;
        final optVol = mkt?.volume;
        final oi = mkt?.openInterest;

        if (optVol != null &&
            oi != null &&
            oi > 0 &&
            optVol >= _minOptionVolumeThreshold) {
          final ratio = optVol / oi;
          if (ratio >= 2.0) {
            final sym = pos.symbol.isNotEmpty
                ? pos.symbol
                : (pos.optionInstrument?.chainSymbol ?? 'Option');

            final firstLeg = pos.legs.isNotEmpty ? pos.legs.first : null;
            final strike =
                firstLeg?.strikePrice ?? pos.optionInstrument?.strikePrice;
            final strikeStr = strike != null
                ? '\$${strike.toStringAsFixed(strike.truncateToDouble() == strike ? 0 : 2)}'
                : '';
            final optType =
                (firstLeg?.optionType ?? pos.optionInstrument?.type ?? '')
                    .toUpperCase();
            final contractsStr =
                '${qty.toStringAsFixed(qty.truncateToDouble() == qty ? 0 : 1)} contract${qty == 1 ? '' : 's'}';

            final isCritical = ratio >= 3.0;
            alerts.add(
              PortfolioAlert(
                id: 'unusual-option-${pos.id.isNotEmpty ? pos.id : sym}',
                severity: isCritical
                    ? PortfolioAlertSeverity.critical
                    : PortfolioAlertSeverity.warning,
                icon: Icons.show_chart,
                title:
                    '$sym: Unusual option volume (${ratio.toStringAsFixed(1)}x OI on $strikeStr $optType)',
                detail:
                    'Held in portfolio ($contractsStr). Today\'s contract volume of ${_compactNumber(optVol.toDouble())} exceeds open interest of ${_compactNumber(oi.toDouble())} (${ratio.toStringAsFixed(1)}x), signaling heavy institutional positioning.',
                metric: '${ratio.toStringAsFixed(1)}x OI',
                target: PortfolioAlertTarget.optionPositions,
                symbol: sym,
                category: 'Activity',
                actionLabel: 'View Options',
                payload: {'symbol': sym, 'position': pos},
              ),
            );
          }
        }
      }
    }

    return alerts;
  }

  /// Evaluates a SmartAlertRule against volume and price activity metrics.
  static bool evaluateUnusualActivityAlert({
    required SmartAlertRule rule,
    double? volume,
    double? averageVolume,
    double? priceChangePercent,
    int? optionVolume,
    int? optionOpenInterest,
  }) {
    if (rule.type != AlertType.volume &&
        rule.type != AlertType.unusual_activity &&
        rule.type != AlertType.price) {
      return false;
    }

    final volMultiple =
        (volume != null && averageVolume != null && averageVolume > 0)
            ? volume / averageVolume
            : null;

    final volOiRatio = (optionVolume != null &&
            optionOpenInterest != null &&
            optionOpenInterest > 0)
        ? optionVolume / optionOpenInterest
        : null;

    switch (rule.condition) {
      case AlertCondition.unusual_volume:
        final threshold = rule.value > 0 ? rule.value : 2.0;
        return volMultiple != null && volMultiple >= threshold;
      case AlertCondition.volume_spike:
        if (rule.value > 100) {
          return volume != null && volume >= rule.value;
        }
        final threshold = rule.value > 0 ? rule.value : 2.0;
        return volMultiple != null && volMultiple >= threshold;
      case AlertCondition.unusual_options_volume:
        final threshold = rule.value > 0 ? rule.value : 2.0;
        return volOiRatio != null && volOiRatio >= threshold;
      case AlertCondition.price_spike:
        final threshold = rule.value > 0 ? rule.value : 5.0;
        return priceChangePercent != null && priceChangePercent >= threshold;
      case AlertCondition.price_drop:
        final threshold = rule.value > 0
            ? -rule.value
            : (rule.value != 0 ? rule.value : -5.0);
        return priceChangePercent != null && priceChangePercent <= threshold;
      case AlertCondition.spike:
        final volThreshold = rule.value > 0 ? rule.value : 2.0;
        final priceThreshold = rule.value > 0 ? rule.value : 5.0;
        final volMatch = volMultiple != null && volMultiple >= volThreshold;
        final priceMatch =
            priceChangePercent != null && priceChangePercent >= priceThreshold;
        return volMatch || priceMatch;
      case AlertCondition.drop:
        final priceThreshold = rule.value > 0 ? -rule.value : -5.0;
        return priceChangePercent != null &&
            priceChangePercent <= priceThreshold;
      case AlertCondition.percent_change:
        final threshold = rule.value > 0 ? rule.value : 5.0;
        return priceChangePercent != null &&
            priceChangePercent.abs() >= threshold;
      case AlertCondition.above:
        if (rule.value > 100 && volume != null) {
          return volume >= rule.value;
        }
        if (volMultiple != null) {
          return volMultiple >= rule.value;
        }
        if (priceChangePercent != null) {
          return priceChangePercent >= rule.value;
        }
        return false;
      case AlertCondition.below:
        if (rule.value > 100 && volume != null) {
          return volume <= rule.value;
        }
        if (priceChangePercent != null) {
          return priceChangePercent <= rule.value;
        }
        return false;
      default:
        return false;
    }
  }

  /// Alias for evaluateUnusualActivityAlert for volume-specific rule evaluations.
  static bool evaluateVolumeAlert({
    required SmartAlertRule rule,
    double? volume,
    double? averageVolume,
    double? priceChangePercent,
    int? optionVolume,
    int? optionOpenInterest,
  }) =>
      evaluateUnusualActivityAlert(
        rule: rule,
        volume: volume,
        averageVolume: averageVolume,
        priceChangePercent: priceChangePercent,
        optionVolume: optionVolume,
        optionOpenInterest: optionOpenInterest,
      );

  static List<PortfolioAlert> _volatilityConeAlerts(
      List<VolatilityConeAnalysis>? analyses) {
    final alerts = <PortfolioAlert>[];
    if (analyses == null || analyses.isEmpty) return alerts;

    for (final analysis in analyses) {
      final metrics = analysis.metrics30d;
      final regime = analysis.overallRegime;

      if (regime == VolatilityRegime.extreme) {
        alerts.add(
          PortfolioAlert(
            id: 'volatility_cone_extreme_${analysis.symbol}',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.warning_amber_rounded,
            title:
                '${analysis.symbol} Extreme Volatility Surge (IV Rank: ${metrics.ivRank.toStringAsFixed(0)}%)',
            detail:
                'Implied volatility (${(metrics.currentIv * 100).toStringAsFixed(1)}%) is trading at historical extremes vs. realized movement. High risk of mean-reverting IV collapse.',
            metric: '${metrics.ivRank.toStringAsFixed(0)}% IVR',
            target: PortfolioAlertTarget.volatilityCone,
            symbol: analysis.symbol,
            category: 'Volatility',
            actionLabel: 'Volatility Cone',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      } else if (regime == VolatilityRegime.expensive) {
        alerts.add(
          PortfolioAlert(
            id: 'volatility_cone_expensive_${analysis.symbol}',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.arrow_upward_rounded,
            title:
                '${analysis.symbol} Elevated Implied Volatility (IV Rank: ${metrics.ivRank.toStringAsFixed(0)}%)',
            detail:
                'Options trade above the 75th percentile of historical realized movement. Positive Variance Risk Premium favors credit collection structures.',
            metric: '${metrics.ivRank.toStringAsFixed(0)}% IVR',
            target: PortfolioAlertTarget.volatilityCone,
            symbol: analysis.symbol,
            category: 'Volatility',
            actionLabel: 'Volatility Cone',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      } else if (regime == VolatilityRegime.cheap) {
        alerts.add(
          PortfolioAlert(
            id: 'volatility_cone_cheap_${analysis.symbol}',
            severity: PortfolioAlertSeverity.positive,
            icon: Icons.arrow_downward_rounded,
            title:
                '${analysis.symbol} Underpriced Volatility (IV Rank: ${metrics.ivRank.toStringAsFixed(0)}%)',
            detail:
                'Options trade in the bottom quartile of historical movement. Option purchase and calendar spreads offer high leverage at minimal extrinsic cost.',
            metric: '${metrics.ivRank.toStringAsFixed(0)}% IVR',
            target: PortfolioAlertTarget.volatilityCone,
            symbol: analysis.symbol,
            category: 'Volatility',
            actionLabel: 'Volatility Cone',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      }
    }
    return alerts;
  }

  /// Generates Action Center alerts from 3D Implied Volatility Surface analyses.
  static List<PortfolioAlert> _ivSurfaceAlerts(
      List<IvSurfaceAnalysis>? analyses) {
    final alerts = <PortfolioAlert>[];
    if (analyses == null || analyses.isEmpty) return alerts;

    for (final analysis in analyses) {
      final metrics = analysis.metrics;

      if (metrics.regime == IvSurfaceRegime.backwardation) {
        alerts.add(
          PortfolioAlert(
            id: 'iv_surface_inverted_${analysis.symbol}',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.warning_amber_rounded,
            title: '${analysis.symbol} Volatility Surface Inverted',
            detail:
                'Short-term options (${(metrics.atmShortTermIv * 100).toStringAsFixed(1)}%) trade at a sharp premium to back months (${(metrics.atmLongTermIv * 100).toStringAsFixed(1)}%). Indicates acute catalyst or stress.',
            metric: '${(metrics.atmShortTermIv * 100).toStringAsFixed(0)}% IV',
            target: PortfolioAlertTarget.ivSurface,
            symbol: analysis.symbol,
            category: 'IV Surface',
            actionLabel: '3D Surface',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      } else if (metrics.hasArbitrage) {
        alerts.add(
          PortfolioAlert(
            id: 'iv_surface_arbitrage_${analysis.symbol}',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.auto_awesome_motion_rounded,
            title: '${analysis.symbol} Pricing Anomaly on IV Surface',
            detail:
                '${metrics.arbitrageCount} potential calendar or butterfly spread pricing discrepancies detected across expiration tenors.',
            metric: '${metrics.arbitrageCount} Spreads',
            target: PortfolioAlertTarget.ivSurface,
            symbol: analysis.symbol,
            category: 'IV Surface',
            actionLabel: '3D Surface',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      } else if (metrics.regime == IvSurfaceRegime.extremePutSkew) {
        alerts.add(
          PortfolioAlert(
            id: 'iv_surface_skew_${analysis.symbol}',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.shield_rounded,
            title: '${analysis.symbol} Steep Downside Put Skew',
            detail:
                '25-Delta put/call risk reversal is ${(metrics.riskReversal25D * 100).toStringAsFixed(1)}% vol points, indicating heavy demand for downside tail protection.',
            metric:
                '+${(metrics.riskReversal25D * 100).toStringAsFixed(0)}% Skew',
            target: PortfolioAlertTarget.ivSurface,
            symbol: analysis.symbol,
            category: 'IV Surface',
            actionLabel: '3D Surface',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      }
    }
    return alerts;
  }

  /// Evaluates a SmartAlertRule against an IvSurfaceAnalysis.
  static bool evaluateIvSurfaceAlert({
    required SmartAlertRule rule,
    required IvSurfaceAnalysis analysis,
  }) {
    if (rule.type != AlertType.iv_surface) return false;

    switch (rule.condition) {
      case AlertCondition.surface_inversion:
        return analysis.metrics.regime == IvSurfaceRegime.backwardation;
      case AlertCondition.above_surface_skew:
      case AlertCondition.above:
        return analysis.metrics.riskReversal25D >= (rule.value / 100.0);
      case AlertCondition.arbitrage_detected:
        return analysis.metrics.hasArbitrage;
      default:
        return analysis.metrics.meanIv >= (rule.value / 100.0);
    }
  }

  /// Evaluates a SmartAlertRule against a VolatilityConeAnalysis.
  static bool evaluateVolatilityConeAlert({
    required SmartAlertRule rule,
    required VolatilityConeAnalysis analysis,
  }) {
    if (rule.type != AlertType.volatility_cone) return false;

    switch (rule.condition) {
      case AlertCondition.above_iv_rank:
      case AlertCondition.above:
        return analysis.metrics30d.ivRank >= rule.value;
      case AlertCondition.below_iv_rank:
      case AlertCondition.below:
        return analysis.metrics30d.ivRank <= rule.value;
      case AlertCondition.above_vrp:
        return analysis.vrp.vrp30d >= (rule.value / 100.0);
      default:
        return analysis.metrics30d.ivRank >= rule.value;
    }
  }

  static List<PortfolioAlert> _deltaNeutralAlerts(
    List<DeltaNeutralAnalysis>? deltaNeutralAnalyses,
  ) {
    if (deltaNeutralAnalyses == null || deltaNeutralAnalyses.isEmpty) {
      return const [];
    }

    final alerts = <PortfolioAlert>[];
    for (final analysis in deltaNeutralAnalyses) {
      final drift = analysis.netDelta - analysis.targetDelta;
      final deltaSign = drift >= 0 ? '+' : '';
      final deltaStr = '$deltaSign${drift.toStringAsFixed(1)} Δ';

      if (analysis.driftStatus == DeltaDriftStatus.severeDrift) {
        alerts.add(
          PortfolioAlert(
            id: 'delta_neutral_severe_${analysis.symbol}',
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.error_outline_rounded,
            title: '${analysis.symbol} Severe Delta Imbalance ($deltaStr)',
            detail: analysis.rebalanceSuggestion.summaryText,
            metric: deltaStr,
            target: PortfolioAlertTarget.deltaNeutral,
            symbol: analysis.symbol,
            category: 'Hedging',
            actionLabel: 'Rebalance Delta',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      } else if (analysis.driftStatus == DeltaDriftStatus.mildDrift) {
        alerts.add(
          PortfolioAlert(
            id: 'delta_neutral_mild_${analysis.symbol}',
            severity: PortfolioAlertSeverity.info,
            icon: Icons.tune_rounded,
            title: '${analysis.symbol} Delta Rebalance Suggested',
            detail: analysis.rebalanceSuggestion.summaryText,
            metric: deltaStr,
            target: PortfolioAlertTarget.deltaNeutral,
            symbol: analysis.symbol,
            category: 'Hedging',
            actionLabel: 'Rebalance Delta',
            payload: {'symbol': analysis.symbol, 'analysis': analysis},
          ),
        );
      }
    }
    return alerts;
  }

  /// Evaluates whether a short call option position faces high probability of
  /// early assignment due to an upcoming ex-dividend date.
  /// Triggered when remaining extrinsic value <= 1.25x upcoming dividend within
  /// 7 calendar days of ex-dividend date.
  static PortfolioAlert? evaluateOptionEarlyAssignmentAlert(
    OptionAggregatePosition pos,
    DateTime now,
    List<DividendPaymentEvent>? dividendEvents,
  ) {
    final qty = pos.quantity ?? 0.0;
    if (qty <= 0) return null;

    final firstLeg = pos.legs.isNotEmpty ? pos.legs.first : null;
    final expDate =
        pos.optionInstrument?.expirationDate ?? firstLeg?.expirationDate;
    if (expDate == null) return null;

    final today = DateTime(now.year, now.month, now.day);
    final expDay = DateTime(expDate.year, expDate.month, expDate.day);
    final daysToExpiration = expDay.difference(today).inDays;
    if (daysToExpiration < 0) return null;

    final isShort = pos.direction == 'credit' ||
        pos.strategy.startsWith('short') ||
        pos.legs.any((l) => l.positionType == 'short');
    final optionType =
        (firstLeg?.optionType ?? pos.optionInstrument?.type ?? '')
            .toUpperCase();

    // Early assignment on ex-dividend applies to short calls
    if (!isShort || optionType != 'CALL') return null;

    final symbol = pos.symbol.isNotEmpty
        ? pos.symbol
        : (pos.optionInstrument?.chainSymbol ??
            pos.instrumentObj?.symbol ??
            'Option');

    // Find upcoming dividend event for symbol within 7 calendar days
    DividendPaymentEvent? upcomingDiv;
    if (dividendEvents != null && symbol.isNotEmpty) {
      for (final div in dividendEvents) {
        if (div.symbol.toUpperCase() == symbol.toUpperCase() &&
            div.exDividendDate != null) {
          final daysToEx = div.daysUntilExDividend(now);
          if (daysToEx != null && daysToEx >= 0 && daysToEx <= 7) {
            upcomingDiv = div;
            break;
          }
        }
      }
    }
    if (upcomingDiv == null) return null;

    final divAmount = upcomingDiv.rate ?? upcomingDiv.amount ?? 0.0;
    if (divAmount <= 0) return null;

    final strike = firstLeg?.strikePrice ?? pos.optionInstrument?.strikePrice;
    final spotPrice = pos.instrumentObj?.quoteObj?.lastTradePrice ??
        pos.instrumentObj?.quoteObj?.lastExtendedHoursTradePrice ??
        pos.instrumentObj?.quoteObj?.previousClose;

    if (strike == null || spotPrice == null) return null;

    final mark = pos.optionInstrument?.optionMarketData?.adjustedMarkPrice ??
        pos.optionInstrument?.optionMarketData?.markPrice ??
        (pos.averageOpenPrice != null ? pos.averageOpenPrice! / 100.0 : null);
    if (mark == null) return null;

    final intrinsic = max(0.0, spotPrice - strike);
    final extrinsic = max(0.0, mark - intrinsic);

    // Hazard condition: remaining extrinsic <= 1.25 * upcoming dividend
    if (extrinsic > 1.25 * divAmount) return null;

    final strikeStr =
        '\$${strike.toStringAsFixed(strike.truncateToDouble() == strike ? 0 : 2)}';
    final contractDesc = [
      symbol,
      strikeStr,
      'CALL',
    ].join(' ');

    final id = 'opt-exdiv-assignment-${pos.id.isNotEmpty ? pos.id : symbol}';
    final daysToEx = upcomingDiv.daysUntilExDividend(now) ?? 0;
    final exDivDateStr = upcomingDiv.exDividendDate != null
        ? '${upcomingDiv.exDividendDate!.month}/${upcomingDiv.exDividendDate!.day}'
        : 'soon';

    return PortfolioAlert(
      id: id,
      severity: PortfolioAlertSeverity.critical,
      icon: Icons.event_busy_outlined,
      title: '$contractDesc Ex-Div Assignment Hazard',
      detail:
          'Extrinsic value (\$${extrinsic.toStringAsFixed(2)}) is <= 1.25x upcoming dividend (\$${divAmount.toStringAsFixed(2)}) with ex-div in $daysToEx day${daysToEx == 1 ? '' : 's'} ($exDivDateStr). Long call holders capture more value by exercising early.',
      metric:
          'Extrinsic \$${extrinsic.toStringAsFixed(2)} vs Div \$${divAmount.toStringAsFixed(2)}',
      target: PortfolioAlertTarget.strategies,
      symbol: symbol,
      category: 'Expirations',
      actionLabel: 'Manage Defense',
      payload: {
        'symbol': symbol,
        'position': pos,
        'isShort': isShort,
        'isExDivRisk': true,
        'extrinsicValue': extrinsic,
        'dividendAmount': divAmount,
        'exDividendDate': upcomingDiv.exDividendDate,
      },
    );
  }

  /// Evaluates whether a 0DTE/1DTE short option position is pinned within 1.0%
  /// of its strike price, creating after-hours unhedged assignment risk and
  /// potential buying power margin shock.
  static PortfolioAlert? evaluateOptionPinRiskAlert(
    OptionAggregatePosition pos,
    DateTime now, {
    Account? account,
    UnifiedAccount? unifiedAccount,
  }) {
    final qty = pos.quantity ?? 0.0;
    if (qty <= 0) return null;

    final firstLeg = pos.legs.isNotEmpty ? pos.legs.first : null;
    final expDate =
        pos.optionInstrument?.expirationDate ?? firstLeg?.expirationDate;
    if (expDate == null) return null;

    final today = DateTime(now.year, now.month, now.day);
    final expDay = DateTime(expDate.year, expDate.month, expDate.day);
    final daysToExpiration = expDay.difference(today).inDays;

    // Pin risk evaluates for 0DTE and 1DTE positions
    if (daysToExpiration < 0 || daysToExpiration > 1) return null;

    final isShort = pos.direction == 'credit' ||
        pos.strategy.startsWith('short') ||
        pos.legs.any((l) => l.positionType == 'short');
    if (!isShort) return null;

    final strike = firstLeg?.strikePrice ?? pos.optionInstrument?.strikePrice;
    final spotPrice = pos.instrumentObj?.quoteObj?.lastTradePrice ??
        pos.instrumentObj?.quoteObj?.lastExtendedHoursTradePrice ??
        pos.instrumentObj?.quoteObj?.previousClose;

    if (strike == null || spotPrice == null || strike <= 0) return null;

    // Pinned within 1.0% of short strike
    final proximityPct = ((spotPrice - strike).abs() / strike) * 100.0;
    if (proximityPct > 1.0) return null;

    final symbol = pos.symbol.isNotEmpty
        ? pos.symbol
        : (pos.optionInstrument?.chainSymbol ??
            pos.instrumentObj?.symbol ??
            'Option');
    final strikeStr =
        '\$${strike.toStringAsFixed(strike.truncateToDouble() == strike ? 0 : 2)}';
    final optionType =
        (firstLeg?.optionType ?? pos.optionInstrument?.type ?? '')
            .toUpperCase();
    final contractDesc = [
      symbol,
      strikeStr,
      if (optionType.isNotEmpty) optionType,
    ].join(' ');

    final contracts = qty.abs();
    final notionalObligation = 100.0 * strike * contracts;
    final availableBuyingPower =
        unifiedAccount?.buyingPower ?? account?.buyingPower;

    final isMarginShock = availableBuyingPower != null &&
        notionalObligation > availableBuyingPower;
    final marginDeficit =
        isMarginShock ? notionalObligation - availableBuyingPower : 0.0;

    final id =
        'opt-pin-risk-${pos.id.isNotEmpty ? pos.id : symbol}-$daysToExpiration';

    final detail = isMarginShock
        ? '$contractDesc is pinned within ${proximityPct.toStringAsFixed(1)}% of strike at $daysToExpiration DTE. Assignment notional (${_currency.format(notionalObligation)}) exceeds buying power (${_currency.format(availableBuyingPower)}) by ${_currency.format(marginDeficit)}! Close or roll before market close.'
        : '$contractDesc is pinned within ${proximityPct.toStringAsFixed(1)}% of strike at $daysToExpiration DTE. After-hours unhedged assignment hazard; close or roll before market close.';

    return PortfolioAlert(
      id: id,
      severity: PortfolioAlertSeverity.critical,
      icon: isMarginShock ? Icons.warning_rounded : Icons.crisis_alert_outlined,
      title: isMarginShock
          ? '$contractDesc Margin Shock Pin Risk'
          : '$contractDesc 0DTE/1DTE Pin Risk',
      detail: detail,
      metric: isMarginShock
          ? 'Deficit -${_currency.format(marginDeficit)}'
          : 'Pin ${proximityPct.toStringAsFixed(2)}%',
      target: PortfolioAlertTarget.strategies,
      symbol: symbol,
      category: 'Expirations',
      actionLabel: isMarginShock ? 'Emergency Close' : 'Manage Defense',
      payload: {
        'symbol': symbol,
        'position': pos,
        'isShort': isShort,
        'isPinRisk': true,
        'isMarginShock': isMarginShock,
        'notionalObligation': notionalObligation,
        'marginDeficit': marginDeficit,
        'availableBuyingPower': availableBuyingPower,
      },
    );
  }

  /// Evaluates rolling hedge-ratio (β) drift relative to an active pair's entry
  /// β and emits a rebalance warning when drift exceeds [thresholdPercent].
  static PortfolioAlert? evaluatePairsBetaDriftAlert({
    required String pairId,
    required double entryBeta,
    required double currentBeta,
    int legAShares = 50,
    double thresholdPercent =
        PairsTradingService.defaultBetaDriftThresholdPercent,
  }) {
    final assessment = PairsTradingService.evaluateBetaDrift(
      pairId: pairId,
      entryBeta: entryBeta,
      currentBeta: currentBeta,
      legAShares: legAShares,
      thresholdPercent: thresholdPercent,
    );
    if (assessment == null || !assessment.requiresRebalance) return null;

    final sign = assessment.driftPercent >= 0 ? '+' : '';
    final delta = assessment.rebalanceShareDelta;
    final actionVerb = delta >= 0 ? 'Add $delta' : 'Trim ${delta.abs()}';

    return PortfolioAlert(
      id: 'pairs-beta-drift-$pairId',
      severity: assessment.driftPercent.abs() >= 30.0
          ? PortfolioAlertSeverity.critical
          : PortfolioAlertSeverity.warning,
      icon: Icons.balance_outlined,
      title: '$pairId Hedge β Drift '
          '($sign${assessment.driftPercent.toStringAsFixed(1)}%)',
      detail: 'Rolling β moved from ${entryBeta.toStringAsFixed(2)} to '
          '${currentBeta.toStringAsFixed(2)}. '
          '$actionVerb Leg B shares (${assessment.entryLegBShares} → '
          '${assessment.currentLegBShares}) to stay market-neutral.',
      metric: 'β ${currentBeta.toStringAsFixed(2)}',
      target: PortfolioAlertTarget.strategies,
      symbol: pairId.split('/').first,
      category: 'Risk',
      actionLabel: 'Rebalance Hedge',
      payload: {
        'pairId': pairId,
        'entryBeta': entryBeta,
        'currentBeta': currentBeta,
        'driftPercent': assessment.driftPercent,
        'rebalanceShareDelta': delta,
      },
    );
  }

  /// Evaluates cointegrated sector pairs for actionable Z-score dislocations
  /// (`±2.0σ` entry, `±0.25σ` mean-reversion unwind, or `±3.5σ` stop-loss).
  static List<PortfolioAlert> evaluatePairsDislocationAlerts({
    required List<PairsCointegrationResult> results,
    Set<String> heldSymbols = const {},
    int maxAlerts = 3,
  }) {
    if (results.isEmpty || maxAlerts <= 0) return const [];
    final prioritized =
        PairsTradingService.prioritizeForHoldings(results, heldSymbols);
    final normalizedHeld =
        heldSymbols.map((s) => s.trim().toUpperCase()).toSet();
    final alerts = <PortfolioAlert>[];

    for (final r in prioritized) {
      if (alerts.length >= maxAlerts) break;
      final isStop = r.signal == PairsSignal.stopLossDivergence;
      final isEntry = r.signal == PairsSignal.longSpread ||
          r.signal == PairsSignal.shortSpread;
      if (!isStop && (!isEntry || !r.isCointegrated)) continue;

      final holdsEither = normalizedHeld.contains(r.symbolA) ||
          normalizedHeld.contains(r.symbolB);
      final zStr = '${r.zScore >= 0 ? "+" : ""}${r.zScore.toStringAsFixed(2)}σ';

      alerts.add(
        PortfolioAlert(
          id: 'pairs-dislocation-${r.symbolA}-${r.symbolB}-${r.signal.wireValue}',
          severity: isStop
              ? PortfolioAlertSeverity.critical
              : (holdsEither
                  ? PortfolioAlertSeverity.warning
                  : PortfolioAlertSeverity.info),
          icon: isStop ? Icons.warning_amber_rounded : Icons.compare_arrows,
          title: '${r.pairId} ${r.signal.label} ($zStr)',
          detail: '${r.legInstruction} · ADF ${r.adfTStat.toStringAsFixed(2)} '
              '(${r.significanceLabel}) · β = ${r.hedgeRatio.toStringAsFixed(2)}'
              '${holdsEither ? " · Matches your holdings." : ""}',
          metric: 'Z $zStr',
          target: PortfolioAlertTarget.strategies,
          symbol: r.symbolA,
          category: 'Signals',
          actionLabel: isStop ? 'Review Stop-Loss' : 'Open Pairs Monitor',
          payload: {
            'symbolA': r.symbolA,
            'symbolB': r.symbolB,
            'pairId': r.pairId,
            'zScore': r.zScore,
            'signal': r.signal.wireValue,
          },
        ),
      );
    }
    return alerts;
  }

  /// Evaluates multi-leg options (verticals, iron condors, butterflies,
  /// calendars) within <= 3 DTE for [Short Strike, Long Strike] Pin-Cliff zones
  /// and weekend Reg-T margin jump.
  static PortfolioAlert? evaluateMultiLegPinCliffAlert(
    OptionAggregatePosition pos,
    DateTime now, {
    Account? account,
    UnifiedAccount? unifiedAccount,
    double? spotPriceOverride,
    double? atr,
    bool showBalances = true,
  }) {
    final spot = spotPriceOverride ??
        pos.instrumentObj?.quoteObj?.lastTradePrice ??
        pos.instrumentObj?.quoteObj?.lastExtendedHoursTradePrice ??
        pos.instrumentObj?.quoteObj?.previousClose ??
        0.0;
    final availableBuyingPower =
        unifiedAccount?.buyingPower ?? account?.buyingPower;

    final sim = PinCliffSimulatorService.analyzePosition(
      position: pos,
      spotPrice: spot,
      availableBuyingPower: availableBuyingPower,
      atr: atr,
      now: now,
    );
    if (sim == null) return null;

    final zone = sim.primaryZone;
    final scenario = sim.currentScenario;
    final isUrgent = sim.isSpotInPinCliff || scenario.buyingPowerDeficit > 0;
    final id =
        'opt-pin-cliff-${pos.id.isNotEmpty ? pos.id : sim.symbol}-${sim.dte}';
    final zoneLabel =
        '[\$${zone.shortStrike.toStringAsFixed(0)}, \$${zone.longStrike.toStringAsFixed(0)}]';
    final marginJumpStr =
        showBalances ? _currency.format(scenario.marginJump) : '••••';
    final deficitStr =
        showBalances ? _currency.format(scenario.buyingPowerDeficit) : '••••';

    return PortfolioAlert(
      id: id,
      severity: isUrgent
          ? PortfolioAlertSeverity.critical
          : PortfolioAlertSeverity.warning,
      icon:
          isUrgent ? Icons.warning_amber_rounded : Icons.crisis_alert_outlined,
      title: '${sim.symbol} Multi-Leg Pin-Cliff (${sim.dte} DTE)',
      detail: sim.isSpotInPinCliff
          ? 'Spot sits inside pin-cliff zone $zoneLabel. Weekend assignment projects ${scenario.projectedUnhedgedShares.abs()} unhedged shares and +$marginJumpStr Reg-T margin jump (deficit: $deficitStr).'
          : 'Spot is ${sim.distanceToPinPct.toStringAsFixed(1)}% from pin-cliff zone $zoneLabel. Close or roll spread before Friday 4:00 PM ET.',
      metric: scenario.buyingPowerDeficit > 0
          ? 'Deficit -$deficitStr'
          : (sim.isSpotInPinCliff
              ? 'IN PIN CLIFF'
              : '${sim.distanceToPinPct.toStringAsFixed(1)}% to Pin'),
      target: PortfolioAlertTarget.strategies,
      symbol: sim.symbol,
      category: 'Expirations',
      actionLabel: isUrgent ? 'Close / Roll Spread' : 'Simulate Pin Cliff',
      payload: {
        'symbol': sim.symbol,
        'position': pos,
        'isPinCliff': true,
        'dte': sim.dte,
        'marginJump': scenario.marginJump,
        'buyingPowerDeficit': scenario.buyingPowerDeficit,
      },
    );
  }

  static List<PortfolioAlert> _optionExpirationAlerts(
    List<OptionAggregatePosition> optionPositions,
    DateTime now, {
    Account? account,
    UnifiedAccount? unifiedAccount,
    List<DividendPaymentEvent>? dividendEvents,
    bool showBalances = true,
  }) {
    final alerts = <PortfolioAlert>[];
    final today = DateTime(now.year, now.month, now.day);

    for (final pos in optionPositions) {
      final qty = pos.quantity ?? 0.0;
      if (qty <= 0) continue;

      final firstLeg = pos.legs.isNotEmpty ? pos.legs.first : null;
      final expDate =
          pos.optionInstrument?.expirationDate ?? firstLeg?.expirationDate;
      if (expDate == null) continue;

      final expDay = DateTime(expDate.year, expDate.month, expDate.day);
      final daysToExpiration = expDay.difference(today).inDays;

      // Ignore already past/expired contracts (> 0 days in the past)
      if (daysToExpiration < 0) continue;

      // 1. Evaluate Ex-Dividend Early Assignment Hazard
      final exDivAlert =
          evaluateOptionEarlyAssignmentAlert(pos, now, dividendEvents);
      if (exDivAlert != null) {
        alerts.add(exDivAlert);
      }

      // 2. Evaluate 0DTE/1DTE Pin Risk & Margin Shock
      final pinAlert = evaluateOptionPinRiskAlert(
        pos,
        now,
        account: account,
        unifiedAccount: unifiedAccount,
      );
      if (pinAlert != null) {
        alerts.add(pinAlert);
      }

      // 2b. Evaluate Multi-Leg <= 3 DTE Pin-Cliff & Weekend Margin Jump
      final pinCliffAlert = evaluateMultiLegPinCliffAlert(
        pos,
        now,
        account: account,
        unifiedAccount: unifiedAccount,
        showBalances: showBalances,
      );
      if (pinCliffAlert != null) {
        alerts.add(pinCliffAlert);
      }

      // Only alert within the immediate expiration window (<= 3 calendar days)
      if (daysToExpiration > 3) continue;

      final symbol = pos.symbol.isNotEmpty
          ? pos.symbol
          : (pos.optionInstrument?.chainSymbol ?? 'Option');
      final strike = firstLeg?.strikePrice ?? pos.optionInstrument?.strikePrice;
      final strikeStr = strike != null
          ? '\$${strike.toStringAsFixed(strike.truncateToDouble() == strike ? 0 : 2)}'
          : '';
      final optionType =
          (firstLeg?.optionType ?? pos.optionInstrument?.type ?? '')
              .toUpperCase();
      final isShort = pos.direction == 'credit' ||
          pos.strategy.startsWith('short') ||
          pos.legs.any((l) => l.positionType == 'short');

      // Determine spot price and moneyness if available
      final spotPrice = pos.instrumentObj?.quoteObj?.lastTradePrice ??
          pos.instrumentObj?.quoteObj?.lastExtendedHoursTradePrice ??
          pos.instrumentObj?.quoteObj?.previousClose;

      bool? isItm;
      if (spotPrice != null && strike != null) {
        if (optionType == 'CALL') {
          isItm = spotPrice >= strike;
        } else if (optionType == 'PUT') {
          isItm = spotPrice <= strike;
        }
      }

      final moneynessStr = isItm == null
          ? ''
          : isItm
              ? 'ITM'
              : 'OTM';

      final contractDesc = [
        symbol,
        if (strikeStr.isNotEmpty) strikeStr,
        if (optionType.isNotEmpty) optionType,
      ].join(' ');

      final id =
          'opt-exp-${pos.id.isNotEmpty ? pos.id : symbol}-$daysToExpiration';

      if (daysToExpiration == 0) {
        // 0 DTE: Expiring Today
        final String detail;
        if (isShort) {
          detail =
              '$contractDesc expires today. High risk of assignment or delivery obligation at 4:00 PM ET.';
        } else if (isItm == true) {
          detail =
              '$contractDesc is In-The-Money ($moneynessStr) and expires today. Will be automatically exercised unless closed before market close.';
        } else if (isItm == false) {
          detail =
              '$contractDesc is Out-of-The-Money ($moneynessStr) and expires today. Will expire worthless at market close unless underlying moves.';
        } else {
          detail =
              '$contractDesc expires today. Review to close, exercise, or roll before market close.';
        }

        alerts.add(
          PortfolioAlert(
            id: id,
            severity: PortfolioAlertSeverity.critical,
            icon:
                isShort ? Icons.assignment_late_outlined : Icons.timer_outlined,
            title: '$contractDesc expires today',
            detail: detail,
            metric: '0 DTE${moneynessStr.isNotEmpty ? ' • $moneynessStr' : ''}',
            target: isShort
                ? PortfolioAlertTarget.strategies
                : PortfolioAlertTarget.optionPositions,
            symbol: symbol,
            category: 'Expirations',
            actionLabel: isShort ? 'Manage Defense' : 'View Options',
            payload: {'symbol': symbol, 'position': pos, 'isShort': isShort},
          ),
        );
      } else if (daysToExpiration == 1) {
        // 1 DTE: Expiring Tomorrow
        final String detail;
        if (isShort) {
          detail =
              '$contractDesc expires tomorrow. Consider rolling or closing to manage assignment exposure.';
        } else if (isItm == true) {
          detail =
              '$contractDesc is ITM and expires tomorrow. Plan for exercise, rolling, or taking profit.';
        } else if (isItm == false) {
          detail =
              '$contractDesc is OTM and expires tomorrow. Rapid theta decay in effect; assess rolling or exit.';
        } else {
          detail =
              '$contractDesc expires tomorrow. Review positions before final trading session.';
        }

        alerts.add(
          PortfolioAlert(
            id: id,
            severity: PortfolioAlertSeverity.warning,
            icon: Icons.alarm_on_outlined,
            title: '$contractDesc expires tomorrow',
            detail: detail,
            metric: '1 DTE${moneynessStr.isNotEmpty ? ' • $moneynessStr' : ''}',
            target: isShort
                ? PortfolioAlertTarget.strategies
                : PortfolioAlertTarget.optionPositions,
            symbol: symbol,
            category: 'Expirations',
            actionLabel: isShort ? 'Manage Defense' : 'View Options',
            payload: {'symbol': symbol, 'position': pos, 'isShort': isShort},
          ),
        );
      } else {
        // 2-3 DTE: Expiring Soon
        final severity = (isShort || isItm == true)
            ? PortfolioAlertSeverity.warning
            : PortfolioAlertSeverity.info;
        final detail = isShort
            ? '$contractDesc expires in $daysToExpiration days. Monitor underlying price for assignment buffer.'
            : '$contractDesc expires in $daysToExpiration days. Evaluate options strategy roll or profit targets as theta decay accelerates.';

        alerts.add(
          PortfolioAlert(
            id: id,
            severity: severity,
            icon: Icons.event_available_outlined,
            title: '$contractDesc expires in $daysToExpiration days',
            detail: detail,
            metric:
                '${daysToExpiration}d DTE${moneynessStr.isNotEmpty ? ' • $moneynessStr' : ''}',
            target: isShort
                ? PortfolioAlertTarget.strategies
                : PortfolioAlertTarget.optionPositions,
            symbol: symbol,
            category: 'Expirations',
            actionLabel: isShort ? 'Manage Defense' : 'View Options',
            payload: {'symbol': symbol, 'position': pos, 'isShort': isShort},
          ),
        );
      }
    }

    return alerts;
  }

  static List<PortfolioAlert> _riskCopilotAlerts(RiskCopilotReport? report) {
    if (report == null || !report.hasElevatedRisk) return const [];
    final alerts = <PortfolioAlert>[];

    // 1. Critical and High gap risk alerts
    for (final gap in report.gapRisks) {
      if (gap.severity == RiskCopilotSeverity.critical ||
          gap.severity == RiskCopilotSeverity.high) {
        alerts.add(
          PortfolioAlert(
            id: 'risk_copilot_gap_${gap.symbol}',
            severity: gap.severity == RiskCopilotSeverity.critical
                ? PortfolioAlertSeverity.critical
                : PortfolioAlertSeverity.warning,
            icon: Icons.shield_outlined,
            title: '${gap.symbol} Overnight Gap Hazard',
            detail:
                '${gap.warningMessage} Suggestion: ${gap.mitigationAction}.',
            metric: '-\$${gap.potentialDollarLoss.toStringAsFixed(0)}',
            target: PortfolioAlertTarget.riskCopilot,
            symbol: gap.symbol,
            category: 'Risk Copilot',
            actionLabel: 'Review Copilot',
            payload: {'report': report, 'symbol': gap.symbol},
          ),
        );
      }
    }

    // 2. Critical and High earnings hazards
    for (final eh in report.earningsHazards) {
      if (eh.severity == RiskCopilotSeverity.critical ||
          eh.severity == RiskCopilotSeverity.high) {
        alerts.add(
          PortfolioAlert(
            id: 'risk_copilot_earnings_${eh.symbol}',
            severity: eh.severity == RiskCopilotSeverity.critical
                ? PortfolioAlertSeverity.critical
                : PortfolioAlertSeverity.warning,
            icon: Icons.event_busy_outlined,
            title: '${eh.symbol} ${eh.hazardType.label}',
            detail: '${eh.warningMessage} Action: ${eh.mitigationAction}.',
            metric: 'In ${eh.daysUntilEarnings}d',
            target: PortfolioAlertTarget.riskCopilot,
            symbol: eh.symbol,
            category: 'Risk Copilot',
            actionLabel: 'Review Copilot',
            payload: {'report': report, 'symbol': eh.symbol},
          ),
        );
      }
    }

    // 3. Severe delta hedges
    for (final dh in report.deltaHedges) {
      if (dh.severity == RiskCopilotSeverity.critical) {
        final deltaSign = dh.netDelta >= 0 ? '+' : '';
        alerts.add(
          PortfolioAlert(
            id: 'risk_copilot_delta_${dh.symbol}',
            severity: PortfolioAlertSeverity.critical,
            icon: Icons.tune_rounded,
            title:
                '${dh.symbol} Severe Delta Exposure ($deltaSign${dh.netDelta.toStringAsFixed(1)} Δ)',
            detail:
                '${dh.hedgeRationale.replaceFirst(RegExp(r'\.+$'), '')}. ${dh.hedgeRationale.contains('Recommended:') ? 'Alternative' : 'Recommended'}: ${dh.suggestedOptionHedge}.',
            metric: '$deltaSign${dh.netDelta.toStringAsFixed(1)} Δ',
            target: PortfolioAlertTarget.riskCopilot,
            symbol: dh.symbol,
            category: 'Risk Copilot',
            actionLabel: 'Hedge Delta',
            payload: {'report': report, 'symbol': dh.symbol},
          ),
        );
      }
    }

    // 4. Fallback overall critical alert
    if (report.overallSeverity == RiskCopilotSeverity.critical &&
        alerts.isEmpty) {
      alerts.add(
        PortfolioAlert(
          id: 'risk_copilot_critical_overview',
          severity: PortfolioAlertSeverity.critical,
          icon: Icons.warning_amber_rounded,
          title: report.statusHeadline,
          detail: report.summary,
          metric: '${report.overallScore.toStringAsFixed(0)}/100',
          target: PortfolioAlertTarget.riskCopilot,
          category: 'Risk Copilot',
          actionLabel: 'Review Copilot',
          payload: {'report': report},
        ),
      );
    }

    return alerts;
  }

  /// Evaluates a SmartAlertRule against a DeltaNeutralAnalysis.
  static bool evaluateDeltaNeutralAlert({
    required SmartAlertRule rule,
    required DeltaNeutralAnalysis analysis,
  }) {
    if (rule.type != AlertType.delta_neutral) return false;

    final drift = (analysis.netDelta - analysis.targetDelta).abs();
    switch (rule.condition) {
      case AlertCondition.delta_drift_exceeded:
      case AlertCondition.above:
        return drift >= rule.value;
      case AlertCondition.below:
        return drift <= rule.value;
      case AlertCondition.delta_rebalance_required:
        return analysis.driftStatus != DeltaDriftStatus.neutral;
      default:
        return drift >= rule.value;
    }
  }

  /// Filters out alerts whose target features are disabled by feature flags or unsupported by account.
  static List<PortfolioAlert> filterAlertsByFeatureAccess(
    List<PortfolioAlert> alerts, {
    UserRole? userRole,
    bool isPaper = false,
    FeatureAccessService? featureService,
  }) {
    final service = featureService ?? FeatureAccessService.instance;

    final isRiskGuardrailsEnabled = service.isFeatureEnabled(
      FeatureBundle.riskGuardrails,
      userRole: userRole,
    );
    final isAdvancedResearchEnabled = service.isFeatureEnabled(
      FeatureBundle.advancedResearch,
      userRole: userRole,
    );
    final isAdvancedTradingEnabled = service.isFeatureEnabled(
      FeatureBundle.advancedTrading,
      userRole: userRole,
    );
    final isAiResearchEnabled = service.isFeatureEnabled(
      FeatureBundle.aiResearch,
      userRole: userRole,
    );
    final isAccountToolsEnabled = service.isFeatureEnabled(
      FeatureBundle.accountTools,
      userRole: userRole,
    );
    final isAutomatedTradingEnabled = service.isFeatureEnabled(
      FeatureBundle.automatedTrading,
      userRole: userRole,
    );

    final filtered = <PortfolioAlert>[];

    for (final alert in alerts) {
      // 1. Risk circuit breakers & tilt alerts
      if (alert.id.startsWith('risk-circuit-breaker-') ||
          alert.id.startsWith('risk-tilt-')) {
        if (!isRiskGuardrailsEnabled) continue;
      }

      // Concentration risk fallback to instrument when rebalancing is disabled
      if (alert.id.startsWith('concentration-')) {
        if (!isAccountToolsEnabled) {
          filtered.add(PortfolioAlert(
            id: alert.id,
            severity: alert.severity,
            icon: alert.icon,
            title: alert.title,
            detail: alert.detail,
            metric: alert.metric,
            target: PortfolioAlertTarget.instrument,
            symbol: alert.symbol,
            category: alert.category,
            actionLabel: alert.symbol != null
                ? 'View ${alert.symbol}'
                : 'View Instrument',
            payload: alert.payload,
          ));
          continue;
        }
      }

      // 2. Filter based on alert target
      switch (alert.target) {
        case PortfolioAlertTarget.taxes:
          if (isPaper || !isAccountToolsEnabled) continue;
          filtered.add(alert);
          break;

        case PortfolioAlertTarget.rebalance:
          if (!isAccountToolsEnabled) continue;
          filtered.add(alert);
          break;

        case PortfolioAlertTarget.zeroDteRadar:
        case PortfolioAlertTarget.earningsIvCrush:
        case PortfolioAlertTarget.volatilityCone:
        case PortfolioAlertTarget.ivSurface:
        case PortfolioAlertTarget.congressionalTrading:
          if (!isAdvancedResearchEnabled) continue;
          filtered.add(alert);
          break;

        case PortfolioAlertTarget.deltaNeutral:
          if (!isAdvancedTradingEnabled) continue;
          filtered.add(alert);
          break;

        case PortfolioAlertTarget.riskCopilot:
          if (!isRiskGuardrailsEnabled || !isAiResearchEnabled) continue;
          filtered.add(alert);
          break;

        case PortfolioAlertTarget.newsIntelligence:
        case PortfolioAlertTarget.insights:
          if (!isAiResearchEnabled) continue;
          filtered.add(alert);
          break;

        case PortfolioAlertTarget.strategies:
          final hasStrategies =
              isAutomatedTradingEnabled || isAdvancedResearchEnabled;
          if (!hasStrategies) {
            // If strategies is disabled but it's an options expiration alert, fallback to optionPositions
            if (alert.category == 'Expirations' ||
                (alert.payload != null && alert.payload!['position'] != null) ||
                alert.id.contains('expir')) {
              filtered.add(PortfolioAlert(
                id: alert.id,
                severity: alert.severity,
                icon: alert.icon,
                title: alert.title,
                detail: alert.detail,
                metric: alert.metric,
                target: PortfolioAlertTarget.optionPositions,
                symbol: alert.symbol,
                category: alert.category,
                actionLabel: 'View Options',
                payload: alert.payload,
              ));
            }
            continue;
          }
          filtered.add(alert);
          break;

        case PortfolioAlertTarget.positions:
        case PortfolioAlertTarget.optionPositions:
        case PortfolioAlertTarget.performance:
        case PortfolioAlertTarget.risk:
        case PortfolioAlertTarget.pdtMonitor:
        case PortfolioAlertTarget.dripSettings:
        case PortfolioAlertTarget.dividends:
        case PortfolioAlertTarget.instrument:
        case PortfolioAlertTarget.optionDefense:
        case PortfolioAlertTarget.search:
        case PortfolioAlertTarget.none:
          filtered.add(alert);
          break;
      }
    }

    return filtered;
  }
}
