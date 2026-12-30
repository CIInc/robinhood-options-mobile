import 'dart:math' as math;

/// Lifecycle status of an options wheel / roll campaign.
enum OptionCampaignStatus {
  open,
  closed,
}

/// High-level wheel cycle phase derived from campaign events and open legs.
enum OptionCampaignPhase {
  csp,
  assigned,
  coveredCall,
  rolled,
  closed,
  other,
}

extension OptionCampaignPhaseLabel on OptionCampaignPhase {
  String get label {
    switch (this) {
      case OptionCampaignPhase.csp:
        return 'CSP';
      case OptionCampaignPhase.assigned:
        return 'Assigned';
      case OptionCampaignPhase.coveredCall:
        return 'Covered Call';
      case OptionCampaignPhase.rolled:
        return 'Rolled';
      case OptionCampaignPhase.closed:
        return 'Closed';
      case OptionCampaignPhase.other:
        return 'Options';
    }
  }
}

/// Optional live brokerage holding used as an estimated opening lot when
/// covered calls are sold on shares purchased before order history begins.
class OptionCampaignOpeningLot {
  final double shares;
  final double averageCost;

  const OptionCampaignOpeningLot({
    required this.shares,
    required this.averageCost,
  });
}

/// Type of ledger event chained inside an [OptionCampaign].
enum OptionCampaignEventType {
  stockBuy,
  stockSell,
  cspOpen,
  cspClose,
  cspAssignment,
  ccOpen,
  ccClose,
  ccAssignment,
  optionRoll,
  otherOptionCredit,
  otherOptionDebit,
  dividend,
}

/// A single chronological cash-flow or share event linked to a campaign.
class OptionCampaignEvent {
  final String id;
  final DateTime timestamp;
  final OptionCampaignEventType type;
  final String label;

  /// Signed cash flow from the trader's perspective:
  /// positive for credits/sales/dividends, negative for debits/purchases.
  final double cashFlow;

  /// Signed share change (+100 on CSP assignment/buy, -100 on CC assignment/sell).
  final double shareDelta;

  /// Relevant option strike price, when applicable.
  final double? optionStrike;

  /// Relevant option expiration date, when applicable.
  final DateTime? expirationDate;

  /// Contract or share quantity associated with the event.
  final double quantity;

  /// Whether this event represents a multi-leg roll order.
  final bool isRoll;

  const OptionCampaignEvent({
    required this.id,
    required this.timestamp,
    required this.type,
    required this.label,
    required this.cashFlow,
    this.shareDelta = 0.0,
    this.optionStrike,
    this.expirationDate,
    this.quantity = 0.0,
    this.isRoll = false,
  });

  bool get isCredit => cashFlow >= 0;

  bool get isOptionEvent =>
      type == OptionCampaignEventType.cspOpen ||
      type == OptionCampaignEventType.cspClose ||
      type == OptionCampaignEventType.cspAssignment ||
      type == OptionCampaignEventType.ccOpen ||
      type == OptionCampaignEventType.ccClose ||
      type == OptionCampaignEventType.ccAssignment ||
      type == OptionCampaignEventType.optionRoll ||
      type == OptionCampaignEventType.otherOptionCredit ||
      type == OptionCampaignEventType.otherOptionDebit;

  /// True for short-premium wheel / roll events (CSPs, CCs, assignments, rolls).
  bool get isWheelEvent =>
      type == OptionCampaignEventType.cspOpen ||
      type == OptionCampaignEventType.cspClose ||
      type == OptionCampaignEventType.cspAssignment ||
      type == OptionCampaignEventType.ccOpen ||
      type == OptionCampaignEventType.ccClose ||
      type == OptionCampaignEventType.ccAssignment ||
      type == OptionCampaignEventType.optionRoll;
}

/// Chained stock lots, CSPs, covered calls, rolls, and dividends for one
/// underlying ticker lifecycle.
class OptionCampaign {
  final String id;
  final String symbol;
  final OptionCampaignStatus status;
  final DateTime startedAt;
  final DateTime? closedAt;

  /// Current shares held in this campaign (0 when closed or CSP-only).
  final double shareCount;

  /// Gross cost basis of currently held shares (before option/dividend offsets).
  final double grossStockBasis;

  /// Cumulative signed net option premium collected (+ credit, - debit).
  final double netOptionPremium;

  /// Cumulative paid/reinvested dividends credited during the campaign.
  final double netDividendCredits;

  /// Net credit/debit attributed specifically to roll orders.
  final double totalRollCreditsDebits;

  /// Count of roll events chained in this campaign.
  final int rollCount;

  /// Open short put collateral required (strike * 100 * open CSP contracts).
  final double openShortPutCollateral;

  /// Open short put contract count.
  final double openShortPutContracts;

  /// Open short call contract count.
  final double openShortCallContracts;

  /// Weighted average strike of open short puts (if any).
  final double? openShortPutStrike;

  /// Cumulative realized cash profit/loss from stock sales + options + dividends
  /// for closed campaigns.
  final double realizedCampaignPnl;

  /// Total peak capital deployed (stock basis or short put collateral) used as
  /// the denominator for annualized campaign yield.
  final double capitalAtRisk;

  /// Reference date used to compute [durationDays] for open campaigns.
  final DateTime referenceDate;

  /// Nearest days-to-expiration across currently open short option legs.
  final int? nearestOpenShortLegDte;

  /// True when an opening stock lot was seeded from live brokerage holdings
  /// because pre-history share purchases were absent from order history.
  final bool hasSeededOpeningLot;

  /// Chronologically ordered events chained into this campaign.
  final List<OptionCampaignEvent> events;

  const OptionCampaign({
    required this.id,
    required this.symbol,
    required this.status,
    required this.startedAt,
    this.closedAt,
    required this.shareCount,
    required this.grossStockBasis,
    required this.netOptionPremium,
    required this.netDividendCredits,
    required this.totalRollCreditsDebits,
    required this.rollCount,
    required this.openShortPutCollateral,
    required this.openShortPutContracts,
    required this.openShortCallContracts,
    this.openShortPutStrike,
    required this.realizedCampaignPnl,
    required this.capitalAtRisk,
    required this.referenceDate,
    this.nearestOpenShortLegDte,
    this.hasSeededOpeningLot = false,
    required this.events,
  });

  bool get isOpen => status == OptionCampaignStatus.open;

  /// True when the campaign spans fewer than 7 days (annualization caveat).
  bool get isShortDuration => durationDays < 7;

  /// Current wheel cycle phase for compact UI badges.
  OptionCampaignPhase get phase {
    if (!isOpen) return OptionCampaignPhase.closed;
    if (openShortCallContracts > 0) return OptionCampaignPhase.coveredCall;
    if (openShortPutContracts > 0) {
      return rollCount > 0
          ? OptionCampaignPhase.rolled
          : OptionCampaignPhase.csp;
    }
    if (shareCount > 0 &&
        events.any((e) => e.type == OptionCampaignEventType.cspAssignment)) {
      return OptionCampaignPhase.assigned;
    }
    if (rollCount > 0) return OptionCampaignPhase.rolled;
    return OptionCampaignPhase.other;
  }

  /// True when this campaign contains at least one CSP, covered call,
  /// assignment, or roll event (excludes pure buy-and-hold stocks and
  /// standalone directional long options).
  bool get isWheelCampaign => events.any((e) => e.isWheelEvent);

  /// Combined option premium + dividend credits collected in this campaign.
  double get totalCreditsCollected => netOptionPremium + netDividendCredits;

  /// Analytical adjusted remaining cost basis after option and dividend offsets.
  /// This is NOT IRS Form 8949 tax cost basis.
  double get effectiveAdjustedCostBasis =>
      grossStockBasis - totalCreditsCollected;

  /// Analytical effective adjusted breakeven per share:
  /// - When open short puts exist without a covering 100-share lot per put:
  ///   avgStrike - (credits / (puts * 100)).
  /// - When shares are held: (grossStockBasis - totalCreditsCollected) / shares.
  /// - Otherwise null.
  double? get effectiveAdjustedBreakeven {
    if (openShortPutContracts > 0 &&
        openShortPutStrike != null &&
        shareCount < openShortPutContracts * 100.0) {
      final contractsShares = openShortPutContracts * 100.0;
      return openShortPutStrike! - (totalCreditsCollected / contractsShares);
    }
    if (shareCount > 0) {
      return effectiveAdjustedCostBasis / shareCount;
    }
    return null;
  }

  /// Timestamp of the first wheel option event (CSP, CC, assignment, or roll),
  /// when present.
  DateTime? get firstWheelEventAt {
    for (final e in events) {
      if (e.isWheelEvent) return e.timestamp;
    }
    return null;
  }

  /// Elapsed days from the start of wheel activity (or [startedAt] if none).
  int get wheelDurationDays {
    final start = firstWheelEventAt ?? startedAt;
    final end = closedAt ?? referenceDate;
    return math.max(1, end.difference(start).inDays);
  }

  /// Gross (unadjusted) average cost per share for held shares, if any.
  double? get grossAverageCostPerShare =>
      shareCount > 0 ? grossStockBasis / shareCount : null;

  /// Capital currently exposed in this open cycle (stock basis + CSP collateral).
  /// Always 0 for closed campaigns.
  double get openCycleRisk =>
      isOpen ? (math.max(0.0, grossStockBasis) + openShortPutCollateral) : 0.0;

  /// Elapsed campaign days (minimum 1 day to avoid divide-by-zero).
  int get durationDays {
    final end = closedAt ?? referenceDate;
    return math.max(1, end.difference(startedAt).inDays);
  }

  /// Cumulative credit return percentage on [capitalAtRisk].
  double? get cumulativeReturnPct {
    if (capitalAtRisk <= 0 || !capitalAtRisk.isFinite) return null;
    final pct = (totalCreditsCollected / capitalAtRisk) * 100;
    return pct.isFinite ? pct : null;
  }

  /// Annualized campaign yield percentage based on [capitalAtRisk].
  /// Returns null when [capitalAtRisk] is zero or non-finite.
  double? get annualizedCampaignYield {
    if (capitalAtRisk <= 0 || !capitalAtRisk.isFinite) return null;
    final yieldPct =
        (totalCreditsCollected / capitalAtRisk) * (365.0 / durationDays) * 100;
    return yieldPct.isFinite ? yieldPct : null;
  }

  /// Annualized yield guarded against ultra-short (< 7 day) distortion.
  double? get safeAnnualizedYield =>
      isShortDuration ? null : annualizedCampaignYield;
}

/// Portfolio-level aggregate metrics across a list of [OptionCampaign]s.
class OptionCampaignSummary {
  final int openCount;
  final int closedCount;
  final double totalNetPremium;
  final double totalDividendCredits;
  final double totalOpenCycleRisk;
  final double totalRealizedPnl;
  final double? weightedAnnualizedYield;

  const OptionCampaignSummary({
    required this.openCount,
    required this.closedCount,
    required this.totalNetPremium,
    required this.totalDividendCredits,
    required this.totalOpenCycleRisk,
    required this.totalRealizedPnl,
    this.weightedAnnualizedYield,
  });

  double get totalCreditsCollected => totalNetPremium + totalDividendCredits;
  int get totalCount => openCount + closedCount;
}
