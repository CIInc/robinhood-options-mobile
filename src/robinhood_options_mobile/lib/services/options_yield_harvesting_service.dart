import 'dart:math' as math;

import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_defense_models.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';

enum YieldStrategyType {
  coveredCall('Covered Call'),
  cashSecuredPut('Cash-Secured Put');

  final String label;
  const YieldStrategyType(this.label);
}

class YieldHarvestCandidate {
  final String symbol;
  final YieldStrategyType strategy;
  final OptionInstrument optionInstrument;
  final int contracts;
  final double strike;
  final DateTime expirationDate;
  final int dte;
  final double delta;
  final double premiumPerShare;
  final double annualizedYieldPercent;
  final String rationale;

  const YieldHarvestCandidate({
    required this.symbol,
    required this.strategy,
    required this.optionInstrument,
    required this.contracts,
    required this.strike,
    required this.expirationDate,
    required this.dte,
    required this.delta,
    required this.premiumPerShare,
    required this.annualizedYieldPercent,
    required this.rationale,
  });

  double get totalPremium => premiumPerShare * 100.0 * contracts;
}

class YieldValidationResult {
  final bool approved;
  final String reason;
  final double availableShares;
  final double requiredShares;
  final double availableCash;
  final double requiredCash;
  final bool hasExDividendRisk;

  const YieldValidationResult({
    required this.approved,
    required this.reason,
    this.availableShares = 0,
    this.requiredShares = 0,
    this.availableCash = 0,
    this.requiredCash = 0,
    this.hasExDividendRisk = false,
  });
}

class YieldDefenseTrigger {
  final String symbol;
  final OptionAggregatePosition position;
  final OptionInstrument optionInstrument;
  final OptionDefensePlaybook playbook;
  final bool requiresRoll;
  final String reason;

  const YieldDefenseTrigger({
    required this.symbol,
    required this.position,
    required this.optionInstrument,
    required this.playbook,
    required this.requiresRoll,
    required this.reason,
  });
}

class OptionsYieldHarvestingService {
  /// Validates defined-risk inventory and cash collateral before writing a
  /// Covered Call or Cash-Secured Put.
  static YieldValidationResult validateYieldOrder({
    required String symbol,
    required YieldStrategyType strategy,
    required int contracts,
    required double strike,
    required List<InstrumentPosition> equityPositions,
    required List<OptionAggregatePosition> existingOptionPositions,
    required double availableCash,
    DateTime? expirationDate,
    DateTime? exDividendDate,
    double? upcomingDividendAmount,
    double? optionExtrinsicValue,
    DateTime? now,
  }) {
    if (contracts <= 0 || strike <= 0) {
      return const YieldValidationResult(
        approved: false,
        reason: 'Contracts and strike price must be positive.',
      );
    }

    final targetSymbol = symbol.trim().toUpperCase();
    final ref = now ?? DateTime.now();

    if (strategy == YieldStrategyType.coveredCall) {
      double heldShares = 0.0;
      for (final pos in equityPositions) {
        final posSym = pos.instrumentObj?.symbol.trim().toUpperCase() ?? '';
        if (posSym == targetSymbol && (pos.quantity ?? 0) > 0) {
          heldShares += pos.quantity!;
        }
      }

      double encumberedShares = 0.0;
      for (final opt in existingOptionPositions) {
        if (opt.symbol.trim().toUpperCase() != targetSymbol) continue;
        final isShort = opt.direction == 'credit' ||
            (opt.legs.isNotEmpty && opt.legs.first.positionType == 'short');
        final isCall = opt.legs.any(
              (l) => l.optionType.toLowerCase() == 'call',
            ) ||
            (opt.optionInstrument?.type.toLowerCase() == 'call');
        if (isShort && isCall) {
          encumberedShares += (opt.quantity ?? 0).abs() * 100.0;
        }
      }

      final uncoveredShares = math.max(0.0, heldShares - encumberedShares);
      final requiredShares = contracts * 100.0;
      if (uncoveredShares < requiredShares) {
        return YieldValidationResult(
          approved: false,
          reason: 'Naked call blocked: $targetSymbol has '
              '${uncoveredShares.toStringAsFixed(0)} uncovered shares '
              '(need ${requiredShares.toStringAsFixed(0)}).',
          availableShares: uncoveredShares,
          requiredShares: requiredShares,
          availableCash: availableCash,
        );
      }

      var exDivRisk = false;
      if (exDividendDate != null &&
          expirationDate != null &&
          !exDividendDate.isBefore(ref) &&
          !exDividendDate.isAfter(expirationDate)) {
        final div = upcomingDividendAmount ?? 0.0;
        final extrinsic = optionExtrinsicValue ?? double.infinity;
        if (div > 0 && extrinsic <= div * 1.25) {
          exDivRisk = true;
        }
      }

      return YieldValidationResult(
        approved: true,
        reason: exDivRisk
            ? 'Covered call backed by ${uncoveredShares.toStringAsFixed(0)} shares '
                '(pre-dividend early assignment warning).'
            : 'Covered call backed by ${uncoveredShares.toStringAsFixed(0)} uncovered shares.',
        availableShares: uncoveredShares,
        requiredShares: requiredShares,
        availableCash: availableCash,
        hasExDividendRisk: exDivRisk,
      );
    }

    // Cash-Secured Put (CSP): 100% cash collateral required.
    final requiredCash = strike * 100.0 * contracts;
    if (availableCash < requiredCash) {
      return YieldValidationResult(
        approved: false,
        reason: 'Insufficient cash collateral for $targetSymbol CSP: '
            'need \$${requiredCash.toStringAsFixed(2)}, '
            'available \$${availableCash.toStringAsFixed(2)}.',
        availableCash: availableCash,
        requiredCash: requiredCash,
      );
    }

    return YieldValidationResult(
      approved: true,
      reason:
          'CSP fully collateralized by \$${requiredCash.toStringAsFixed(2)} cash.',
      availableCash: availableCash,
      requiredCash: requiredCash,
    );
  }

  /// Scans option chain candidates for Systematic Covered Calls on overbought
  /// equity holdings with >= 100 uncovered shares.
  static List<YieldHarvestCandidate> scanCoveredCallCandidates({
    required String symbol,
    required double spotPrice,
    required List<OptionInstrument> optionChain,
    required List<InstrumentPosition> equityPositions,
    required List<OptionAggregatePosition> existingOptionPositions,
    double? rsi,
    bool upperBollingerTouch = false,
    double minDelta = 0.20,
    double maxDelta = 0.30,
    int minDte = 21,
    int maxDte = 45,
    double minAnnualizedYieldPercent = 12.0,
    DateTime? now,
  }) {
    if (spotPrice <= 0) return const [];
    final isOverbought = (rsi != null && rsi > 70.0) || upperBollingerTouch;
    if (!isOverbought) return const [];

    final ref = now ?? DateTime.now();
    final baseCheck = validateYieldOrder(
      symbol: symbol,
      strategy: YieldStrategyType.coveredCall,
      contracts: 1,
      strike: spotPrice,
      equityPositions: equityPositions,
      existingOptionPositions: existingOptionPositions,
      availableCash: 0,
      now: ref,
    );
    if (!baseCheck.approved) return const [];
    final maxContracts = (baseCheck.availableShares ~/ 100);
    if (maxContracts <= 0) return const [];

    final candidates = <YieldHarvestCandidate>[];
    for (final opt in optionChain) {
      if (opt.type.toLowerCase() != 'call') continue;
      final strike = opt.strikePrice ?? 0.0;
      if (strike <= spotPrice || opt.expirationDate == null) continue;
      final dte = opt.expirationDate!.difference(ref).inDays;
      if (dte < minDte || dte > maxDte || dte <= 0) continue;

      final delta = (opt.optionMarketData?.delta ?? 0.0).abs();
      if (delta < minDelta || delta > maxDelta) continue;

      final prem = opt.optionMarketData?.bidPrice ??
          opt.optionMarketData?.markPrice ??
          0.0;
      if (prem <= 0) continue;

      final annualizedYield = (prem / spotPrice) * (365.0 / dte) * 100.0;
      if (annualizedYield < minAnnualizedYieldPercent) continue;

      candidates.add(
        YieldHarvestCandidate(
          symbol: symbol.trim().toUpperCase(),
          strategy: YieldStrategyType.coveredCall,
          optionInstrument: opt,
          contracts: maxContracts,
          strike: strike,
          expirationDate: opt.expirationDate!,
          dte: dte,
          delta: delta,
          premiumPerShare: prem,
          annualizedYieldPercent: annualizedYield,
          rationale:
              'Overbought (${rsi != null ? "RSI ${rsi.toStringAsFixed(1)}" : "Upper BB"}) · '
              'Δ${delta.toStringAsFixed(2)} · ${dte}d · '
              '${annualizedYield.toStringAsFixed(1)}% ann.',
        ),
      );
    }

    candidates.sort(
      (a, b) => b.annualizedYieldPercent.compareTo(a.annualizedYieldPercent),
    );
    return candidates;
  }

  /// Scans option chain candidates for Systematic Cash-Secured Puts at key
  /// support/pivot levels when 100% cash collateral is available.
  static List<YieldHarvestCandidate> scanCashSecuredPutCandidates({
    required String symbol,
    required double spotPrice,
    required double supportOrPivotPrice,
    required double availableCash,
    required List<OptionInstrument> optionChain,
    bool qualifiedBuySetup = true,
    double minDelta = 0.20,
    double maxDelta = 0.30,
    int minDte = 21,
    int maxDte = 45,
    double minAnnualizedYieldPercent = 12.0,
    DateTime? now,
  }) {
    if (!qualifiedBuySetup || spotPrice <= 0 || supportOrPivotPrice <= 0) {
      return const [];
    }

    final ref = now ?? DateTime.now();
    final candidates = <YieldHarvestCandidate>[];
    for (final opt in optionChain) {
      if (opt.type.toLowerCase() != 'put') continue;
      final strike = opt.strikePrice ?? 0.0;
      if (strike <= 0 ||
          strike >= spotPrice ||
          strike > supportOrPivotPrice * 1.01 ||
          opt.expirationDate == null) {
        continue;
      }

      final dte = opt.expirationDate!.difference(ref).inDays;
      if (dte < minDte || dte > maxDte || dte <= 0) continue;

      final absDelta = (opt.optionMarketData?.delta ?? 0.0).abs();
      if (absDelta < minDelta || absDelta > maxDelta) continue;

      final check = validateYieldOrder(
        symbol: symbol,
        strategy: YieldStrategyType.cashSecuredPut,
        contracts: 1,
        strike: strike,
        equityPositions: const [],
        existingOptionPositions: const [],
        availableCash: availableCash,
        now: ref,
      );
      if (!check.approved) continue;

      final prem = opt.optionMarketData?.bidPrice ??
          opt.optionMarketData?.markPrice ??
          0.0;
      if (prem <= 0) continue;

      final annualizedYield = (prem / strike) * (365.0 / dte) * 100.0;
      if (annualizedYield < minAnnualizedYieldPercent) continue;

      candidates.add(
        YieldHarvestCandidate(
          symbol: symbol.trim().toUpperCase(),
          strategy: YieldStrategyType.cashSecuredPut,
          optionInstrument: opt,
          contracts: 1,
          strike: strike,
          expirationDate: opt.expirationDate!,
          dte: dte,
          delta: absDelta,
          premiumPerShare: prem,
          annualizedYieldPercent: annualizedYield,
          rationale: 'Support \$${supportOrPivotPrice.toStringAsFixed(2)} · '
              'Δ${absDelta.toStringAsFixed(2)} · ${dte}d · '
              '${annualizedYield.toStringAsFixed(1)}% ann.',
        ),
      );
    }

    candidates.sort(
      (a, b) => b.annualizedYieldPercent.compareTo(a.annualizedYieldPercent),
    );
    return candidates;
  }

  /// Evaluates open short option positions for automated roll triggers
  /// (|delta| >= 0.50 or DTE <= 7) and integrates with [OptionDefensePlaybook].
  static List<YieldDefenseTrigger> evaluateDefensiveRollTriggers({
    required List<OptionAggregatePosition> optionPositions,
    double rollDeltaThreshold = 0.50,
    int rollDteThreshold = 7,
    double? availableBuyingPower,
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final triggers = <YieldDefenseTrigger>[];

    for (final pos in optionPositions) {
      final isShort = pos.direction == 'credit' ||
          (pos.legs.isNotEmpty && pos.legs.first.positionType == 'short');
      final inst = pos.optionInstrument;
      if (!isShort || inst == null) continue;

      final absDelta = (inst.optionMarketData?.delta ?? 0.0).abs();
      final dte = inst.expirationDate != null
          ? inst.expirationDate!.difference(ref).inDays
          : 0;
      final requiresRoll =
          absDelta >= rollDeltaThreshold || dte <= rollDteThreshold;

      final playbook = OptionDefensePlaybook.analyze(
        position: pos,
        optionInstrument: inst,
        availableBuyingPower: availableBuyingPower,
        now: ref,
      );

      final reasons = <String>[];
      if (absDelta >= rollDeltaThreshold) {
        reasons.add(
            '|Δ| ${absDelta.toStringAsFixed(2)} >= ${rollDeltaThreshold.toStringAsFixed(2)}');
      }
      if (dte <= rollDteThreshold) {
        reasons.add('${dte}d DTE <= ${rollDteThreshold}d');
      }

      triggers.add(
        YieldDefenseTrigger(
          symbol: pos.symbol.toUpperCase(),
          position: pos,
          optionInstrument: inst,
          playbook: playbook,
          requiresRoll: requiresRoll,
          reason: reasons.isNotEmpty
              ? reasons.join(' · ')
              : 'Short leg within safe parameters',
        ),
      );
    }

    triggers.sort((a, b) {
      if (a.requiresRoll != b.requiresRoll) {
        return a.requiresRoll ? -1 : 1;
      }
      return b.playbook.threat.level.index
          .compareTo(a.playbook.threat.level.index);
    });
    return triggers;
  }
}
