import 'package:flutter/foundation.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/services/extended_hours_liquidity_guard.dart';
import 'package:robinhood_options_mobile/services/options_yield_harvesting_service.dart';

/// Supported single-leg option strategies for automated execution.
///
/// Naked short calls and naked short puts are unconditionally disallowed.
enum SingleLegOptionStrategy {
  longCall('Long Call'),
  longPut('Long Put'),
  coveredCall('Covered Call'),
  cashSecuredPut('Cash-Secured Put');

  final String label;
  const SingleLegOptionStrategy(this.label);

  bool get isCredit =>
      this == SingleLegOptionStrategy.coveredCall ||
      this == SingleLegOptionStrategy.cashSecuredPut;
}

/// Option order action / position effect for single-leg automation.
enum SingleLegOptionAction {
  buyToOpen('BUY_TO_OPEN'),
  sellToOpen('SELL_TO_OPEN'),
  sellToClose('SELL_TO_CLOSE'),
  buyToClose('BUY_TO_CLOSE');

  final String label;
  const SingleLegOptionAction(this.label);
}

/// Immutable, approval-gated, Paper-first single-leg option proposal.
@immutable
class SingleLegOptionProposal {
  final String symbol;
  final SingleLegOptionStrategy strategy;
  final SingleLegOptionAction action;
  final OptionInstrument optionInstrument;
  final int contracts;
  final double strike;
  final DateTime expirationDate;
  final int dte;
  final double delta;
  final double? ivRank;
  final double bid;
  final double ask;
  final double collaredLimitPrice;
  final double estimatedPremiumRisk;
  final bool requiresApproval;
  final bool isPaperMode;
  final bool shouldRetryOrder;
  final String rationale;

  const SingleLegOptionProposal({
    required this.symbol,
    required this.strategy,
    required this.action,
    required this.optionInstrument,
    required this.contracts,
    required this.strike,
    required this.expirationDate,
    required this.dte,
    required this.delta,
    this.ivRank,
    required this.bid,
    required this.ask,
    required this.collaredLimitPrice,
    required this.estimatedPremiumRisk,
    this.requiresApproval = true,
    this.isPaperMode = true,
    this.shouldRetryOrder = false,
    required this.rationale,
  });
}

/// Evaluation outcome for a single-leg option entry proposal.
@immutable
class SingleLegOptionEvaluationResult {
  final bool approved;
  final SingleLegOptionProposal? proposal;
  final AutoTradeGateCategory gateCategory;
  final String reason;
  final String symbol;
  final bool isPaperMode;

  const SingleLegOptionEvaluationResult({
    required this.approved,
    this.proposal,
    required this.gateCategory,
    required this.reason,
    required this.symbol,
    this.isPaperMode = true,
  });

  AutoTradeGateDecision toAuditDecision({DateTime? now}) {
    return AutoTradeGateDecision(
      symbol: symbol.isNotEmpty ? symbol : 'OPTION',
      timestamp: now ?? DateTime.now(),
      trigger: 'options_auto',
      category: approved ? AutoTradeGateCategory.accepted : gateCategory,
      passed: approved,
      reason: AutoTradeGateAuditService.redactReason(reason),
      action: proposal?.action.label,
      isPaperMode: isPaperMode,
    );
  }
}

/// Exit evaluation result for an open single-leg option position.
@immutable
class SingleLegOptionExitDecision {
  final bool shouldExit;
  final SingleLegOptionAction action;
  final String reason;
  final double collaredExitPrice;
  final bool isUrgentPinOrAssignmentRisk;
  final bool shouldRetryOrder;

  const SingleLegOptionExitDecision({
    required this.shouldExit,
    required this.action,
    required this.reason,
    required this.collaredExitPrice,
    this.isUrgentPinOrAssignmentRisk = false,
    this.shouldRetryOrder = false,
  });
}

/// Pure, approval-gated, Paper-first single-leg options execution engine.
///
/// Safety invariants:
/// - Unconditionally blocks naked short calls and puts by delegating CC/CSP
///   collateral verification to [OptionsYieldHarvestingService.validateYieldOrder].
/// - Enforces live bid/ask spread checks, midpoint collared limits,
///   `maxPremiumRisk` caps, and earnings/macro blackout gates.
/// - Never sets `shouldRetryOrder: true` for ambiguous live submissions.
class SingleLegOptionsExecutionService {
  const SingleLegOptionsExecutionService._();

  /// Computes a midpoint collared limit price clamped inside `[bid, ask]` and
  /// snapped to a valid `$0.01` increment.
  static double computeCollaredLimitPrice({
    required double bid,
    required double ask,
    required bool isBuy,
    double collarPercent = 0.15,
  }) {
    if (!bid.isFinite || !ask.isFinite || bid <= 0 || ask <= 0 || ask < bid) {
      return 0.0;
    }
    final mid = (bid + ask) / 2.0;
    final safeCollar =
        collarPercent.isFinite ? collarPercent.clamp(0.0, 0.50) : 0.15;
    final raw = isBuy ? mid * (1 + safeCollar) : mid * (1 - safeCollar);
    final clamped = raw.clamp(bid, ask).toDouble();
    return ExtendedHoursLiquidityGuard.snapToTick(clamped, tickSize: 0.01);
  }

  /// Selects the best single-leg directional option contract (`longCall` or
  /// `longPut`) matching delta, DTE, IV-rank, and bid/ask spread constraints.
  static OptionInstrument? selectDirectionalContract({
    required List<OptionInstrument> optionChain,
    required bool isBullish,
    double minDelta = 0.35,
    double maxDelta = 0.65,
    int minDte = 14,
    int maxDte = 45,
    double? ivRank,
    double maxIvRank = 70.0,
    double maxSpreadPercent = 10.0,
    DateTime? now,
  }) {
    if (ivRank != null && ivRank.isFinite && ivRank > maxIvRank) {
      return null;
    }
    final ref = now ?? DateTime.now();
    final targetType = isBullish ? 'call' : 'put';
    final targetMidDelta = (minDelta + maxDelta) / 2.0;

    OptionInstrument? best;
    double bestScore = double.infinity;

    for (final contract in optionChain) {
      if (contract.type.toLowerCase() != targetType) continue;
      final exp = contract.expirationDate;
      if (exp == null) continue;
      final dte = exp.difference(ref).inDays;
      if (dte < minDte || dte > maxDte) continue;

      final md = contract.optionMarketData;
      if (md == null) continue;
      final delta = (md.delta ?? 0.0).abs();
      if (!delta.isFinite || delta < minDelta || delta > maxDelta) continue;

      final bid = md.bidPrice ?? 0.0;
      final ask = md.askPrice ?? 0.0;
      if (bid <= 0 || ask <= 0 || ask < bid) continue;
      final mid = (bid + ask) / 2.0;
      final spreadPct = mid > 0 ? ((ask - bid) / mid) * 100.0 : 999.0;
      if (spreadPct > maxSpreadPercent) continue;

      final score = (delta - targetMidDelta).abs() + (spreadPct / 100.0);
      if (score < bestScore) {
        bestScore = score;
        best = contract;
      }
    }
    return best;
  }

  /// Builds an approval-gated, Paper-first directional long call or long put
  /// proposal after enforcing blackout, spread, and `maxPremiumRisk` guards.
  static SingleLegOptionEvaluationResult buildDirectionalProposal({
    required String symbol,
    required bool isBullish,
    required List<OptionInstrument> optionChain,
    int contracts = 1,
    double minDelta = 0.35,
    double maxDelta = 0.65,
    int minDte = 14,
    int maxDte = 45,
    double? ivRank,
    double maxIvRank = 70.0,
    double maxSpreadPercent = 10.0,
    double maxPremiumRisk = 1000.0,
    double collarPercent = 0.15,
    bool inEarningsBlackout = false,
    bool inMacroBlackout = false,
    bool isPaperMode = true,
    bool requireApproval = true,
    DateTime? now,
  }) {
    final normalizedSymbol = symbol.trim().toUpperCase();
    if (inEarningsBlackout) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.earningsBlackout,
        reason: 'Blocked by upcoming earnings blackout for $normalizedSymbol.',
        symbol: normalizedSymbol,
        isPaperMode: isPaperMode,
      );
    }
    if (inMacroBlackout) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.macroBlackout,
        reason: 'Blocked by Tier-1 macro event blackout for $normalizedSymbol.',
        symbol: normalizedSymbol,
        isPaperMode: isPaperMode,
      );
    }
    if (contracts <= 0) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.riskGuard,
        reason: 'Contracts must be positive.',
        symbol: normalizedSymbol,
        isPaperMode: isPaperMode,
      );
    }
    if (ivRank != null && ivRank.isFinite && ivRank > maxIvRank) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.riskGuard,
        reason:
            'IV Rank ${ivRank.toStringAsFixed(0)}% exceeds max ${maxIvRank.toStringAsFixed(0)}%.',
        symbol: normalizedSymbol,
        isPaperMode: isPaperMode,
      );
    }

    final selected = selectDirectionalContract(
      optionChain: optionChain,
      isBullish: isBullish,
      minDelta: minDelta,
      maxDelta: maxDelta,
      minDte: minDte,
      maxDte: maxDte,
      ivRank: ivRank,
      maxIvRank: maxIvRank,
      maxSpreadPercent: maxSpreadPercent,
      now: now,
    );
    if (selected == null) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.other,
        reason:
            'No liquid ${isBullish ? 'call' : 'put'} matched Δ$minDelta–$maxDelta, '
            '$minDte–$maxDte DTE, spread ≤${maxSpreadPercent.toStringAsFixed(0)}%.',
        symbol: normalizedSymbol,
        isPaperMode: isPaperMode,
      );
    }

    final md = selected.optionMarketData!;
    final bid = md.bidPrice ?? 0.0;
    final ask = md.askPrice ?? 0.0;
    final collaredPrice = computeCollaredLimitPrice(
      bid: bid,
      ask: ask,
      isBuy: true,
      collarPercent: collarPercent,
    );
    final premiumRisk = collaredPrice * 100.0 * contracts;
    if (premiumRisk > maxPremiumRisk) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.riskGuard,
        reason:
            'Estimated premium risk \$${premiumRisk.toStringAsFixed(0)} exceeds '
            'cap \$${maxPremiumRisk.toStringAsFixed(0)}.',
        symbol: normalizedSymbol,
        isPaperMode: isPaperMode,
      );
    }

    final ref = now ?? DateTime.now();
    final exp = selected.expirationDate!;
    final dte = exp.difference(ref).inDays;
    final strategy = isBullish
        ? SingleLegOptionStrategy.longCall
        : SingleLegOptionStrategy.longPut;
    final proposal = SingleLegOptionProposal(
      symbol: normalizedSymbol,
      strategy: strategy,
      action: SingleLegOptionAction.buyToOpen,
      optionInstrument: selected,
      contracts: contracts,
      strike: selected.strikePrice ?? 0.0,
      expirationDate: exp,
      dte: dte,
      delta: md.delta ?? 0.0,
      ivRank: ivRank,
      bid: bid,
      ask: ask,
      collaredLimitPrice: collaredPrice,
      estimatedPremiumRisk: premiumRisk,
      requiresApproval: isPaperMode ? requireApproval : true,
      isPaperMode: isPaperMode,
      shouldRetryOrder: false,
      rationale:
          '${strategy.label} Δ${(md.delta ?? 0).abs().toStringAsFixed(2)}, '
          '${dte}d DTE, collared limit \$${collaredPrice.toStringAsFixed(2)}.',
    );
    return SingleLegOptionEvaluationResult(
      approved: true,
      proposal: proposal,
      gateCategory: AutoTradeGateCategory.accepted,
      reason: proposal.rationale,
      symbol: normalizedSymbol,
      isPaperMode: isPaperMode,
    );
  }

  /// Converts a [YieldHarvestCandidate] into an approval-gated `SELL_TO_OPEN`
  /// proposal while unconditionally blocking naked short calls and puts.
  static SingleLegOptionEvaluationResult buildYieldProposal({
    required YieldHarvestCandidate candidate,
    required List<InstrumentPosition> equityPositions,
    required List<OptionAggregatePosition> existingOptionPositions,
    required double availableCash,
    double maxSpreadPercent = 10.0,
    double collarPercent = 0.15,
    bool inEarningsBlackout = false,
    bool inMacroBlackout = false,
    bool isPaperMode = true,
    bool requireApproval = true,
    DateTime? exDividendDate,
    double? upcomingDividendAmount,
    DateTime? now,
  }) {
    final symbol = candidate.symbol.trim().toUpperCase();
    if (inEarningsBlackout) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.earningsBlackout,
        reason: 'Blocked by upcoming earnings blackout for $symbol.',
        symbol: symbol,
        isPaperMode: isPaperMode,
      );
    }
    if (inMacroBlackout) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.macroBlackout,
        reason: 'Blocked by Tier-1 macro event blackout for $symbol.',
        symbol: symbol,
        isPaperMode: isPaperMode,
      );
    }

    // Unconditional naked-short guard: verify full share coverage (CC) or
    // cash collateral (CSP) before building any SELL_TO_OPEN proposal.
    final collateral = OptionsYieldHarvestingService.validateYieldOrder(
      symbol: symbol,
      strategy: candidate.strategy,
      contracts: candidate.contracts,
      strike: candidate.strike,
      equityPositions: equityPositions,
      existingOptionPositions: existingOptionPositions,
      availableCash: availableCash,
      expirationDate: candidate.expirationDate,
      exDividendDate: exDividendDate,
      upcomingDividendAmount: upcomingDividendAmount,
      now: now,
    );
    if (!collateral.approved) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.riskGuard,
        reason: 'Naked short blocked: ${collateral.reason}',
        symbol: symbol,
        isPaperMode: isPaperMode,
      );
    }

    final md = candidate.optionInstrument.optionMarketData;
    final bid = md?.bidPrice ?? candidate.premiumPerShare;
    final ask = md?.askPrice ?? candidate.premiumPerShare;
    if (bid <= 0 || ask <= 0 || ask < bid) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.other,
        reason: 'Invalid bid/ask quote for $symbol option.',
        symbol: symbol,
        isPaperMode: isPaperMode,
      );
    }
    final mid = (bid + ask) / 2.0;
    final spreadPct = mid > 0 ? ((ask - bid) / mid) * 100.0 : 999.0;
    if (spreadPct > maxSpreadPercent) {
      return SingleLegOptionEvaluationResult(
        approved: false,
        gateCategory: AutoTradeGateCategory.riskGuard,
        reason:
            'Bid/ask spread ${spreadPct.toStringAsFixed(1)}% exceeds max ${maxSpreadPercent.toStringAsFixed(0)}%.',
        symbol: symbol,
        isPaperMode: isPaperMode,
      );
    }

    final collaredPrice = computeCollaredLimitPrice(
      bid: bid,
      ask: ask,
      isBuy: false,
      collarPercent: collarPercent,
    );
    final strategy = candidate.strategy == YieldStrategyType.coveredCall
        ? SingleLegOptionStrategy.coveredCall
        : SingleLegOptionStrategy.cashSecuredPut;
    final riskBasis = strategy == SingleLegOptionStrategy.cashSecuredPut
        ? candidate.strike * 100.0 * candidate.contracts
        : 0.0;
    final proposal = SingleLegOptionProposal(
      symbol: symbol,
      strategy: strategy,
      action: SingleLegOptionAction.sellToOpen,
      optionInstrument: candidate.optionInstrument,
      contracts: candidate.contracts,
      strike: candidate.strike,
      expirationDate: candidate.expirationDate,
      dte: candidate.dte,
      delta: candidate.delta,
      bid: bid,
      ask: ask,
      collaredLimitPrice: collaredPrice,
      estimatedPremiumRisk: riskBasis,
      requiresApproval: isPaperMode ? requireApproval : true,
      isPaperMode: isPaperMode,
      shouldRetryOrder: false,
      rationale:
          '${strategy.label} Δ${candidate.delta.abs().toStringAsFixed(2)}, '
          '${candidate.dte}d DTE, ${candidate.annualizedYieldPercent.toStringAsFixed(1)}% ann.',
    );
    return SingleLegOptionEvaluationResult(
      approved: true,
      proposal: proposal,
      gateCategory: AutoTradeGateCategory.accepted,
      reason: proposal.rationale,
      symbol: symbol,
      isPaperMode: isPaperMode,
    );
  }

  /// Evaluates automated TP, SL, DTE time-stop, ex-dividend early-assignment,
  /// and 0DTE/1DTE pin-risk exit triggers for an open single-leg option.
  static SingleLegOptionExitDecision evaluateExit({
    required bool isShort,
    required bool isCall,
    required double entryPrice,
    required double currentBid,
    required double currentAsk,
    required double strike,
    required double underlyingPrice,
    required int dte,
    double takeProfitPercent = 50.0,
    double stopLossPercent = 35.0,
    int minExitDte = 3,
    double pinProximityPercent = 1.0,
    double collarPercent = 0.15,
    bool hasExDividendAssignmentRisk = false,
  }) {
    final action = isShort
        ? SingleLegOptionAction.buyToClose
        : SingleLegOptionAction.sellToClose;
    final hasValidQuote = currentBid.isFinite &&
        currentAsk.isFinite &&
        currentBid > 0 &&
        currentAsk > 0 &&
        currentAsk >= currentBid;
    final collaredExitPrice = hasValidQuote
        ? computeCollaredLimitPrice(
            bid: currentBid,
            ask: currentAsk,
            isBuy: isShort,
            collarPercent: collarPercent,
          )
        : 0.0;
    final mid = hasValidQuote ? (currentBid + currentAsk) / 2.0 : 0.0;
    final pnlPct = (hasValidQuote && entryPrice > 0)
        ? ((isShort ? (entryPrice - mid) : (mid - entryPrice)) / entryPrice) *
            100.0
        : 0.0;

    if (isShort && isCall && hasExDividendAssignmentRisk) {
      return SingleLegOptionExitDecision(
        shouldExit: true,
        action: action,
        reason: 'Early assignment risk ahead of ex-dividend date.',
        collaredExitPrice: collaredExitPrice,
        isUrgentPinOrAssignmentRisk: true,
      );
    }

    if (isShort && dte <= 1 && underlyingPrice > 0 && strike > 0) {
      final distPct = ((underlyingPrice - strike).abs() / strike) * 100.0;
      if (distPct <= pinProximityPercent) {
        return SingleLegOptionExitDecision(
          shouldExit: true,
          action: action,
          reason:
              '0DTE/1DTE pin risk: spot within ${distPct.toStringAsFixed(2)}% of strike.',
          collaredExitPrice: collaredExitPrice,
          isUrgentPinOrAssignmentRisk: true,
        );
      }
    }

    if (hasValidQuote && pnlPct >= takeProfitPercent) {
      return SingleLegOptionExitDecision(
        shouldExit: true,
        action: action,
        reason:
            'Take profit triggered (+${pnlPct.toStringAsFixed(1)}% ≥ +${takeProfitPercent.toStringAsFixed(0)}%).',
        collaredExitPrice: collaredExitPrice,
      );
    }

    if (hasValidQuote && pnlPct <= -stopLossPercent) {
      return SingleLegOptionExitDecision(
        shouldExit: true,
        action: action,
        reason:
            'Stop loss triggered (${pnlPct.toStringAsFixed(1)}% ≤ -${stopLossPercent.toStringAsFixed(0)}%).',
        collaredExitPrice: collaredExitPrice,
      );
    }

    if (dte <= minExitDte) {
      return SingleLegOptionExitDecision(
        shouldExit: true,
        action: action,
        reason: 'DTE time-stop triggered (${dte}d ≤ ${minExitDte}d).',
        collaredExitPrice: collaredExitPrice,
      );
    }

    return SingleLegOptionExitDecision(
      shouldExit: false,
      action: action,
      reason: 'Holding (${pnlPct.toStringAsFixed(1)}%, ${dte}d DTE).',
      collaredExitPrice: collaredExitPrice,
    );
  }
}
