import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/options_yield_harvesting_service.dart';
import 'package:robinhood_options_mobile/services/single_leg_options_execution_service.dart';
import 'package:robinhood_options_mobile/services/pairs_trading_service.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/model/trade_signals_provider.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/strategy_archetype.dart';
import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';
import 'package:robinhood_options_mobile/services/entry_quote_evaluator.dart';
import 'package:robinhood_options_mobile/services/market_close_exit_tracker.dart';
import 'package:robinhood_options_mobile/services/earnings_blackout_service.dart';
import 'package:robinhood_options_mobile/services/macro_event_blackout_service.dart';
import 'package:robinhood_options_mobile/services/sector_velocity_service.dart';
import 'package:robinhood_options_mobile/services/strategy_drift_monitor_service.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_brokerage_service_factory.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_run_journal.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';
import 'package:robinhood_options_mobile/model/automated_trade_proposal.dart';
import 'package:robinhood_options_mobile/model/trade_lifecycle_event.dart';
import 'package:robinhood_options_mobile/services/agentic_approval_notification_service.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Summary result of a batch approval execution over multiple pending proposals.
class BatchApprovalResult {
  final int totalRequested;
  final int approvedCount;
  final int failedCount;
  final int droppedCount;
  final List<String> successfulSymbols;
  final List<String> failedSymbols;

  const BatchApprovalResult({
    required this.totalRequested,
    required this.approvedCount,
    required this.failedCount,
    required this.droppedCount,
    required this.successfulSymbols,
    required this.failedSymbols,
  });
}

class AgenticTradingCycleDependencies {
  final BrokerageUserStore userStore;
  final AccountStore accountStore;
  final InstrumentStore instrumentStore;
  final PortfolioStore portfolioStore;
  final TradeSignalsProvider tradeSignalsProvider;
  final InstrumentPositionStore instrumentPositionStore;
  final OptionPositionStore optionPositionStore;
  final PaperTradingStore paperTradingStore;
  final QuoteStore quoteStore;
  final bool requireFreshQuotes;

  const AgenticTradingCycleDependencies({
    required this.userStore,
    required this.accountStore,
    required this.instrumentStore,
    required this.portfolioStore,
    required this.tradeSignalsProvider,
    required this.instrumentPositionStore,
    required this.optionPositionStore,
    required this.paperTradingStore,
    required this.quoteStore,
    this.requireFreshQuotes = false,
  });

  factory AgenticTradingCycleDependencies.fromContext(BuildContext context) =>
      AgenticTradingCycleDependencies(
        userStore: Provider.of<BrokerageUserStore>(context, listen: false),
        accountStore: Provider.of<AccountStore>(context, listen: false),
        instrumentStore: Provider.of<InstrumentStore>(context, listen: false),
        portfolioStore: Provider.of<PortfolioStore>(context, listen: false),
        tradeSignalsProvider:
            Provider.of<TradeSignalsProvider>(context, listen: false),
        instrumentPositionStore:
            Provider.of<InstrumentPositionStore>(context, listen: false),
        optionPositionStore:
            Provider.of<OptionPositionStore>(context, listen: false),
        paperTradingStore:
            Provider.of<PaperTradingStore>(context, listen: false),
        quoteStore: Provider.of<QuoteStore>(context, listen: false),
        requireFreshQuotes: true,
      );
}

/// Non-mutating result of a pre-flight dry-run simulation cycle.
class DryRunSimulationResult {
  final bool success;
  final int signalsEvaluated;
  final int qualifiedSignals;
  final List<String> qualifiedSymbols;
  final String riskGuardStatus;
  final String summary;
  final DateTime timestamp;

  const DryRunSimulationResult({
    required this.success,
    required this.signalsEvaluated,
    required this.qualifiedSignals,
    required this.qualifiedSymbols,
    required this.riskGuardStatus,
    required this.summary,
    required this.timestamp,
  });
}

class AgenticTradingProvider with ChangeNotifier {
  static const String uiModePrefsKey = 'agentic_trading_ui_mode';
  static const Duration macroAssessmentFreshnessWindow = Duration(hours: 6);

  final FirebaseAnalytics _analytics;
  AgenticTradingUiMode _uiMode = AgenticTradingUiMode.simplified;
  bool _hasExplicitUiMode = false;
  bool _isDisposed = false;
  final Map<String, (DateTime?, String?, DateTime)> _earningsCache = {};
  List<YieldHarvestCandidate> _yieldCandidates = const [];
  List<YieldDefenseTrigger> _yieldDefenseTriggers = const [];
  DateTime? _lastYieldEvaluationAt;

  List<YieldHarvestCandidate> get yieldCandidates =>
      List.unmodifiable(_yieldCandidates);
  List<YieldDefenseTrigger> get yieldDefenseTriggers =>
      List.unmodifiable(_yieldDefenseTriggers);
  DateTime? get lastYieldEvaluationAt => _lastYieldEvaluationAt;

  /// Evaluates covered call / cash-secured put candidates and defensive roll
  /// triggers from current equity, option, and buying-power state, caching
  /// results on [yieldCandidates] and [yieldDefenseTriggers].
  Future<
      ({
        List<YieldHarvestCandidate> candidates,
        List<YieldDefenseTrigger> triggers,
      })> evaluateYieldHarvestingOpportunities({
    required List<InstrumentPosition> equityPositions,
    required List<OptionAggregatePosition> optionPositions,
    required double availableCash,
    Map<String, List<OptionInstrument>> optionChainsBySymbol = const {},
    Map<String, double> spotPricesBySymbol = const {},
    Map<String, double> rsiBySymbol = const {},
    Map<String, double> supportPricesBySymbol = const {},
    DateTime? now,
  }) async {
    final triggers =
        OptionsYieldHarvestingService.evaluateDefensiveRollTriggers(
      optionPositions: optionPositions,
      now: now,
    );

    final candidates = <YieldHarvestCandidate>[];
    if (_config.coveredCallHarvestingEnabled) {
      for (final pos in equityPositions) {
        if ((pos.quantity ?? 0) < 100) continue;
        final symbol = (pos.instrumentObj?.symbol ?? '').toUpperCase();
        if (symbol.isEmpty) continue;
        final chain = optionChainsBySymbol[symbol];
        final spot = spotPricesBySymbol[symbol] ??
            pos.instrumentObj?.quoteObj?.lastTradePrice ??
            0.0;
        if (chain == null || chain.isEmpty || spot <= 0) continue;
        candidates.addAll(
          OptionsYieldHarvestingService.scanCoveredCallCandidates(
            symbol: symbol,
            spotPrice: spot,
            optionChain: chain,
            equityPositions: equityPositions,
            existingOptionPositions: optionPositions,
            rsi: rsiBySymbol[symbol],
            minDelta: _config.yieldTargetDeltaMin,
            maxDelta: _config.yieldTargetDeltaMax,
            minDte: _config.yieldMinDte,
            maxDte: _config.yieldMaxDte,
            minAnnualizedYieldPercent: _config.yieldMinAnnualizedPercent,
            now: now,
          ),
        );
      }
    }

    if (_config.cashSecuredPutHarvestingEnabled && availableCash > 0) {
      for (final entry in optionChainsBySymbol.entries) {
        final symbol = entry.key.toUpperCase();
        final spot = spotPricesBySymbol[symbol] ?? 0.0;
        if (entry.value.isEmpty || spot <= 0) continue;
        candidates.addAll(
          OptionsYieldHarvestingService.scanCashSecuredPutCandidates(
            symbol: symbol,
            spotPrice: spot,
            supportOrPivotPrice: supportPricesBySymbol[symbol] ?? spot,
            availableCash: availableCash,
            optionChain: entry.value,
            minDelta: _config.yieldTargetDeltaMin,
            maxDelta: _config.yieldTargetDeltaMax,
            minDte: _config.yieldMinDte,
            maxDte: _config.yieldMaxDte,
            minAnnualizedYieldPercent: _config.yieldMinAnnualizedPercent,
            now: now,
          ),
        );
      }
    }

    candidates.sort(
      (a, b) => b.annualizedYieldPercent.compareTo(a.annualizedYieldPercent),
    );
    _yieldCandidates = candidates;
    _yieldDefenseTriggers = triggers;
    _lastYieldEvaluationAt = now ?? DateTime.now();

    final rollAlerts = triggers.where((t) => t.requiresRoll).length;
    if (candidates.isNotEmpty || rollAlerts > 0) {
      _log(
        '🌾 Yield Harvest scan: ${candidates.length} candidate${candidates.length == 1 ? '' : 's'}, '
        '$rollAlerts defensive roll alert${rollAlerts == 1 ? '' : 's'}',
      );
    }
    if (!_isDisposed) notifyListeners();
    return (candidates: candidates, triggers: triggers);
  }

  /// Evaluates single-leg directional and yield option proposals using
  /// [SingleLegOptionsExecutionService], enforcing approval-gated, Paper-first
  /// defaults and unconditional naked-short blocking.
  ///
  /// Evaluations are logged via [AutoTradeGateAuditService].
  List<SingleLegOptionEvaluationResult> evaluateSingleLegOptionProposals({
    required List<({String symbol, bool isBullish, double? ivRank})> signals,
    required Map<String, List<OptionInstrument>> optionChainsBySymbol,
    List<YieldHarvestCandidate> yieldCandidates = const [],
    List<InstrumentPosition> equityPositions = const [],
    List<OptionAggregatePosition> existingOptionPositions = const [],
    double availableCash = 0.0,
    Set<String> earningsBlackoutSymbols = const {},
    bool? inMacroBlackout,
    DateTime? now,
  }) {
    if (!_config.singleLegOptionsAutoEnabled) return const [];
    final results = <SingleLegOptionEvaluationResult>[];
    final decisions = <AutoTradeGateDecision>[];
    final resolvedMacroBlackout =
        inMacroBlackout ?? evaluateMacroBlackout(now: now).isBlackoutActive;

    if (_config.directionalOptionsEnabled) {
      for (final signal in signals) {
        final sym = signal.symbol.trim().toUpperCase();
        final chain = optionChainsBySymbol[sym] ?? const [];
        final isEarningsBlocked = earningsBlackoutSymbols.contains(sym) ||
            checkEarningsBlackoutForSymbol(sym, now: now).isBlackoutActive;
        final eval = SingleLegOptionsExecutionService.buildDirectionalProposal(
          symbol: sym,
          isBullish: signal.isBullish,
          optionChain: chain,
          minDelta: _config.optionsTargetDeltaMin,
          maxDelta: _config.optionsTargetDeltaMax,
          minDte: _config.optionsMinDte,
          maxDte: _config.optionsMaxDte,
          ivRank: signal.ivRank,
          maxIvRank: _config.optionsMaxIvRank,
          maxSpreadPercent: _config.optionsMaxSpreadPercent,
          maxPremiumRisk: _config.optionsMaxPremiumRisk,
          collarPercent: _config.optionsCollarPercent,
          inEarningsBlackout: isEarningsBlocked,
          inMacroBlackout: resolvedMacroBlackout,
          isPaperMode: _config.paperTradingMode,
          requireApproval: true,
          now: now,
        );
        results.add(eval);
        decisions.add(eval.toAuditDecision(now: now));
      }
    }

    for (final candidate in yieldCandidates) {
      final sym = candidate.symbol.trim().toUpperCase();
      final isEarningsBlocked = earningsBlackoutSymbols.contains(sym) ||
          checkEarningsBlackoutForSymbol(sym, now: now).isBlackoutActive;
      final eval = SingleLegOptionsExecutionService.buildYieldProposal(
        candidate: candidate,
        equityPositions: equityPositions,
        existingOptionPositions: existingOptionPositions,
        availableCash: availableCash,
        maxSpreadPercent: _config.optionsMaxSpreadPercent,
        collarPercent: _config.optionsCollarPercent,
        inEarningsBlackout: isEarningsBlocked,
        inMacroBlackout: resolvedMacroBlackout,
        isPaperMode: _config.paperTradingMode,
        requireApproval: true,
        now: now,
      );
      results.add(eval);
      decisions.add(eval.toAuditDecision(now: now));
    }

    if (decisions.isNotEmpty) {
      _recordGateDecisions(decisions);
    }
    return results;
  }

  /// Submits an approved [SingleLegOptionProposal] through the isolated Paper
  /// ledger when `isPaperMode` is true, or enqueues an approval-gated Live
  /// option proposal for manual review (never submits Live orders unattended).
  Future<bool> submitSingleLegOptionProposal({
    required SingleLegOptionProposal proposal,
    required PaperTradingStore paperStore,
    DocumentReference? userDocRef,
  }) async {
    if (proposal.shouldRetryOrder) {
      _log(
          '🛡️ Blocked option proposal with unsafe retry flag for ${proposal.symbol}');
      return false;
    }

    if (proposal.isPaperMode) {
      final isBuy = proposal.action == SingleLegOptionAction.buyToOpen ||
          proposal.action == SingleLegOptionAction.buyToClose;
      final positionEffect =
          (proposal.action == SingleLegOptionAction.buyToOpen ||
                  proposal.action == SingleLegOptionAction.sellToOpen)
              ? 'open'
              : 'close';
      await paperStore.executeOptionOrder(
        optionInstrument: proposal.optionInstrument,
        quantity: proposal.contracts.toDouble(),
        price: proposal.collaredLimitPrice,
        side: isBuy ? 'buy' : 'sell',
        orderType: 'limit',
        positionEffect: positionEffect,
      );
      _log(
        '🧪 Paper option executed: ${proposal.strategy.label} '
        '${proposal.symbol} \$${proposal.strike} (${proposal.dte}d) '
        '@ \$${proposal.collaredLimitPrice.toStringAsFixed(2)}',
      );
      return true;
    }

    if (userDocRef == null) {
      _log('⚠️ Cannot enqueue live option proposal: missing userDocRef.');
      return false;
    }

    final payload = <String, dynamic>{
      'symbol': proposal.symbol,
      'assetType': 'option',
      'optionStrategy': proposal.strategy.label,
      'action': proposal.action.label,
      'quantity': proposal.contracts,
      'strike': proposal.strike,
      'dte': proposal.dte,
      'delta': proposal.delta,
      if (proposal.ivRank != null) 'ivRank': proposal.ivRank,
      'price': proposal.collaredLimitPrice,
      'collaredLimitPrice': proposal.collaredLimitPrice,
      'estimatedPremiumRisk': proposal.estimatedPremiumRisk,
      'requiresApproval': true,
      'status': 'pending',
      'timestamp': DateTime.now().toIso8601String(),
      'rationale': proposal.rationale,
    };
    await userDocRef.collection('auto_trade_proposals').add(payload);
    _log(
      '📝 Live option proposal queued for approval: ${proposal.strategy.label} '
      '${proposal.symbol} \$${proposal.strike} (${proposal.dte}d)',
    );
    return true;
  }

  /// Convenience cycle hook evaluating and routing approved single-leg option
  /// proposals (Paper fills via [paperStore], Live proposals queued for
  /// approval in `auto_trade_proposals`). Returns the count submitted/queued.
  Future<int> runSingleLegOptionsCycle({
    required List<({String symbol, bool isBullish, double? ivRank})> signals,
    required Map<String, List<OptionInstrument>> optionChainsBySymbol,
    required PaperTradingStore paperStore,
    List<YieldHarvestCandidate> yieldCandidates = const [],
    List<InstrumentPosition> equityPositions = const [],
    List<OptionAggregatePosition> existingOptionPositions = const [],
    double availableCash = 0.0,
    DocumentReference? userDocRef,
    DateTime? now,
  }) async {
    if (!_config.singleLegOptionsAutoEnabled) return 0;
    final evaluations = evaluateSingleLegOptionProposals(
      signals: signals,
      optionChainsBySymbol: optionChainsBySymbol,
      yieldCandidates: yieldCandidates,
      equityPositions: equityPositions,
      existingOptionPositions: existingOptionPositions,
      availableCash: availableCash,
      now: now,
    );
    var submitted = 0;
    for (final eval in evaluations) {
      if (!eval.approved || eval.proposal == null) continue;
      final ok = await submitSingleLegOptionProposal(
        proposal: eval.proposal!,
        paperStore: paperStore,
        userDocRef: userDocRef,
      );
      if (ok) submitted++;
    }
    return submitted;
  }

  /// Evaluates automated TP, SL, DTE time-stop, pin-risk, and ex-dividend
  /// early-assignment exits for open single-leg option positions.
  SingleLegOptionExitDecision evaluateSingleLegOptionExit({
    required bool isShort,
    required bool isCall,
    required double entryPrice,
    required double currentBid,
    required double currentAsk,
    required double strike,
    required double underlyingPrice,
    required int dte,
    bool hasExDividendAssignmentRisk = false,
  }) {
    return SingleLegOptionsExecutionService.evaluateExit(
      isShort: isShort,
      isCall: isCall,
      entryPrice: entryPrice,
      currentBid: currentBid,
      currentAsk: currentAsk,
      strike: strike,
      underlyingPrice: underlyingPrice,
      dte: dte,
      takeProfitPercent: _config.optionsTakeProfitPercent,
      stopLossPercent: _config.optionsStopLossPercent,
      minExitDte: _config.optionsMinExitDte,
      pinProximityPercent: _config.optionsPinProximityPercent,
      collarPercent: _config.optionsCollarPercent,
      hasExDividendAssignmentRisk: hasExDividendAssignmentRisk,
    );
  }

  @visibleForTesting
  Future<List<dynamic>> Function(String symbol)? earningsLookupOverride;
  @visibleForTesting
  bool? tradingSessionAllowedOverride;

  /// Returns the latest cross-asset SPDR sector velocity snapshot from
  /// [macroAssessment], if available.
  SectorBreadthSnapshot? get sectorBreadthSnapshot =>
      _macroAssessment?.sectorBreadth;

  /// Evaluates [symbol] against the 11-sector SPDR relative velocity gate.
  SectorGateResult evaluateSectorVelocityGate({
    required String symbol,
    String? sectorHint,
    SectorBreadthSnapshot? snapshotOverride,
  }) {
    return SectorVelocityService.evaluatePreEntryGate(
      enabled: _config.enableSectorBreadthFilter,
      symbol: symbol,
      sectorHint: sectorHint,
      snapshot: snapshotOverride ?? _macroAssessment?.sectorBreadth,
    );
  }

  /// Evaluates the configured Tier-1 Macro Catalyst Blackout window using
  /// cached `macroAssessment` catalyst timestamps or deterministic fallback.
  MacroBlackoutResult evaluateMacroBlackout({
    DateTime? now,
    List<MacroCatalystEvent>? catalystsOverride,
  }) {
    return MacroEventBlackoutService.evaluateBlackout(
      enabled: _config.macroEventBlackoutEnabled,
      preEventMinutes: _config.macroPreEventMinutes,
      postEventMinutes: _config.macroPostEventMinutes,
      catalysts: catalystsOverride,
      cachedEvents: _macroAssessment?.macroCatalysts,
      cachedSource: _macroAssessment?.catalystCalendarSource,
      cachedUpdatedAt:
          _macroAssessment?.catalystUpdatedAt ?? _macroAssessment?.timestamp,
      now: now,
    );
  }

  /// Returns the resolved upcoming Tier-1 macro catalyst schedule with
  /// source/freshness provenance.
  MacroCatalystSchedule getUpcomingMacroCatalysts({DateTime? now}) {
    return MacroEventBlackoutService.resolveSchedule(
      cachedEvents: _macroAssessment?.macroCatalysts,
      cachedSource: _macroAssessment?.catalystCalendarSource,
      cachedUpdatedAt:
          _macroAssessment?.catalystUpdatedAt ?? _macroAssessment?.timestamp,
      now: now,
    );
  }

  /// Evaluates the configured Earnings Blackout Gate synchronously from a
  /// known [nextEarningsDate] and optional [timing] (`'am'` / `'pm'`).
  EarningsBlackoutResult checkEarningsBlackoutForSymbol(
    String symbol, {
    DateTime? nextEarningsDate,
    String? timing,
    DateTime? now,
    bool failClosedOnMissingDate = false,
  }) {
    final cached = _earningsCache[symbol.toUpperCase()];
    return EarningsBlackoutService.evaluateBlackout(
      enabled: _config.earningsBlackoutEnabled,
      blackoutDays: _config.earningsBlackoutDays,
      nextEarningsDate: nextEarningsDate ?? cached?.$1,
      timing: timing ?? cached?.$2,
      now: now,
      failClosedOnMissingDate: failClosedOnMissingDate,
    );
  }

  /// Resolves upcoming earnings for [symbol] (from [signal], cache,
  /// [earningsLookupOverride], or [brokerageService]) and evaluates blackout.
  Future<EarningsBlackoutResult> resolveEarningsBlackout({
    required String symbol,
    Map<String, dynamic>? signal,
    dynamic brokerageUser,
    dynamic brokerageService,
    dynamic instrumentStore,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now();
    final key = symbol.toUpperCase();

    DateTime? nextDate;
    String? timing;
    if (signal != null) {
      final rawDate = signal['nextEarningsDate'] ?? signal['earningsDate'];
      if (rawDate is DateTime) {
        nextDate = rawDate;
      } else if (rawDate != null) {
        nextDate = DateTime.tryParse(rawDate.toString());
      }
      timing = (signal['earningsTiming'] ?? signal['timing'])?.toString();
    }

    if (nextDate == null) {
      final cached = _earningsCache[key];
      if (cached != null &&
          current.difference(cached.$3) < const Duration(hours: 6)) {
        nextDate = cached.$1;
        timing = cached.$2;
      } else if (earningsLookupOverride != null) {
        try {
          final raw = await earningsLookupOverride!(key);
          final parsed =
              EarningsBlackoutService.extractNextEarnings(raw, now: current);
          nextDate = parsed.$1;
          timing = parsed.$2;
          _earningsCache[key] = (nextDate, timing, current);
        } catch (_) {
          // Fail-closed when explicit earnings lookup errors.
          return EarningsBlackoutService.evaluateBlackout(
            enabled: _config.earningsBlackoutEnabled,
            blackoutDays: _config.earningsBlackoutDays,
            now: current,
            failClosedOnMissingDate: true,
          );
        }
      } else if (brokerageService != null &&
          brokerageUser != null &&
          instrumentStore != null) {
        try {
          dynamic instrumentObj;
          for (final item in (instrumentStore.items as Iterable? ?? const [])) {
            if (item.symbol?.toString().toUpperCase() == key) {
              instrumentObj = item;
              break;
            }
          }
          List<dynamic>? rawEarnings =
              instrumentObj?.earningsObj as List<dynamic>?;
          if ((rawEarnings == null || rawEarnings.isEmpty) &&
              instrumentObj?.id != null) {
            rawEarnings = await brokerageService.getEarnings(
              brokerageUser,
              instrumentObj.id.toString(),
            ) as List<dynamic>?;
          }
          final parsed = EarningsBlackoutService.extractNextEarnings(
            rawEarnings,
            now: current,
          );
          nextDate = parsed.$1;
          timing = parsed.$2;
          _earningsCache[key] = (nextDate, timing, current);
        } catch (_) {
          // Non-fatal if brokerage does not provide earnings calendar.
        }
      }
    }

    return EarningsBlackoutService.evaluateBlackout(
      enabled: _config.earningsBlackoutEnabled,
      blackoutDays: _config.earningsBlackoutDays,
      nextEarningsDate: nextDate,
      timing: timing,
      now: current,
    );
  }

  /// Evaluates the opt-in Pre-Earnings IV Expansion Harvester for [symbol].
  PreEarningsIvHarvesterSignal evaluatePreEarningsHarvesterForSymbol(
    String symbol, {
    DateTime? nextEarningsDate,
    String? timing,
    EarningsMoveAnalysis? analysis,
    bool hasOpenHarvesterPosition = false,
    DateTime? now,
  }) {
    final cached = _earningsCache[symbol.toUpperCase()];
    return EarningsBlackoutService.evaluatePreEarningsIvHarvester(
      symbol: symbol,
      enabled: _config.preEarningsIvHarvesterEnabled,
      nextEarningsDate: nextEarningsDate ?? cached?.$1,
      timing: timing ?? cached?.$2,
      analysis: analysis,
      hasOpenHarvesterPosition: hasOpenHarvesterPosition,
      entryMinDays: _config.preEarningsIvEntryMinDays,
      entryMaxDays: _config.preEarningsIvEntryMaxDays,
      exitHoursBefore: _config.preEarningsIvExitHoursBefore,
      now: now,
    );
  }

  AgenticTradingUiMode get uiMode => _uiMode;

  AgenticTradingProvider({FirebaseAnalytics? analytics})
      : _analytics = analytics ?? FirebaseAnalytics.instance {
    loadCachedMacroAssessment();
    unawaited(loadUiMode());
  }

  /// Loads the persisted progressive disclosure UI mode from SharedPreferences.
  Future<void> loadUiMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_isDisposed || _hasExplicitUiMode) return;
      final modeStr = prefs.getString(uiModePrefsKey);
      final loadedMode = modeStr == AgenticTradingUiMode.quantPro.name
          ? AgenticTradingUiMode.quantPro
          : AgenticTradingUiMode.simplified;
      if (_uiMode != loadedMode) {
        _uiMode = loadedMode;
        notifyListeners();
      }
    } catch (_) {
      // Ignore local preference read failures
    }
  }

  /// Switches between Simplified and Quant Pro UI modes without altering config state.
  Future<void> setUiMode(AgenticTradingUiMode mode) async {
    _hasExplicitUiMode = true;
    if (_uiMode != mode && !_isDisposed) {
      _uiMode = mode;
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(uiModePrefsKey, mode.name);
    } catch (_) {
      // Ignore local preference write failures
    }
  }

  static bool get _isFirebaseAuthenticated {
    try {
      return FirebaseAuth.instance.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  static String createCycleDiagnosticId() => const Uuid().v4();

  @visibleForTesting
  static int countAcceptedCycleSignals(dynamic processedSignals) {
    if (processedSignals is! List) return 0;
    return processedSignals
        .whereType<Map>()
        .where((signal) => signal['processedStatus'] == 'Accepted')
        .length;
  }

  @visibleForTesting
  static ({String phase, String reason}) cycleDiagnosticOutcome({
    required bool blocked,
    required int signalsEvaluated,
    required int signalsAccepted,
    bool fetchFailed = false,
  }) {
    if (blocked) return (phase: 'blocked', reason: 'cycle_blocked');
    if (fetchFailed) return (phase: 'failed', reason: 'signal_fetch_failed');
    if (signalsEvaluated == 0) {
      return (phase: 'completed', reason: 'no_signals');
    }
    if (signalsAccepted == 0) {
      return (phase: 'completed', reason: 'no_qualified_signals');
    }
    return (phase: 'completed', reason: 'cycle_completed');
  }

  static Future<void> logCycleDiagnostic({
    required String cycleId,
    required String phase,
    required String trigger,
    required String reason,
    bool? paperMode,
    String? tradingMode,
    String? quoteSource,
    int? signalsFetched,
    int? signalsEvaluated,
    int? signalsAccepted,
    int? ordersExecuted,
    int? positionsMonitored,
    int? exitsExecuted,
    int? durationMs,
  }) async {
    final data = <String, dynamic>{
      'cycleId': cycleId,
      'phase': phase,
      'trigger': trigger,
      'reason': reason,
      if (paperMode != null) 'paperMode': paperMode,
      if (tradingMode != null) 'tradingMode': tradingMode,
      if (quoteSource != null) 'quoteSource': quoteSource,
      if (signalsFetched != null) 'signalsFetched': signalsFetched,
      if (signalsEvaluated != null) 'signalsEvaluated': signalsEvaluated,
      if (signalsAccepted != null) 'signalsAccepted': signalsAccepted,
      if (ordersExecuted != null) 'ordersExecuted': ordersExecuted,
      if (positionsMonitored != null) 'positionsMonitored': positionsMonitored,
      if (exitsExecuted != null) 'exitsExecuted': exitsExecuted,
      if (durationMs != null) 'durationMs': durationMs,
    };

    Future<void> recordCycleEvent({
      required String event,
      String? eventReason,
    }) async {
      try {
        await AgenticTradingRunJournal.record(
          event: event,
          trigger: trigger,
          phase: phase,
          reason: eventReason ?? reason,
          cycleId: cycleId,
        );
      } catch (error) {
        debugPrint(
            'Could not persist background diagnostic: ${error.runtimeType}');
      }
    }

    try {
      await recordCycleEvent(event: 'cycle_diagnostic');
      if (trigger == 'background') {
        try {
          if (!await AgenticTradingRunJournal.shouldUploadBackgroundDiagnostic(
              reason: reason)) {
            await recordCycleEvent(event: 'cloud_log_coalesced');
            return;
          }
        } catch (error) {
          debugPrint(
              'Could not check diagnostic upload throttle: ${error.runtimeType}');
          await recordCycleEvent(
            event: 'cloud_log_throttle_check_failed',
            eventReason: error.runtimeType.toString(),
          );
          return;
        }
      }
      if (!_isFirebaseAuthenticated) return;
      await FirebaseFunctions.instance
          .httpsCallable('logAgenticTradingCycle')
          .call(data)
          .timeout(const Duration(seconds: 4));
    } catch (error) {
      debugPrint('Auto-trade diagnostics unavailable: ${error.runtimeType}');
      await recordCycleEvent(
        event: 'cloud_log_failed',
        eventReason: error.runtimeType.toString(),
      );
      return;
    }
    if (trigger == 'background') {
      try {
        await AgenticTradingRunJournal.markBackgroundDiagnosticUploaded(
          reason: reason,
        );
      } catch (error) {
        debugPrint(
            'Could not persist diagnostic upload throttle: ${error.runtimeType}');
        await recordCycleEvent(
          event: 'cloud_log_upload_marker_failed',
          eventReason: error.runtimeType.toString(),
        );
      }
    }
    await recordCycleEvent(event: 'cloud_log_uploaded');
  }

  // Constants
  static const int _tradeDelaySeconds =
      2; // Delay between auto-trades to avoid rate limiting

  /// Simulate paper order without calling broker API
  http.Response _simulatePaperOrder(
    String action,
    String symbol,
    int quantity,
    double price, {
    String state = 'filled',
    String? orderId,
  }) {
    // Simulate successful order response
    final id = orderId ?? 'paper_${DateTime.now().millisecondsSinceEpoch}';
    final isFilled = state == 'filled';
    final simulatedResponse = {
      'id': id,
      'symbol': symbol,
      'side': action.toLowerCase(),
      'quantity': quantity,
      'price': price,
      'state': state,
      'type': 'market',
      'time_in_force': 'gtc',
      'executions': isFilled
          ? [
              {
                'price': price.toString(),
                'quantity': quantity.toString(),
                'timestamp': DateTime.now().toIso8601String(),
              }
            ]
          : [],
    };

    return http.Response(
      jsonEncode(simulatedResponse),
      200,
      headers: {'content-type': 'application/json'},
    );
  }

  AgenticTradingConfig _config =
      AgenticTradingConfig(strategyConfig: TradeStrategyConfig());

  // Auto-trade state tracking
  bool _isAutoTrading = false;
  bool _showAutoTradingVisual =
      false; // Extended visual state (persists for 3s)
  Timer? _autoTradingVisualTimer;
  Timer? _logNotifyTimer;
  Timer? _autoTradeTimer;
  DocumentReference? _autoTradeUserDocRef;
  bool _isMonitoringExits = false;
  DateTime? _lastAutoTradeTime;
  int _dailyTradeCount = 0;
  DateTime? _dailyTradeCountResetDate;
  bool _emergencyStopActivated = false;
  bool _emergencyStopWritePending = false;
  final MarketCloseExitTracker _marketCloseExitTracker =
      MarketCloseExitTracker();
  Map<String, dynamic>? _latestMarketCloseExitStatus;
  final List<Map<String, dynamic>> _autoTradeHistory = [];
  String? _loadingAutoTradeHistoryPath;
  String? _loadedAutoTradeHistoryPath;
  // Track automated BUY trades for TP/SL monitoring (with quantity and entry price)
  // Each entry: {symbol, quantity, entryPrice, timestamp}
  List<Map<String, dynamic>> _automatedBuyTrades = [];
  // Pending orders requiring approval
  final List<Map<String, dynamic>> _pendingOrders = [];

  // Auto-trade timer countdown
  DateTime? _nextAutoTradeTime;
  int _autoTradeCountdownSeconds = 0;

  // Last auto-trade execution result
  Map<String, dynamic>? _lastAutoTradeResult;
  List<Map<String, dynamic>> _signalProcessingHistory = [];
  List<AutoTradeGateDecision> _gateDecisions = [];
  bool _gateDecisionsLoaded = false;

  // Signal processing tracking
  final Map<String, int> _processedSignalTimestamps = {};

  // Activity Log
  final List<String> _activityLog = [];
  final Map<String, DateTime> _recentActivityMessages = {};
  List<String> get activityLog => _activityLog;

  // Macro Assessment
  MacroAssessment? _macroAssessment;
  MacroAssessment? get macroAssessment => _macroAssessment;
  bool get isMacroAssessmentStale {
    final assessment = _macroAssessment;
    return assessment != null &&
        DateTime.now().difference(assessment.timestamp) >
            macroAssessmentFreshnessWindow;
  }

  @visibleForTesting
  set macroAssessmentForTesting(MacroAssessment? assessment) =>
      _macroAssessment = assessment;
  MacroAssessment? _previousMacroAssessment;
  MacroAssessment? get previousMacroAssessment => _previousMacroAssessment;
  @visibleForTesting
  set previousMacroAssessmentForTesting(MacroAssessment? assessment) =>
      _previousMacroAssessment = assessment;
  List<MacroAssessment> _macroHistory = [];
  List<MacroAssessment> get macroHistory => _macroHistory;
  int _macroHistoryLoadedLimit = 0;
  int get macroHistoryLoadedLimit => _macroHistoryLoadedLimit;
  bool _isMacroHistoryLoading = false;
  bool get isMacroHistoryLoading => _isMacroHistoryLoading;
  bool _isAiAnalysisLoading = false;
  bool get isAiAnalysisLoading => _isAiAnalysisLoading;

  MacroAssessment _getMockMacroAssessment() {
    final now = DateTime.now();
    return MacroAssessment(
      status: 'BULLISH',
      score: 72,
      confidence: 84,
      economicCycle: 'Expansion',
      inflationYoY: 2.6,
      officialInflation: OfficialInflationData(
        cpiYoY: 2.6,
        cpiMoM: 0.2,
        cpiYoYDelta: -0.1,
        coreCpiYoY: 3.1,
        coreCpiMoM: 0.25,
        coreCpiYoYDelta: -0.05,
        corePceYoY: 2.8,
        corePceMoM: 0.2,
        corePceYoYDelta: -0.08,
        fedFundsRate: 4.33,
        fedFundsReleaseDate: '2026-11-01',
        realPolicyRate: 1.53,
        cpiReleaseDate: '2026-11-01',
        coreCpiReleaseDate: '2026-11-01',
        corePceReleaseDate: '2026-10-01',
        latestReleaseDate: '2026-11-01',
        source: 'FRED (BLS / BEA)',
        fetchedAt: now,
      ),
      signalDivergence: SignalDivergence(
        bullishCount: 14,
        bearishCount: 3,
        neutralCount: 5,
        isConflicted: false,
      ),
      indicators: MacroIndicators(
        vix: MacroIndicator(
          value: 14.85,
          signal: 'BULLISH',
          trend: 'Falling',
          momentum: '-1.2/wk',
        ),
        tnx: MacroIndicator(
          value: 4.12,
          signal: 'NEUTRAL',
          trend: 'Stable',
          momentum: '+0.03',
        ),
        marketTrend: MacroIndicator(
          value: 584.50,
          signal: 'BULLISH',
          trend: 'Uptrend',
          momentum: 'Above 20/50/200 SMA',
        ),
        technologyLeadership: MacroIndicator(
          value: 492.30,
          signal: 'BULLISH',
          trend: 'Outperforming',
          momentum: '+1.8% vs SPY',
        ),
        yieldCurve: MacroIndicator(
          value: 0.18,
          signal: 'BULLISH',
          trend: 'Normalizing',
          momentum: 'Disinverted',
        ),
        gold: MacroIndicator(
          value: 2680.50,
          signal: 'NEUTRAL',
          trend: 'Consolidating',
        ),
        oil: MacroIndicator(
          value: 71.40,
          signal: 'NEUTRAL',
          trend: 'Rangebound',
        ),
        dxy: MacroIndicator(
          value: 103.20,
          signal: 'NEUTRAL',
          trend: 'Softening',
        ),
        btc: MacroIndicator(
          value: 68500.0,
          signal: 'BULLISH',
          trend: 'Breakout',
        ),
        hyg: MacroIndicator(
          value: 78.40,
          signal: 'BULLISH',
          trend: 'Tight Spreads',
        ),
        putCallRatio: MacroIndicator(
          value: 0.68,
          signal: 'BULLISH',
          trend: 'Greed',
        ),
        advDecline: MacroIndicator(
          value: 2.15,
          signal: 'BULLISH',
          trend: 'Broad Participation',
        ),
        inflationExpectations: MacroIndicator(
          value: 2.32,
          signal: 'BULLISH',
          trend: 'Anchored 2.3%',
        ),
      ),
      sectorRotation: SectorRotation(
        bullish: [
          'Technology (XLK)',
          'Communication (XLC)',
          'Financials (XLF)'
        ],
        bearish: [
          'Utilities (XLU)',
          'Real Estate (XLRE)',
          'Consumer Staples (XLP)'
        ],
      ),
      sectorBreadth: SectorBreadthSnapshot(
        sectors: const [
          SectorVelocityItem(
            etf: 'XLK',
            sectorName: 'Technology',
            return5d: 0.032,
            return20d: 0.068,
            relative5dVsSpy: 0.021,
            relative20dVsSpy: 0.034,
            velocityScore: 0.026,
            alignment: SectorAlignment.leading,
          ),
          SectorVelocityItem(
            etf: 'XLC',
            sectorName: 'Communication Services',
            return5d: 0.025,
            return20d: 0.052,
            relative5dVsSpy: 0.014,
            relative20dVsSpy: 0.018,
            velocityScore: 0.016,
            alignment: SectorAlignment.leading,
          ),
          SectorVelocityItem(
            etf: 'XLF',
            sectorName: 'Financials',
            return5d: 0.019,
            return20d: 0.044,
            relative5dVsSpy: 0.008,
            relative20dVsSpy: 0.010,
            velocityScore: 0.009,
            alignment: SectorAlignment.leading,
          ),
          SectorVelocityItem(
            etf: 'XLI',
            sectorName: 'Industrials',
            return5d: 0.011,
            return20d: 0.031,
            relative5dVsSpy: 0.0,
            relative20dVsSpy: -0.003,
            velocityScore: -0.001,
            alignment: SectorAlignment.neutral,
          ),
          SectorVelocityItem(
            etf: 'XLE',
            sectorName: 'Energy',
            return5d: 0.004,
            return20d: 0.018,
            relative5dVsSpy: -0.007,
            relative20dVsSpy: -0.016,
            velocityScore: -0.011,
            alignment: SectorAlignment.neutral,
          ),
          SectorVelocityItem(
            etf: 'XLU',
            sectorName: 'Utilities',
            return5d: -0.012,
            return20d: -0.015,
            relative5dVsSpy: -0.023,
            relative20dVsSpy: -0.049,
            velocityScore: -0.033,
            alignment: SectorAlignment.lagging,
          ),
          SectorVelocityItem(
            etf: 'XLRE',
            sectorName: 'Real Estate',
            return5d: -0.016,
            return20d: -0.022,
            relative5dVsSpy: -0.027,
            relative20dVsSpy: -0.056,
            velocityScore: -0.039,
            alignment: SectorAlignment.lagging,
          ),
        ],
        spyReturn5d: 0.011,
        spyReturn20d: 0.034,
        breadthPositive20dRatio: 0.71,
        breadthOutperformingSpyRatio: 0.43,
        computedAtUtc: DateTime.now().toUtc(),
      ),
      assetAllocation: AssetAllocation(
        equity: '65%',
        fixedIncome: '20%',
        cash: '10%',
        commodities: '5%',
      ),
      strategies: [
        MacroStrategy(
          name: 'Tech Momentum & Growth',
          icon: 'trending_up',
          risk: 'MODERATE',
          description:
              'Overweight semiconductors, cloud infrastructure, and large-cap tech while yields remain stable.',
        ),
        MacroStrategy(
          name: 'Covered Calls on Extended Equities',
          icon: 'shield',
          risk: 'LOW',
          description:
              'Sell out-of-the-money calls on high-beta names to capture elevated implied volatility skew.',
        ),
      ],
      reason:
          'Broad market breadth remains positive with technology leadership outperforming. VIX below 16 and credit spreads near historical lows provide supportive liquidity backdrop.',
      aiAnalysis:
          'Macro economic environment is favorable for trend-following and momentum strategies. Low volatility regime combined with yield curve normalization supports cyclical and large-cap equity exposure.',
      timestamp: now,
    );
  }

  void _loadMockMacroHistory() {
    final now = DateTime.now();
    final mockCurrent = _macroAssessment ?? _getMockMacroAssessment();
    final points = <MacroAssessment>[mockCurrent];
    // Deterministic multi-regime series spanning 365 days so 7D/14D/30D/90D/1Y
    // each display distinct macro regime shifts in Demo Mode.
    const waypoints = <(int daysAgo, int score)>[
      (1, 70),
      (3, 68),
      (6, 65),
      (10, 62),
      (14, 59),
      (20, 64),
      (28, 67),
      (38, 61),
      (50, 52),
      (62, 44),
      (75, 48),
      (90, 55),
      (115, 63),
      (140, 69),
      (168, 72),
      (195, 58),
      (225, 41),
      (255, 36),
      (285, 49),
      (315, 60),
      (340, 66),
      (365, 62),
    ];
    for (final (daysAgo, score) in waypoints) {
      final status =
          score >= 65 ? 'BULLISH' : (score <= 45 ? 'BEARISH' : 'NEUTRAL');
      points.add(
        mockCurrent.copyWith(
          score: score,
          status: status,
          timestamp: now.subtract(Duration(days: daysAgo)),
        ),
      );
    }
    _macroHistory = points;
    _macroHistoryLoadedLimit = 500;
    if (_previousMacroAssessment == null && _macroHistory.length > 1) {
      _previousMacroAssessment = _macroHistory[1];
    }
    notifyListeners();
  }

  Future<void> fetchMacroAssessment({
    bool forceRefresh = false,
    bool includeAiAnalysis = false,
  }) async {
    try {
      if (!_isFirebaseAuthenticated) {
        if (_macroAssessment != null) {
          _previousMacroAssessment = _macroAssessment;
        }
        _macroAssessment = _getMockMacroAssessment();
        notifyListeners();
        _log(
            "Macro assessment updated (Demo Mock): ${_macroAssessment?.status}");
        _loadMockMacroHistory();
        return;
      }

      final functions = FirebaseFunctions.instance;
      final callable = functions.httpsCallable('getMacroAssessment');
      final result = await callable.call({
        'forceRefresh': forceRefresh,
        'includeAiAnalysis': includeAiAnalysis,
      });
      if (result.data != null) {
        if (_macroAssessment != null) {
          _previousMacroAssessment = _macroAssessment;
        }
        final dataMap = Map<String, dynamic>.from(result.data);
        _macroAssessment = MacroAssessment.fromMap(dataMap);
        notifyListeners();
        _log(
            "Macro assessment updated: ${_macroAssessment?.status}${forceRefresh ? ' (Refreshed)' : ''}");

        // Cache locally for instant startup display
        _persistCachedMacroAssessment(dataMap);

        // Also fetch history
        await fetchMacroHistory();
      }
    } catch (e) {
      _log("Error fetching macro assessment: $e");
      if (_macroAssessment == null ||
          e.toString().contains('unauthenticated')) {
        _macroAssessment = _getMockMacroAssessment();
        notifyListeners();
        _loadMockMacroHistory();
      }
    }
  }

  Future<void> fetchMacroAiAnalysis({bool forceRefresh = false}) async {
    if (_isAiAnalysisLoading) return;
    _isAiAnalysisLoading = true;
    notifyListeners();
    try {
      if (!_isFirebaseAuthenticated) {
        if (_macroAssessment != null) {
          _macroAssessment = _macroAssessment!.copyWith(
            aiAnalysis:
                'Macro economic environment is favorable for trend-following and momentum strategies. Low volatility regime combined with yield curve normalization supports cyclical and large-cap equity exposure.',
          );
          notifyListeners();
        }
        return;
      }

      final functions = FirebaseFunctions.instance;
      final callable = functions.httpsCallable('getMacroAiAnalysis');
      final result = await callable.call({'forceRefresh': forceRefresh});
      if (result.data != null && result.data['aiAnalysis'] != null) {
        final aiText = result.data['aiAnalysis'] as String;
        if (aiText.isNotEmpty && _macroAssessment != null) {
          _macroAssessment = _macroAssessment!.copyWith(aiAnalysis: aiText);
          notifyListeners();
          _log("Macro AI analysis updated.");
        }
      }
    } catch (e) {
      _log("Error fetching macro AI analysis: $e");
      if (_macroAssessment != null &&
          (_macroAssessment!.aiAnalysis == null ||
              _macroAssessment!.aiAnalysis!.isEmpty)) {
        _macroAssessment = _macroAssessment!.copyWith(
          aiAnalysis:
              'Macro economic environment is favorable for trend-following and momentum strategies. Low volatility regime combined with yield curve normalization supports cyclical and large-cap equity exposure.',
        );
        notifyListeners();
      }
    } finally {
      _isAiAnalysisLoading = false;
      notifyListeners();
    }
  }

  Future<void> _persistCachedMacroAssessment(Map<String, dynamic> data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('cached_macro_assessment', jsonEncode(data));
    } catch (e) {
      // Ignore local storage error
    }
  }

  Future<void> loadCachedMacroAssessment() async {
    try {
      if (_macroAssessment != null) return;
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString('cached_macro_assessment');
      if (cachedJson != null) {
        final data = jsonDecode(cachedJson) as Map<String, dynamic>;
        _macroAssessment = MacroAssessment.fromMap(data);
        notifyListeners();
      }
    } catch (e) {
      // Ignore cache decode error
    }
  }

  Future<void> fetchMacroHistory({
    int limit = 30,
    int? days,
    bool forceRefresh = false,
  }) async {
    final effectiveLimit = limit.clamp(1, 500);
    if (!forceRefresh &&
        _macroHistory.isNotEmpty &&
        effectiveLimit <= _macroHistoryLoadedLimit &&
        days == null) {
      return;
    }
    if (_isMacroHistoryLoading) return;
    _isMacroHistoryLoading = true;
    notifyListeners();

    try {
      if (!_isFirebaseAuthenticated) {
        _loadMockMacroHistory();
        return;
      }

      final functions = FirebaseFunctions.instance;
      final callable = functions.httpsCallable('getMacroHistory');
      final payload = <String, dynamic>{
        'limit': effectiveLimit,
        if (days != null) 'days': days.clamp(1, 3650),
      };
      final result = await callable.call(payload);
      if (result.data != null && result.data is List) {
        final fetched = (result.data as List)
            .map((item) =>
                MacroAssessment.fromMap(Map<String, dynamic>.from(item)))
            .toList();
        _macroHistory = fetched;
        if (effectiveLimit > _macroHistoryLoadedLimit) {
          _macroHistoryLoadedLimit = effectiveLimit;
        }

        // Set previous assessment from history if not already set by session
        if (_previousMacroAssessment == null && _macroHistory.length > 1) {
          _previousMacroAssessment = _macroHistory[1];
        }
      }
    } catch (e) {
      _log("Error fetching macro history: $e");
      if (_macroHistory.isEmpty) {
        _loadMockMacroHistory();
      }
    } finally {
      _isMacroHistoryLoading = false;
      notifyListeners();
    }
  }

  void _log(String message) {
    debugPrint(message);
    final now = DateTime.now();
    _recentActivityMessages.removeWhere(
      (_, loggedAt) => now.difference(loggedAt) >= const Duration(seconds: 5),
    );
    if (_recentActivityMessages.containsKey(message)) {
      return;
    }
    _recentActivityMessages[message] = now;
    final timeStr =
        "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}";
    _activityLog.insert(0, '[$timeStr] $message');
    // Keep log manageable
    if (_activityLog.length > 200) {
      _activityLog.removeLast();
    }
    // Coalesce rapid log bursts during scheduled runs to avoid full-page
    // flicker in Automated Trading settings.
    if (_isDisposed || (_logNotifyTimer?.isActive ?? false)) return;
    _logNotifyTimer = Timer(const Duration(milliseconds: 250), () {
      _logNotifyTimer = null;
      if (!_isDisposed) notifyListeners();
    });
  }

  void clearLog() {
    _activityLog.clear();
    _recentActivityMessages.clear();
    _processedSignalTimestamps.clear();
    notifyListeners();
  }

  AgenticTradingConfig get config => _config;

  // Auto-trade getters
  bool get isAutoTrading => _isAutoTrading;
  bool get showAutoTradingVisual =>
      _showAutoTradingVisual; // Visual persists 3s after trade
  DateTime? get lastAutoTradeTime => _lastAutoTradeTime;
  int get dailyTradeCount => _dailyTradeCount;

  int _executedOrderCount = 0;

  /// Bumps for every order the auto-trader executes (entries, approvals, exits) so screens can refetch orders.
  int get executedOrderCount => _executedOrderCount;
  bool get emergencyStopActivated => _emergencyStopActivated;
  Map<String, dynamic>? get latestMarketCloseExitStatus =>
      _latestMarketCloseExitStatus;
  List<Map<String, dynamic>> get autoTradeHistory => _autoTradeHistory;
  List<Map<String, dynamic>> get pendingOrders => _pendingOrders;

  /// Strongly typed access to pending trade proposals.
  List<AutomatedTradeProposal> get pendingProposals =>
      _pendingOrders.map((m) => AutomatedTradeProposal.fromMap(m)).toList();

  /// Total count of pending proposals awaiting approval.
  int get pendingApprovalsCount => _pendingOrders.length;

  /// Total estimated capital required for all pending proposals.
  double get totalPendingCapital => _pendingOrders.fold<double>(
      0.0,
      (total, o) =>
          total +
          ((o['quantity'] as num? ?? 0).toDouble() *
              (o['price'] as num? ?? 0).toDouble()));
  DateTime? get nextAutoTradeTime => _nextAutoTradeTime;
  int get autoTradeCountdownSeconds => _autoTradeCountdownSeconds;
  // Is this property needed if we have autoTradeHistory?
  Map<String, dynamic>? get lastAutoTradeResult => _lastAutoTradeResult;
  List<Map<String, dynamic>> get signalProcessingHistory =>
      _signalProcessingHistory;
  List<AutoTradeGateDecision> get gateDecisions =>
      List.unmodifiable(_gateDecisions);

  /// Loads persisted cycle gate decisions lazily for the audit inspector.
  Future<void> loadGateDecisions({bool force = false}) async {
    if (_gateDecisionsLoaded && !force) return;
    _gateDecisionsLoaded = true;
    final loaded = await AutoTradeGateAuditService.load();
    if (loaded.isEmpty && _gateDecisions.isEmpty) return;
    final merged = <AutoTradeGateDecision>[..._gateDecisions, ...loaded];
    merged.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    _gateDecisions = merged.length > AutoTradeGateAuditService.maxEntries
        ? merged.sublist(0, AutoTradeGateAuditService.maxEntries)
        : merged;
    notifyListeners();
  }

  /// Clears locally persisted cycle gate decisions.
  Future<void> clearGateDecisions() async {
    _gateDecisions = [];
    _signalProcessingHistory = [];
    await AutoTradeGateAuditService.clear();
    notifyListeners();
  }

  void _recordGateDecisions(List<AutoTradeGateDecision> decisions) {
    if (decisions.isEmpty) return;
    final combined = <AutoTradeGateDecision>[
      ...decisions.where((d) => !d.isSample),
      ..._gateDecisions,
    ];
    combined.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    _gateDecisions = combined.length > AutoTradeGateAuditService.maxEntries
        ? combined.sublist(0, AutoTradeGateAuditService.maxEntries)
        : combined;
    unawaited(AutoTradeGateAuditService.recordBatch(decisions));
  }

  /// Evaluates realized Live execution drift against [baseline] and, when
  /// `autoDemoteToPaperOnDrift` is enabled, reverts Live auto-trading back to
  /// Paper mode without mutating any open Live positions (#337).
  Future<ExecutionDriftReport?> evaluateDriftAndAutoDemote({
    required DriftBaselineMetrics baseline,
    DocumentReference? userDocRef,
  }) async {
    final realized = StrategyDriftMonitorService.computeRealizedMetrics(
      _autoTradeHistory,
      paperMode: false,
    );
    final report =
        StrategyDriftMonitorService.evaluateDrift(realized, baseline);
    if (!_config.paperTradingMode &&
        _config.autoDemoteToPaperOnDrift &&
        report.isDrifting) {
      _log(
        '🛡️ Strategy drift >2σ detected (${report.statusLabel}); auto-demoting Live execution to Paper mode without touching open positions.',
      );
      final nextConfig = _config.copyWith(paperTradingMode: true);
      if (userDocRef != null) {
        await updateConfig(nextConfig, userDocRef);
      } else {
        _config = nextConfig;
        notifyListeners();
      }
    }
    return report;
  }

  static bool supportsAutoTradingBrokerage(BrokerageSource? source) =>
      source == BrokerageSource.robinhood ||
      source == BrokerageSource.schwab ||
      source == BrokerageSource.public;

  static BrokerageUser? resolvePaperQuoteUser({
    required BrokerageUserStore userStore,
    required PaperQuoteSource source,
  }) {
    final activeUser = userStore.currentUser;
    if (source == PaperQuoteSource.selectedBrokerage) {
      if (supportsAutoTradingBrokerage(activeUser?.source)) return activeUser;
      for (final user in userStore.items) {
        if (supportsAutoTradingBrokerage(user.source)) return user;
      }
      return null;
    }
    final brokerageSource = switch (source) {
      PaperQuoteSource.selectedBrokerage => null,
      PaperQuoteSource.robinhood => BrokerageSource.robinhood,
      PaperQuoteSource.schwab => BrokerageSource.schwab,
      PaperQuoteSource.public => BrokerageSource.public,
    };
    if (!supportsAutoTradingBrokerage(brokerageSource)) return null;

    for (final user in userStore.items) {
      if (user.source == brokerageSource) return user;
    }
    return null;
  }

  /// Resolves the authoritative live execution [BrokerageUser] when
  /// [liveAccountPin] is configured (`'<source>'` or `'<source>:<accountNumber>'`).
  /// Returns `null` if a pin is set and that account is not currently linked.
  static BrokerageUser? resolveLiveExecutionUser({
    required BrokerageUserStore userStore,
    String? liveAccountPin,
  }) {
    final pin = liveAccountPin?.trim();
    if (pin == null || pin.isEmpty || pin == 'auto') {
      final active = userStore.currentUser;
      if (supportsAutoTradingBrokerage(active?.source)) return active;
      return null;
    }
    final parts = pin.split(':');
    final sourceName = parts.first;
    final targetAccount = parts.length > 1 ? parts[1] : null;
    for (final user in userStore.items) {
      if (user.source.name != sourceName) continue;
      if (!supportsAutoTradingBrokerage(user.source)) continue;
      if (targetAccount == null ||
          targetAccount.isEmpty ||
          user.accounts.any((a) => a.accountNumber == targetAccount)) {
        return user;
      }
    }
    return null;
  }

  /// Initialize the timer's next trade time (called from navigation widget when timer starts)
  void initializeAutoTradeTimer() {
    final interval = _config.checkIntervalMinutes;
    _nextAutoTradeTime = DateTime.now().add(Duration(minutes: interval));
    _autoTradeCountdownSeconds = interval * 60;
    notifyListeners();
  }

  /// Tick the countdown and check if it's time to reset
  /// Returns true if countdown reached 0 and should be reset
  bool tickAutoTradeCountdown() {
    if (_nextAutoTradeTime == null) return false;

    final now = DateTime.now();
    final remaining = _nextAutoTradeTime!.difference(now).inSeconds;

    if (remaining <= 0) {
      // Time to reset for next cycle
      resetAutoTradeCountdownForNextCycle();
      return true;
    }

    // Update countdown
    _autoTradeCountdownSeconds = remaining;
    notifyListeners();
    return false;
  }

  /// Reset countdown for the next 5-minute cycle
  void resetAutoTradeCountdownForNextCycle() {
    final interval = _config.checkIntervalMinutes;
    _nextAutoTradeTime = DateTime.now().add(Duration(minutes: interval));
    _autoTradeCountdownSeconds = interval * 60;
    notifyListeners();
  }

  /// Update the auto-trade countdown (called from settings widget to manually set countdown)
  void updateAutoTradeCountdown(DateTime nextTime, int secondsRemaining) {
    _nextAutoTradeTime = nextTime;
    _autoTradeCountdownSeconds = secondsRemaining;
    notifyListeners();
  }

  /// Update the last auto-trade execution result
  void updateLastAutoTradeResult(Map<String, dynamic> result) {
    _lastAutoTradeResult = Map<String, dynamic>.from(result);
    if (!_lastAutoTradeResult!.containsKey('timestamp')) {
      _lastAutoTradeResult!['timestamp'] = DateTime.now().toIso8601String();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _logNotifyTimer?.cancel();
    _log('🧹 Disposing AgenticTradingProvider');
    _autoTradingVisualTimer?.cancel();
    _autoTradeTimer?.cancel();
    super.dispose();
  }

  /// Schedules the visual state to reset after 3 seconds
  void _scheduleVisualStateReset() {
    _autoTradingVisualTimer?.cancel();
    _autoTradingVisualTimer = Timer(const Duration(seconds: 3), () {
      _showAutoTradingVisual = false;
      notifyListeners();
    });
  }

  /// Starts the auto-trade timer that periodically checks for and executes auto-trades
  void startAutoTradeTimer({
    required BuildContext context,
    required dynamic brokerageService,
    DocumentReference? userDocRef,
  }) {
    // The timer outlives the first call, which can happen before the user doc loads.
    _autoTradeUserDocRef = userDocRef;
    unawaited(refreshEmergencyStopState(userDocRef));
    unawaited(loadLatestMarketCloseExitStatus(userDocRef));

    // Prevent duplicate timers
    if (_autoTradeTimer != null && _autoTradeTimer!.isActive) {
      // _log('🤖 Auto-trade timer already running, skipping start');
      return;
    }

    _autoTradeTimer?.cancel();

    // Initialize countdown
    initializeAutoTradeTimer();

    _autoTradeTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final countdownReachedZero = tickAutoTradeCountdown();
      if (!countdownReachedZero) return;

      await runAutoTradeCycle(
        context: context,
        brokerageService: brokerageService,
        userDocRef: _autoTradeUserDocRef,
      );
    });

    _log('🤖 Auto-trade timer started'); // (provider-owned, 5-minute cadence)
  }

  /// Manually triggers an auto-trade cycle
  Future<void> runAutoTradeCycle({
    BuildContext? context,
    required dynamic brokerageService,
    DocumentReference? userDocRef,
    AgenticTradingCycleDependencies? dependencies,
    String trigger = 'foreground',
    String? cycleId,
    bool logStarted = true,
    void Function(String reason)? onCycleSkipped,
  }) async {
    final diagnosticCycleId = cycleId ?? createCycleDiagnosticId();
    final cycleStartedAt = DateTime.now();
    var diagnosticPhase = 'completed';
    var diagnosticReason = 'cycle_completed';
    int? signalsFetched;
    int? signalsEvaluated;
    int? signalsAccepted;
    int? ordersExecuted;
    int? positionsMonitored;
    int? exitsExecuted;
    final cycleDependencies = dependencies ??
        (context == null
            ? null
            : AgenticTradingCycleDependencies.fromContext(context));

    if (_isAutoTrading) {
      _log('⚠️ Auto-trade cycle already in progress');
      await logCycleDiagnostic(
        cycleId: diagnosticCycleId,
        phase: 'blocked',
        trigger: trigger,
        reason: 'cycle_in_progress',
        paperMode: _config.paperTradingMode,
        tradingMode: _config.tradingMode.name,
        quoteSource: _config.paperQuoteSource.name,
      );
      onCycleSkipped?.call('cycle_in_progress');
      return;
    }

    final leaseClaim = await claimAutoTradeCycleLease(userDocRef);
    if (leaseClaim.owner == null) {
      await logCycleDiagnostic(
        cycleId: diagnosticCycleId,
        phase: 'blocked',
        trigger: trigger,
        reason: leaseClaim.failureReason!,
        paperMode: _config.paperTradingMode,
        tradingMode: _config.tradingMode.name,
        quoteSource: _config.paperQuoteSource.name,
      );
      onCycleSkipped?.call(leaseClaim.failureReason!);
      return;
    }

    try {
      _log('🤖 Starting auto-trade cycle...');
      if (logStarted) {
        unawaited(logCycleDiagnostic(
          cycleId: diagnosticCycleId,
          phase: 'started',
          trigger: trigger,
          reason: 'cycle_started',
          paperMode: _config.paperTradingMode,
          tradingMode: _config.tradingMode.name,
          quoteSource: _config.paperQuoteSource.name,
        ));
      }
      if (await _shouldHaltForEmergencyStop(userDocRef)) {
        diagnosticPhase = 'blocked';
        diagnosticReason = 'emergency_stop';
        return;
      }
      if (cycleDependencies == null) {
        _log('⚠️ Auto-trade cycle requires dependencies or a BuildContext');
        diagnosticPhase = 'blocked';
        diagnosticReason = 'missing_dependencies';
        return;
      }
      final userStore = cycleDependencies.userStore;
      final accountStore = cycleDependencies.accountStore;
      final instrumentStore = cycleDependencies.instrumentStore;
      final portfolioStore = cycleDependencies.portfolioStore;
      final tradeSignalsProvider = cycleDependencies.tradeSignalsProvider;
      final instrumentPositionStore = cycleDependencies.instrumentPositionStore;
      final optionPositionStore = cycleDependencies.optionPositionStore;
      final paperTradingStore = cycleDependencies.paperTradingStore;

      // Check auto-trade enabled
      final autoTradeEnabled = _config.autoTradeEnabled;
      if (!autoTradeEnabled) {
        _log('🤖 Auto-trade check: disabled in config');
        diagnosticPhase = 'blocked';
        diagnosticReason = 'auto_trade_disabled';
        return;
      }

      // Evaluate live execution drift before resolving Paper vs. Live mode.
      if (!_config.paperTradingMode && _config.autoDemoteToPaperOnDrift) {
        final archetype = StrategyArchetypes.curated.firstWhere(
          (a) => a.id == _config.tradeStrategyTemplateId,
          orElse: () => StrategyArchetypes.conservativeCore,
        );
        await evaluateDriftAndAutoDemote(
          baseline: DriftBaselineMetrics.fromArchetype(archetype),
          userDocRef: userDocRef,
        );
      }

      final isPaperMode = _config.paperTradingMode;
      final executedBeforeCycle = _executedOrderCount;
      final quoteStore = cycleDependencies.quoteStore;

      // Validate user/account
      if (!isPaperMode &&
          (userStore.items.isEmpty ||
              userStore.currentUser == null ||
              accountStore.items.isEmpty)) {
        _log('❌ Auto-trade check: missing user or account data');
        diagnosticPhase = 'blocked';
        diagnosticReason = 'missing_live_account';
        return;
      }

      final activeUser = isPaperMode
          ? userStore.currentUser
          : resolveLiveExecutionUser(
              userStore: userStore,
              liveAccountPin: _config.liveAccountPin,
            );
      final currentUser = isPaperMode
          ? resolvePaperQuoteUser(
              userStore: userStore,
              source: _config.paperQuoteSource,
            )
          : activeUser;
      final selectedAccount = isPaperMode
          ? null
          : (activeUser != null && activeUser != userStore.currentUser
              ? (activeUser.accounts.isNotEmpty
                  ? activeUser.accounts.first
                  : accountStore.selectedAccount)
              : accountStore.selectedAccount);
      if (!isPaperMode && activeUser == null) {
        final pin = _config.liveAccountPin;
        final msg = (pin != null && pin.isNotEmpty && pin != 'auto')
            ? 'Pinned live account ($pin) is not linked on this device.'
            : 'No supported live brokerage account is linked.';
        _log('❌ Auto-trade check: $msg');
        diagnosticPhase = 'blocked';
        diagnosticReason = 'missing_live_account';
        updateLastAutoTradeResult({
          'success': false,
          'tradesExecuted': 0,
          'message': msg,
          'trades': <dynamic>[],
        });
        return;
      }
      if (isPaperMode && currentUser == null) {
        final message = switch (_config.paperQuoteSource) {
          PaperQuoteSource.selectedBrokerage =>
            'Paper trading needs a linked Robinhood, Schwab, or Public.com account for quotes.',
          PaperQuoteSource.robinhood =>
            'Robinhood is not linked as the pinned Paper quote source. Choose Automatic or link Robinhood in Execution Settings.',
          PaperQuoteSource.schwab =>
            'Schwab is not linked as the pinned Paper quote source. Choose Automatic or link Schwab in Execution Settings.',
          PaperQuoteSource.public =>
            'Public.com is not linked as the pinned Paper quote source. Choose Automatic or link Public.com in Execution Settings.',
        };
        _log('⏭️ $message');
        updateLastAutoTradeResult({
          'success': false,
          'tradesExecuted': 0,
          'message': message,
          'trades': <dynamic>[],
          'blocked': true,
        });
        diagnosticPhase = 'blocked';
        diagnosticReason = 'quote_source_unavailable';
        return;
      }
      final cycleBrokerageService = isPaperMode && currentUser != null
          ? AgenticTradingBrokerageServiceFactory.forSource(currentUser.source)
          : brokerageService;
      if (isPaperMode && cycleBrokerageService == null) {
        _log('⏭️ Paper quote source service is unavailable');
        diagnosticPhase = 'blocked';
        diagnosticReason = 'quote_service_unavailable';
        return;
      }

      // Build portfolio state
      final Map<String, dynamic> portfolioState = isPaperMode
          ? {
              'portfolioValue': paperTradingStore.equity,
              'buyingPower': paperTradingStore.cashBalance,
              'cashAvailable': paperTradingStore.cashBalance,
              'positions': paperTradingStore.positions.length +
                  paperTradingStore.optionPositions.length,
            }
          : {
              'portfolioValue': portfolioStore.items.isNotEmpty
                  ? portfolioStore.items.first.equity
                  : 0.0,
              'buyingPower': selectedAccount?.buyingPower ?? 0.0,
              'cashAvailable': selectedAccount?.portfolioCash ?? 0.0,
              'positions': portfolioStore.items.length,
            };

      // Add stock positions
      final stockPositions = isPaperMode
          ? paperTradingStore.positions
          : instrumentPositionStore.items;
      for (var pos in stockPositions) {
        if (pos.instrumentObj != null &&
            pos.quantity != null &&
            pos.quantity! != 0) {
          double? price = pos.instrumentObj!.quoteObj?.lastTradePrice ??
              pos.averageBuyPrice;
          if (price != null) {
            portfolioState[pos.instrumentObj!.symbol] = {
              'quantity': pos.quantity,
              'price': price
            };
          }
        }
      }

      // Add option positions
      final optionPositions = isPaperMode
          ? paperTradingStore.optionPositions
          : optionPositionStore.items;
      for (var pos in optionPositions) {
        if (pos.optionInstrument != null &&
            pos.quantity != null &&
            pos.quantity! != 0) {
          double? price =
              pos.optionInstrument!.optionMarketData?.adjustedMarkPrice ??
                  pos.averageOpenPrice;
          if (price != null) {
            // Use position ID as key since we don't have a simple option symbol
            // and we want to ensure uniqueness and inclusion in total value
            portfolioState[pos.id] = {
              'quantity':
                  (pos.quantity ?? 0) * 100, // Adjust for contract multiplier
              'price': price
            };
          }
        }
      }

      final minSignalStrength =
          _config.strategyConfig.minSignalStrength.toInt();

      int minStrengthFilter = minSignalStrength;

      // Determine start date for signal fetch (since last run or recent window)
      // Default to 60 minutes lookback on first run to avoid processing ancient signals
      // final startDate = _lastSignalCheckTime ??
      //     DateTime.now().subtract(const Duration(minutes: 60));
      final startDate = DateTime.now().subtract(const Duration(days: 5));

      _log(
          '📡 Fetching signals since ${startDate.month}/${startDate.day} ${startDate.hour}:${startDate.minute}');

      // Filter by symbol whitelist if configured
      final symbolFilter = _config.strategyConfig.symbolFilter;
      List<String>? symbols;
      if (symbolFilter.isNotEmpty) {
        symbols = symbolFilter.map((e) => e.toString().toUpperCase()).toList();
        // _log('🤖 Auto-trade check: filtering for allowed symbols: $symbols');
        _log('🔍 Filtering for allowed symbols: ${symbols.length}');
      }

      List<Map<String, dynamic>> tradeSignals;

      // In Reasoning mode, we're more lenient with initial signal fetching
      // to allow the AI to "discover" opportunities the deterministic algo might have missed
      // or marked as HOLD but with high confidence.
      final isReasoningMode = _config.tradingMode == TradingMode.reasoning;

      final enabledIndicatorMap = _config.strategyConfig.enabledIndicators;
      final activeIndicatorKeys = enabledIndicatorMap.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList();
      // Stored signals are scored with every default indicator, so a custom indicator subset can't be matched on the overall signal or strength.
      final matchByIndicators = !isReasoningMode &&
          activeIndicatorKeys.isNotEmpty &&
          activeIndicatorKeys.length < enabledIndicatorMap.length;

      if (matchByIndicators) {
        tradeSignals = await tradeSignalsProvider.fetchSignals(
          indicatorFilters: activeIndicatorKeys.length == 1
              ? {activeIndicatorKeys.first: 'BUY'}
              : null,
          sortBy: 'signalStrength',
          startDate: startDate,
          symbols: symbols,
          interval: _config.strategyConfig.interval,
        );
        final cutoffMs = startDate.millisecondsSinceEpoch;
        tradeSignals = tradeSignals.where((s) {
          final ts = (s['timestamp'] as num?)?.toInt();
          if (ts == null || ts < cutoffMs) return false;
          return symbols == null ||
              symbols.contains((s['symbol'] as String?)?.toUpperCase());
        }).toList();
      } else if (symbols != null && symbols.isNotEmpty) {
        tradeSignals = await tradeSignalsProvider.fetchSignals(
          signalType: isReasoningMode ? null : 'BUY',
          minSignalStrength: isReasoningMode ? 40 : minStrengthFilter,
          sortBy: 'signalStrength',
          startDate: startDate,
          symbols: symbols,
          interval: _config.strategyConfig.interval,
        );
      } else {
        tradeSignals = await tradeSignalsProvider.fetchSignals(
          signalType: isReasoningMode ? null : 'BUY',
          minSignalStrength: isReasoningMode ? 40 : minStrengthFilter,
          // Used to sort by timestamp, consider the implications of such a decision, the latest signals may not get picked up
          // sortBy: 'timestamp',
          sortBy: 'signalStrength',
          startDate: startDate,
          interval: _config.strategyConfig.interval,
        );
      }

      if (tradeSignalsProvider.lastFetchSignalsHasMore) {
        _log(
            '⚠️ Signal query reached the 1,000-result limit; some matching signals may be missing');
      }

      final fetchError = tradeSignalsProvider.lastFetchSignalsError;
      if (fetchError != null) {
        _log('❌ Signal query failed: $fetchError');
      }
      _log(
          '📡 Fetched ${tradeSignals.length} signals (${matchByIndicators ? "by enabled indicators" : "overall BUY"})');
      signalsFetched = tradeSignals.length;

      // Filter out already processed signals (deduplication)
      final originalCount = tradeSignals.length;
      tradeSignals = tradeSignals.where((s) {
        final symbol = s['symbol'] as String?;
        final timestamp = s['timestamp'] as int?;
        if (symbol == null || timestamp == null) return false;

        final signalId = '${symbol}_$timestamp';
        return !_processedSignalTimestamps.containsKey(signalId);
      }).toList();

      if (originalCount != tradeSignals.length) {
        _log(
            '🗑️ Filtered ${originalCount - tradeSignals.length} duplicate signals');
      }

      _log('📥 Processing ${tradeSignals.length} new signals');
      signalsEvaluated = tradeSignals.length;

      final result = await autoTrade(
        tradeSignals: tradeSignals,
        tradeSignalsProvider: tradeSignalsProvider,
        portfolioState: portfolioState,
        brokerageUser: currentUser,
        account: selectedAccount,
        brokerageService: cycleBrokerageService,
        instrumentStore: instrumentStore,
        paperTradingStore: paperTradingStore,
        userDocRef: userDocRef,
        quoteStore: quoteStore,
        requireFreshQuotes: cycleDependencies.requireFreshQuotes,
        trigger: trigger,
      );

      if (_config.coveredCallHarvestingEnabled ||
          _config.cashSecuredPutHarvestingEnabled) {
        final yieldEquity = _config.paperTradingMode
            ? paperTradingStore.positions
            : cycleDependencies.instrumentPositionStore.items;
        final yieldOptions = _config.paperTradingMode
            ? paperTradingStore.optionPositions
            : cycleDependencies.optionPositionStore.items;
        final yieldCash = _config.paperTradingMode
            ? paperTradingStore.cashBalance
            : (selectedAccount?.buyingPower ?? 0.0);
        await evaluateYieldHarvestingOpportunities(
          equityPositions: yieldEquity,
          optionPositions: yieldOptions,
          availableCash: yieldCash,
        );
      }

      // A blocked cycle (market closed, daily limit, cooldown) never evaluated
      // these signals, so they must stay eligible for the next cycle.
      rememberProcessedSignals(tradeSignals, result);
      signalsAccepted = countAcceptedCycleSignals(result['processedSignals']);
      final outcome = cycleDiagnosticOutcome(
        blocked: result['blocked'] == true,
        signalsEvaluated: signalsEvaluated,
        signalsAccepted: signalsAccepted,
        fetchFailed: fetchError != null,
      );
      diagnosticPhase = outcome.phase;
      diagnosticReason = outcome.reason;
      ordersExecuted = (result['tradesExecuted'] as int?) ?? 0;

      if (result['tradesExecuted'] > 0) {
        final count = result['tradesExecuted'];
        final symbols = (result['trades'] as List)
            .map((t) => t['symbol'])
            .toSet()
            .join(', ');
        final msg =
            result['message'] ?? 'Executed $count auto-trades: $symbols';
        _log('✅ $msg');
      } else if (tradeSignals.isNotEmpty) {
        _log('ℹ️ No trades executed from ${tradeSignals.length} signals');
      }

      updateLastAutoTradeResult(result);

      // Prune processed signals older than 24 hours
      final cutoff = DateTime.now()
          .subtract(const Duration(hours: 24))
          .millisecondsSinceEpoch;
      _processedSignalTimestamps.removeWhere((_, ts) => ts < cutoff);

      // Monitor TP/SL when positions exist
      // final instrumentPositionStore =
      //    Provider.of<InstrumentPositionStore>(context, listen: false);

      final positionsToMonitor = isPaperMode
          ? paperTradingStore.positions
          : instrumentPositionStore.items;
      positionsMonitored = positionsToMonitor.length;

      if (positionsToMonitor.isNotEmpty) {
        // _log('📊 Monitoring ${positionsToMonitor.length} positions for TP/SL');
        final tpSlResult = await monitorTakeProfitStopLoss(
          positions: positionsToMonitor,
          brokerageUser: currentUser,
          account: selectedAccount,
          brokerageService: cycleBrokerageService,
          instrumentStore: instrumentStore,
          paperTradingStore: paperTradingStore,
          quoteStore: quoteStore,
          requireFreshQuotes: cycleDependencies.requireFreshQuotes,
          userDocRef: userDocRef,
        );
        // _log(
        //     '📊 TP/SL result: ${tpSlResult['success']}, exits: ${tpSlResult['exitsExecuted']}, message: ${tpSlResult['message']}');
        final exitsCount = (tpSlResult['exitsExecuted'] as int?) ?? 0;
        final placedCount = (tpSlResult['exitsPlaced'] as int?) ?? 0;
        if (exitsCount > 0 || placedCount > 0) {
          exitsExecuted = exitsCount;
          _log('📊 TP/SL result: ${tpSlResult['message']}');

          // Merge exits into result for Last Execution display
          final exits = (tpSlResult['exits'] as List?) ?? [];
          final currentTrades = result['trades'] as List? ?? [];
          final allTrades = [...currentTrades, ...exits];

          result['trades'] = allTrades;
          result['tradesExecuted'] =
              (result['tradesExecuted'] as int? ?? 0) + exitsCount;
          ordersExecuted = result['tradesExecuted'] as int;

          if (tpSlResult['message'] != null &&
              tpSlResult['message'] != 'No exits required') {
            result['message'] =
                "${result['message']} | ${tpSlResult['message']}";
          }
          result['success'] = true; // Mark as success since action was taken

          updateLastAutoTradeResult(result);
        }
      } else {
        _log('📊 No positions to monitor for TP/SL');
      }

      if (!isPaperMode &&
          currentUser != null &&
          _executedOrderCount != executedBeforeCycle) {
        await _refreshStockPositions(
          brokerageService: brokerageService,
          brokerageUser: currentUser,
          store: instrumentPositionStore,
          instrumentStore: instrumentStore,
          quoteStore: quoteStore,
        );
      }
      _log('✅ Auto-trade cycle complete.');
    } catch (e) {
      _log('❌ Auto-trade error: $e');
      diagnosticPhase = 'failed';
      diagnosticReason = 'cycle_error';
    } finally {
      await releaseAutoTradeCycleLease(userDocRef, leaseClaim.owner!);
      await logCycleDiagnostic(
        cycleId: diagnosticCycleId,
        phase: diagnosticPhase,
        trigger: trigger,
        reason: diagnosticReason,
        paperMode: _config.paperTradingMode,
        tradingMode: _config.tradingMode.name,
        quoteSource: _config.paperQuoteSource.name,
        signalsFetched: signalsFetched,
        signalsEvaluated: signalsEvaluated,
        signalsAccepted: signalsAccepted,
        ordersExecuted: ordersExecuted,
        positionsMonitored: positionsMonitored,
        exitsExecuted: exitsExecuted,
        durationMs: DateTime.now()
            .difference(cycleStartedAt)
            .inMilliseconds
            .clamp(0, 300000)
            .toInt(),
      );
    }
  }

  /// Executes a read-only pre-flight simulation cycle without mutating
  /// balances, positions, or submitting brokerage orders.
  Future<DryRunSimulationResult> runDryRunCycle({
    BuildContext? context,
    TradeSignalsProvider? tradeSignalsProvider,
    AgenticTradingConfig? configOverride,
  }) async {
    final effectiveConfig = configOverride ?? _config;
    final strategy = effectiveConfig.strategyConfig;
    final isReasoningMode =
        effectiveConfig.tradingMode == TradingMode.reasoning;
    final signalsProvider = tradeSignalsProvider ??
        (context != null
            ? Provider.of<TradeSignalsProvider>(context, listen: false)
            : null);

    var evaluatedCount = 0;
    final qualifiedSymbols = <String>[];

    if (signalsProvider != null) {
      try {
        final signals = await signalsProvider.fetchSignals(
          signalType: isReasoningMode ? null : 'BUY',
          minSignalStrength: strategy.minSignalStrength.round(),
          sortBy: 'signalStrength',
          startDate: DateTime.now().subtract(const Duration(days: 7)),
          interval: strategy.interval,
        );
        evaluatedCount = signals.length;
        final symbolFilter =
            strategy.symbolFilter.map((s) => s.trim().toUpperCase()).toSet();
        for (final signal in signals) {
          final symbol = (signal['symbol'] as String?)?.toUpperCase();
          if (symbol == null || symbol.isEmpty) continue;
          if (symbolFilter.isNotEmpty && !symbolFilter.contains(symbol)) {
            continue;
          }
          final strength = (signal['signalStrength'] as num?)?.toDouble() ?? 0;
          if (strength >= strategy.minSignalStrength &&
              !qualifiedSymbols.contains(symbol)) {
            qualifiedSymbols.add(symbol);
          }
        }
      } catch (e) {
        _log('ℹ️ Dry-run signal lookup skipped/unavailable: $e');
      }
    }

    final dailyLimitOk = effectiveConfig.strategyConfig.dailyTradeLimit <= 0 ||
        _dailyTradeCount < effectiveConfig.strategyConfig.dailyTradeLimit;
    final budgetOk =
        effectiveConfig.strategyConfig.totalCapitalBudgetPercent > 0;
    final riskGuardStatus = !dailyLimitOk
        ? 'Daily limit reached ($_dailyTradeCount/${effectiveConfig.strategyConfig.dailyTradeLimit})'
        : !budgetOk
            ? 'Capital budget is 0%'
            : 'All RiskGuard gates clear';

    final summary = signalsProvider == null
        ? 'Simulation verified config & RiskGuard limits (signal feed offline in local preview).'
        : evaluatedCount == 0
            ? 'Pipeline connected • 0 signals met >= ${strategy.minSignalStrength.toStringAsFixed(0)}% strength in lookback.'
            : 'Evaluated $evaluatedCount signals • ${qualifiedSymbols.length} matched strategy threshold.';

    return DryRunSimulationResult(
      success: dailyLimitOk && budgetOk,
      signalsEvaluated: evaluatedCount,
      qualifiedSignals: qualifiedSymbols.length,
      qualifiedSymbols: qualifiedSymbols.take(5).toList(),
      riskGuardStatus: riskGuardStatus,
      summary: summary,
      timestamp: DateTime.now(),
    );
  }

  @visibleForTesting
  Future<({String? owner, String? failureReason})> claimAutoTradeCycleLease(
      DocumentReference? userDocRef) async {
    if (userDocRef == null) {
      return (owner: null, failureReason: 'missing_user_document');
    }
    final owner = const Uuid().v4();
    final leaseRef =
        userDocRef.collection('agentic_trading_cycles').doc('active');
    try {
      final claimed = await userDocRef.firestore.runTransaction<bool>(
        (transaction) async {
          final snapshot = await transaction.get(leaseRef);
          final expiresAt = snapshot.data()?['expiresAt'];
          final expiration = expiresAt is Timestamp
              ? expiresAt.toDate()
              : expiresAt is DateTime
                  ? expiresAt
                  : null;
          if (expiration != null && expiration.isAfter(DateTime.now())) {
            return false;
          }
          transaction.set(leaseRef, {
            'owner': owner,
            'expiresAt': DateTime.now().add(const Duration(minutes: 10)),
          });
          return true;
        },
      );
      return claimed
          ? (owner: owner, failureReason: null)
          : (owner: null, failureReason: 'lease_held');
    } catch (error) {
      _log(
          'Could not claim auto-trade cycle lease; skipping: ${error.runtimeType}');
      return (owner: null, failureReason: 'lease_claim_failed');
    }
  }

  @visibleForTesting
  Future<void> releaseAutoTradeCycleLease(
    DocumentReference? userDocRef,
    String owner,
  ) async {
    if (userDocRef == null || owner.isEmpty) return;
    final leaseRef =
        userDocRef.collection('agentic_trading_cycles').doc('active');
    try {
      await userDocRef.firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(leaseRef);
        if (snapshot.data()?['owner'] == owner) {
          transaction.set(
            leaseRef,
            {'expiresAt': DateTime.fromMillisecondsSinceEpoch(0)},
            SetOptions(merge: true),
          );
        }
      });
    } catch (error) {
      _log('Could not release auto-trade cycle lease: $error');
    }
  }

  bool _hasLoadedConfig = false;

  /// True once a config came from the user document or a settings save.
  bool get hasLoadedConfig => _hasLoadedConfig;

  /// Load configuration from User model
  void loadConfigFromUser(AgenticTradingConfig? agenticTradingConfig) {
    _hasLoadedConfig = true;
    if (agenticTradingConfig != null) {
      _config = agenticTradingConfig;
      _analytics.logEvent(name: 'agentic_trading_config_loaded_from_user');
    } else {
      _config = AgenticTradingConfig(strategyConfig: TradeStrategyConfig());
      _analytics.logEvent(name: 'agentic_trading_config_loaded_defaults');
    }
    _forgetProcessedSignalsIfRulesChanged();
    notifyListeners();
  }

  String? _signalRulesSignature;

  /// Marks [signals] processed unless the cycle was blocked before evaluating them.
  @visibleForTesting
  void rememberProcessedSignals(
      List<Map<String, dynamic>> signals, Map<String, dynamic> result) {
    if (result['blocked'] == true) return;
    final retryingSignalIds = <String>{};
    final processedSignals = result['processedSignals'];
    if (processedSignals is List) {
      for (final processedSignal in processedSignals.whereType<Map>()) {
        final status = processedSignal['processedStatus'];
        if (status != 'Retry' && status != 'Deferred') continue;
        final symbol = processedSignal['symbol'] as String?;
        final timestamp = processedSignal['timestamp'] as int?;
        if (symbol != null && timestamp != null) {
          retryingSignalIds.add('${symbol}_$timestamp');
        }
      }
    }
    for (final signal in signals) {
      final symbol = signal['symbol'] as String?;
      final timestamp = signal['timestamp'] as int?;
      if (symbol != null && timestamp != null) {
        final signalId = '${symbol}_$timestamp';
        if (!retryingSignalIds.contains(signalId)) {
          _processedSignalTimestamps[signalId] = timestamp;
        }
      }
    }
  }

  @visibleForTesting
  bool hasProcessedSignal(String symbol, int timestamp) =>
      _processedSignalTimestamps.containsKey('${symbol}_$timestamp');

  /// Signals rejected under old entry rules must be re-evaluated under new ones.
  void _forgetProcessedSignalsIfRulesChanged() {
    final s = _config.strategyConfig;
    final signature = [
      s.enabledIndicators.entries
          .where((e) => e.value)
          .map((e) => e.key)
          .toList()
        ..sort(),
      s.requireAllIndicatorsGreen,
      s.minSignalStrength,
      s.interval,
      s.symbolFilter,
      s.customIndicators.map((c) => c.id).toList(),
      s.macroRiskOffPolicy.name,
      s.riskOffSizeReduction,
      _config.tradingMode,
      _config.requireApproval,
    ].join('|');
    if (_signalRulesSignature != null && _signalRulesSignature != signature) {
      _processedSignalTimestamps.clear();
    }
    _signalRulesSignature = signature;
  }

  /// Queued approvals came from the old setting; the next cycle re-proposes qualified signals and executes them directly.
  Future<void> _discardPendingApprovals(DocumentReference userDocRef) async {
    _pendingOrders.clear();
    try {
      final snapshot = await userDocRef.collection('pending_orders').get();
      for (final doc in snapshot.docs) {
        await doc.reference.delete();
      }
      if (snapshot.docs.isNotEmpty) {
        _log(
            '🧹 Cleared ${snapshot.docs.length} pending approvals: Require Approval is off');
      }
    } catch (e) {
      _log('❌ Failed to clear pending approvals: $e');
    }
  }

  /// Update configuration and save to User document
  Future<void> updateConfig(
    AgenticTradingConfig newConfig,
    DocumentReference userDocRef,
  ) async {
    final approvalTurnedOff =
        _config.requireApproval && !newConfig.requireApproval;
    _config = newConfig;
    _hasLoadedConfig = true;
    _forgetProcessedSignalsIfRulesChanged();

    try {
      await userDocRef.update({'agenticTradingConfig': newConfig.toJson()});
      _analytics.logEvent(name: 'agentic_trading_config_updated');
    } catch (e) {
      _log('❌ Failed to save auto-trade settings: $e');
      _analytics.logEvent(
        name: 'agentic_trading_config_update_failed',
        parameters: {'error': e.toString()},
      );
    }
    if (approvalTurnedOff) await _discardPendingApprovals(userDocRef);
    if (!_isDisposed) notifyListeners();
  }

  /// Applies a [RiskComfortLevel] preset to stop-loss, take-profit, quantity, and risk-per-trade
  /// while preserving all other strategy and quantitative parameters.
  Future<void> applyRiskComfortLevel(
    RiskComfortLevel level,
    DocumentReference? userDocRef,
  ) async {
    final updatedStrategy = _config.strategyConfig.copyWith(
      stopLossPercent: level.stopLossPercent,
      takeProfitPercent: level.takeProfitPercent,
      tradeQuantity: level.tradeQuantity,
      riskPerTrade: level.riskPerTrade,
    );
    final updatedConfig = _config.copyWith(strategyConfig: updatedStrategy);
    if (userDocRef != null) {
      await updateConfig(updatedConfig, userDocRef);
    } else {
      _config = updatedConfig;
      _hasLoadedConfig = true;
      _forgetProcessedSignalsIfRulesChanged();
      if (!_isDisposed) notifyListeners();
    }
  }

  /// Updates the capital allocation budget ([totalCapitalBudgetPercent] in 0.05..1.0)
  /// while preserving all other strategy and quantitative parameters.
  Future<void> applyCapitalAllocation(
    double concentrationFraction,
    DocumentReference? userDocRef,
  ) async {
    final clamped = concentrationFraction.clamp(0.05, 1.0);
    final updatedStrategy = _config.strategyConfig.copyWith(
      totalCapitalBudgetPercent: clamped,
      maxPortfolioConcentration:
          _config.strategyConfig.maxPortfolioConcentration > clamped
              ? clamped
              : _config.strategyConfig.maxPortfolioConcentration,
    );
    final updatedConfig = _config.copyWith(strategyConfig: updatedStrategy);
    if (userDocRef != null) {
      await updateConfig(updatedConfig, userDocRef);
    } else {
      _config = updatedConfig;
      if (!_isDisposed) notifyListeners();
    }
  }

  /// Save automated buy trades to Firestore
  // Saves run one at a time; overlapping delete-then-add cycles duplicated every tracked trade.
  Future<void> _tradesSaveQueue = Future.value();
  int _pendingTradeSaves = 0;

  Future<void> _saveAutomatedBuyTradesToFirestore(
      DocumentReference? userDocRef) {
    _pendingTradeSaves++;
    final write =
        _tradesSaveQueue.then((_) => _writeAutomatedBuyTrades(userDocRef));
    // The caller stops waiting early, but the queue only advances once the write
    // ends (or a long cap), so a slow write never overlaps the next one.
    _tradesSaveQueue = write
        .timeout(const Duration(minutes: 2))
        .catchError((_) {})
        .whenComplete(() {
      _pendingTradeSaves--;
    });
    return write.timeout(const Duration(seconds: 20),
        onTimeout: () => _log('⏱️ Saving automated buy trades timed out'));
  }

  /// Stable document id for a tracked trade, so saves upsert instead of re-adding.
  static String automatedTradeDocId(Map<String, dynamic> trade) {
    final raw = '${trade['symbol']}_${trade['timestamp']}_'
        '${trade['initialQuantity'] ?? trade['quantity']}_${trade['entryPrice']}';
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  @visibleForTesting
  static String signalExecutionClaimDocId(Map<String, dynamic> signal) {
    final raw = '${signal['symbol']}_${signal['timestamp']}_'
        '${signal['interval'] ?? 'unknown'}';
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  Future<bool> claimSignalExecution({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> signal,
  }) async {
    if (userDocRef == null) return true;
    final claimRef = userDocRef
        .collection('agentic_trading_execution_claims')
        .doc(signalExecutionClaimDocId(signal));
    try {
      return await userDocRef.firestore.runTransaction<bool>(
        (transaction) async {
          final snapshot = await transaction.get(claimRef);
          final existing = snapshot.data();
          final status = existing?['status'];
          if (status == 'attempted' ||
              status == 'completed' ||
              status == 'unknown') {
            return false;
          }
          transaction.set(
            claimRef,
            {
              'symbol': signal['symbol'],
              'timestamp': signal['timestamp'],
              'interval': signal['interval'],
              'status': 'attempted',
              'attemptedAt': FieldValue.serverTimestamp(),
              'attemptCount': ((existing?['attemptCount'] as num?) ?? 0) + 1,
              if (!snapshot.exists) 'createdAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          return true;
        },
      );
    } catch (error) {
      _log('Failed to claim signal execution; skipping order: $error');
      return false;
    }
  }

  @visibleForTesting
  Future<void> updateSignalExecutionClaim({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> signal,
    required String status,
    String? message,
  }) async {
    if (userDocRef == null) return;
    try {
      await userDocRef
          .collection('agentic_trading_execution_claims')
          .doc(signalExecutionClaimDocId(signal))
          .set(
        {
          'status': status,
          'updatedAt': FieldValue.serverTimestamp(),
          if (status == 'completed')
            'completedAt': FieldValue.serverTimestamp(),
          if (message != null) 'message': message,
        },
        SetOptions(merge: true),
      );
    } catch (error) {
      _log('Failed to update signal execution claim: $error');
    }
  }

  @visibleForTesting
  static String marketCloseExitStatusDocId(
    Map<String, dynamic> trade,
    DateTime tradingDate,
  ) =>
      MarketCloseExitTracker.statusDocId(
        tradeDocId: automatedTradeDocId(trade),
        tradingDate: tradingDate,
      );

  Future<void> loadLatestMarketCloseExitStatus(
      DocumentReference? userDocRef) async {
    if (userDocRef == null) return;
    _latestMarketCloseExitStatus = await _marketCloseExitTracker.loadLatest(
      userDocRef,
      onLog: _log,
    );
    notifyListeners();
  }

  Future<bool> claimMarketCloseExitAttempt({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> trade,
    required DateTime tradingDate,
    required int quantity,
  }) async {
    final claimed = await _marketCloseExitTracker.claimAttempt(
      userDocRef: userDocRef,
      trade: trade,
      tradeDocId: automatedTradeDocId(trade),
      tradingDate: tradingDate,
      quantity: quantity,
      onLog: _log,
    );
    if (claimed == null) return false;
    _latestMarketCloseExitStatus = claimed;
    notifyListeners();
    return true;
  }

  Future<void> updateMarketCloseExitStatus({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> trade,
    required DateTime tradingDate,
    required String status,
    String? message,
  }) async {
    _latestMarketCloseExitStatus = await _marketCloseExitTracker.updateStatus(
      userDocRef: userDocRef,
      trade: trade,
      tradeDocId: automatedTradeDocId(trade),
      tradingDate: tradingDate,
      status: status,
      previousStatus: _latestMarketCloseExitStatus,
      message: message,
      onLog: _log,
    );
    notifyListeners();
  }

  @visibleForTesting
  Future<bool> markMarketCloseExitMissed({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> trade,
    required DateTime tradingDate,
  }) async {
    final missed = await _marketCloseExitTracker.markMissed(
      userDocRef: userDocRef,
      trade: trade,
      tradeDocId: automatedTradeDocId(trade),
      tradingDate: tradingDate,
      onLog: _log,
    );
    if (missed == null) return false;
    _latestMarketCloseExitStatus = missed;
    notifyListeners();
    if (_config.notifyOnMissedExit) {
      unawaited(_sendTradeNotification(
        userDocRef,
        'missed_exit',
        symbol: trade['symbol'] as String?,
        quantity: (trade['quantity'] as num?)?.toInt(),
      ));
    }
    return true;
  }

  Future<void> _reconcileMissedMarketCloseExits({
    required List<InstrumentPosition> positions,
    required DocumentReference? userDocRef,
    required DateTime now,
  }) async {
    if (userDocRef == null || !_config.strategyConfig.marketCloseExitEnabled) {
      return;
    }
    final tradingDate = MarketHours.mostRecentCompletedTradingDate(now);
    final openSymbols = positions
        .where((position) => (position.quantity ?? 0) > 0)
        .map((position) => position.instrumentObj?.symbol)
        .whereType<String>()
        .toSet();
    for (final trade in List<Map<String, dynamic>>.of(_automatedBuyTrades)) {
      final symbol = trade['symbol'] as String?;
      if (symbol == null || !openSymbols.contains(symbol)) continue;
      final tradePaperMode = trade['paperMode'] as bool?;
      if (tradePaperMode != null &&
          tradePaperMode != _config.paperTradingMode) {
        continue;
      }
      final timestamp = trade['timestamp'] as String?;
      final entryTime = timestamp == null ? null : DateTime.tryParse(timestamp);
      if (entryTime == null ||
          entryTime.toUtc().isAfter(MarketHours.marketCloseDeadlineUtc(
                tradingDate,
                _config.strategyConfig.marketCloseExitMinutes,
              ))) {
        continue;
      }
      await markMarketCloseExitMissed(
        userDocRef: userDocRef,
        trade: trade,
        tradingDate: tradingDate,
      );
    }
  }

  Future<void> reconcileMissedMarketCloseExits({
    required List<InstrumentPosition> positions,
    required DocumentReference? userDocRef,
    DateTime? now,
  }) =>
      _reconcileMissedMarketCloseExits(
        positions: positions,
        userDocRef: userDocRef,
        now: now ?? DateTime.now(),
      );

  List<Map<String, dynamic>> get automatedBuyTrades => _automatedBuyTrades;

  @visibleForTesting
  Future<void> saveAutomatedBuyTrades(DocumentReference? userDocRef) =>
      _saveAutomatedBuyTradesToFirestore(userDocRef);

  Future<void> _writeAutomatedBuyTrades(DocumentReference? userDocRef) async {
    if (userDocRef == null) {
      _log('⚠️ Cannot save automated buy trades: userDocRef is null');
      return;
    }

    try {
      // Store in a subcollection under the user document
      final tradesCollection = userDocRef.collection('automated_buy_trades');
      final firestore = userDocRef.firestore;

      // Upsert by stable id, then delete what is no longer tracked. Writing
      // before deleting means an interrupted save can leave a stale trade
      // behind but never loses a tracked one.
      final timer = Stopwatch()..start();
      final existingDocs = await tradesCollection.get();
      _log(
          '🔎 automated_buy_trades: ${existingDocs.docs.length} stored docs read in ${timer.elapsedMilliseconds}ms');
      final desired = <String, Map<String, dynamic>>{
        for (final trade in List<Map<String, dynamic>>.of(_automatedBuyTrades))
          automatedTradeDocId(trade): trade,
      };
      var batch = firestore.batch();
      var operations = 0;
      Future<void> flush() async {
        if (operations == 0) return;
        await batch.commit();
        batch = firestore.batch();
        operations = 0;
      }

      for (final entry in desired.entries) {
        batch.set(tradesCollection.doc(entry.key), entry.value);
        if (++operations >= 400) await flush();
      }
      for (final doc in existingDocs.docs) {
        if (desired.containsKey(doc.id)) continue;
        batch.delete(doc.reference);
        if (++operations >= 400) await flush();
      }
      await flush();

      _log(
          '💾 Saved ${_automatedBuyTrades.length} automated buy trades to Firestore in ${timer.elapsedMilliseconds}ms');
      _analytics.logEvent(
        name: 'agentic_trading_trades_saved',
        parameters: {'count': _automatedBuyTrades.length},
      );
    } catch (e) {
      _log('❌ Failed to save automated buy trades to Firestore: $e');
      _analytics.logEvent(
        name: 'agentic_trading_trades_save_failed',
        parameters: {'error': e.toString()},
      );
    }
  }

  /// Load automated buy trades from Firestore
  Future<void> loadAutomatedBuyTradesFromFirestore(
      DocumentReference? userDocRef) async {
    if (userDocRef == null) {
      _log('⚠️ Cannot load automated buy trades: userDocRef is null');
      return;
    }
    // A reload would overwrite in-memory changes the server hasn't acknowledged yet.
    if (_pendingTradeSaves > 0) return;

    try {
      final tradesCollection = userDocRef.collection('automated_buy_trades');
      final snapshot = await tradesCollection.get();

      _automatedBuyTrades =
          snapshot.docs.map((doc) => doc.data()).where((trade) {
        // Validate required fields exist and have correct types
        return trade.containsKey('symbol') &&
            trade['symbol'] is String &&
            trade.containsKey('quantity') &&
            trade['quantity'] is int &&
            trade.containsKey('entryPrice') &&
            trade['entryPrice'] is double &&
            trade.containsKey('timestamp') &&
            trade['timestamp'] is String;
      }).toList();
      // Stored copies can briefly coexist (legacy random ids and stable ids).
      final seenIds = <String>{};
      _automatedBuyTrades
          .removeWhere((trade) => !seenIds.add(automatedTradeDocId(trade)));

      // _log(
      //     '📥 Loaded ${_automatedBuyTrades.length} automated buy trades from Firestore');
      if (_automatedBuyTrades.isNotEmpty) {
        final symbols = _automatedBuyTrades
            .map((t) => '${t['symbol']} x${t['quantity']}')
            .join(', ');
        _log('📝 Automated buy trades: $symbols');
      }

      _analytics.logEvent(
        name: 'agentic_trading_trades_loaded',
        parameters: {'count': _automatedBuyTrades.length},
      );

      notifyListeners();
    } catch (e) {
      _log('❌ Failed to load automated buy trades from Firestore: $e');
      _analytics.logEvent(
        name: 'agentic_trading_trades_load_failed',
        parameters: {'error': e.toString()},
      );
    }
  }

  /// Load auto-trade history from Firestore
  Future<void> loadAutoTradeHistoryFromFirestore(
      DocumentReference? userDocRef) async {
    if (userDocRef == null) {
      _log('⚠️ Cannot load auto-trade history: userDocRef is null');
      return;
    }

    final userPath = userDocRef.path;
    if (_loadingAutoTradeHistoryPath == userPath ||
        _loadedAutoTradeHistoryPath == userPath) {
      return;
    }
    _loadingAutoTradeHistoryPath = userPath;

    try {
      final historyCollection = userDocRef.collection('auto_trade_history');
      final snapshot = await historyCollection
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get();

      _autoTradeHistory.clear();
      _autoTradeHistory.addAll(
        snapshot.docs.map((doc) => withDerivedProfitLoss(doc.data())),
      );
      restoreExecutionLimitsFromHistory();

      _loadedAutoTradeHistoryPath = userPath;
      _log('📖 Loaded ${_autoTradeHistory.length} trade history records');
      notifyListeners();
    } catch (e) {
      _log('❌ Failed to load auto-trade history: $e');
    } finally {
      if (_loadingAutoTradeHistoryPath == userPath) {
        _loadingAutoTradeHistoryPath = null;
      }
    }
  }

  /// Add a single trade to Firestore history
  Future<void> _addTradeToHistoryFirestore(
      Map<String, dynamic> tradeRecord, DocumentReference? userDocRef) async {
    if (userDocRef == null) return;

    try {
      await userDocRef.collection('auto_trade_history').add(tradeRecord);
    } catch (e) {
      _log('❌ Failed to save trade to history: $e');
    }
  }

  /// Add a single pending order to Firestore
  Future<void> _addPendingOrderToFirestore(
      DocumentReference userDocRef, Map<String, dynamic> order) async {
    try {
      final ordersCollection = userDocRef.collection('pending_orders');
      final orderToSave = Map<String, dynamic>.from(order);

      // Remove UI-specific or complex objects before saving
      if (orderToSave.containsKey('instrument') &&
          orderToSave['instrument'] is! String &&
          orderToSave['instrument'] is! Map) {
        orderToSave.remove('instrument');
      }
      // Remove internal ID if present to avoid confusion, or keep it.
      // Firestore will generate its own ID, which we'll store in 'firestoreId'

      final docRef = await ordersCollection.add(orderToSave);
      order['firestoreId'] = docRef.id;

      _log('💾 Added pending order to Firestore: ${docRef.id}');
    } catch (e) {
      _log('❌ Failed to add pending order to Firestore: $e');
    }
  }

  /// Update an existing pending order in Firestore
  Future<void> _updatePendingOrderInFirestore(
      DocumentReference userDocRef, Map<String, dynamic> order) async {
    try {
      final firestoreId = order['firestoreId'] as String?;
      if (firestoreId == null) {
        await _addPendingOrderToFirestore(userDocRef, order);
        return;
      }

      final ordersCollection = userDocRef.collection('pending_orders');
      final orderToSave = Map<String, dynamic>.from(order);

      // Remove UI-specific or complex objects before saving
      if (orderToSave.containsKey('instrument') &&
          orderToSave['instrument'] is! String &&
          orderToSave['instrument'] is! Map) {
        orderToSave.remove('instrument');
      }

      await ordersCollection.doc(firestoreId).update(orderToSave);
      _log('💾 Updated pending order in Firestore: $firestoreId');
    } catch (e) {
      _log('❌ Failed to update pending order in Firestore: $e');
    }
  }

  /// Remove a single pending order from Firestore
  Future<void> _removePendingOrderFromFirestore(
      DocumentReference userDocRef, Map<String, dynamic> order) async {
    try {
      final firestoreId = order['firestoreId'] as String?;
      if (firestoreId == null) {
        _log('⚠️ Cannot remove pending order: missing firestoreId');
        // Fallback: try to find by internal ID if available, or just return
        // For now, we assume firestoreId is present if loaded/saved correctly
        return;
      }

      final ordersCollection = userDocRef.collection('pending_orders');
      await ordersCollection.doc(firestoreId).delete();

      _log('🗑️ Removed pending order from Firestore: $firestoreId');
    } catch (e) {
      _log('❌ Failed to remove pending order from Firestore: $e');
    }
  }

  /// Load pending orders from Firestore
  Future<void> loadPendingOrdersFromFirestore(
      DocumentReference? userDocRef) async {
    if (userDocRef == null) {
      _log('⚠️ Cannot load pending orders: userDocRef is null');
      return;
    }

    try {
      final ordersCollection = userDocRef.collection('pending_orders');
      final snapshot = await ordersCollection.get();

      _pendingOrders.clear();

      for (final doc in snapshot.docs) {
        final order = doc.data();
        // Basic validation
        if (order.containsKey('symbol') &&
            order.containsKey('quantity') &&
            order.containsKey('action')) {
          // Store the Firestore document ID for future updates/deletes
          order['firestoreId'] = doc.id;
          final symbol = (order['symbol'] as String?)?.toUpperCase();
          final action = (order['action'] as String?)?.toUpperCase();

          final existingIndex = _pendingOrders.indexWhere((o) =>
              (o['symbol'] as String?)?.toUpperCase() == symbol &&
              (o['action'] as String?)?.toUpperCase() == action);

          if (existingIndex != -1) {
            // Duplicate detected from Firestore collection
            final existingOrder = _pendingOrders[existingIndex];
            final existingTime = DateTime.tryParse(
                    existingOrder['timestamp'] as String? ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final orderTime =
                DateTime.tryParse(order['timestamp'] as String? ?? '') ??
                    DateTime.fromMillisecondsSinceEpoch(0);

            if (orderTime.isAfter(existingTime)) {
              // Delete older duplicate from Firestore
              final oldFirestoreId = existingOrder['firestoreId'] as String?;
              if (oldFirestoreId != null) {
                ordersCollection.doc(oldFirestoreId).delete().catchError((e) {
                  _log('❌ Failed to delete duplicate pending order: $e');
                });
              }
              _pendingOrders[existingIndex] = order;
            } else {
              // Current doc is older duplicate; delete it
              doc.reference.delete().catchError((e) {
                _log('❌ Failed to delete duplicate pending order: $e');
              });
            }
          } else {
            _pendingOrders.add(order);
          }
        }
      }

      // _log('📥 Loaded ${_pendingOrders.length} pending orders from Firestore');

      _analytics.logEvent(
        name: 'agentic_trading_pending_orders_loaded',
        parameters: {'count': _pendingOrders.length},
      );

      notifyListeners();
    } catch (e) {
      _log('❌ Failed to load pending orders from Firestore: $e');
      _analytics.logEvent(
        name: 'agentic_trading_pending_orders_load_failed',
        parameters: {'error': e.toString()},
      );
    }
  }

  // Public getter for market status (delegates to utility)
  bool get isMarketOpen {
    return MarketHours.isTradingSessionAllowed(
      allowPreMarket: _config.allowPreMarketTrading,
      allowAfterHours: _config.allowAfterHoursTrading,
    );
  }

  /// Loads the persisted kill switch before a cycle is allowed to trade.
  Future<bool> refreshEmergencyStopState(DocumentReference? userDocRef) async {
    if (userDocRef == null) {
      return true;
    }
    try {
      final rawUserRef = userDocRef.firestore.doc(userDocRef.path);
      if (_emergencyStopWritePending) {
        await rawUserRef.set(
          {'agenticTradingEmergencyStop': true},
          SetOptions(merge: true),
        );
        _emergencyStopWritePending = false;
      }
      final snapshot =
          await rawUserRef.get(const GetOptions(source: Source.server));
      final data = snapshot.data();
      _emergencyStopActivated = data is Map<String, dynamic> &&
          data['agenticTradingEmergencyStop'] == true;
      notifyListeners();
      return true;
    } catch (error) {
      _log('Failed to load persisted emergency stop: $error');
      return false;
    }
  }

  Future<bool> _shouldHaltForEmergencyStop(
      DocumentReference? userDocRef) async {
    if (!await refreshEmergencyStopState(userDocRef)) return true;
    if (!_emergencyStopActivated) return false;
    _log('🛑 Emergency stop activated; blocking order submission');
    return true;
  }

  Future<void> _persistEmergencyStop(
      DocumentReference? userDocRef, bool activated) async {
    if (userDocRef == null) return;
    final rawUserRef = userDocRef.firestore.doc(userDocRef.path);
    await rawUserRef.set(
      {'agenticTradingEmergencyStop': activated},
      SetOptions(merge: true),
    );
  }

  /// Activates emergency stop to halt all auto-trading.
  Future<void> activateEmergencyStop({DocumentReference? userDocRef}) async {
    _emergencyStopActivated = true;
    _analytics.logEvent(
      name: 'agentic_trading_emergency_stop',
      parameters: {'reason': 'manual_activation'},
    );
    try {
      await _persistEmergencyStop(userDocRef, true);
      _emergencyStopWritePending = userDocRef == null;
    } catch (error) {
      _emergencyStopWritePending = true;
      _log(
          'Failed to persist emergency stop; it remains active in this app: $error');
    }
    // Send push notification if enabled
    if (_config.notifyOnEmergencyStop) {
      _sendTradeNotification(userDocRef, 'emergency_stop');
    }
    notifyListeners();
  }

  /// Deactivates emergency stop to resume auto-trading.
  Future<void> deactivateEmergencyStop({DocumentReference? userDocRef}) async {
    try {
      await _persistEmergencyStop(userDocRef, false);
      _emergencyStopWritePending = false;
    } catch (error) {
      _emergencyStopWritePending = true;
      _log(
          'Failed to clear persisted emergency stop; trading remains halted: $error');
      return;
    }
    _emergencyStopActivated = false;
    _analytics.logEvent(name: 'agentic_trading_emergency_stop_deactivated');
    notifyListeners();
  }

  /// Sends a daily summary notification using current trade history
  Future<void> sendDailySummary(DocumentReference? userDocRef) async {
    if (!_config.notifyDailySummary) {
      return;
    }

    // Aggregate simple stats from today's trades
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int totalTrades = 0;
    int wins = 0;
    int losses = 0;
    double totalPnL = 0.0;

    for (final trade in _autoTradeHistory) {
      if (trade['rejected'] == true || trade['status'] == 'rejected') continue;
      final ts = trade['timestamp'];
      DateTime? dt;
      if (ts is String) {
        dt = DateTime.tryParse(ts);
      } else if (ts is int) {
        dt = DateTime.fromMillisecondsSinceEpoch(ts);
      }
      if (dt == null) continue;
      final dkey = DateTime(dt.year, dt.month, dt.day);
      if (dkey != today) continue;

      totalTrades += 1;
      final profitLoss =
          (trade['profitLoss'] as num?)?.toDouble(); // may be null
      if (profitLoss != null) {
        totalPnL += profitLoss;
        if (profitLoss > 0) {
          wins += 1;
        } else if (profitLoss < 0) {
          losses += 1;
        }
      }
    }

    await _sendTradeNotification(
      userDocRef,
      'daily_summary',
      dailyStats: {
        'totalTrades': totalTrades,
        'wins': wins,
        'losses': losses,
        'totalPnL': totalPnL,
      },
    );
  }

  /// getStockPositionStore only adds or updates, so load a scratch store and
  /// prune the sold-out positions from the shared one.
  Future<void> _refreshStockPositions({
    required dynamic brokerageService,
    required dynamic brokerageUser,
    required InstrumentPositionStore store,
    required InstrumentStore instrumentStore,
    required QuoteStore quoteStore,
  }) async {
    try {
      final fresh = await brokerageService.getStockPositionStore(brokerageUser,
          InstrumentPositionStore(), instrumentStore, quoteStore);
      final accountNumbers = <String>{
        for (final account in brokerageUser.accounts) account.accountNumber,
      };
      syncPositions(store, fresh.items, accountNumbers);
      _log('🔄 Refreshed stock positions after executed orders');
    } catch (e) {
      _log('⚠️ Could not refresh stock positions: $e');
    }
  }

  /// Replaces [store] contents for [accountNumbers] with [fresh]; other accounts stay untouched.
  static void syncPositions(InstrumentPositionStore store,
      Iterable<InstrumentPosition> fresh, Set<String> accountNumbers) {
    final keep = {
      for (final p in fresh) '${p.accountNumber}|${p.instrumentId}',
    };
    store.removeWhere((p) =>
        accountNumbers.contains(p.accountNumber) &&
        !keep.contains('${p.accountNumber}|${p.instrumentId}'));
    for (final p in fresh) {
      store.addOrUpdate(p);
    }
  }

  /// Counts history records executed on [day] (local time); unlike
  /// [dailyTradeCount] it survives restarts and includes exits.
  static int countTradesOn(
      Iterable<Map<String, dynamic>> history, DateTime day) {
    var count = 0;
    for (final trade in history) {
      if (trade['rejected'] == true || trade['status'] == 'rejected') {
        continue;
      }
      final ts = trade['timestamp'];
      final DateTime? dt = switch (ts) {
        String s => DateTime.tryParse(s)?.toLocal(),
        int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        Timestamp t => t.toDate(),
        _ => null,
      };
      if (dt != null &&
          dt.year == day.year &&
          dt.month == day.month &&
          dt.day == day.day) {
        count++;
      }
    }
    return count;
  }

  @visibleForTesting
  void restoreExecutionLimitsFromHistory({DateTime? now}) {
    final referenceTime = now ?? DateTime.now();
    _dailyTradeCount = countTradesOn(_autoTradeHistory, referenceTime);
    _dailyTradeCountResetDate = DateTime(
      referenceTime.year,
      referenceTime.month,
      referenceTime.day,
    );

    DateTime? latestTrade;
    for (final trade in _autoTradeHistory) {
      if (trade['rejected'] == true || trade['status'] == 'rejected') {
        continue;
      }
      final rawTimestamp = trade['timestamp'];
      final timestamp = switch (rawTimestamp) {
        String value => DateTime.tryParse(value)?.toLocal(),
        int value => DateTime.fromMillisecondsSinceEpoch(value),
        Timestamp value => value.toDate(),
        _ => null,
      };
      if (timestamp != null &&
          (latestTrade == null || timestamp.isAfter(latestTrade))) {
        latestTrade = timestamp;
      }
    }
    _lastAutoTradeTime = latestTrade;
  }

  /// Older exit records stored only prices; derive their dollar P&L.
  static Map<String, dynamic> withDerivedProfitLoss(
      Map<String, dynamic> trade) {
    if (trade['profitLoss'] != null) return trade;
    final entry = trade['entryPrice'];
    final exit = trade['exitPrice'];
    final quantity = trade['quantity'];
    if (entry is! num || exit is! num || quantity is! num) return trade;
    return {...trade, 'profitLoss': ((exit - entry) * quantity).toDouble()};
  }

  /// Resets daily trade counters (called at start of new trading day)
  void _resetDailyCounters() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (_dailyTradeCountResetDate == null ||
        _dailyTradeCountResetDate!.isBefore(today)) {
      _dailyTradeCount = 0;
      _dailyTradeCountResetDate = today;
      _log('🔄 Reset daily trade counters for $today');
    }
  }

  String? _marketCloseEntryBlockReason() {
    if (!_config.strategyConfig.marketCloseExitEnabled) return null;

    final session = MarketHours.getCurrentTradingSession();
    if (session == TradingSession.afterHours) {
      return 'Market-close exit mode is active; new entries are disabled after the regular close';
    }

    final minutesUntilClose = MarketHours.minutesUntilMarketClose();
    final exitWindowMinutes = _config.strategyConfig.marketCloseExitMinutes;
    if (minutesUntilClose != null && minutesUntilClose <= exitWindowMinutes) {
      return 'Market-close exit window is active; new entries are disabled';
    }

    return null;
  }

  /// Checks if auto-trading can proceed based on configured limits
  /// Returns null if allowed, or a reason string if not allowed
  String? _checkAutoTradeConditions() {
    // Reset daily counters if needed
    _resetDailyCounters();

    // Check if auto-trade is enabled
    final autoTradeEnabled = _config.autoTradeEnabled;
    if (!autoTradeEnabled) {
      _log('❌ Auto-trade not enabled in config');
      return 'Auto-trade disabled in settings';
    }

    // Check emergency stop
    if (_emergencyStopActivated) {
      _log('🛑 Emergency stop activated');
      return 'Emergency stop is activated';
    }

    if (!(tradingSessionAllowedOverride ??
        MarketHours.isTradingSessionAllowed(
          allowPreMarket: _config.allowPreMarketTrading,
          allowAfterHours: _config.allowAfterHoursTrading,
        ))) {
      return _formatMarketClosedReason();
    }

    final marketCloseEntryBlockReason = _marketCloseEntryBlockReason();
    if (marketCloseEntryBlockReason != null) {
      return marketCloseEntryBlockReason;
    }

    // Check daily trade limit
    final dailyLimit = _config.strategyConfig.dailyTradeLimit;
    if (_dailyTradeCount >= dailyLimit) {
      // _log('📊 Daily trade limit reached: $_dailyTradeCount/$dailyLimit');
      return 'Daily trade limit reached ($_dailyTradeCount/$dailyLimit)';
    }

    // Check cooldown period
    if (_lastAutoTradeTime != null) {
      final cooldownMinutes = _config.autoTradeCooldownMinutes;
      final cooldownDuration = Duration(minutes: cooldownMinutes);
      final timeSinceLastTrade = DateTime.now().difference(_lastAutoTradeTime!);

      if (timeSinceLastTrade < cooldownDuration) {
        final remainingMinutes =
            (cooldownDuration - timeSinceLastTrade).inMinutes;
        // _log('⏰ Cooldown active: $remainingMinutes minutes remaining');
        return 'Cooldown active ($remainingMinutes min remaining)';
      }
    }

    return null;
  }

  String _formatMarketClosedReason() => formatMarketClosedReason(
        instant: MarketHours.testTime ?? DateTime.now(),
        allowPreMarket: _config.allowPreMarketTrading,
        allowAfterHours: _config.allowAfterHoursTrading,
      );

  /// Formats a descriptive market-closed gate reason with ET wall-clock time
  /// and the active extended-hours session cutoff.
  static String formatMarketClosedReason({
    required DateTime instant,
    required bool allowPreMarket,
    required bool allowAfterHours,
  }) {
    final nowEt = MarketHours.easternWallTime(instant);
    final hour12 = nowEt.hour % 12 == 0 ? 12 : nowEt.hour % 12;
    final minute = nowEt.minute.toString().padLeft(2, '0');
    final period = nowEt.hour >= 12 ? 'PM' : 'AM';
    final etLabel = '$hour12:$minute $period ET';
    final cutoff = allowAfterHours
        ? 'After-Hours ends 8:00 PM ET'
        : allowPreMarket
            ? 'Pre-Market 4:00–9:30 AM ET'
            : 'Regular session 9:30 AM–4:00 PM ET';
    return 'Market is closed ($etLabel · $cutoff)';
  }

  static String? _extractBrokerageSource(dynamic brokerageService) {
    if (brokerageService == null) return null;
    if (brokerageService is String) {
      return brokerageService.isEmpty ? null : brokerageService;
    }
    try {
      final dynamic name = brokerageService.name;
      return name is String && name.isNotEmpty ? name : null;
    } on NoSuchMethodError {
      return null;
    } on UnimplementedError {
      return null;
    }
  }

  /// Helper to fetch instrument safely
  Future<dynamic> _getInstrument(
    dynamic brokerageService,
    dynamic brokerageUser,
    dynamic instrumentStore,
    String symbol,
  ) async {
    if (brokerageService == null || brokerageUser == null) return null;
    try {
      return await brokerageService.getInstrumentBySymbol(
        brokerageUser,
        instrumentStore,
        symbol,
      );
    } catch (e) {
      _log('⚠️ Error fetching instrument for $symbol: $e');
      return null;
    }
  }

  /// Scores [signal] across [activeIndicators] (0-100) for ranking Reasoning
  /// candidates, falling back to overall `signalStrength` when unavailable.
  @visibleForTesting
  static double scoreSignalForEnabledIndicators(
    Map<String, dynamic> signal,
    List<String> activeIndicators,
  ) {
    final multiIndicatorResult = signal['multiIndicatorResult'];
    if (multiIndicatorResult is! Map) {
      return (signal['signalStrength'] as num?)?.toDouble() ?? 50.0;
    }
    final rawIndicators = multiIndicatorResult['indicators'];
    final indicatorResults = rawIndicators is Map ? rawIndicators : const {};
    final rawCustom = multiIndicatorResult['customIndicators'];
    final customResults = rawCustom is Map ? rawCustom : const {};

    var buyCount = 0;
    var sellCount = 0;
    var totalEnabled = 0;

    for (final indicator in activeIndicators) {
      final data = indicatorResults[indicator];
      if (data is Map) {
        totalEnabled++;
        final sig = data['signal'] as String?;
        if (sig == 'BUY') {
          buyCount++;
        } else if (sig == 'SELL') {
          sellCount++;
        }
      }
    }

    for (final data in customResults.values) {
      if (data is Map) {
        totalEnabled++;
        final sig = data['signal'] as String?;
        if (sig == 'BUY') {
          buyCount++;
        } else if (sig == 'SELL') {
          sellCount++;
        }
      }
    }

    if (totalEnabled > 0) {
      return ((buyCount - sellCount + totalEnabled) / (2 * totalEnabled)) *
          100.0;
    }
    return (multiIndicatorResult['signalStrength'] as num?)?.toDouble() ??
        (signal['signalStrength'] as num?)?.toDouble() ??
        50.0;
  }

  /// Widest gap between a stored price and the live quote that still allows an entry.
  static const double maxEntryPriceDeviation =
      EntryQuoteEvaluator.defaultMaxEntryPriceDeviation;

  @visibleForTesting
  static bool isEntryPriceStale(double price, double livePrice) =>
      EntryQuoteEvaluator.isEntryPriceStale(
        price,
        livePrice,
        maxDeviationFraction: maxEntryPriceDeviation,
      );

  @visibleForTesting
  static bool isQuoteFresh({
    required DateTime? updatedAt,
    required double? price,
    DateTime? now,
  }) =>
      EntryQuoteEvaluator.isQuoteFresh(
        updatedAt: updatedAt,
        price: price,
        now: now,
      );

  @visibleForTesting
  static double? executablePriceFromQuote({
    required Quote quote,
    required bool isBuy,
  }) =>
      EntryQuoteEvaluator.executablePriceFromQuote(
        quote: quote,
        isBuy: isBuy,
      );

  double _extractFillPrice(String responseBody, double fallbackPrice) =>
      EntryQuoteEvaluator.extractFillPrice(responseBody, fallbackPrice);

  ({double? stopLossPrice, double? takeProfitPrice}) _computeSuggestedBracket({
    required double entryPrice,
    Map<String, dynamic>? proposal,
  }) {
    if (!entryPrice.isFinite || entryPrice <= 0) {
      return (stopLossPrice: null, takeProfitPrice: null);
    }
    final strat = _config.strategyConfig;
    if (strat.dynamicAtrStopsEnabled) {
      final rawAtr = proposal?['atr'] ??
          (proposal?['multiIndicatorResult'] is Map
              ? ((proposal!['multiIndicatorResult'] as Map)['indicators'] is Map
                  ? (((proposal['multiIndicatorResult'] as Map)['indicators']
                          as Map)['atr'] is Map
                      ? (((proposal['multiIndicatorResult']
                          as Map)['indicators'] as Map)['atr'] as Map)['value']
                      : null)
                  : null)
              : null);
      if (rawAtr is num && rawAtr.isFinite && rawAtr > 0) {
        final atr = rawAtr.toDouble();
        return (
          stopLossPrice: (entryPrice - atr * strat.atrStopMultiplier)
              .clamp(0.01, double.infinity),
          takeProfitPrice: entryPrice + atr * strat.atrProfitMultiplier,
        );
      }
    }
    return (
      stopLossPrice: (entryPrice * (1.0 - strat.stopLossPercent / 100.0))
          .clamp(0.01, double.infinity),
      takeProfitPrice: entryPrice * (1.0 + strat.takeProfitPercent / 100.0),
    );
  }

  /// Returns the live price to enter at, or null when the entry must be skipped.
  /// Without a quote source the stored [price] is returned unchanged.
  Future<double?> _confirmEntryPrice({
    required dynamic brokerageService,
    required dynamic brokerageUser,
    required dynamic quoteStore,
    required String symbol,
    required double price,
    bool requireFreshQuote = false,
  }) async {
    if (brokerageService == null ||
        brokerageUser == null ||
        quoteStore == null) {
      return requireFreshQuote ? null : price;
    }
    double? live;
    try {
      final quote = requireFreshQuote
          ? await brokerageService.refreshQuote(
              brokerageUser, quoteStore, symbol)
          : await brokerageService.getQuote(brokerageUser, quoteStore, symbol);
      live = executablePriceFromQuote(quote: quote, isBuy: true);
      if (requireFreshQuote &&
          !isQuoteFresh(updatedAt: quote.updatedAt, price: live)) {
        _log('⏭️ Skipping BUY for $symbol: quote is stale or has no timestamp');
        return null;
      }
    } catch (e) {
      _log('⏭️ Skipping BUY for $symbol: could not confirm live price ($e)');
      return null;
    }
    if (live == null || live <= 0) {
      _log('⏭️ Skipping BUY for $symbol: no live price available');
      return null;
    }
    if (isEntryPriceStale(price, live)) {
      _log(
          '⏭️ Skipping BUY for $symbol: stored price \$$price is stale vs live \$$live');
      return null;
    }
    return live;
  }

  /// Helper to execute order (handles paper vs real)
  Future<http.Response> _executeOrder({
    required dynamic brokerageService,
    required dynamic brokerageUser,
    required dynamic account,
    required dynamic instrument,
    required String symbol,
    required String action,
    required double price,
    required int quantity,
    required bool isPaperMode,
    PaperTradingStore? paperTradingStore,
  }) async {
    if (action.toUpperCase() == 'BUY') {
      final entryBlockReason = _marketCloseEntryBlockReason();
      if (entryBlockReason != null) {
        _log('⏸️ $entryBlockReason');
        return http.Response(entryBlockReason, 409);
      }
    }

    if (isPaperMode) {
      String orderState = 'filled';
      String? orderId;
      if (paperTradingStore != null && instrument != null) {
        try {
          Instrument? inst;
          if (instrument is Instrument) {
            inst = instrument;
          } else if (instrument is Map<String, dynamic>) {
            inst = Instrument.fromJson(instrument);
          } else {
            try {
              inst = Instrument.fromJson((instrument as dynamic).toJson());
            } catch (_) {
              inst = Instrument.forSymbol(symbol);
            }
          }

          final result = await paperTradingStore.submitStockOrder(
            instrument: inst,
            quantity: quantity.toDouble(),
            side: action.toLowerCase(),
            orderType: 'market',
            marketPrice: price,
            allowShort: false,
          );
          orderState = result.state;
          orderId = result.id;
        } catch (e) {
          _log('❌ Error persisting paper trade: $e');
          // Start simulation anyway so the loop continues, or fail?
          // If persistence fails, maybe we should fail the order.
          return http.Response('Error persisting paper trade: $e', 400);
        }
      } else {
        final marketOpen = MarketHours.isMarketOpen();
        orderState = marketOpen ? 'filled' : 'confirmed';
      }
      return _simulatePaperOrder(
        action,
        symbol,
        quantity,
        price,
        state: orderState,
        orderId: orderId,
      );
    }
    return await brokerageService.placeInstrumentOrder(
      brokerageUser,
      account,
      instrument,
      symbol,
      action.toLowerCase(),
      price,
      quantity,
    );
  }

  /// Executes automatic trading based on current signals
  ///
  /// This method:
  /// 1. Checks if auto-trading can proceed (limits, cooldowns, etc.)
  /// 2. Fetches current trade signals
  /// 3. Filters for BUY signals that pass all enabled indicators
  /// 4. Initiates trade proposals for qualified signals
  /// 5. Executes approved orders through brokerage service
  /// 6. Tracks executed trades and updates counters
  ///
  /// Returns a map with:
  /// - 'success': bool indicating if any trades were executed
  /// - 'tradesExecuted': number of trades executed
  /// - 'message': status message
  /// - 'trades': list of executed trade details
  Future<Map<String, dynamic>> autoTrade({
    required List<Map<String, dynamic>> tradeSignals,
    required Map<String, dynamic> portfolioState,
    required dynamic brokerageUser,
    required dynamic account,
    required dynamic brokerageService,
    required dynamic instrumentStore,
    required dynamic tradeSignalsProvider,
    DocumentReference? userDocRef,
    PaperTradingStore? paperTradingStore,
    dynamic quoteStore,
    bool requireFreshQuotes = false,
    String trigger = 'foreground',
  }) async {
    _isAutoTrading = true;
    _showAutoTradingVisual = true;
    _autoTradingVisualTimer?.cancel(); // Cancel any existing timer
    notifyListeners();

    final processedSignals = <Map<String, dynamic>>[];

    try {
      final isPaperMode = _config.paperTradingMode;
      final activeBrokerageSource = _extractBrokerageSource(brokerageService);

      // Validate required parameters
      if ((!isPaperMode &&
              (brokerageUser == null ||
                  account == null ||
                  brokerageService == null)) ||
          instrumentStore == null) {
        _log('❌ Missing required parameters for auto-trade');
        _isAutoTrading = false;
        _scheduleVisualStateReset();
        notifyListeners();
        return {
          'success': false,
          'tradesExecuted': 0,
          'message':
              'Missing required parameters (brokerageUser, account, service, or store)',
          'trades': [],
          'blocked': true,
          'processedSignals': processedSignals,
        };
      }

      if (await _shouldHaltForEmergencyStop(userDocRef)) {
        _recordGateDecisions([
          AutoTradeGateDecision(
            symbol: 'CYCLE',
            timestamp: DateTime.now().toUtc(),
            trigger: trigger,
            category: AutoTradeGateCategory.emergencyStop,
            passed: false,
            reason: 'Emergency stop is activated or unavailable',
            isPaperMode: isPaperMode,
            brokerageSource: activeBrokerageSource,
          ),
        ]);
        _isAutoTrading = false;
        _scheduleVisualStateReset();
        notifyListeners();
        return {
          'success': false,
          'tradesExecuted': 0,
          'message':
              'Auto-trade conditions not met: Emergency stop is activated or unavailable',
          'trades': [],
          'blocked': true,
          'processedSignals': processedSignals,
        };
      }

      // Check if auto-trading can proceed
      final conditionCheck = _checkAutoTradeConditions();
      if (conditionCheck != null) {
        _recordGateDecisions([
          AutoTradeGateDecision(
            symbol: 'CYCLE',
            timestamp: DateTime.now().toUtc(),
            trigger: trigger,
            category: AutoTradeGateAuditService.classifyReason(
              passed: false,
              reason: conditionCheck,
            ),
            passed: false,
            reason: AutoTradeGateAuditService.redactReason(conditionCheck),
            isPaperMode: isPaperMode,
            brokerageSource: activeBrokerageSource,
          ),
        ]);
        _isAutoTrading = false;
        _scheduleVisualStateReset();
        _log('❌ Conditions not met: $conditionCheck');
        notifyListeners();
        return {
          'success': false,
          'tradesExecuted': 0,
          'message': 'Auto-trade conditions not met: $conditionCheck',
          'trades': [],
          'blocked': true,
          'processedSignals': processedSignals,
        };
      }

      // Pending BUYs queued before a position opened would stack a second entry.
      final staleBuys = _pendingOrders
          .where((o) =>
              (o['action'] as String?)?.toUpperCase() == 'BUY' &&
              ((portfolioState[o['symbol']]?['quantity'] as num?) ?? 0) > 0)
          .toList();
      if (staleBuys.isNotEmpty) {
        final nowUtc = DateTime.now().toUtc();
        _recordGateDecisions([
          for (final stale in staleBuys)
            AutoTradeGateDecision(
              symbol: (stale['symbol'] ?? 'UNKNOWN').toString().toUpperCase(),
              timestamp: nowUtc,
              trigger: trigger,
              category: AutoTradeGateCategory.duplicatePosition,
              passed: false,
              reason:
                  'Dropped pending BUY for ${stale['symbol']}: position already held',
              action: 'BUY',
              isPaperMode: isPaperMode,
              brokerageSource: activeBrokerageSource,
            ),
        ]);
      }
      for (final stale in staleBuys) {
        _log(
            '\u23ed\ufe0f Dropped pending BUY for ${stale['symbol']}: position already held');
        _pendingOrders.remove(stale);
        if (userDocRef != null) {
          unawaited(_removePendingOrderFromFirestore(userDocRef, stale));
        }
      }
      if (staleBuys.isNotEmpty) notifyListeners();

      // Get enabled indicators from config
      final enabledIndicators = _config.strategyConfig.enabledIndicators;
      final activeIndicators = enabledIndicators.entries
          .where((entry) => entry.value == true)
          .map((entry) => entry.key)
          .toList();

      final requireAllIndicatorsGreen =
          _config.strategyConfig.requireAllIndicatorsGreen;
      final minSignalStrength = _config.strategyConfig.minSignalStrength;
      final isReasoningMode = _config.tradingMode == TradingMode.reasoning;

      // _log('📊 Active indicators for auto-trade filtering: $activeIndicators');
      // _log(
      //     '📊 Strategy: ${requireAllIndicatorsGreen ? "All Indicators Green" : "Min Signal Strength ($minSignalStrength)"}');

      // Get current signals - filter for BUY signals that pass enabled indicators
      // processedSignals is defined at the top of the method

      final buySignals = <Map<String, dynamic>>[];

      for (final signal in tradeSignals) {
        String? rejectionReason;
        bool isAccepted = false;

        // In Reasoning mode, we bypass systematic filtering and let the AI decide,
        // as long as the signal has basic technical merit (already filtered by fetchSignals)
        if (isReasoningMode) {
          isAccepted = true;
        } else if (signal['signal']?.toString().toUpperCase() == 'SELL') {
          // HOLD is allowed: stored signals are scored with default indicators, not the user's.
          rejectionReason = 'Signal is SELL, not BUY';
        } else {
          // Check if all enabled indicators agree with BUY signal
          final multiIndicatorResult =
              signal['multiIndicatorResult'] as Map<String, dynamic>?;

          if (multiIndicatorResult == null) {
            rejectionReason = 'Missing multi-indicator result';
          } else {
            final indicators =
                multiIndicatorResult['indicators'] as Map<String, dynamic>?;
            final indicatorResults = indicators ?? const <String, dynamic>{};
            final customIndicatorsResult =
                multiIndicatorResult['customIndicators']
                    as Map<String, dynamic>?;

            if (activeIndicators.isNotEmpty &&
                (indicators == null || indicators.isEmpty)) {
              rejectionReason = 'No indicators data';
            } else if (indicatorResults.isEmpty &&
                (customIndicatorsResult == null ||
                    customIndicatorsResult.isEmpty)) {
              rejectionReason = 'No indicators data';
            } else if (activeIndicators.isEmpty &&
                (customIndicatorsResult == null ||
                    customIndicatorsResult.isEmpty)) {
              rejectionReason = 'No active indicators configured';
            } else {
              if (requireAllIndicatorsGreen) {
                // Verify that all enabled indicators have BUY signals
                for (final indicator in activeIndicators) {
                  final indicatorData =
                      indicatorResults[indicator] as Map<String, dynamic>?;
                  if (indicatorData == null) {
                    rejectionReason = 'Indicator $indicator missing';
                    break;
                  }
                  final indicatorSignal = indicatorData['signal'] as String?;
                  if (indicatorSignal != 'BUY') {
                    rejectionReason =
                        '$indicator is ${indicatorSignal ?? "Neutral"}';
                    break;
                  }
                }
                if (rejectionReason == null && customIndicatorsResult != null) {
                  for (final entry in customIndicatorsResult.entries) {
                    final indicatorData = entry.value as Map<String, dynamic>?;
                    if (indicatorData == null) {
                      rejectionReason = 'Custom indicator ${entry.key} missing';
                      break;
                    }
                    final indicatorSignal = indicatorData['signal'] as String?;
                    if (indicatorSignal != 'BUY') {
                      rejectionReason =
                          'Custom indicator ${entry.key} is ${indicatorSignal ?? "Neutral"}';
                      break;
                    }
                  }
                }
                if (rejectionReason == null) {
                  isAccepted = true;
                }
              } else {
                // Calculate signal strength based on enabled indicators
                int buyCount = 0;
                int sellCount = 0;
                int totalEnabled = 0;

                // Standard indicators
                for (final indicator in activeIndicators) {
                  final indicatorData =
                      indicatorResults[indicator] as Map<String, dynamic>?;
                  if (indicatorData != null) {
                    totalEnabled++;
                    final signal = indicatorData['signal'] as String?;
                    if (signal == 'BUY') {
                      buyCount++;
                    } else if (signal == 'SELL') {
                      sellCount++;
                    }
                  }
                }

                // Custom indicators
                if (customIndicatorsResult != null) {
                  for (final key in customIndicatorsResult.keys) {
                    final indicatorData =
                        customIndicatorsResult[key] as Map<String, dynamic>?;
                    if (indicatorData != null) {
                      totalEnabled++;
                      final signal = indicatorData['signal'] as String?;
                      if (signal == 'BUY') {
                        buyCount++;
                      } else if (signal == 'SELL') {
                        sellCount++;
                      }
                    }
                  }
                }

                if (totalEnabled == 0) {
                  rejectionReason = 'No enabled indicators found in signal';
                } else {
                  final calculatedStrength =
                      ((buyCount - sellCount + totalEnabled) /
                              (2 * totalEnabled)) *
                          100;

                  if (calculatedStrength < minSignalStrength) {
                    rejectionReason =
                        'Strength ${calculatedStrength.toStringAsFixed(1)}% < $minSignalStrength%';
                  } else {
                    isAccepted = true;
                  }
                }
              }
            }
          }
        }

        // Create a copy of the signal with processing info
        final processedSignal = Map<String, dynamic>.from(signal);
        if (isAccepted && _config.macroEventBlackoutEnabled) {
          final macroBlackout = evaluateMacroBlackout();
          if (macroBlackout.isBlocked) {
            isAccepted = false;
            rejectionReason = macroBlackout.rejectionReason;
            processedSignal['macroBlackoutActive'] = true;
            if (macroBlackout.activeEvent != null) {
              processedSignal['macroCatalyst'] =
                  macroBlackout.activeEvent!.toMap();
            }
            _log(
              '🚫 Macro catalyst blackout active: '
              '${macroBlackout.rejectionReason}',
            );
          }
        }
        if (isAccepted) {
          final sym = (signal['symbol'] ?? '').toString().toUpperCase();
          if (sym.isNotEmpty) {
            final sectorGate = evaluateSectorVelocityGate(
              symbol: sym,
              sectorHint: signal['sector']?.toString(),
            );
            processedSignal['sectorAlignment'] = sectorGate.alignment.name;
            if (sectorGate.sectorEtf != null) {
              processedSignal['sectorEtf'] = sectorGate.sectorEtf;
            }
            if (sectorGate.velocityScore != null) {
              processedSignal['sectorVelocityScore'] = sectorGate.velocityScore;
            }
            if (sectorGate.isBlocked) {
              isAccepted = false;
              rejectionReason = sectorGate.rejectionReason;
              processedSignal['sectorBreadthBlocked'] = true;
              _log('🚫 ${sectorGate.rejectionReason} for $sym');
            }
          }
        }
        if (isAccepted && _config.earningsBlackoutEnabled) {
          final symbol = (signal['symbol'] ?? '').toString().toUpperCase();
          if (symbol.isNotEmpty) {
            final blackout = await resolveEarningsBlackout(
              symbol: symbol,
              signal: signal,
              brokerageUser: brokerageUser,
              brokerageService: brokerageService,
              instrumentStore: instrumentStore,
            );
            if (blackout.nextEarningsDate != null) {
              processedSignal['nextEarningsDate'] =
                  blackout.nextEarningsDate!.toIso8601String();
              processedSignal['earningsSession'] = blackout.sessionLabel;
            }
            if (blackout.isBlocked) {
              isAccepted = false;
              rejectionReason = blackout.rejectionReason;
              processedSignal['earningsBlackoutActive'] = true;
              _log(
                '🚫 Earnings blackout active for $symbol: '
                '${blackout.rejectionReason} (${blackout.sessionLabel})',
              );
            }
          }
        }
        processedSignal['processedStatus'] =
            isAccepted ? 'Accepted' : 'Rejected';
        if (rejectionReason != null) {
          processedSignal['rejectionReason'] = rejectionReason;
        }
        processedSignals.add(processedSignal);

        if (isAccepted) {
          buySignals.add(signal);
        }
      }

      // Update history (keep last 50)
      _signalProcessingHistory.insertAll(0, processedSignals);
      if (_signalProcessingHistory.length > 50) {
        _signalProcessingHistory = _signalProcessingHistory.sublist(0, 50);
      }
      if (processedSignals.isNotEmpty) {
        final batchTimestamp = DateTime.now().toUtc();
        _recordGateDecisions(
          processedSignals
              .map(
                (signalMap) => AutoTradeGateAuditService.fromSignalMap(
                  signalMap,
                  trigger: trigger,
                  fallbackTimestamp: batchTimestamp,
                  isPaperMode: isPaperMode,
                  brokerageSource: activeBrokerageSource,
                ),
              )
              .toList(growable: false),
        );
      }

      if (buySignals.isEmpty) {
        // _log('📭 No BUY signals available matching enabled indicators');
        _log('📭 No BUY signals matching criteria');
        final reasonCounts = <String, int>{};
        for (final s in processedSignals) {
          final reason = (s['rejectionReason'] as String?)
              ?.replaceAll(RegExp(r'\d+(\.\d+)?'), '#');
          if (reason != null) {
            reasonCounts[reason] = (reasonCounts[reason] ?? 0) + 1;
          }
        }
        final topReasons = reasonCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        if (topReasons.isNotEmpty) {
          _log(
              '🔍 Rejected: ${topReasons.take(3).map((e) => '${e.value}× ${e.key}').join('; ')}');
        }
        _isAutoTrading = false;
        _scheduleVisualStateReset();
        notifyListeners();
        return {
          'success': false,
          'tradesExecuted': 0,
          'message': 'No BUY signals matching enabled indicators',
          'trades': [],
          'processedSignals': processedSignals,
        };
      }

      if (isReasoningMode && buySignals.length > 1) {
        final indexed = buySignals.asMap().entries.toList();
        indexed.sort((a, b) {
          final aScore =
              scoreSignalForEnabledIndicators(a.value, activeIndicators);
          final bScore =
              scoreSignalForEnabledIndicators(b.value, activeIndicators);
          final scoreCmp = bScore.compareTo(aScore);
          if (scoreCmp != 0) return scoreCmp;
          final aOverall =
              (a.value['multiIndicatorResult']?['signalStrength'] as num?)
                      ?.toDouble() ??
                  0.0;
          final bOverall =
              (b.value['multiIndicatorResult']?['signalStrength'] as num?)
                      ?.toDouble() ??
                  0.0;
          final overallCmp = bOverall.compareTo(aOverall);
          if (overallCmp != 0) return overallCmp;
          return a.key.compareTo(b.key);
        });
        buySignals
          ..clear()
          ..addAll(indexed.map((e) => e.value));
      }

      // Cap the number of signals to process in Reasoning Mode to avoid
      // excessive Cloud Function calls and costs.
      if (isReasoningMode && buySignals.length > 15) {
        _log(
            '🤖 Capping analysis to top 15 highest-strength signals (out of ${buySignals.length})');
        final deferredSignals = buySignals.sublist(15);
        for (final deferred in deferredSignals) {
          final processedSignalIndex = processedSignals.indexWhere(
            (processedSignal) =>
                processedSignal['symbol'] == deferred['symbol'] &&
                processedSignal['timestamp'] == deferred['timestamp'] &&
                processedSignal['interval'] == deferred['interval'],
          );
          if (processedSignalIndex != -1) {
            processedSignals[processedSignalIndex]
              ..['processedStatus'] = 'Deferred'
              ..['rejectionReason'] =
                  'Deferred by 15-proposal per-cycle cap; eligible next cycle';
          }
        }
        buySignals.removeRange(15, buySignals.length);
      }

      // _log(
      //     '🎯 Found ${buySignals.length} BUY signals matching enabled indicators for auto-trade');
      _log('🎯 Found ${buySignals.length} qualified BUY signals');

      final executedTrades = <Map<String, dynamic>>[];
      final dailyLimit = _config.strategyConfig.dailyTradeLimit;

      // Process each signal (respecting daily limit)
      // Parallelize proposal generation to speed up the cycle
      if (buySignals.isNotEmpty) {
        _log(
            '🤖 Initiating ${buySignals.length} trade proposals in parallel...');
      }

      final proposalFutures = buySignals.map((signal) async {
        final symbol = signal['symbol'] as String?;
        if (symbol == null || symbol.isEmpty) return null;

        final currentPrice =
            (signal['currentPrice'] as num?)?.toDouble() ?? 0.0;
        if (currentPrice <= 0) return null;

        try {
          final result = await tradeSignalsProvider.initiateTradeProposal(
            symbol: symbol,
            currentPrice: currentPrice,
            portfolioState: portfolioState,
            config: _config,
            interval: signal['interval'] as String?,
            skipSignalUpdate: true,
          );
          return {
            'signal': signal,
            'result': result,
            'symbol': symbol,
            'currentPrice': currentPrice
          };
        } catch (e) {
          _log('❌ Error initiating proposal for $symbol: $e');
          return {
            'signal': signal,
            'result': {
              'status': 'error',
              'message': e.toString(),
              'retryable': TradeSignalsProvider.isRetryableProposalFailure(e),
            },
            'symbol': symbol,
            'currentPrice': currentPrice,
          };
        }
      });

      final proposalResults = await Future.wait(proposalFutures);
      final validProposals = proposalResults.where((r) => r != null).toList();

      // Track available funds locally to handle parallel approvals
      double estimatedBuyingPower =
          (portfolioState['buyingPower'] as num?)?.toDouble() ?? 0.0;

      // One entry per symbol: signals exist per interval and may repeat a symbol.
      final buySymbolsThisCycle = <String>{};

      for (final item in validProposals) {
        if (item == null) continue;
        if (await _shouldHaltForEmergencyStop(userDocRef)) break;

        // Check if we've hit the limit
        if (_dailyTradeCount >= dailyLimit) {
          _log(
              '⚠️ Reached daily trade limit during execution ($_dailyTradeCount/$dailyLimit)');
          break;
        }

        final signal = item['signal'] as Map<String, dynamic>;
        final symbol = item['symbol'] as String;
        var currentPrice = item['currentPrice'] as double;
        final proposalResult = item['result'] as Map<String, dynamic>;

        try {
          _log('🤖 Processing proposal for $symbol at \$$currentPrice');

          // Configured result available from parallel fetch
          // final proposalResult = ... (already fetched)

          final proposalStatus = proposalResult['status'] as String?;
          final proposal = proposalResult['proposal'] != null
              ? Map<String, dynamic>.from(proposalResult['proposal'] as Map)
              : null;
          final assessment = proposalResult['assessment'] != null
              ? Map<String, dynamic>.from(proposalResult['assessment'] as Map)
              : null;

          // If proposal was approved, execute the order
          if (proposal != null && proposalStatus == 'approved') {
            final proposalPrice = (proposal['price'] as num?)?.toDouble();
            if (proposalPrice != null &&
                proposalPrice.isFinite &&
                proposalPrice > 0) {
              currentPrice = proposalPrice;
            }
            final double signalPrice = proposalPrice != null &&
                    proposalPrice.isFinite &&
                    proposalPrice > 0
                ? proposalPrice
                : ((signal['currentPrice'] as num?)?.toDouble() ??
                    currentPrice);
            double? liveQuotePrice;
            final action = proposal['action'] as String?;
            final quantity = proposal['quantity'] as int?;

            if (action == null || quantity == null || quantity <= 0) {
              _log(
                  '⚠️ Invalid proposal for $symbol: Action=$action, Quantity=$quantity');
              continue;
            }

            // RiskGuard treats a SELL as a short, so only sell what is actually held.
            if (action.toUpperCase() == 'SELL') {
              final heldQuantity =
                  (portfolioState[symbol]?['quantity'] as num?) ?? 0;
              if (heldQuantity <= 0) {
                _log('⏭️ Skipping SELL for $symbol: no position held');
                continue;
              }
            }

            // Never stack a new entry on top of an open position.
            if (action.toUpperCase() == 'BUY') {
              final heldQuantity =
                  (portfolioState[symbol]?['quantity'] as num?) ?? 0;
              if (heldQuantity > 0) {
                _log('⏭️ Skipping BUY for $symbol: position already held');
                _recordGateDecisions([
                  AutoTradeGateDecision(
                    symbol: symbol.toUpperCase(),
                    timestamp: DateTime.now().toUtc(),
                    trigger: trigger,
                    category: AutoTradeGateCategory.duplicatePosition,
                    passed: false,
                    reason: 'Skipped BUY for $symbol: position already held',
                    action: 'BUY',
                    isPaperMode: isPaperMode,
                    brokerageSource: activeBrokerageSource,
                  ),
                ]);
                continue;
              }
              if (!buySymbolsThisCycle.add(symbol.toUpperCase())) {
                _log(
                    '⏭️ Skipping BUY for $symbol: already proposed this cycle');
                _recordGateDecisions([
                  AutoTradeGateDecision(
                    symbol: symbol.toUpperCase(),
                    timestamp: DateTime.now().toUtc(),
                    trigger: trigger,
                    category: AutoTradeGateCategory.duplicatePosition,
                    passed: false,
                    reason:
                        'Skipped BUY for $symbol: already proposed this cycle',
                    action: 'BUY',
                    isPaperMode: isPaperMode,
                    brokerageSource: activeBrokerageSource,
                  ),
                ]);
                continue;
              }

              final confirmedPrice = await _confirmEntryPrice(
                brokerageService: brokerageService,
                brokerageUser: brokerageUser,
                quoteStore: quoteStore,
                symbol: symbol,
                price: currentPrice,
                requireFreshQuote: requireFreshQuotes,
              );
              if (confirmedPrice == null) {
                _recordGateDecisions([
                  AutoTradeGateDecision(
                    symbol: symbol.toUpperCase(),
                    timestamp: DateTime.now().toUtc(),
                    trigger: trigger,
                    category: AutoTradeGateCategory.quoteDeviation,
                    passed: false,
                    reason:
                        'Live quote deviated beyond 3% entry guard or fetch failed',
                    action: 'BUY',
                    isPaperMode: isPaperMode,
                    brokerageSource: activeBrokerageSource,
                  ),
                ]);
                continue;
              }
              liveQuotePrice = confirmedPrice;
              currentPrice = confirmedPrice;
            }

            // Check buying power for parallel execution safety
            if (action.toUpperCase() == 'BUY' && !isPaperMode) {
              final cost = quantity * currentPrice;
              if (cost > estimatedBuyingPower) {
                final bpReason =
                    'Insufficient buying power for $symbol (Cost: \$${cost.toStringAsFixed(2)}, Avail: \$${estimatedBuyingPower.toStringAsFixed(2)})';
                _log('⚠️ $bpReason');
                _recordGateDecisions([
                  AutoTradeGateDecision(
                    symbol: symbol.toUpperCase(),
                    timestamp: DateTime.now().toUtc(),
                    trigger: trigger,
                    category: AutoTradeGateCategory.riskGuard,
                    passed: false,
                    reason: AutoTradeGateAuditService.redactReason(bpReason),
                    action: 'BUY',
                    isPaperMode: isPaperMode,
                    brokerageSource: activeBrokerageSource,
                  ),
                ]);
                continue;
              }
              estimatedBuyingPower -= cost;
            }

            // Get instrument from store
            dynamic instrument = await _getInstrument(
                brokerageService, brokerageUser, instrumentStore, symbol);

            if (instrument == null) {
              if (!isPaperMode) {
                _log(
                    '⚠️ Could not find instrument for $symbol (or service missing), skipping real trade');
                continue;
              }
              // In paper mode, we can proceed without instrument object if needed,
              // but usually it's better to have it. The original code allowed proceeding.
            }

            // Execute the order through brokerage service
            try {
              // Validate action is BUY or SELL
              final normalizedAction = action.toUpperCase();
              if (normalizedAction != 'BUY' && normalizedAction != 'SELL') {
                _log('⚠️ Invalid action "$action" for $symbol, skipping');
                continue;
              }

              final side = normalizedAction == 'BUY' ? 'buy' : 'sell';

              final isPaperMode = _config.paperTradingMode;
              final requireApproval = _config.requireApproval;

              if (await _shouldHaltForEmergencyStop(userDocRef)) break;

              if (requireApproval) {
                final strength = signal['signalStrength'];
                final interval = signal['interval'];
                var reason = 'Auto-trade signal';

                // Use the reasoning from the agent if available
                final agentReason = proposal['reason'];
                final agentConfidence = proposalResult['analysis'] != null
                    ? proposalResult['analysis']['score']
                    : null;

                if (agentReason != null && agentReason.toString().isNotEmpty) {
                  reason = agentReason.toString();
                } else {
                  if (strength != null) {
                    reason += ' (${strength.toString()}%)';
                  }
                  if (interval != null) {
                    reason += ' • $interval';
                  }
                }

                // Check for existing pending approval for the same recommendation
                final existingIndex = _pendingOrders.indexWhere((o) =>
                    (o['symbol'] as String?)?.toUpperCase() ==
                        symbol.toUpperCase() &&
                    (o['action'] as String?)?.toUpperCase() ==
                        normalizedAction);

                if (existingIndex != -1) {
                  final existingOrder = _pendingOrders[existingIndex];
                  final existingPrice =
                      (existingOrder['price'] as num?)?.toDouble();
                  final existingQuantity = existingOrder['quantity'];
                  final existingReason = existingOrder['reason'];
                  final existingConfidence = existingOrder['confidence'];

                  final bool needsUpdate = existingPrice != currentPrice ||
                      existingQuantity != quantity ||
                      existingReason != reason ||
                      existingConfidence != agentConfidence;

                  if (needsUpdate) {
                    existingOrder['price'] = currentPrice;
                    existingOrder['quantity'] = quantity;
                    existingOrder['reason'] = reason;
                    existingOrder['confidence'] = agentConfidence;
                    existingOrder['signal'] = signal;
                    existingOrder['proposal'] = proposal;
                    existingOrder['assessment'] = assessment;
                    existingOrder['timestamp'] =
                        DateTime.now().toIso8601String();
                    if (instrument != null) {
                      existingOrder['instrument'] = instrument;
                    }

                    if (userDocRef != null) {
                      await _updatePendingOrderInFirestore(
                          userDocRef, existingOrder);
                    }
                    notifyListeners();
                    _log(
                        '📝 Updated pending approval: $symbol ($normalizedAction $quantity @ \$$currentPrice)');
                  } else {
                    _log(
                        'ℹ️ Pending approval for $symbol is up to date, skipping duplicate');
                  }
                  continue;
                }

                final pendingOrder = {
                  'id': DateTime.now().millisecondsSinceEpoch.toString(),
                  'timestamp': DateTime.now().toIso8601String(),
                  'symbol': symbol,
                  'action': normalizedAction,
                  'quantity': quantity,
                  'price': currentPrice,
                  'signalPrice': signalPrice,
                  if (liveQuotePrice != null) 'liveQuotePrice': liveQuotePrice,
                  'paperMode': isPaperMode,
                  'instrument': instrument,
                  'status': 'pending',
                  'reason': reason,
                  'confidence': agentConfidence,
                  'signal': signal,
                  'proposal': proposal,
                  'assessment': assessment,
                  if (_macroAssessment != null)
                    'macroAssessment': <String, dynamic>{
                      'status': _macroAssessment!.status,
                      'reason': _macroAssessment!.reason,
                      'score': _macroAssessment!.score,
                    },
                };
                _pendingOrders.add(pendingOrder);
                if (userDocRef != null) {
                  await _addPendingOrderToFirestore(userDocRef, pendingOrder);
                }
                notifyListeners();
                _log('📝 Order added to pending approval: $symbol');
                if (_config.notifyOnBuy) {
                  final bracket = _computeSuggestedBracket(
                    entryPrice: currentPrice,
                    proposal: proposal,
                  );
                  unawaited(
                    AgenticApprovalNotificationService
                        .showPendingApprovalNotification(
                      pendingOrder: pendingOrder,
                      stopLossPrice: bracket.stopLossPrice,
                      takeProfitPrice: bracket.takeProfitPrice,
                    ),
                  );
                  _sendTradeNotification(
                    userDocRef,
                    'pending_approval',
                    symbol: symbol,
                    quantity: quantity,
                    price: currentPrice,
                    proposalId:
                        (pendingOrder['firestoreId'] ?? pendingOrder['id'])
                            ?.toString(),
                    action: normalizedAction,
                    confidence: (agentConfidence as num?)?.toDouble() ??
                        (strength as num?)?.toDouble(),
                    stopLossPrice: bracket.stopLossPrice,
                    takeProfitPrice: bracket.takeProfitPrice,
                  );
                }
                continue;
              }

              if (!_config.stocksAutoTradeEnabled) {
                _log(
                    '⏭️ Skipping stock entry for $symbol: Stocks asset class disabled.');
                _recordGateDecisions([
                  AutoTradeGateDecision(
                    symbol: symbol,
                    timestamp: DateTime.now(),
                    trigger: 'auto_trade',
                    category: AutoTradeGateCategory.other,
                    passed: false,
                    reason:
                        'Stocks asset class disabled in Auto-Trading settings.',
                    action: normalizedAction,
                    isPaperMode: _config.paperTradingMode,
                  ),
                ]);
                continue;
              }

              if (!await claimSignalExecution(
                userDocRef: userDocRef,
                signal: signal,
              )) {
                _log(
                    '⏭️ Skipping $symbol: this signal was already attempted or completed; check brokerage orders before any manual retry.');
                continue;
              }

              if (await _shouldHaltForEmergencyStop(userDocRef)) {
                await updateSignalExecutionClaim(
                  userDocRef: userDocRef,
                  signal: signal,
                  status: 'failed',
                  message: 'Emergency stop activated before order submission.',
                );
                break;
              }

              _log(
                  '${isPaperMode ? '📝 PAPER' : '📤'} Placing order: $action $quantity shares of $symbol at \$$currentPrice');

              final orderResponse = await _executeOrder(
                brokerageService: brokerageService,
                brokerageUser: brokerageUser,
                account: account,
                instrument: instrument,
                symbol: symbol,
                action: side,
                price: currentPrice,
                quantity: quantity,
                isPaperMode: isPaperMode,
                paperTradingStore: paperTradingStore,
              );

              // Check if order was successful (HTTP 200 OK or 201 Created)
              const httpOk = 200;
              const httpCreated = 201;
              if (orderResponse.statusCode == httpOk ||
                  orderResponse.statusCode == httpCreated) {
                await updateSignalExecutionClaim(
                  userDocRef: userDocRef,
                  signal: signal,
                  status: 'completed',
                );
                final fillPrice =
                    _extractFillPrice(orderResponse.body, currentPrice);
                final slippageBps = TradeLifecycleAudit.calculateSlippageBps(
                  action: action,
                  signalPrice: signalPrice,
                  fillPrice: fillPrice,
                );
                final bracket = _computeSuggestedBracket(
                  entryPrice: fillPrice,
                  proposal: proposal,
                );
                final tradeRecord = <String, dynamic>{
                  'timestamp': DateTime.now().toIso8601String(),
                  'symbol': symbol,
                  'action': action,
                  'quantity': quantity,
                  'price': fillPrice,
                  'signalPrice': signalPrice,
                  if (liveQuotePrice != null) 'liveQuotePrice': liveQuotePrice,
                  if (slippageBps != null) 'slippageBps': slippageBps,
                  if (bracket.stopLossPrice != null)
                    'stopLossPrice': bracket.stopLossPrice,
                  if (bracket.takeProfitPrice != null)
                    'takeProfitPrice': bracket.takeProfitPrice,
                  'paperMode': isPaperMode,
                  if (_macroAssessment?.status != null)
                    'macroStatus': _macroAssessment!.status,
                  'signal': Map<String, dynamic>.from(signal),
                  'proposal': Map<String, dynamic>.from(proposal),
                  'assessment': assessment != null
                      ? Map<String, dynamic>.from(assessment)
                      : null,
                  'orderResponse': orderResponse.body,
                };
                tradeRecord['lifecycleEvents'] =
                    TradeLifecycleAudit.buildLifecycleEventMaps(
                  trade: tradeRecord,
                  strategyConfig: _config.strategyConfig,
                );

                executedTrades.add(tradeRecord);
                _autoTradeHistory.insert(0, tradeRecord);
                _addTradeToHistoryFirestore(tradeRecord, userDocRef);

                // Keep only last 100 trades in history
                if (_autoTradeHistory.length > 100) {
                  _autoTradeHistory.removeRange(100, _autoTradeHistory.length);
                }

                _dailyTradeCount++;
                _executedOrderCount++;
                _lastAutoTradeTime = DateTime.now();

                // Track this trade for TP/SL monitoring (only if it's a BUY)
                if (normalizedAction == 'BUY') {
                  _automatedBuyTrades.add({
                    'symbol': symbol,
                    'quantity': quantity,
                    'initialQuantity': quantity,
                    'executedStages': <int>[],
                    'entryPrice': fillPrice,
                    'signalPrice': signalPrice,
                    if (slippageBps != null) 'slippageBps': slippageBps,
                    if (bracket.stopLossPrice != null)
                      'stopLossPrice': bracket.stopLossPrice,
                    if (bracket.takeProfitPrice != null)
                      'takeProfitPrice': bracket.takeProfitPrice,
                    'highestPrice': fillPrice,
                    'paperMode': isPaperMode,
                    'timestamp': DateTime.now().toIso8601String(),
                    'enabledIndicators': List<String>.from(
                      _config.strategyConfig.enabledIndicators.entries
                          .where((e) => e.value == true)
                          .map((e) => e.key),
                    ),
                    'entryMacroStatus': _macroAssessment?.status,
                    'proposal': Map<String, dynamic>.from(proposal),
                  });
                  _log(
                      '📝 Added automated BUY trade: $symbol x$quantity @ \$$currentPrice for TP/SL tracking');

                  // Save to Firestore
                  await _saveAutomatedBuyTradesToFirestore(userDocRef);

                  // Send notification if enabled
                  if (_config.notifyOnBuy) {
                    _sendTradeNotification(
                      userDocRef,
                      'buy',
                      symbol: symbol,
                      quantity: quantity,
                      price: currentPrice,
                    );
                  }
                }

                _analytics.logEvent(
                  name: 'agentic_trading_auto_executed',
                  parameters: {
                    'symbol': symbol,
                    'daily_count': _dailyTradeCount,
                    'action': action,
                    'quantity': quantity,
                  },
                );

                _log(
                    '✅ Order executed for $symbol: $action $quantity shares at \$$currentPrice ($_dailyTradeCount/$dailyLimit today)');
              } else {
                await updateSignalExecutionClaim(
                  userDocRef: userDocRef,
                  signal: signal,
                  status: orderResponse.statusCode >= 400 &&
                          orderResponse.statusCode < 500
                      ? 'failed'
                      : 'unknown',
                  message: 'Order response ${orderResponse.statusCode}',
                );
                if (orderResponse.statusCode == 409 &&
                    orderResponse.body.startsWith('Market-close exit')) {
                  final processedSignalIndex = processedSignals.indexWhere(
                    (processedSignal) =>
                        processedSignal['symbol'] == symbol &&
                        processedSignal['timestamp'] == signal['timestamp'] &&
                        processedSignal['interval'] == signal['interval'],
                  );
                  if (processedSignalIndex != -1) {
                    processedSignals[processedSignalIndex]
                      ..['processedStatus'] = 'Retry'
                      ..['rejectionReason'] =
                          'Market-close entry cutoff began before order submission; retrying next eligible cycle';
                  }
                  _log(
                      '⏳ Market-close entry cutoff started before order submission for $symbol; signal will be retried next eligible cycle');
                }
                _log(
                    '❌ Order failed for $symbol: ${orderResponse.statusCode} - ${orderResponse.body}');
                _analytics.logEvent(
                  name: 'agentic_trading_order_failed',
                  parameters: {
                    'symbol': symbol,
                    'status_code': orderResponse.statusCode,
                    'error': orderResponse.body,
                  },
                );
              }
            } catch (e) {
              await updateSignalExecutionClaim(
                userDocRef: userDocRef,
                signal: signal,
                status: 'unknown',
                message: e.toString(),
              );
              _log('❌ Error placing order for $symbol: $e');
              _analytics.logEvent(
                name: 'agentic_trading_order_error',
                parameters: {
                  'symbol': symbol,
                  'error': e.toString(),
                },
              );
            }
          } else {
            String? assessmentReason;
            // Update processedSignals with the rejection reason from assessment
            if (assessment != null && assessment['approved'] == false) {
              assessmentReason = assessment['reason'] as String?;
              if (assessmentReason != null) {
                final processedSignalIndex =
                    processedSignals.indexWhere((s) => s['symbol'] == symbol);
                if (processedSignalIndex != -1) {
                  processedSignals[processedSignalIndex]['processedStatus'] =
                      'Rejected';
                  processedSignals[processedSignalIndex]['rejectionReason'] =
                      assessmentReason;
                }
              }
            }
            final reasonToLog = assessmentReason ??
                (proposalResult['message'] as String?) ??
                'Rejected by agent';
            if (proposalStatus == 'error') {
              final retryable = proposalResult['retryable'] == true;
              final processedSignalIndex = processedSignals.indexWhere(
                (processedSignal) =>
                    processedSignal['symbol'] == symbol &&
                    processedSignal['timestamp'] == signal['timestamp'] &&
                    processedSignal['interval'] == signal['interval'],
              );
              if (processedSignalIndex != -1) {
                processedSignals[processedSignalIndex]
                  ..['processedStatus'] = retryable ? 'Retry' : 'Rejected'
                  ..['rejectionReason'] = retryable
                      ? 'Proposal request failed; retrying next eligible cycle: $reasonToLog'
                      : 'Proposal request failed; not automatically retried: $reasonToLog';
              }
              if (retryable) {
                _log(
                    '⏳ Trade proposal failed for $symbol; signal will be retried next eligible cycle: $reasonToLog');
              } else {
                _log(
                    '❌ Trade proposal failed for $symbol and will not be retried automatically: $reasonToLog');
              }
            } else {
              _log('❌ Trade proposal rejected for $symbol: $reasonToLog');
              _recordGateDecisions([
                AutoTradeGateDecision(
                  symbol: symbol.toUpperCase(),
                  timestamp: DateTime.now().toUtc(),
                  trigger: trigger,
                  category: AutoTradeGateAuditService.classifyReason(
                    passed: false,
                    reason: reasonToLog,
                  ),
                  passed: false,
                  reason: AutoTradeGateAuditService.redactReason(reasonToLog),
                  action: signal['action']?.toString().toUpperCase(),
                  isPaperMode: isPaperMode,
                  brokerageSource: activeBrokerageSource,
                ),
              ]);
            }
          }

          // Delay between trades to avoid rate limiting
          await Future.delayed(const Duration(seconds: _tradeDelaySeconds));
        } catch (e) {
          _log('❌ Error auto-trading $symbol: $e');
          _analytics.logEvent(
            name: 'agentic_trading_auto_error',
            parameters: {
              'symbol': symbol,
              'error': e.toString(),
            },
          );
        }
      }

      _isAutoTrading = false;
      _scheduleVisualStateReset();
      notifyListeners();

      final message = executedTrades.isEmpty
          ? 'No trades executed'
          : 'Executed ${executedTrades.length} trade${executedTrades.length == 1 ? '' : 's'}';

      _log(
          '📊 Auto-trade summary: ${executedTrades.length} executed, ${processedSignals.length} processed');

      return {
        'success': executedTrades.isNotEmpty,
        'tradesExecuted': executedTrades.length,
        'message': message,
        'trades': executedTrades,
        'processedSignals': processedSignals,
      };
    } catch (e) {
      _isAutoTrading = false;
      _scheduleVisualStateReset();
      notifyListeners();
      _log('❌ Error in auto-trade execution: $e');
      return {
        'success': false,
        'tradesExecuted': 0,
        'message': 'Error: $e',
        'trades': [],
        'processedSignals': processedSignals,
      };
    }
  }

  /// Pending orders are rebuilt from Firestore on reload, so a UI-held map can be stale.
  Map<String, dynamic>? _findPendingOrder(Map<String, dynamic> order) {
    if (_pendingOrders.contains(order)) return order;
    final firestoreId = order['firestoreId'];
    final symbol = (order['symbol'] as String?)?.toUpperCase();
    final action = (order['action'] as String?)?.toUpperCase();
    if (firestoreId != null) {
      for (final o in _pendingOrders) {
        if (o['firestoreId'] == firestoreId) return o;
      }
    }
    for (final o in _pendingOrders) {
      if ((o['symbol'] as String?)?.toUpperCase() == symbol &&
          (o['action'] as String?)?.toUpperCase() == action) {
        return o;
      }
    }
    return null;
  }

  /// Approves a pending order and executes it. Returns true if it was executed.
  /// [heldQuantity] is the caller's current holding of the order's symbol; a BUY
  /// for a symbol already held is dropped instead of stacking a second entry.
  Future<bool> approveOrder(
    Map<String, dynamic> staleOrder, {
    required dynamic brokerageUser,
    required dynamic account,
    required dynamic brokerageService,
    DocumentReference? userDocRef,
    PaperTradingStore? paperTradingStore,
    double? heldQuantity,
    dynamic quoteStore,
    RiskCircuitBreakerService? riskCircuitBreakerService,
  }) async {
    final order = _findPendingOrder(staleOrder);
    if (order == null) {
      _log('❌ Order not found in pending list');
      return false;
    }
    if (await _shouldHaltForEmergencyStop(userDocRef)) return false;

    if (!_config.paperTradingMode) {
      final cbService =
          riskCircuitBreakerService ?? RiskCircuitBreakerService();
      final cbConfig = riskCircuitBreakerService != null
          ? cbService.config
          : await cbService.loadConfig();
      if (cbConfig.enabled && (cbConfig.isInCoolingOff || cbConfig.isTripped)) {
        _log(
            '🛑 Blocked Live order approval for ${order['symbol']}: Risk Circuit Breaker active');
        return false;
      }
    }

    if ((order['action'] as String?)?.toUpperCase() == 'BUY' &&
        (heldQuantity ?? 0) > 0) {
      _log(
          '⏭️ Dropped pending BUY for ${order['symbol']}: position already held');
      _pendingOrders.remove(order);
      if (userDocRef != null) {
        unawaited(_removePendingOrderFromFirestore(userDocRef, order));
      }
      notifyListeners();
      return false;
    }

    final symbol = order['symbol'] as String;
    final action = order['action'] as String;
    final quantity = order['quantity'] as int;
    var price = (order['price'] as num).toDouble();
    final proposalMap = order['proposal'] is Map
        ? Map<String, dynamic>.from(order['proposal'] as Map)
        : null;
    final signalMap = order['signal'] is Map
        ? Map<String, dynamic>.from(order['signal'] as Map)
        : null;
    final assessmentMap = order['assessment'] is Map
        ? Map<String, dynamic>.from(order['assessment'] as Map)
        : null;
    final signalPrice = (order['signalPrice'] as num?)?.toDouble() ??
        (proposalMap?['price'] as num?)?.toDouble() ??
        price;
    double? liveQuotePrice = (order['liveQuotePrice'] as num?)?.toDouble();
    final instrument = order['instrument'];

    // A queued price can be hours old; never fill an entry far from the market.
    if (action.toUpperCase() == 'BUY') {
      final confirmedPrice = await _confirmEntryPrice(
        brokerageService: brokerageService,
        brokerageUser: brokerageUser,
        quoteStore: quoteStore,
        symbol: symbol,
        price: price,
      );
      if (confirmedPrice == null) {
        _pendingOrders.remove(order);
        if (userDocRef != null) {
          unawaited(_removePendingOrderFromFirestore(userDocRef, order));
        }
        notifyListeners();
        return false;
      }
      liveQuotePrice = confirmedPrice;
      price = confirmedPrice;
    }

    try {
      final side = action.toLowerCase() == 'buy' ? 'buy' : 'sell';
      final isPaperMode = _config.paperTradingMode;

      if (!isPaperMode && brokerageService == null) {
        _log('❌ Cannot approve real order without brokerage service');
        return false;
      }
      if (await _shouldHaltForEmergencyStop(userDocRef)) return false;

      _log(
          '${isPaperMode ? '📝 PAPER' : '📤'} Approving order: $action $quantity shares of $symbol at \$$price');

      // Execute order
      final orderResponse = await _executeOrder(
        brokerageService: brokerageService,
        brokerageUser: brokerageUser,
        account: account,
        instrument: instrument,
        symbol: symbol,
        action: side,
        price: price,
        quantity: quantity,
        isPaperMode: isPaperMode,
        paperTradingStore: paperTradingStore,
      );

      const httpOk = 200;
      const httpCreated = 201;
      if (orderResponse.statusCode == httpOk ||
          orderResponse.statusCode == httpCreated) {
        final fillPrice = _extractFillPrice(orderResponse.body, price);
        final slippageBps = TradeLifecycleAudit.calculateSlippageBps(
          action: action,
          signalPrice: signalPrice,
          fillPrice: fillPrice,
        );
        final bracket = _computeSuggestedBracket(
          entryPrice: fillPrice,
          proposal: proposalMap,
        );
        final macroStatus = _macroAssessment?.status ??
            (order['macroAssessment'] is Map
                ? (order['macroAssessment'] as Map)['status']?.toString()
                : null);

        // Add to history
        final tradeRecord = <String, dynamic>{
          'timestamp': DateTime.now().toIso8601String(),
          'symbol': symbol,
          'action': action,
          'quantity': quantity,
          'price': fillPrice,
          'signalPrice': signalPrice,
          if (liveQuotePrice != null) 'liveQuotePrice': liveQuotePrice,
          if (slippageBps != null) 'slippageBps': slippageBps,
          if (bracket.stopLossPrice != null)
            'stopLossPrice': bracket.stopLossPrice,
          if (bracket.takeProfitPrice != null)
            'takeProfitPrice': bracket.takeProfitPrice,
          'paperMode': isPaperMode,
          if (macroStatus != null) 'macroStatus': macroStatus,
          if (order['reason'] != null) 'reason': order['reason'],
          if (signalMap != null) 'signal': signalMap,
          if (proposalMap != null) 'proposal': proposalMap,
          if (assessmentMap != null) 'assessment': assessmentMap,
          'orderResponse': orderResponse.body,
          'approved': true,
        };
        tradeRecord['lifecycleEvents'] =
            TradeLifecycleAudit.buildLifecycleEventMaps(
          trade: tradeRecord,
          strategyConfig: _config.strategyConfig,
        );

        _autoTradeHistory.insert(0, tradeRecord);
        _addTradeToHistoryFirestore(tradeRecord, userDocRef);
        if (_autoTradeHistory.length > 100) {
          _autoTradeHistory.removeRange(100, _autoTradeHistory.length);
        }

        _dailyTradeCount++;
        _executedOrderCount++;
        _lastAutoTradeTime = DateTime.now();

        // Track BUY trades
        if (action.toUpperCase() == 'BUY') {
          _automatedBuyTrades.add({
            'symbol': symbol,
            'quantity': quantity,
            'initialQuantity': quantity,
            'executedStages': <int>[],
            'entryPrice': fillPrice,
            'signalPrice': signalPrice,
            if (slippageBps != null) 'slippageBps': slippageBps,
            if (bracket.stopLossPrice != null)
              'stopLossPrice': bracket.stopLossPrice,
            if (bracket.takeProfitPrice != null)
              'takeProfitPrice': bracket.takeProfitPrice,
            'highestPrice': fillPrice,
            'paperMode': isPaperMode,
            'timestamp': DateTime.now().toIso8601String(),
            'enabledIndicators': List<String>.from(
              _config.strategyConfig.enabledIndicators.entries
                  .where((e) => e.value == true)
                  .map((e) => e.key),
            ),
            'entryMacroStatus': macroStatus,
            if (proposalMap != null) 'proposal': proposalMap,
          });
          if (userDocRef != null) {
            // Firestore queues the write locally; waiting for the server ack stalls the UI.
            unawaited(_saveAutomatedBuyTradesToFirestore(userDocRef));
          }
        }

        // Remove from pending
        _pendingOrders.remove(order);
        if (userDocRef != null) {
          unawaited(_removePendingOrderFromFirestore(userDocRef, order));
        }
        notifyListeners();

        _log('✅ Approved order executed for $symbol');
        return true;
      } else {
        _log(
            '❌ Approved order failed for $symbol: ${orderResponse.statusCode}');
      }
    } catch (e) {
      _log('❌ Error executing approved order for $symbol: $e');
    }
    return false;
  }

  /// Rejects a pending order and appends an audit record to history.
  Future<void> rejectOrder(Map<String, dynamic> staleOrder,
      {DocumentReference? userDocRef}) async {
    final order = _findPendingOrder(staleOrder);
    if (order != null) {
      final symbol = (order['symbol'] as String?)?.toUpperCase() ?? 'UNKNOWN';
      final action = (order['action'] as String?)?.toUpperCase() ?? 'BUY';
      final quantity = (order['quantity'] as num?)?.toInt() ?? 0;
      final price = (order['price'] as num?)?.toDouble() ?? 0.0;
      final isPaperMode = _config.paperTradingMode;

      final proposalMap = order['proposal'] is Map
          ? Map<String, dynamic>.from(order['proposal'] as Map)
          : null;
      final signalMap = order['signal'] is Map
          ? Map<String, dynamic>.from(order['signal'] as Map)
          : null;
      final assessmentMap = order['assessment'] is Map
          ? Map<String, dynamic>.from(order['assessment'] as Map)
          : null;
      final signalPrice = (order['signalPrice'] as num?)?.toDouble() ??
          (proposalMap?['price'] as num?)?.toDouble() ??
          price;

      final rejectRecord = <String, dynamic>{
        'timestamp': DateTime.now().toIso8601String(),
        'symbol': symbol,
        'action': action,
        'quantity': quantity,
        'price': price,
        'signalPrice': signalPrice,
        'paperMode': isPaperMode,
        'status': 'rejected',
        'reason': order['reason'],
        'rejectionReason': 'Manually rejected by user',
        if (signalMap != null) 'signal': signalMap,
        if (proposalMap != null) 'proposal': proposalMap,
        if (assessmentMap != null) 'assessment': assessmentMap,
        'rejected': true,
      };
      rejectRecord['lifecycleEvents'] =
          TradeLifecycleAudit.buildLifecycleEventMaps(
        trade: rejectRecord,
        strategyConfig: _config.strategyConfig,
      );

      _autoTradeHistory.insert(0, rejectRecord);
      _addTradeToHistoryFirestore(rejectRecord, userDocRef);
      if (_autoTradeHistory.length > 100) {
        _autoTradeHistory.removeRange(100, _autoTradeHistory.length);
      }

      _pendingOrders.remove(order);
      if (userDocRef != null) {
        await _removePendingOrderFromFirestore(userDocRef, order);
      }
      notifyListeners();
      _log('🚫 Order manually rejected for $symbol');
    }
  }

  /// Approves multiple pending orders sequentially.
  /// Each order is verified individually against live quotes and available balances.
  Future<BatchApprovalResult> batchApproveOrders(
    List<Map<String, dynamic>> orders, {
    required dynamic brokerageUser,
    required dynamic account,
    required dynamic brokerageService,
    DocumentReference? userDocRef,
    PaperTradingStore? paperTradingStore,
    double? Function(String symbol)? getHeldQuantity,
    dynamic quoteStore,
  }) async {
    int approved = 0;
    int failed = 0;
    int dropped = 0;
    final successSymbols = <String>[];
    final failedSymbols = <String>[];

    final ordersToProcess = List<Map<String, dynamic>>.from(orders);

    for (final order in ordersToProcess) {
      final symbol = (order['symbol'] as String?)?.toUpperCase() ?? '';
      final heldQty = getHeldQuantity != null ? getHeldQuantity(symbol) : null;

      final success = await approveOrder(
        order,
        brokerageUser: brokerageUser,
        account: account,
        brokerageService: brokerageService,
        userDocRef: userDocRef,
        paperTradingStore: paperTradingStore,
        heldQuantity: heldQty,
        quoteStore: quoteStore,
      );

      if (success) {
        approved++;
        if (symbol.isNotEmpty) successSymbols.add(symbol);
      } else {
        if (_findPendingOrder(order) == null) {
          dropped++;
        } else {
          failed++;
          if (symbol.isNotEmpty) failedSymbols.add(symbol);
        }
      }
    }

    return BatchApprovalResult(
      totalRequested: ordersToProcess.length,
      approvedCount: approved,
      failedCount: failed,
      droppedCount: dropped,
      successfulSymbols: successSymbols,
      failedSymbols: failedSymbols,
    );
  }

  /// Rejects multiple pending orders sequentially.
  Future<void> batchRejectOrders(
    List<Map<String, dynamic>> orders, {
    DocumentReference? userDocRef,
  }) async {
    final ordersToReject = List<Map<String, dynamic>>.from(orders);
    for (final order in ordersToReject) {
      await rejectOrder(order, userDocRef: userDocRef);
    }
  }

  /// Monitors positions and executes take profit or stop loss orders
  ///
  /// This method:
  /// 1. Checks current positions against entry prices
  /// 2. Calculates profit/loss percentage for each position
  /// 3. Executes sell orders for positions that hit take profit or stop loss thresholds
  /// 4. Tracks executed exit orders
  ///
  /// Returns a map with:
  /// - 'success': bool indicating if any exits were executed
  /// - 'exitsExecuted': number of exit orders placed
  /// - 'message': status message
  /// - 'exits': list of executed exit details
  Future<Map<String, dynamic>> monitorTakeProfitStopLoss({
    required List<InstrumentPosition> positions,
    required dynamic brokerageUser,
    required dynamic account,
    required dynamic brokerageService,
    required dynamic instrumentStore,
    DocumentReference? userDocRef,
    PaperTradingStore? paperTradingStore,
    QuoteStore? quoteStore,
    bool requireFreshQuotes = false,
  }) async {
    if (await _shouldHaltForEmergencyStop(userDocRef)) {
      return {
        'success': false,
        'exitsExecuted': 0,
        'exitsPlaced': 0,
        'message': 'Emergency stop is activated or unavailable',
        'exits': [],
        'placedExits': [],
      };
    }

    // Overlapping runs would both see the same tracked trade and exit it twice.
    if (_isMonitoringExits) {
      _log('⏭️ Exit monitor already running, skipping');
      return {
        'success': false,
        'exitsExecuted': 0,
        'exitsPlaced': 0,
        'message': 'Exit monitor already running',
        'exits': [],
        'placedExits': [],
      };
    }
    _isMonitoringExits = true;
    try {
      // Validate required parameters
      final isPaperMode = _config.paperTradingMode;
      if (brokerageUser == null ||
          (!isPaperMode && account == null) ||
          brokerageService == null ||
          instrumentStore == null ||
          (isPaperMode && paperTradingStore == null)) {
        _log(
            '❌ Missing required parameters for take profit/stop loss monitoring');
        return {
          'success': false,
          'exitsExecuted': 0,
          'exitsPlaced': 0,
          'message': 'Missing required parameters',
          'exits': [],
          'placedExits': [],
        };
      }

      // Get take profit and stop loss percentages from config
      final takeProfitPercent = _config.strategyConfig.takeProfitPercent;
      final stopLossPercent = _config.strategyConfig.stopLossPercent;

      // Get partial exit config
      final enablePartialExits = _config.strategyConfig.enablePartialExits;
      final exitStages = _config.strategyConfig.exitStages;

      // _log(
      //     '📊 Monitoring ${positions.length} total positions, ${_automatedBuyTrades.length} automated buy trades for TP: $takeProfitPercent%, SL: $stopLossPercent%');
      /*
      if (_automatedBuyTrades.isNotEmpty) {
        final symbols = _automatedBuyTrades
            .map((t) => '${t['symbol']} x${t['quantity']}')
            .join(', ');
        _log('📝 Automated buy trades: $symbols');
      }
      */

      final executedExits = <Map<String, dynamic>>[];
      final placedExits = <Map<String, dynamic>>[];
      final tradesToRemove = <Map<String, dynamic>>[];
      // Shares still held per symbol, shared by every tracked lot of that symbol.
      final remainingBySymbol = <String, int>{};
      final exitSummaries = <String, Map<String, dynamic>>{};

      // Create a map for faster position lookup
      final positionMap = {for (var p in positions) p.instrumentObj?.symbol: p};

      await _reconcileMissedMarketCloseExits(
        positions: positions,
        userDocRef: userDocRef,
        now: MarketHours.testTime ?? DateTime.now(),
      );

      // Reconcile pending paper exits that were queued for market open
      if (isPaperMode && paperTradingStore != null) {
        final quotes = <String, double>{};
        for (var p in positions) {
          final sym = p.instrumentObj?.symbol;
          final pr =
              p.instrumentObj?.quoteObj?.lastTradePrice ?? p.averageBuyPrice;
          if (sym != null && pr != null) {
            quotes[sym] = pr;
          }
        }
        if (quotes.isNotEmpty) {
          await paperTradingStore.evaluatePendingOrders(stockPrices: quotes);
        }

        for (final buyTrade
            in List<Map<String, dynamic>>.from(_automatedBuyTrades)) {
          final pendingOrderId = buyTrade['pendingExitOrderId'] as String?;
          if (pendingOrderId == null) continue;

          final symbol = buyTrade['symbol'] as String?;
          if (symbol == null) continue;

          final isStillPending = paperTradingStore.pendingOrders
              .any((o) => o.id == pendingOrderId);
          if (isStillPending) {
            // Still resting in pending orders, not filled yet
            continue;
          }

          // Order has left pending orders! Reconcile as filled
          final entryPrice =
              (buyTrade['entryPrice'] as num?)?.toDouble() ?? 0.0;
          final exitQty = (buyTrade['pendingExitQuantity'] as num?)?.toInt() ??
              (buyTrade['quantity'] as num?)?.toInt() ??
              0;
          final exitReason = buyTrade['pendingExitReason'] as String? ??
              'Take Profit / Stop Loss';
          final stageIndex = buyTrade['pendingExitStageIndex'] as int?;

          double? fillPrice;
          final historyMatches = paperTradingStore.history.where(
            (h) =>
                (h['symbol'] as String?)?.toUpperCase() ==
                    symbol.toUpperCase() &&
                (h['side'] as String?)?.toLowerCase() == 'sell',
          );
          if (historyMatches.isNotEmpty) {
            fillPrice = (historyMatches.first['price'] as num?)?.toDouble();
          }
          fillPrice ??=
              positionMap[symbol]?.instrumentObj?.quoteObj?.lastTradePrice ??
                  (buyTrade['pendingExitPrice'] as num?)?.toDouble() ??
                  entryPrice;

          final fillRecord = {
            'timestamp': DateTime.now().toIso8601String(),
            'symbol': symbol,
            'action': 'SELL',
            'quantity': exitQty,
            'entryPrice': entryPrice,
            'exitPrice': fillPrice,
            'profitLoss': (fillPrice - entryPrice) * exitQty,
            'profitLossPercent': entryPrice > 0
                ? ((fillPrice - entryPrice) / entryPrice) * 100
                : 0.0,
            'reason': '$exitReason (executed at open)',
            'status': 'filled',
            'paperMode': true,
            'enabledIndicators': buyTrade['enabledIndicators'] ?? [],
          };

          executedExits.add(fillRecord);
          _executedOrderCount++;
          _autoTradeHistory.insert(0, fillRecord);
          _addTradeToHistoryFirestore(fillRecord, userDocRef);

          if (_autoTradeHistory.length > 100) {
            _autoTradeHistory.removeRange(100, _autoTradeHistory.length);
          }

          if (stageIndex != null) {
            final executedStages =
                List<int>.from(buyTrade['executedStages'] ?? []);
            executedStages.add(stageIndex);
            buyTrade['executedStages'] = executedStages;
            final buyQuantity =
                (buyTrade['quantity'] as num?)?.toInt() ?? exitQty;
            buyTrade['quantity'] = buyQuantity - exitQty;
            buyTrade.remove('pendingExitOrderId');
            buyTrade.remove('pendingExitQuantity');
            buyTrade.remove('pendingExitReason');
            buyTrade.remove('pendingExitPrice');
            buyTrade.remove('pendingExitStageIndex');
            buyTrade.remove('pendingExitPlacedAt');

            if (buyTrade['quantity'] <= 0) {
              tradesToRemove.add(buyTrade);
            } else if (userDocRef != null) {
              unawaited(_saveAutomatedBuyTradesToFirestore(userDocRef));
            }
          } else {
            tradesToRemove.add(buyTrade);
          }

          _log(
              '✅ $symbol queued exit order executed at market open: SELL $exitQty at \$$fillPrice');
        }
      }

      // Pre-fetch signals for all relevant symbols in parallel to avoid sequential waits
      final technicalExitEnabled = _config.strategyConfig.rsiExitEnabled ||
          _config.strategyConfig.signalStrengthExitEnabled ||
          _config.strategyConfig.gexExitEnabled ||
          _config.strategyConfig.enableGexStructuralStops ||
          _config.strategyConfig.enableMacroRegimeStop ||
          _config.strategyConfig.dynamicAtrStopsEnabled;
      final Map<String, Map<String, dynamic>> fetchedSignals = {};

      if (technicalExitEnabled && _automatedBuyTrades.isNotEmpty) {
        final symbolsToFetch = _automatedBuyTrades
            .map((t) => t['symbol'] as String?)
            .where((s) => s != null && s.isNotEmpty)
            .where((s) =>
                positionMap.containsKey(s)) // Only fetch if position exists
            .toSet()
            .toList();

        if (symbolsToFetch.isNotEmpty) {
          // _log('📡 Pre-fetching signals for ${symbolsToFetch.length} positions');
          final interval = _config.strategyConfig.interval;
          // Use Future.wait to fetch all signals in parallel
          await Future.wait(symbolsToFetch.map((symbol) async {
            try {
              final docId = interval == '1d' ? symbol : '${symbol}_$interval';

              final doc = await FirebaseFirestore.instance
                  .collection('signals')
                  .doc(docId!)
                  .get();
              if (doc.exists && doc.data() != null) {
                fetchedSignals[symbol!] = doc.data()!;
              }
            } catch (e) {
              // Ignore individual fetch errors
            }
          }));
        }
      }

      // Check each automated buy trade (copy: other cycles add trades while this awaits)
      for (final buyTrade in List.of(_automatedBuyTrades)) {
        if (await _shouldHaltForEmergencyStop(userDocRef)) break;
        if (tradesToRemove.contains(buyTrade)) continue;
        try {
          final symbol = buyTrade['symbol'] as String?;
          final buyQuantity = buyTrade['quantity'] as int?;
          final entryPrice = (buyTrade['entryPrice'] as num?)?.toDouble();
          final initialQuantity =
              buyTrade['initialQuantity'] as int? ?? buyQuantity;
          final executedStages =
              (buyTrade['executedStages'] as List<dynamic>?)?.cast<int>() ??
                  <int>[];

          if (symbol == null ||
              buyQuantity == null ||
              entryPrice == null ||
              entryPrice <= 0) {
            continue;
          }

          // Strict mode check: prevent processing or removing trades from wrong mode
          final tradePaperMode = buyTrade['paperMode'] as bool?;
          final currentMode = _config.paperTradingMode;
          if (tradePaperMode != null && tradePaperMode != currentMode) {
            continue;
          }

          // If this paper trade already has a resting exit order placed and queued for market open, skip it
          final pendingExitOrderId = buyTrade['pendingExitOrderId'] as String?;
          if (isPaperMode &&
              pendingExitOrderId != null &&
              paperTradingStore != null &&
              paperTradingStore.pendingOrders
                  .any((o) => o.id == pendingExitOrderId)) {
            _log(
                '⏳ $symbol exit order already placed and queued for market open (orderId: $pendingExitOrderId)');
            continue;
          }

          // Find the corresponding position in the portfolio
          final position = positionMap[symbol];

          if (position == null) {
            // Position no longer exists (might have been manually closed)
            _log(
                '⚠️ Automated buy trade for $symbol not found in positions, removing from tracking');
            tradesToRemove.add(buyTrade);
            continue;
          }

          final cachedQuote = position.instrumentObj?.quoteObj;
          final quote = requireFreshQuotes
              ? quoteStore == null
                  ? null
                  : await brokerageService.refreshQuote(
                      brokerageUser, quoteStore, symbol)
              : cachedQuote;
          final currentPrice = quote == null
              ? null
              : executablePriceFromQuote(quote: quote, isBuy: false);

          if (currentPrice == null ||
              (requireFreshQuotes &&
                  !isQuoteFresh(
                    updatedAt: quote.updatedAt,
                    price: currentPrice,
                  ))) {
            _log(
                '⚠️ No fresh executable quote available for $symbol, skipping TP/SL check');
            continue;
          }

          // Calculate profit/loss percentage based on automated trade entry price
          final profitLossPercent =
              ((currentPrice - entryPrice) / entryPrice) * 100;

          _log(
              '📈 $symbol (automated): Entry=\$${entryPrice.toStringAsFixed(2)}, Current=\$${currentPrice.toStringAsFixed(2)}, P/L=${profitLossPercent.toStringAsFixed(2)}%');

          bool shouldExit = false;
          bool isMarketCloseExit = false;
          String exitReason = '';
          int quantityToSell = buyQuantity;
          int? stageIndexToMark;
          DateTime? marketCloseTradingDate;

          final signalData = fetchedSignals[symbol];
          final gexData =
              signalData?['gammaExposureResult'] as Map<String, dynamic>? ??
                  signalData?['gexData'] as Map<String, dynamic>?;
          final nTrans = (gexData?['nTrans'] as num?)?.toDouble();
          final plusGex = (gexData?['plusGex'] as num?)?.toDouble();
          final macroData =
              signalData?['macroAssessment'] as Map<String, dynamic>? ??
                  signalData?['multiIndicatorResult']?['macroAssessment']
                      as Map<String, dynamic>?;
          final macroStatus =
              _macroAssessment?.status ?? macroData?['status'] as String?;

          // Track highest price and profit percentage for trailing stops
          final prevHighestPrice =
              (buyTrade['highestPrice'] as num?)?.toDouble() ?? entryPrice;
          final newHighestPrice =
              currentPrice > prevHighestPrice ? currentPrice : prevHighestPrice;
          if (newHighestPrice != prevHighestPrice) {
            buyTrade['highestPrice'] = newHighestPrice;
            _log(
                '🔼 $symbol new highest price since entry: \$${newHighestPrice.toStringAsFixed(2)}');
          }

          final prevHighestProfit =
              (buyTrade['highestProfitPercent'] as num?)?.toDouble() ??
                  profitLossPercent;
          final newHighestProfit = profitLossPercent > prevHighestProfit
              ? profitLossPercent
              : prevHighestProfit;
          if (newHighestProfit != prevHighestProfit) {
            buyTrade['highestProfitPercent'] = newHighestProfit;
          }

          // Extract ATR indicator for volatility-adaptive dynamic stops & ratchet
          final indicatorsMap =
              signalData?['indicators'] as Map<String, dynamic>?;
          final atrIndicator = indicatorsMap?['atr'];
          final rawAtr = buyTrade['atr'] ??
              (atrIndicator is Map ? atrIndicator['value'] : atrIndicator) ??
              signalData?['atr'];
          final atr = (rawAtr as num?)?.toDouble();

          double effectiveAtrStopMult =
              _config.strategyConfig.atrStopMultiplier;
          final natr =
              entryPrice > 0 && atr != null ? (atr / entryPrice) * 100.0 : 0.0;
          String volatilityRegime = 'Normal';

          if (_config.strategyConfig.atrRatchetEnabled &&
              atr != null &&
              atr > 0) {
            if (natr < 1.0) {
              effectiveAtrStopMult *= 1.25; // Compression widening buffer
              volatilityRegime = 'Compression (Widened 1.25x)';
            } else if (natr > 3.0) {
              effectiveAtrStopMult *= 0.75; // Expansion tightening lock
              volatilityRegime = 'Expansion (Tightened 0.75x)';
            }
          }

          final dynamicAtrStopPrice = (atr != null && atr > 0)
              ? entryPrice - (atr * effectiveAtrStopMult)
              : null;
          final dynamicAtrTrailStopPrice = (atr != null && atr > 0)
              ? newHighestPrice - (atr * effectiveAtrStopMult)
              : null;
          final dynamicAtrTargetPrice = (atr != null && atr > 0)
              ? entryPrice + (atr * _config.strategyConfig.atrProfitMultiplier)
              : null;

          // =========================================================================
          // 🛡️ 5-TIER SEQUENTIAL EXIT STOP PRIORITY QUEUE (GEX Orchestrator Parity)
          // Defensive and protective halts take absolute precedence over profit targets
          // =========================================================================

          // --- STOP 1: Structural Stop (Close below nTrans / Secondary Support) ---
          if (!shouldExit &&
              _config.strategyConfig.enableGexStructuralStops &&
              nTrans != null &&
              currentPrice < nTrans) {
            shouldExit = true;
            exitReason =
                'Stop 1: Structural Stop (Spot \$$currentPrice < nTrans \$$nTrans)';
            quantityToSell = buyQuantity;
            _log('🚨 $symbol triggered Stop 1 Structural Stop: $exitReason');
          }

          // --- STOP 2: Trailing Stop (Dynamic ATR takes precedence when enabled) ---
          if (!shouldExit && _config.strategyConfig.trailingStopEnabled) {
            if (_config.strategyConfig.dynamicAtrStopsEnabled &&
                dynamicAtrTrailStopPrice != null) {
              if (currentPrice <= dynamicAtrTrailStopPrice &&
                  currentPrice > entryPrice) {
                shouldExit = true;
                exitReason =
                    'Dynamic ATR Trailing Stop (\$${currentPrice.toStringAsFixed(2)} <= \$${dynamicAtrTrailStopPrice.toStringAsFixed(2)}, ${effectiveAtrStopMult.toStringAsFixed(1)}x ATR, $volatilityRegime)';
                quantityToSell = buyQuantity;
                _log(
                    '🟡 $symbol dynamic ATR trailing stop triggered: $exitReason');
              }
            } else {
              final trailPercent = _config.strategyConfig.trailingStopPercent;
              final trailStopPrice =
                  newHighestPrice * (1 - trailPercent / 100.0);
              if (currentPrice <= trailStopPrice && currentPrice > entryPrice) {
                shouldExit = true;
                exitReason = 'Trailing Stop ($trailPercent%)';
                quantityToSell = buyQuantity;
                _log(
                    '🟡 $symbol trailing stop triggered: current $currentPrice <= trail $trailStopPrice (highest $newHighestPrice)');
              }
            }
          }

          // --- STOP 3: Time Stop / Theta Gate ---
          if (!shouldExit && _config.strategyConfig.enableTimeThetaStop) {
            final tradeTimestamp = buyTrade['timestamp'] as String?;
            if (tradeTimestamp != null) {
              final tradeTime = DateTime.tryParse(tradeTimestamp);
              if (tradeTime != null) {
                final daysOpen = DateTime.now().difference(tradeTime).inDays;
                if (daysOpen >=
                        _config.strategyConfig.stalledSessionsStopLimit &&
                    profitLossPercent.abs() < 2.0) {
                  shouldExit = true;
                  exitReason =
                      'Stop 3: Momentum Stalled Stop ($daysOpen sessions with stalled progress)';
                  quantityToSell = buyQuantity;
                  _log('⏱️ $symbol triggered Stop 3 Stalled Stop: $exitReason');
                }
              }
            }

            // Check DTE expiration cutoff if position has an expiration date
            if (!shouldExit) {
              final expirationStr = buyTrade['expirationDate'] as String?;
              if (expirationStr != null) {
                final expDate = DateTime.tryParse(expirationStr);
                if (expDate != null) {
                  final dte = expDate.difference(DateTime.now()).inDays;
                  if (dte <= _config.strategyConfig.minDteStopDays) {
                    shouldExit = true;
                    exitReason =
                        'Stop 3: Theta Expiry Stop (DTE $dte <= ${_config.strategyConfig.minDteStopDays} days)';
                    quantityToSell = buyQuantity;
                    _log('⏱️ $symbol triggered Stop 3 DTE Stop: $exitReason');
                  }
                }
              }
            }
          }

          // --- STOP 4: Macro / Regime Stop (Bearish / Defensive Shift) ---
          if (!shouldExit &&
              _config.strategyConfig.enableMacroRegimeStop &&
              macroStatus != null) {
            final isBearish = macroStatus == 'DEFENSIVE' ||
                macroStatus == 'BEARISH' ||
                macroStatus == 'RISK_OFF';
            if (isBearish) {
              final policy = _config.strategyConfig.macroRiskOffPolicy;
              final entryMacro = buyTrade['entryMacroStatus'] as String?;
              final wasEnteredDuringRiskOff = entryMacro == 'RISK_OFF' ||
                  entryMacro == 'BEARISH' ||
                  entryMacro == 'DEFENSIVE';

              // If policy allows RISK_OFF entries (ignore / reduceSize), do not immediately
              // stop out positions that were intentionally opened during RISK_OFF. Only stop out
              // if macro transitioned into RISK_OFF after entry, or if policy is blockEntries.
              final shouldTriggerExit =
                  policy == MacroRiskOffPolicy.blockEntries ||
                      !wasEnteredDuringRiskOff;

              if (shouldTriggerExit) {
                shouldExit = true;
                exitReason = 'Stop 4: Macro Regime Stop ($macroStatus)';
                quantityToSell = buyQuantity;
                _log(
                    '🌍 $symbol triggered Stop 4 Macro Regime Stop: $exitReason');
              }
            }
          }

          // --- STOP 5: Catastrophic Risk Stop (Hard -50% floor) ---
          if (!shouldExit && _config.strategyConfig.enableCatastrophicStop) {
            final catLimit = _config.strategyConfig.catastrophicStopPercent;
            if (profitLossPercent <= -catLimit) {
              shouldExit = true;
              exitReason =
                  'Stop 5: Catastrophic Stop (${profitLossPercent.toStringAsFixed(1)}% <= -$catLimit%)';
              quantityToSell = buyQuantity;
              _log(
                  '🛑 $symbol triggered Stop 5 Catastrophic Stop: $exitReason');
            }
          }

          // --- Stop Loss Check (Dynamic ATR or Standard % Fallback) ---
          if (!shouldExit) {
            if (_config.strategyConfig.dynamicAtrStopsEnabled &&
                dynamicAtrStopPrice != null) {
              if (currentPrice <= dynamicAtrStopPrice) {
                shouldExit = true;
                exitReason =
                    'Dynamic ATR Stop Loss (\$${currentPrice.toStringAsFixed(2)} <= \$${dynamicAtrStopPrice.toStringAsFixed(2)}, ${effectiveAtrStopMult.toStringAsFixed(1)}x ATR, $volatilityRegime)';
                quantityToSell = buyQuantity;
                _log('🛑 $symbol triggered Dynamic ATR Stop Loss: $exitReason');
              }
            } else if (profitLossPercent <= -stopLossPercent) {
              shouldExit = true;
              exitReason = 'Stop Loss ($stopLossPercent%)';
              quantityToSell = buyQuantity;
              _log(
                  '🛑 $symbol hit standard stop loss threshold: ${profitLossPercent.toStringAsFixed(2)}% <= -$stopLossPercent%');
            }
          }

          // --- Take Profit Targets (Only reached if NO protective stop was hit) ---
          if (!shouldExit) {
            // Check +GEX Target (T1 Target Reach)
            if (plusGex != null &&
                currentPrice >= plusGex &&
                profitLossPercent > 0) {
              shouldExit = true;
              exitReason = 'Target Met: +GEX Strike Reached (\$$plusGex)';
              quantityToSell = buyQuantity;
              _log('🎯 $symbol hit +GEX target strike: $exitReason');
            }
            // Check Dynamic ATR Take Profit Target
            else if (_config.strategyConfig.dynamicAtrStopsEnabled &&
                dynamicAtrTargetPrice != null &&
                currentPrice >= dynamicAtrTargetPrice) {
              shouldExit = true;
              exitReason =
                  'Dynamic ATR Take Profit (\$${currentPrice.toStringAsFixed(2)} >= \$${dynamicAtrTargetPrice.toStringAsFixed(2)}, ${_config.strategyConfig.atrProfitMultiplier.toStringAsFixed(1)}x ATR)';
              quantityToSell = buyQuantity;
              _log(
                  '💰 $symbol hit Dynamic ATR Take Profit target: $exitReason');
            }
            // Check Partial Exits
            else if (enablePartialExits && exitStages.isNotEmpty) {
              for (int i = 0; i < exitStages.length; i++) {
                if (executedStages.contains(i)) continue;

                final stage = exitStages[i];
                if (profitLossPercent >= stage.profitTargetPercent) {
                  shouldExit = true;
                  exitReason =
                      'Partial Take Profit ${i + 1} (${stage.profitTargetPercent}%)';

                  int stageQty =
                      (initialQuantity! * stage.quantityPercent).round();
                  if (stageQty < 1) stageQty = 1;
                  if (stageQty > buyQuantity) stageQty = buyQuantity;

                  quantityToSell = stageQty;
                  stageIndexToMark = i;
                  break;
                }
              }
            }
            // Check Standard Take Profit
            else if (profitLossPercent >= takeProfitPercent) {
              shouldExit = true;
              exitReason = 'Take Profit ($takeProfitPercent%)';
              _log(
                  '💰 $symbol hit take profit threshold: ${profitLossPercent.toStringAsFixed(2)}% >= $takeProfitPercent%');
            }
          }

          // Time-Based Exit
          if (!shouldExit && _config.strategyConfig.timeBasedExitEnabled) {
            final exitMinutes = _config.strategyConfig.timeBasedExitMinutes;
            if (exitMinutes > 0) {
              final tradeTimestamp = buyTrade['timestamp'] as String?;
              if (tradeTimestamp != null) {
                final tradeTime = DateTime.tryParse(tradeTimestamp);
                if (tradeTime != null) {
                  final duration = DateTime.now().difference(tradeTime);
                  if (duration.inMinutes >= exitMinutes) {
                    shouldExit = true;
                    exitReason = 'Time-Based Exit ($exitMinutes min)';
                    quantityToSell = buyQuantity;
                    _log(
                        '⏱️ $symbol time-based exit triggered: ${duration.inMinutes} min >= $exitMinutes min');
                  }
                }
              }
            }
          }

          // Market Close Exit
          if (!shouldExit && _config.strategyConfig.marketCloseExitEnabled) {
            final exitMinutes = _config.strategyConfig.marketCloseExitMinutes;
            final minutesUntilClose = MarketHours.minutesUntilMarketClose();
            if (minutesUntilClose != null &&
                minutesUntilClose <= exitMinutes &&
                minutesUntilClose > 0) {
              shouldExit = true;
              isMarketCloseExit = true;
              final now = MarketHours.testTime ?? DateTime.now();
              final easternNow = MarketHours.easternWallTime(now);
              marketCloseTradingDate = DateTime.utc(
                easternNow.year,
                easternNow.month,
                easternNow.day,
              );
              exitReason =
                  'Market Close Exit ($minutesUntilClose min remaining)';
              quantityToSell = buyQuantity;
              _log(
                  '🌅 $symbol market close exit triggered: $minutesUntilClose min remaining <= $exitMinutes min');
            }
          }

          // Technical Exits (RSI & Signal Strength)
          if (!shouldExit &&
              (_config.strategyConfig.rsiExitEnabled ||
                  _config.strategyConfig.signalStrengthExitEnabled)) {
            try {
              // Use pre-fetched signal based on current interval
              final data = fetchedSignals[symbol];

              if (data != null) {
                final multiIndicatorResult =
                    data['multiIndicatorResult'] as Map<String, dynamic>?;

                // Check RSI Exit
                if (!shouldExit && _config.strategyConfig.rsiExitEnabled) {
                  final rsiThreshold = _config.strategyConfig.rsiExitThreshold;
                  if (multiIndicatorResult != null) {
                    final indicators = multiIndicatorResult['indicators']
                        as Map<String, dynamic>?;
                    final rsi = indicators?['rsi'] as Map<String, dynamic>?;
                    final rsiValue = (rsi?['value'] as num?)?.toDouble();

                    if (rsiValue != null && rsiValue >= rsiThreshold) {
                      shouldExit = true;
                      exitReason =
                          'RSI Overbought (RSI ${rsiValue.toStringAsFixed(1)} >= $rsiThreshold)';
                      quantityToSell = buyQuantity *
                          1; // Explicitly cast to int? No buyQuantity is int?
                      quantityToSell = buyQuantity;
                      _log('📈 $symbol RSI exit triggered: $exitReason');
                    }
                  }
                }

                // Check Signal Strength Exit
                if (!shouldExit &&
                    _config.strategyConfig.signalStrengthExitEnabled) {
                  final strengthThreshold =
                      _config.strategyConfig.signalStrengthExitThreshold;
                  final optimization =
                      data['optimization'] as Map<String, dynamic>?;

                  if (optimization != null) {
                    final confidence =
                        (optimization['confidenceScore'] as num?)?.toDouble() ??
                            0.0;
                    if (confidence < strengthThreshold) {
                      shouldExit = true;
                      exitReason =
                          'Weak Signal (Strength ${confidence.toStringAsFixed(1)} < $strengthThreshold)';
                      quantityToSell = buyQuantity;
                      _log(
                          '📉 $symbol Signal Strength exit triggered: $exitReason');
                    }
                  }
                }

                // Check GEX Exit
                if (!shouldExit && _config.strategyConfig.gexExitEnabled) {
                  final gexThreshold = _config.strategyConfig.gexExitThreshold;
                  if (multiIndicatorResult != null) {
                    final indicators = multiIndicatorResult['indicators']
                        as Map<String, dynamic>?;
                    final gexIndicator =
                        indicators?['gammaExposure'] as Map<String, dynamic>?;
                    final gexValue =
                        (gexIndicator?['value'] as num?)?.toDouble();

                    if (gexValue != null && gexValue < gexThreshold) {
                      shouldExit = true;
                      exitReason =
                          'Negative GEX (GEX \$${(gexValue / 1e6).toStringAsFixed(1)}M < \$${(gexThreshold / 1e6).toStringAsFixed(1)}M)';
                      quantityToSell = buyQuantity;
                      _log('📉 $symbol GEX exit triggered: $exitReason');
                    }
                  }
                }
              }
            } catch (e) {
              _log('⚠️ Error checking technical exits for $symbol: $e');
            }
          }

          if (shouldExit) {
            // Never sell more than the position still holds.
            final heldQuantity = remainingBySymbol.putIfAbsent(
                symbol, () => (position.quantity ?? 0).floor());
            if (heldQuantity <= 0) {
              tradesToRemove.add(buyTrade);
              continue;
            }
            if (quantityToSell > heldQuantity) quantityToSell = heldQuantity;

            if (isMarketCloseExit && marketCloseTradingDate != null) {
              final claimed = await claimMarketCloseExitAttempt(
                userDocRef: userDocRef,
                trade: buyTrade,
                tradingDate: marketCloseTradingDate,
                quantity: quantityToSell,
              );
              if (!claimed) {
                _log(
                    '⏭️ Market-close exit already attempted for $symbol today');
                continue;
              }
            }

            // Get instrument data
            final instrument = position.instrumentObj ??
                await _getInstrument(
                    brokerageService, brokerageUser, instrumentStore, symbol) ??
                (isPaperMode ? Instrument.forSymbol(symbol) : null);

            if (instrument == null) {
              _log('⚠️ Could not find instrument for $symbol, skipping exit');
              if (isMarketCloseExit && marketCloseTradingDate != null) {
                await updateMarketCloseExitStatus(
                  userDocRef: userDocRef,
                  trade: buyTrade,
                  tradingDate: marketCloseTradingDate,
                  status: 'attempted',
                  message: 'No instrument was available to submit the exit.',
                );
              }
              continue;
            }

            // Execute sell order for the automated buy quantity
            if (await _shouldHaltForEmergencyStop(userDocRef)) {
              if (isMarketCloseExit && marketCloseTradingDate != null) {
                await updateMarketCloseExitStatus(
                  userDocRef: userDocRef,
                  trade: buyTrade,
                  tradingDate: marketCloseTradingDate,
                  status: 'attempted',
                  message: 'Emergency stop activated before exit submission.',
                );
              }
              break;
            }
            try {
              final isPaperMode = _config.paperTradingMode;
              _log(
                  '${isPaperMode ? '📝 PAPER' : '📤'} Placing exit order: SELL $quantityToSell shares of $symbol at \$$currentPrice ($exitReason)');

              final orderResponse = await _executeOrder(
                brokerageService: brokerageService,
                brokerageUser: brokerageUser,
                account: account,
                instrument: instrument,
                symbol: symbol,
                action: 'sell',
                price: currentPrice,
                quantity: quantityToSell,
                isPaperMode: isPaperMode,
                paperTradingStore: paperTradingStore,
              );

              // Check if order was successful
              const httpOk = 200;
              const httpCreated = 201;
              if (orderResponse.statusCode == httpOk ||
                  orderResponse.statusCode == httpCreated) {
                if (isMarketCloseExit && marketCloseTradingDate != null) {
                  await updateMarketCloseExitStatus(
                    userDocRef: userDocRef,
                    trade: buyTrade,
                    tradingDate: marketCloseTradingDate,
                    status: 'completed',
                    message:
                        'Exit order was accepted; this does not confirm a fill.',
                  );
                }

                Map<String, dynamic>? parsedOrder;
                try {
                  parsedOrder =
                      jsonDecode(orderResponse.body) as Map<String, dynamic>?;
                } catch (_) {}
                final orderState = parsedOrder?['state'] as String?;
                final orderId = parsedOrder?['id'] as String?;
                final isFilled = orderState == 'filled' ||
                    (orderState == null && !isPaperMode);

                if (isPaperMode && !isFilled) {
                  buyTrade['pendingExitOrderId'] = orderId;
                  buyTrade['pendingExitQuantity'] = quantityToSell;
                  buyTrade['pendingExitReason'] = exitReason;
                  buyTrade['pendingExitPrice'] = currentPrice;
                  buyTrade['pendingExitStageIndex'] = stageIndexToMark;
                  buyTrade['pendingExitPlacedAt'] =
                      DateTime.now().toIso8601String();

                  if (userDocRef != null) {
                    await _saveAutomatedBuyTradesToFirestore(userDocRef);
                  }

                  final placedRecord = {
                    'timestamp': DateTime.now().toIso8601String(),
                    'symbol': symbol,
                    'action': 'SELL',
                    'quantity': quantityToSell,
                    'entryPrice': entryPrice,
                    'exitPrice': currentPrice,
                    'reason': exitReason,
                    'orderId': orderId,
                    'status': orderState ?? 'confirmed',
                    'paperMode': true,
                  };
                  placedExits.add(placedRecord);

                  _log(
                      '⏳ Exit order placed and queued for market open for $symbol: SELL $quantityToSell at \$$currentPrice ($exitReason, orderId: $orderId)');
                  continue;
                }

                final exitFillPrice =
                    _extractFillPrice(orderResponse.body, currentPrice);
                final exitSlippageBps =
                    TradeLifecycleAudit.calculateSlippageBps(
                  action: 'SELL',
                  signalPrice: currentPrice,
                  fillPrice: exitFillPrice,
                );
                final exitRecord = <String, dynamic>{
                  'timestamp': DateTime.now().toIso8601String(),
                  'symbol': symbol,
                  'action': 'SELL',
                  'quantity': quantityToSell,
                  'entryPrice': entryPrice,
                  'exitPrice': exitFillPrice,
                  'signalPrice': currentPrice,
                  'fillPrice': exitFillPrice,
                  if (exitSlippageBps != null) 'slippageBps': exitSlippageBps,
                  'paperMode': isPaperMode,
                  if (buyTrade['highestPrice'] != null)
                    'highestPrice': buyTrade['highestPrice'],
                  'executedStages': List<dynamic>.from(executedStages),
                  if (buyTrade['proposal'] is Map)
                    'proposal':
                        Map<String, dynamic>.from(buyTrade['proposal'] as Map),
                  'profitLoss': (exitFillPrice - entryPrice) * quantityToSell,
                  'profitLossPercent': profitLossPercent,
                  'reason': exitReason,
                  'orderResponse': orderResponse.body,
                  'enabledIndicators': buyTrade['enabledIndicators'] ?? [],
                };
                exitRecord['lifecycleEvents'] =
                    TradeLifecycleAudit.buildLifecycleEventMaps(
                  trade: exitRecord,
                  strategyConfig: _config.strategyConfig,
                );

                executedExits.add(exitRecord);
                _executedOrderCount++;
                remainingBySymbol[symbol] = heldQuantity - quantityToSell;
                _autoTradeHistory.insert(0, exitRecord);
                _addTradeToHistoryFirestore(exitRecord, userDocRef);

                // Keep only last 100 trades in history
                if (_autoTradeHistory.length > 100) {
                  _autoTradeHistory.removeRange(100, _autoTradeHistory.length);
                }

                // Update trade state
                if (stageIndexToMark != null) {
                  executedStages.add(stageIndexToMark);
                  buyTrade['executedStages'] = executedStages;

                  // Ensure initialQuantity is set if it wasn't (for legacy trades)
                  if (buyTrade['initialQuantity'] == null) {
                    buyTrade['initialQuantity'] = buyQuantity;
                  }

                  buyTrade['quantity'] = buyQuantity - quantityToSell;

                  if (buyTrade['quantity'] <= 0) {
                    tradesToRemove.add(buyTrade);
                    _log(
                        '📝 Marked automated buy trade for removal: $symbol (all stages executed)');
                  } else {
                    _log(
                        '📝 Updated automated buy trade: $symbol remaining ${buyTrade['quantity']}');
                    // Save updated list to Firestore immediately to persist partial state
                    if (userDocRef != null) {
                      await _saveAutomatedBuyTradesToFirestore(userDocRef);
                    }
                  }
                } else {
                  // Full exit (Stop Loss, Trailing Stop, or Legacy TP)
                  tradesToRemove.add(buyTrade);
                  _log(
                      '📝 Marked automated buy trade for removal: $symbol x$buyQuantity after TP/SL exit');
                }

                // Batch exits per symbol so many lots send one notification
                final type = exitReason.contains('Take Profit')
                    ? 'take_profit'
                    : (exitReason.startsWith('Stop Loss') ||
                            exitReason.startsWith('Trailing Stop'))
                        ? 'stop_loss'
                        : 'other';
                final notifyEnabled = switch (type) {
                  'take_profit' => _config.notifyOnTakeProfit,
                  'stop_loss' => _config.notifyOnStopLoss,
                  _ => _config.notifyOnTakeProfit || _config.notifyOnStopLoss,
                };
                if (notifyEnabled) {
                  final summary = exitSummaries.putIfAbsent(
                      '${type}_$symbol',
                      () => {
                            'type': type,
                            'symbol': symbol,
                            'quantity': 0,
                            'profitLoss': 0.0,
                            'lots': 0,
                            'winningLots': 0,
                            'price': currentPrice,
                          });
                  final lotPnL = (currentPrice - entryPrice) * quantityToSell;
                  summary['quantity'] =
                      (summary['quantity'] as int) + quantityToSell;
                  summary['profitLoss'] =
                      (summary['profitLoss'] as double) + lotPnL;
                  summary['lots'] = (summary['lots'] as int) + 1;
                  if (lotPnL >= 0) {
                    summary['winningLots'] =
                        (summary['winningLots'] as int) + 1;
                  }
                }

                _analytics.logEvent(
                  name: 'agentic_trading_exit_executed',
                  parameters: {
                    'symbol': symbol,
                    'reason': exitReason,
                    'profit_loss_percent': profitLossPercent,
                    'quantity': quantityToSell,
                  },
                );

                _log(
                    '✅ Exit order executed for $symbol: $exitReason, P/L: ${profitLossPercent.toStringAsFixed(2)}%');
              } else {
                if (isMarketCloseExit && marketCloseTradingDate != null) {
                  await updateMarketCloseExitStatus(
                    userDocRef: userDocRef,
                    trade: buyTrade,
                    tradingDate: marketCloseTradingDate,
                    status: 'attempted',
                    message:
                        'Exit order was not accepted (${orderResponse.statusCode}).',
                  );
                }
                _log(
                    '❌ Exit order failed for $symbol: ${orderResponse.statusCode} - ${orderResponse.body}');
                _analytics.logEvent(
                  name: 'agentic_trading_exit_failed',
                  parameters: {
                    'symbol': symbol,
                    'status_code': orderResponse.statusCode,
                    'error': orderResponse.body,
                  },
                );
              }
            } catch (e) {
              if (isMarketCloseExit && marketCloseTradingDate != null) {
                await updateMarketCloseExitStatus(
                  userDocRef: userDocRef,
                  trade: buyTrade,
                  tradingDate: marketCloseTradingDate,
                  status: 'attempted',
                  message: 'Exit order result was not confirmed: $e',
                );
              }
              _log('❌ Error placing exit order for $symbol: $e');
              _analytics.logEvent(
                name: 'agentic_trading_exit_error',
                parameters: {
                  'symbol': symbol,
                  'error': e.toString(),
                },
              );
            }

            // Small delay between orders to avoid rate limiting
            await Future.delayed(const Duration(seconds: _tradeDelaySeconds));
          }
        } catch (e) {
          _log('❌ Error processing position: $e');
        }
      }

      // Keep small exit batches symbol-specific; group larger batches to
      // avoid flooding the user's notification tray.
      const maxIndividualPushes = 3;
      final summaries = exitSummaries.values.toList();
      final sendIndividually = summaries.length <= maxIndividualPushes;
      final grouped = sendIndividually ? <Map<String, dynamic>>[] : summaries;

      if (tradesToRemove.isNotEmpty) {
        _automatedBuyTrades
            .removeWhere((trade) => tradesToRemove.contains(trade));
        _log(
            '📝 Removed ${tradesToRemove.length} automated buy trade${tradesToRemove.length == 1 ? '' : 's'} from tracking');

        // Save updated list to Firestore
        await _saveAutomatedBuyTradesToFirestore(userDocRef);
      }

      if (sendIndividually) {
        for (final summary in summaries) {
          await _sendTradeNotification(
            userDocRef,
            summary['type'] == 'other' ? 'sell' : summary['type'] as String,
            symbol: summary['symbol'] as String,
            quantity: summary['quantity'] as int,
            price: summary['price'] as double,
            profitLoss: summary['profitLoss'] as double,
            action: 'SELL',
          );
        }
      }
      if (grouped.isNotEmpty) {
        final pnl = grouped.fold<double>(
            0, (total, s) => total + (s['profitLoss'] as double));
        final trades =
            grouped.fold<int>(0, (total, s) => total + (s['lots'] as int));
        final wins = grouped.fold<int>(
            0, (total, s) => total + (s['winningLots'] as int));
        await _sendTradeNotification(
          userDocRef,
          'sell_summary',
          dailyStats: {
            'totalTrades': trades,
            'wins': wins,
            'losses': trades - wins,
            'totalPnL': pnl,
          },
        );
      }

      final message = executedExits.isEmpty
          ? (placedExits.isEmpty
              ? 'No exits triggered'
              : 'Placed ${placedExits.length} exit${placedExits.length == 1 ? '' : 's'} queued for market open')
          : 'Executed ${executedExits.length} exit${executedExits.length == 1 ? '' : 's'}${placedExits.isNotEmpty ? ', placed ${placedExits.length} queued for market open' : ''}';

      return {
        'success': executedExits.isNotEmpty || placedExits.isNotEmpty,
        'exitsExecuted': executedExits.length,
        'exitsPlaced': placedExits.length,
        'message': message,
        'exits': executedExits,
        'placedExits': placedExits,
      };
    } catch (e) {
      _log('❌ Take profit/stop loss monitoring failed: $e');
      _analytics.logEvent(
        name: 'agentic_trading_tp_sl_failed',
        parameters: {'error': e.toString()},
      );

      return {
        'success': false,
        'exitsExecuted': 0,
        'exitsPlaced': 0,
        'message': 'Monitoring failed: ${e.toString()}',
        'exits': [],
        'placedExits': [],
      };
    } finally {
      _isMonitoringExits = false;
    }
  }

  /// Send trade notification via Cloud Function
  ///
  /// Calls the sendAgenticTradeNotification Cloud Function to send
  /// push notifications to the user's devices.
  Future<void> _sendTradeNotification(
    DocumentReference? userDocRef,
    String type, {
    String? symbol,
    int? quantity,
    double? price,
    double? profitLoss,
    String? proposalId,
    String? action,
    double? confidence,
    double? stopLossPrice,
    double? takeProfitPrice,
    Map<String, dynamic>? dailyStats,
  }) async {
    if (userDocRef == null || !_isFirebaseAuthenticated) return;

    try {
      final functions = FirebaseFunctions.instance;
      final callable = functions.httpsCallable(
        'sendAgenticTradeNotification',
        options: HttpsCallableOptions(
          timeout: const Duration(seconds: 5),
        ),
      );

      final data = {
        'userId': userDocRef.id,
        'type': type,
        'isPaperTrade': _config.paperTradingMode,
        if (symbol != null) 'symbol': symbol,
        if (quantity != null) 'quantity': quantity,
        if (price != null) 'price': price,
        if (profitLoss != null) 'profitLoss': profitLoss,
        if (proposalId != null) 'proposalId': proposalId,
        if (action != null) 'action': action,
        if (confidence != null) 'confidence': confidence,
        if (stopLossPrice != null) 'stopLossPrice': stopLossPrice,
        if (takeProfitPrice != null) 'takeProfitPrice': takeProfitPrice,
        if (dailyStats != null) 'dailyStats': dailyStats,
      };

      await callable.call(data);
      _log('📲 Notification sent: $type for $symbol');
    } catch (e) {
      _log('❌ Failed to send notification: $e');
      // Don't throw - notifications are non-critical
    }
  }

  /// Validates borrow availability, margin eligibility, and slippage bounds
  /// before executing a dual-leg statistical arbitrage pairs entry.
  ///
  /// If Leg A succeeds and Leg B fails, [rollbackLegA] is invoked immediately
  /// so the portfolio is never left with an unhedged directional leg.
  Future<PairsExecutionOutcome> evaluateAndExecutePairsEntry({
    required PairsCointegrationResult cointegration,
    required bool isMarginAccount,
    required bool shortLegBorrowAvailable,
    required double borrowFeeAprPercent,
    double maxBorrowFeeAprPercent =
        PairsTradingService.defaultMaxBorrowFeeAprPercent,
    double legSlippagePercent = 0.0,
    double maxLegSlippagePercent =
        PairsTradingService.defaultMaxLegSlippagePercent,
    required Future<String?> Function() submitLegA,
    required Future<String?> Function() submitLegB,
    required Future<void> Function(String legAOrderId) rollbackLegA,
  }) async {
    final guard = PairsTradingService.validatePairsEntry(
      result: cointegration,
      isPaperMode: _config.paperTradingMode,
      isMarginAccount: isMarginAccount,
      shortLegBorrowAvailable: shortLegBorrowAvailable,
      borrowFeeAprPercent: borrowFeeAprPercent,
      maxBorrowFeeAprPercent: maxBorrowFeeAprPercent,
      legSlippagePercent: legSlippagePercent,
      maxLegSlippagePercent: maxLegSlippagePercent,
    );

    if (!guard.allowed) {
      _log('⛔ Pairs entry blocked (${cointegration.pairId}): ${guard.reason}');
      return PairsExecutionOutcome(
        succeeded: false,
        message: guard.reason,
      );
    }

    String? legAOrderId;
    var rollbackAttempted = false;
    try {
      legAOrderId = await submitLegA();
      if (legAOrderId == null || legAOrderId.isEmpty) {
        return const PairsExecutionOutcome(
          succeeded: false,
          message: 'Leg A submission failed; Leg B was not dispatched.',
        );
      }

      final legBOrderId = await submitLegB();
      if (legBOrderId == null || legBOrderId.isEmpty) {
        rollbackAttempted = true;
        await rollbackLegA(legAOrderId);
        return PairsExecutionOutcome(
          succeeded: false,
          rolledBackLegA: true,
          legAOrderId: legAOrderId,
          message: 'Leg B failed; rolled back Leg A to prevent legging risk.',
        );
      }

      return PairsExecutionOutcome(
        succeeded: true,
        legAOrderId: legAOrderId,
        legBOrderId: legBOrderId,
        message: 'Dual-leg pairs entry submitted (${cointegration.pairId}).',
      );
    } catch (e) {
      if (legAOrderId != null && legAOrderId.isNotEmpty) {
        if (!rollbackAttempted) {
          try {
            await rollbackLegA(legAOrderId);
          } catch (_) {
            // Best-effort rollback already logged by caller.
          }
        }
        return PairsExecutionOutcome(
          succeeded: false,
          rolledBackLegA: true,
          legAOrderId: legAOrderId,
          message: 'Leg B threw ($e); rolled back Leg A.',
        );
      }
      return PairsExecutionOutcome(
        succeeded: false,
        message: 'Pairs entry error: $e',
      );
    }
  }
}
