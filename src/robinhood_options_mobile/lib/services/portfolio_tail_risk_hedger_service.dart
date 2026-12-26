import 'dart:math' as math;

/// Allowed defined-risk hedging vehicles for Tail-Risk Armor.
enum TailRiskHedgeVehicle {
  none('None'),
  putDebitSpread('Put Debit Spread'),
  inverseEtf('Inverse ETF');

  final String label;
  const TailRiskHedgeVehicle(this.label);
}

/// High-level protection state surfaced in the UI.
enum TailRiskProtectionState {
  standby('Standby'),
  cooldown('Cooldown'),
  hedgeRecommended('Hedge Recommended'),
  inverseFallback('Inverse ETF Fallback'),
  unwindReady('Unwind Ready');

  final String label;
  const TailRiskProtectionState(this.label);
}

/// Market regime snapshot evaluated by [PortfolioTailRiskHedgerService].
enum TailRiskRegime {
  bullLowVol('Bull Low-Vol'),
  neutral('Neutral'),
  bearHighVol('Bear High-Vol');

  final String label;
  const TailRiskRegime(this.label);
}

/// User-configured Tail-Risk Armor hedging parameters.
class TailRiskArmorConfig {
  final bool enabled;

  /// Max aggregate premium spend as a percentage of portfolio equity (0.5%–5.0%).
  final double maxHedgingBudgetPercent;

  /// Fraction of net positive SPY-weighted delta to neutralize (0.0–1.0).
  final double targetDeltaCoverage;

  /// Level 3 options spread approval flag; falls back to inverse ETF when false.
  final bool hasOptionsSpreadApproval;

  /// Minimum cooling-off period between hedge entries/unwinds to avoid whipsaw drag.
  final int hysteresisCooldownMinutes;

  const TailRiskArmorConfig({
    this.enabled = true,
    this.maxHedgingBudgetPercent = 1.5,
    this.targetDeltaCoverage = 0.50,
    this.hasOptionsSpreadApproval = false,
    this.hysteresisCooldownMinutes = 60,
  });

  TailRiskArmorConfig copyWith({
    bool? enabled,
    double? maxHedgingBudgetPercent,
    double? targetDeltaCoverage,
    bool? hasOptionsSpreadApproval,
    int? hysteresisCooldownMinutes,
  }) {
    return TailRiskArmorConfig(
      enabled: enabled ?? this.enabled,
      maxHedgingBudgetPercent:
          maxHedgingBudgetPercent ?? this.maxHedgingBudgetPercent,
      targetDeltaCoverage: targetDeltaCoverage ?? this.targetDeltaCoverage,
      hasOptionsSpreadApproval:
          hasOptionsSpreadApproval ?? this.hasOptionsSpreadApproval,
      hysteresisCooldownMinutes:
          hysteresisCooldownMinutes ?? this.hysteresisCooldownMinutes,
    );
  }

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'maxHedgingBudgetPercent': maxHedgingBudgetPercent,
        'targetDeltaCoverage': targetDeltaCoverage,
        'hasOptionsSpreadApproval': hasOptionsSpreadApproval,
        'hysteresisCooldownMinutes': hysteresisCooldownMinutes,
      };

  factory TailRiskArmorConfig.fromJson(Map<String, dynamic> json) {
    return TailRiskArmorConfig(
      enabled: json['enabled'] as bool? ?? true,
      maxHedgingBudgetPercent:
          (json['maxHedgingBudgetPercent'] as num?)?.toDouble() ?? 1.5,
      targetDeltaCoverage:
          (json['targetDeltaCoverage'] as num?)?.toDouble() ?? 0.50,
      hasOptionsSpreadApproval:
          json['hasOptionsSpreadApproval'] as bool? ?? false,
      hysteresisCooldownMinutes:
          (json['hysteresisCooldownMinutes'] as num?)?.toInt() ?? 60,
    );
  }
}

/// RiskGuard validation outcome for a proposed hedge order.
class HedgeGuardValidation {
  final bool isAllowed;
  final String? rejectionReason;

  const HedgeGuardValidation({
    required this.isAllowed,
    this.rejectionReason,
  });
}

/// Deterministic hedge proposal produced by [PortfolioTailRiskHedgerService].
class TailRiskHedgeProposal {
  final TailRiskProtectionState state;
  final TailRiskHedgeVehicle vehicle;
  final String symbol;
  final int suggestedQuantity;
  final double currentNetDeltaSpy;
  final double targetDeltaOffset;
  final double postHedgeDeltaSpy;
  final double maxBudgetDollars;
  final double estimatedCostDollars;
  final bool isDefinedRisk;
  final bool shouldUnwind;
  final String rationale;

  const TailRiskHedgeProposal({
    required this.state,
    required this.vehicle,
    required this.symbol,
    required this.suggestedQuantity,
    required this.currentNetDeltaSpy,
    required this.targetDeltaOffset,
    required this.postHedgeDeltaSpy,
    required this.maxBudgetDollars,
    required this.estimatedCostDollars,
    required this.isDefinedRisk,
    required this.shouldUnwind,
    required this.rationale,
  });

  bool get hasAction =>
      state == TailRiskProtectionState.hedgeRecommended ||
      state == TailRiskProtectionState.inverseFallback ||
      state == TailRiskProtectionState.unwindReady;
}

/// Pure on-device $O(1)$ portfolio delta-neutral hedging & Tail-Risk Armor engine.
///
/// Guarantees:
/// - Zero network calls or credential access.
/// - Strictly defined-risk hedges (naked short options rejected by [validateHedgeOrder]).
/// - Aggregate hedge spend capped by `maxHedgingBudgetPercent`.
/// - Hysteresis cooldown prevents whipsaw drag near regime boundaries.
class PortfolioTailRiskHedgerService {
  const PortfolioTailRiskHedgerService._();

  /// Evaluates whether a hedge entry or unwind is appropriate for the current portfolio.
  static TailRiskHedgeProposal evaluate({
    required TailRiskArmorConfig config,
    required double portfolioEquity,
    required double netDeltaSpy,
    required TailRiskRegime regime,
    double dealerGex = 0.0,
    bool hasActiveHedge = false,
    double benchmarkSpot = 550.0,
    double inverseEtfPrice = 40.0,
    double spreadDebitEstimate = 250.0,
    double spreadDeltaPerContract = -15.0,
    DateTime? lastActionAt,
    DateTime? now,
  }) {
    final safeEquity =
        portfolioEquity.isFinite && portfolioEquity > 0 ? portfolioEquity : 0.0;
    final safeDelta = netDeltaSpy.isFinite ? netDeltaSpy : 0.0;
    final rawBudgetPct = config.maxHedgingBudgetPercent.isFinite
        ? config.maxHedgingBudgetPercent
        : 1.5;
    final safeBudgetPct = rawBudgetPct.clamp(0.5, 5.0);
    final rawCoverage =
        config.targetDeltaCoverage.isFinite ? config.targetDeltaCoverage : 0.50;
    final safeCoverage = rawCoverage.clamp(0.0, 1.0);
    final maxBudgetDollars = safeEquity * (safeBudgetPct / 100.0);

    if (!config.enabled || safeEquity <= 0) {
      return TailRiskHedgeProposal(
        state: TailRiskProtectionState.standby,
        vehicle: TailRiskHedgeVehicle.none,
        symbol: 'SPY',
        suggestedQuantity: 0,
        currentNetDeltaSpy: safeDelta,
        targetDeltaOffset: 0.0,
        postHedgeDeltaSpy: safeDelta,
        maxBudgetDollars: maxBudgetDollars,
        estimatedCostDollars: 0.0,
        isDefinedRisk: true,
        shouldUnwind: false,
        rationale: !config.enabled
            ? 'Tail-Risk Armor is paused.'
            : 'Requires positive portfolio equity to size hedges.',
      );
    }

    // Hysteresis cooldown check against whipsaw churn.
    final currentTime = now ?? DateTime.now();
    final cooldownMinutes = math.max(0, config.hysteresisCooldownMinutes);
    if (lastActionAt != null && cooldownMinutes > 0) {
      final elapsed = currentTime.difference(lastActionAt).inMinutes;
      if (elapsed >= 0 && elapsed < cooldownMinutes) {
        final remaining = cooldownMinutes - elapsed;
        return TailRiskHedgeProposal(
          state: TailRiskProtectionState.cooldown,
          vehicle: TailRiskHedgeVehicle.none,
          symbol: 'SPY',
          suggestedQuantity: 0,
          currentNetDeltaSpy: safeDelta,
          targetDeltaOffset: 0.0,
          postHedgeDeltaSpy: safeDelta,
          maxBudgetDollars: maxBudgetDollars,
          estimatedCostDollars: 0.0,
          isDefinedRisk: true,
          shouldUnwind: false,
          rationale:
              'Hysteresis cooldown active (${remaining}m remaining) to prevent whipsaw drag.',
        );
      }
    }

    // Regime-driven unwind when market normalizes.
    final isNormalized = regime == TailRiskRegime.bullLowVol && dealerGex >= 0;
    if (hasActiveHedge && isNormalized) {
      return TailRiskHedgeProposal(
        state: TailRiskProtectionState.unwindReady,
        vehicle: TailRiskHedgeVehicle.none,
        symbol: config.hasOptionsSpreadApproval ? 'SPY' : 'SH',
        suggestedQuantity: 0,
        currentNetDeltaSpy: safeDelta,
        targetDeltaOffset: 0.0,
        postHedgeDeltaSpy: safeDelta,
        maxBudgetDollars: maxBudgetDollars,
        estimatedCostDollars: 0.0,
        isDefinedRisk: true,
        shouldUnwind: true,
        rationale:
            'Regime normalized to Bull Low-Vol with positive/neutral GEX; ready to unwind hedges.',
      );
    }

    // Trigger condition: Bear High-Vol OR negative dealer gamma acceleration.
    final shouldHedge = regime == TailRiskRegime.bearHighVol || dealerGex < 0;
    if (!shouldHedge || safeDelta <= 0) {
      return TailRiskHedgeProposal(
        state: TailRiskProtectionState.standby,
        vehicle: TailRiskHedgeVehicle.none,
        symbol: config.hasOptionsSpreadApproval ? 'SPY' : 'SH',
        suggestedQuantity: 0,
        currentNetDeltaSpy: safeDelta,
        targetDeltaOffset: 0.0,
        postHedgeDeltaSpy: safeDelta,
        maxBudgetDollars: maxBudgetDollars,
        estimatedCostDollars: 0.0,
        isDefinedRisk: true,
        shouldUnwind: false,
        rationale: safeDelta <= 0
            ? 'Portfolio net Δ_SPY is already neutral or defensive.'
            : 'Monitoring regime (${regime.label}); no hedge needed.',
      );
    }

    final targetOffset = safeDelta * safeCoverage;

    // Prefer defined-risk put debit spreads when Level 3 approval is enabled.
    if (config.hasOptionsSpreadApproval &&
        spreadDebitEstimate.isFinite &&
        spreadDebitEstimate > 0 &&
        spreadDeltaPerContract.isFinite &&
        spreadDeltaPerContract < 0) {
      final deltaAbs = spreadDeltaPerContract.abs();
      final desiredRatio = targetOffset / deltaAbs;
      final budgetRatio = maxBudgetDollars / spreadDebitEstimate;
      if (desiredRatio.isFinite && budgetRatio.isFinite) {
        final desiredContracts = desiredRatio.ceil();
        final budgetContracts = budgetRatio.floor();
        final contracts = math.min(desiredContracts, budgetContracts);

        if (contracts > 0) {
          final cost = contracts * spreadDebitEstimate;
          final actualOffset = contracts * deltaAbs;
          return TailRiskHedgeProposal(
            state: TailRiskProtectionState.hedgeRecommended,
            vehicle: TailRiskHedgeVehicle.putDebitSpread,
            symbol: 'SPY',
            suggestedQuantity: contracts,
            currentNetDeltaSpy: safeDelta,
            targetDeltaOffset: -actualOffset,
            postHedgeDeltaSpy: safeDelta - actualOffset,
            maxBudgetDollars: maxBudgetDollars,
            estimatedCostDollars: cost,
            isDefinedRisk: true,
            shouldUnwind: false,
            rationale:
                'Bear/negative-GEX regime detected. Defined-risk SPY put debit spread sized within ${safeBudgetPct.toStringAsFixed(1)}% cap.',
          );
        }
      }
    }

    // Fallback to liquid inverse ETF shares (SH = -1x SPY) when spreads unavailable/unapproved.
    final safeInversePrice = inverseEtfPrice.isFinite && inverseEtfPrice > 0
        ? inverseEtfPrice
        : 40.0;
    final safeBenchmarkSpot =
        benchmarkSpot.isFinite && benchmarkSpot > 0 ? benchmarkSpot : 550.0;
    // 1 share of SH offsets roughly (inverseEtfPrice / benchmarkSpot) SPY delta.
    final spyDeltaPerShare = safeInversePrice / safeBenchmarkSpot;
    final desiredShareRatio =
        spyDeltaPerShare > 0 ? targetOffset / spyDeltaPerShare : double.nan;
    final budgetShareRatio = maxBudgetDollars / safeInversePrice;
    final desiredShares =
        desiredShareRatio.isFinite ? desiredShareRatio.ceil() : 0;
    final budgetShares =
        budgetShareRatio.isFinite ? budgetShareRatio.floor() : 0;
    final shares = math.max(0, math.min(desiredShares, budgetShares));
    final cost = shares * safeInversePrice;
    final actualOffset = shares * spyDeltaPerShare;

    return TailRiskHedgeProposal(
      state: shares > 0
          ? TailRiskProtectionState.inverseFallback
          : TailRiskProtectionState.standby,
      vehicle: shares > 0
          ? TailRiskHedgeVehicle.inverseEtf
          : TailRiskHedgeVehicle.none,
      symbol: 'SH',
      suggestedQuantity: shares,
      currentNetDeltaSpy: safeDelta,
      targetDeltaOffset: -actualOffset,
      postHedgeDeltaSpy: safeDelta - actualOffset,
      maxBudgetDollars: maxBudgetDollars,
      estimatedCostDollars: cost,
      isDefinedRisk: true,
      shouldUnwind: false,
      rationale: shares > 0
          ? 'Using liquid inverse ETF (SH) fallback within ${safeBudgetPct.toStringAsFixed(1)}% budget cap.'
          : 'Budget cap (${safeBudgetPct.toStringAsFixed(1)}%) too small for 1 hedge unit.',
    );
  }

  /// RiskGuard enforcement for Tail-Risk Armor hedge proposals.
  ///
  /// Strictly rejects naked short options and any order exceeding [maxBudgetDollars].
  static HedgeGuardValidation validateHedgeOrder({
    required TailRiskHedgeVehicle vehicle,
    required bool isNakedShort,
    required double estimatedCostDollars,
    required double maxBudgetDollars,
  }) {
    if (isNakedShort) {
      return const HedgeGuardValidation(
        isAllowed: false,
        rejectionReason:
            'RiskGuard blocked naked short option hedge. Only defined-risk put debit spreads or inverse ETFs are allowed.',
      );
    }
    if (vehicle == TailRiskHedgeVehicle.none) {
      return const HedgeGuardValidation(
        isAllowed: false,
        rejectionReason: 'No active hedge vehicle selected.',
      );
    }
    if (!estimatedCostDollars.isFinite ||
        !maxBudgetDollars.isFinite ||
        estimatedCostDollars < 0 ||
        maxBudgetDollars <= 0) {
      return const HedgeGuardValidation(
        isAllowed: false,
        rejectionReason: 'Invalid hedge cost or budget limit.',
      );
    }
    if (estimatedCostDollars > maxBudgetDollars + 1e-6) {
      return const HedgeGuardValidation(
        isAllowed: false,
        rejectionReason:
            'Proposed hedge exceeds configured maxHedgingBudgetPercent cap.',
      );
    }
    return const HedgeGuardValidation(isAllowed: true);
  }
}
