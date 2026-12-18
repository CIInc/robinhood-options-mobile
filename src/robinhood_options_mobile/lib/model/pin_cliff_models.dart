import 'dart:math';

/// Represents a [Short Strike, Long Strike] pin-cliff zone for a multi-leg spread.
class PinCliffZone {
  final String optionType; // 'call' or 'put'
  final double shortStrike;
  final double longStrike;
  final int contracts;
  final double spreadMaxLoss;
  final bool isCalendarOrDiagonal;
  final int residualWingDte;

  const PinCliffZone({
    required this.optionType,
    required this.shortStrike,
    required this.longStrike,
    required this.contracts,
    required this.spreadMaxLoss,
    this.isCalendarOrDiagonal = false,
    this.residualWingDte = 0,
  });

  double get lowerBound => min(shortStrike, longStrike);
  double get upperBound => max(shortStrike, longStrike);
  double get width => (upperBound - lowerBound).abs();

  /// Returns whether [spot] settles inside the unhedged pin-cliff zone
  /// (short leg ITM, long protective wing OTM).
  bool containsSpot(double spot) {
    if (optionType.toLowerCase() == 'call') {
      return spot >= shortStrike && spot < longStrike;
    }
    return spot <= shortStrike && spot > longStrike;
  }

  /// Distance in percent from [spot] to the short strike (0% if inside zone).
  double distancePct(double spot) {
    if (spot <= 0) return 0.0;
    if (containsSpot(spot)) return 0.0;
    return ((spot - shortStrike).abs() / spot) * 100.0;
  }

  /// Distance in ATR multiples if [atr] > 0.
  double? distanceAtr(double spot, double? atr) {
    if (atr == null || atr <= 0) return null;
    if (containsSpot(spot)) return 0.0;
    return (spot - shortStrike).abs() / atr;
  }
}

/// Weekend assignment & Monday-open Reg-T margin projection at [simulatedSpot].
class PinCliffSettlementScenario {
  final double simulatedSpot;
  final bool isInPinCliffZone;
  final int projectedUnhedgedShares;
  final double projectedShareNotional;
  final double regTMaintenanceMargin;
  final double definedSpreadMaxLoss;
  final double marginJump;
  final double buyingPowerDeficit;

  const PinCliffSettlementScenario({
    required this.simulatedSpot,
    required this.isInPinCliffZone,
    required this.projectedUnhedgedShares,
    required this.projectedShareNotional,
    required this.regTMaintenanceMargin,
    required this.definedSpreadMaxLoss,
    required this.marginJump,
    required this.buyingPowerDeficit,
  });
}

/// Complete Pin-Cliff & Weekend Assignment Margin analysis for a spread.
class PinCliffSimulationResult {
  final String symbol;
  final String strategy;
  final double spotPrice;
  final int dte;
  final List<PinCliffZone> zones;
  final PinCliffZone primaryZone;
  final double distanceToPinPct;
  final double? distanceToPinAtr;
  final bool isSpotInPinCliff;
  final PinCliffSettlementScenario currentScenario;
  final double sliderMinSpot;
  final double sliderMaxSpot;
  final DateTime? expirationDate;

  const PinCliffSimulationResult({
    required this.symbol,
    required this.strategy,
    required this.spotPrice,
    required this.dte,
    required this.zones,
    required this.primaryZone,
    required this.distanceToPinPct,
    this.distanceToPinAtr,
    required this.isSpotInPinCliff,
    required this.currentScenario,
    required this.sliderMinSpot,
    required this.sliderMaxSpot,
    this.expirationDate,
  });

  /// On 0DTE, returns remaining duration until the 5:30 PM ET contrarian
  /// exercise cutoff, or `null` if not 0DTE or already past cutoff.
  Duration? timeUntilExerciseCutoff({DateTime? now}) {
    if (dte != 0) return null;
    final ref = (now ?? DateTime.now()).toUtc();
    // 5:30 PM ET is 22:30 UTC (EST) / 21:30 UTC (EDT); use 22:30 UTC as
    // conservative standard-time cutoff if timezone db is unavailable.
    final cutoffUtc = DateTime.utc(ref.year, ref.month, ref.day, 22, 30);
    final remaining = cutoffUtc.difference(ref);
    if (remaining.isNegative) return Duration.zero;
    return remaining;
  }
}
