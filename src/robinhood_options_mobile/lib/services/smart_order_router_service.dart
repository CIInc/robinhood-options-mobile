import 'dart:math' as math;

/// Order side evaluated by [SmartOrderRouterService].
enum SorOrderSide {
  buy('BUY'),
  sell('SELL'),
  shortSell('SHORT');

  final String label;
  const SorOrderSide(this.label);
}

/// Capabilities and fee/yield schedule for a connected brokerage venue.
class BrokerRoutingProfile {
  final String brokerId;
  final String brokerLabel;
  final double availableCash;
  final double marginBuyingPower;

  /// Annualized margin interest rate (e.g., 5.75 = 5.75% APR).
  final double marginAprPercent;

  /// Annualized yield earned on uninvested sweep cash (e.g., 4.0 = 4.00% APR).
  final double cashYieldAprPercent;

  /// Annualized short borrow fee rate (e.g., 1.5 = 1.50% APR).
  final double borrowFeeAprPercent;

  /// Flat estimated commission/regulatory fee per order.
  final double estimatedCommission;

  final bool isAuthenticated;
  final bool supportsShorting;

  const BrokerRoutingProfile({
    required this.brokerId,
    required this.brokerLabel,
    required this.availableCash,
    required this.marginBuyingPower,
    this.marginAprPercent = 0.0,
    this.cashYieldAprPercent = 0.0,
    this.borrowFeeAprPercent = 0.0,
    this.estimatedCommission = 0.0,
    this.isAuthenticated = true,
    this.supportsShorting = true,
  });
}

/// Proposed order request scored across connected brokerages.
class SorOrderRequest {
  final String symbol;
  final SorOrderSide side;
  final double notionalValue;
  final int holdingDays;
  final bool requiresMargin;

  /// Authoritative `liveAccountPin` broker ID override when configured.
  final String? pinnedBrokerId;

  const SorOrderRequest({
    required this.symbol,
    required this.side,
    required this.notionalValue,
    this.holdingDays = 30,
    this.requiresMargin = false,
    this.pinnedBrokerId,
  });
}

/// Per-broker scoring breakdown produced by [SmartOrderRouterService.route].
class SorBrokerScore {
  final BrokerRoutingProfile profile;
  final bool isEligible;
  final String? disqualificationReason;

  /// Net estimated cost over `holdingDays` (positive = cost, negative = net yield).
  final double holdingPeriodNetCost;

  /// Annualized net cost equivalent in dollars.
  final double annualizedNetCost;

  final double marginPortion;
  final double effectiveBorrowApr;

  const SorBrokerScore({
    required this.profile,
    required this.isEligible,
    this.disqualificationReason,
    required this.holdingPeriodNetCost,
    required this.annualizedNetCost,
    required this.marginPortion,
    required this.effectiveBorrowApr,
  });
}

/// Final routing recommendation from [SmartOrderRouterService.route].
class SorRoutingDecision {
  final SorOrderRequest request;
  final List<SorBrokerScore> rankedScores;
  final SorBrokerScore? recommended;
  final bool isPinnedOverride;
  final double holdingPeriodSavingsDollars;
  final double annualizedSavingsDollars;
  final String rationale;

  const SorRoutingDecision({
    required this.request,
    required this.rankedScores,
    required this.recommended,
    required this.isPinnedOverride,
    required this.holdingPeriodSavingsDollars,
    required this.annualizedSavingsDollars,
    required this.rationale,
  });
}

/// Deterministic on-device Smart Order Routing (SOR) & cross-broker
/// margin/borrow/cash-yield optimizer.
///
/// Honors authoritative `liveAccountPin` ([SorOrderRequest.pinnedBrokerId])
/// precedence over pure cost optimization. Zero network calls.
class SmartOrderRouterService {
  const SmartOrderRouterService._();

  /// Convenience wrapper selecting the lowest-cost authenticated venue for
  /// a statistical-arbitrage **short leg** based on borrow fee APR, margin APR,
  /// and shorting support.
  static SorRoutingDecision recommendShortLegBroker({
    required String symbol,
    required double notionalValue,
    required List<BrokerRoutingProfile> brokers,
    int holdingDays = 10,
    String? pinnedBrokerId,
  }) {
    return route(
      request: SorOrderRequest(
        symbol: symbol,
        side: SorOrderSide.shortSell,
        notionalValue: notionalValue,
        holdingDays: holdingDays,
        requiresMargin: true,
        pinnedBrokerId: pinnedBrokerId,
      ),
      brokers: brokers,
    );
  }

  static SorRoutingDecision route({
    required SorOrderRequest request,
    required List<BrokerRoutingProfile> brokers,
  }) {
    final notional = request.notionalValue.isFinite && request.notionalValue > 0
        ? request.notionalValue
        : 0.0;
    final days = math.max(1, request.holdingDays);
    final yearFraction = days / 365.0;

    final scores = <SorBrokerScore>[];
    for (final b in brokers) {
      if (!b.isAuthenticated) {
        scores.add(
          SorBrokerScore(
            profile: b,
            isEligible: false,
            disqualificationReason: 'Not authenticated',
            holdingPeriodNetCost: double.infinity,
            annualizedNetCost: double.infinity,
            marginPortion: 0.0,
            effectiveBorrowApr: 0.0,
          ),
        );
        continue;
      }

      if (request.side == SorOrderSide.shortSell && !b.supportsShorting) {
        scores.add(
          SorBrokerScore(
            profile: b,
            isEligible: false,
            disqualificationReason: 'Shorting unsupported',
            holdingPeriodNetCost: double.infinity,
            annualizedNetCost: double.infinity,
            marginPortion: 0.0,
            effectiveBorrowApr: 0.0,
          ),
        );
        continue;
      }

      final safeCash = b.availableCash.isFinite && b.availableCash > 0
          ? b.availableCash
          : 0.0;
      final safeBp = b.marginBuyingPower.isFinite && b.marginBuyingPower > 0
          ? b.marginBuyingPower
          : safeCash;

      if (request.side != SorOrderSide.sell && notional > safeBp + 1e-6) {
        scores.add(
          SorBrokerScore(
            profile: b,
            isEligible: false,
            disqualificationReason: 'Insufficient buying power',
            holdingPeriodNetCost: double.infinity,
            annualizedNetCost: double.infinity,
            marginPortion: 0.0,
            effectiveBorrowApr: 0.0,
          ),
        );
        continue;
      }

      final marginApr = b.marginAprPercent.isFinite
          ? b.marginAprPercent.clamp(0.0, 50.0)
          : 0.0;
      final cashYieldApr = b.cashYieldAprPercent.isFinite
          ? b.cashYieldAprPercent.clamp(0.0, 25.0)
          : 0.0;
      final borrowApr = b.borrowFeeAprPercent.isFinite
          ? b.borrowFeeAprPercent.clamp(0.0, 200.0)
          : 0.0;
      final commission =
          b.estimatedCommission.isFinite && b.estimatedCommission >= 0
              ? b.estimatedCommission
              : 0.0;

      double marginPortion = 0.0;
      double annualFinancingCost = 0.0;

      if (request.side == SorOrderSide.shortSell) {
        // Shorting pays borrow fee while cash proceeds remain uninvested.
        annualFinancingCost = notional * (borrowApr / 100.0);
      } else if (request.side == SorOrderSide.buy) {
        if (request.requiresMargin) {
          marginPortion = notional;
        } else {
          marginPortion = math.max(0.0, notional - safeCash);
        }
        final remainingCash =
            math.max(0.0, safeCash - (notional - marginPortion));
        final marginCost = marginPortion * (marginApr / 100.0);
        final idleCashYield = remainingCash * (cashYieldApr / 100.0);
        annualFinancingCost = marginCost - idleCashYield;
      } else {
        // Selling raises cash earning broker's sweep yield.
        annualFinancingCost = -(safeCash + notional) * (cashYieldApr / 100.0);
      }

      final holdingCost = (annualFinancingCost * yearFraction) + commission;
      final annualizedCost = annualFinancingCost + commission;

      scores.add(
        SorBrokerScore(
          profile: b,
          isEligible: true,
          holdingPeriodNetCost: holdingCost,
          annualizedNetCost: annualizedCost,
          marginPortion: marginPortion,
          effectiveBorrowApr:
              request.side == SorOrderSide.shortSell ? borrowApr : marginApr,
        ),
      );
    }

    // Sort eligible venues by lowest holding-period net cost first.
    scores.sort((a, b) {
      if (a.isEligible != b.isEligible) return a.isEligible ? -1 : 1;
      return a.holdingPeriodNetCost.compareTo(b.holdingPeriodNetCost);
    });

    final eligible = scores.where((s) => s.isEligible).toList();
    if (eligible.isEmpty) {
      return SorRoutingDecision(
        request: request,
        rankedScores: scores,
        recommended: null,
        isPinnedOverride: false,
        holdingPeriodSavingsDollars: 0.0,
        annualizedSavingsDollars: 0.0,
        rationale: 'No eligible authenticated brokerage available for routing.',
      );
    }

    final best = eligible.first;
    final runnerUp = eligible.length >= 2 ? eligible[1] : null;
    final pinId = request.pinnedBrokerId?.trim();
    if (pinId != null && pinId.isNotEmpty) {
      final pinned =
          eligible.where((s) => s.profile.brokerId == pinId).toList();
      if (pinned.isNotEmpty) {
        final chosen = pinned.first;
        final isOverride = chosen.profile.brokerId != best.profile.brokerId;
        return SorRoutingDecision(
          request: request,
          rankedScores: scores,
          recommended: chosen,
          isPinnedOverride: isOverride,
          holdingPeriodSavingsDollars: 0.0,
          annualizedSavingsDollars: 0.0,
          rationale: isOverride
              ? 'Authoritative liveAccountPin routed to ${chosen.profile.brokerLabel} (cost-optimal venue: ${best.profile.brokerLabel}).'
              : 'Pinned venue ${chosen.profile.brokerLabel} is also the lowest-cost route.',
        );
      }
    }

    final holdingSavings = runnerUp != null
        ? math.max(
            0.0, runnerUp.holdingPeriodNetCost - best.holdingPeriodNetCost)
        : 0.0;
    final annualSavings = runnerUp != null
        ? math.max(0.0, runnerUp.annualizedNetCost - best.annualizedNetCost)
        : 0.0;

    return SorRoutingDecision(
      request: request,
      rankedScores: scores,
      recommended: best,
      isPinnedOverride: false,
      holdingPeriodSavingsDollars: holdingSavings,
      annualizedSavingsDollars: annualSavings,
      rationale: runnerUp != null
          ? '${best.profile.brokerLabel} beats ${runnerUp.profile.brokerLabel} on net margin/borrow/yield cost.'
          : 'Single eligible brokerage: ${best.profile.brokerLabel}.',
    );
  }
}
