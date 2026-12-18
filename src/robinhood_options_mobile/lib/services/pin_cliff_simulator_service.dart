import 'dart:math';

import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/pin_cliff_models.dart';

/// Deterministic multi-leg expiration Pin-Cliff & Weekend Assignment Margin Simulator.
class PinCliffSimulatorService {
  static const int defaultMaxDte = 3;
  static const double longRegTMaintenanceRate = 0.25;
  static const double shortRegTMaintenanceRate = 0.30;

  /// Scans [positions] and returns Pin-Cliff analyses for multi-leg spreads
  /// expiring within [maxDte] days, prioritized by risk.
  static List<PinCliffSimulationResult> scanPortfolio({
    required List<OptionAggregatePosition> positions,
    double? availableBuyingPower,
    Map<String, double> spotPricesBySymbol = const {},
    Map<String, double> atrBySymbol = const {},
    int maxDte = defaultMaxDte,
    DateTime? now,
  }) {
    final results = <PinCliffSimulationResult>[];
    for (final pos in positions) {
      final sym = pos.symbol.toUpperCase();
      final spot = spotPricesBySymbol[sym] ??
          pos.instrumentObj?.quoteObj?.lastTradePrice ??
          pos.optionInstrument?.strikePrice ??
          (pos.legs.isNotEmpty ? pos.legs.first.strikePrice : null) ??
          0.0;
      final res = analyzePosition(
        position: pos,
        spotPrice: spot,
        availableBuyingPower: availableBuyingPower,
        atr: atrBySymbol[sym],
        maxDte: maxDte,
        now: now,
      );
      if (res != null) {
        results.add(res);
      }
    }
    results.sort((a, b) {
      if (a.isSpotInPinCliff != b.isSpotInPinCliff) {
        return a.isSpotInPinCliff ? -1 : 1;
      }
      final marginCmp =
          b.currentScenario.marginJump.compareTo(a.currentScenario.marginJump);
      if (marginCmp != 0) return marginCmp;
      return a.distanceToPinPct.compareTo(b.distanceToPinPct);
    });
    return results;
  }

  /// Analyzes a single multi-leg [position] within [maxDte].
  /// Returns `null` if single-leg, no paired short/long wings exist, or DTE > [maxDte].
  static PinCliffSimulationResult? analyzePosition({
    required OptionAggregatePosition position,
    required double spotPrice,
    double? availableBuyingPower,
    double? atr,
    int maxDte = defaultMaxDte,
    DateTime? now,
  }) {
    if (position.legs.length < 2 || spotPrice <= 0) return null;

    final effectiveNow = now ?? DateTime.now();
    DateTime? nearestExp;
    for (final leg in position.legs) {
      final exp = leg.expirationDate;
      if (exp != null && (nearestExp == null || exp.isBefore(nearestExp))) {
        nearestExp = exp;
      }
    }
    nearestExp ??= position.optionInstrument?.expirationDate;
    if (nearestExp == null) return null;

    final today =
        DateTime(effectiveNow.year, effectiveNow.month, effectiveNow.day);
    final expDay = DateTime(nearestExp.year, nearestExp.month, nearestExp.day);
    final dte = expDay.difference(today).inDays;
    if (dte < 0 || dte > maxDte) return null;

    final baseContracts = max(1, (position.quantity ?? 1).abs().round());
    final zones = <PinCliffZone>[];

    for (final optionType in const ['call', 'put']) {
      final typedLegs = position.legs
          .where((l) => l.optionType.toLowerCase() == optionType)
          .toList();
      if (typedLegs.length < 2) continue;

      final shortLegs = typedLegs.where(_isShortLeg).toList();
      final longLegs = typedLegs.where((l) => !_isShortLeg(l)).toList();
      if (shortLegs.isEmpty || longLegs.isEmpty) continue;

      for (final sLeg in shortLegs) {
        final sStrike = sLeg.strikePrice;
        if (sStrike == null || sStrike <= 0) continue;

        // Match nearest protective long wing (same-exp higher call / lower put,
        // or back-month calendar/diagonal wing at same or protective strike).
        OptionLeg? wing;
        for (final lLeg in longLegs) {
          final lStrike = lLeg.strikePrice;
          if (lStrike == null || lStrike <= 0) continue;
          final isCalendar = sLeg.expirationDate != null &&
              lLeg.expirationDate != null &&
              lLeg.expirationDate!.isAfter(sLeg.expirationDate!);
          final validWing = isCalendar
              ? (optionType == 'call' ? lStrike >= sStrike : lStrike <= sStrike)
              : (optionType == 'call' ? lStrike > sStrike : lStrike < sStrike);
          if (!validWing) continue;
          if (wing == null ||
              (lStrike - sStrike).abs() <
                  ((wing.strikePrice ?? lStrike) - sStrike).abs()) {
            wing = lLeg;
          }
        }
        if (wing == null || wing.strikePrice == null) continue;

        final contracts = (baseContracts * max(1, sLeg.ratioQuantity)).toInt();
        final width = (wing.strikePrice! - sStrike).abs();
        final residualDte = (sLeg.expirationDate != null &&
                wing.expirationDate != null &&
                wing.expirationDate!.isAfter(sLeg.expirationDate!))
            ? wing.expirationDate!.difference(sLeg.expirationDate!).inDays
            : 0;
        zones.add(
          PinCliffZone(
            optionType: optionType,
            shortStrike: sStrike,
            longStrike: wing.strikePrice!,
            contracts: contracts,
            spreadMaxLoss: width * 100.0 * contracts,
            isCalendarOrDiagonal: residualDte > 0,
            residualWingDte: residualDte,
          ),
        );
      }
    }

    if (zones.isEmpty) return null;

    zones.sort((a, b) {
      final aIn = a.containsSpot(spotPrice);
      final bIn = b.containsSpot(spotPrice);
      if (aIn != bIn) return aIn ? -1 : 1;
      return a.distancePct(spotPrice).compareTo(b.distancePct(spotPrice));
    });

    final primary = zones.first;
    final currentScenario = simulateAtSpot(
      zones: zones,
      simulatedSpot: spotPrice,
      availableBuyingPower: availableBuyingPower,
    );

    final minStrike = zones.map((z) => z.lowerBound).reduce(min);
    final maxStrike = zones.map((z) => z.upperBound).reduce(max);
    final pad = max(2.0, (maxStrike - minStrike) * 0.35);

    return PinCliffSimulationResult(
      symbol: position.symbol,
      strategy: position.strategy,
      spotPrice: spotPrice,
      dte: dte,
      zones: zones,
      primaryZone: primary,
      distanceToPinPct: primary.distancePct(spotPrice),
      distanceToPinAtr: primary.distanceAtr(spotPrice, atr),
      isSpotInPinCliff: zones.any((z) => z.containsSpot(spotPrice)),
      currentScenario: currentScenario,
      sliderMinSpot: max(0.01, min(minStrike, spotPrice) - pad),
      sliderMaxSpot: max(maxStrike, spotPrice) + pad,
      expirationDate: nearestExp,
    );
  }

  /// Evaluates Monday-open unhedged assignment, Reg-T maintenance margin jump,
  /// and buying-power deficit for [zones] at a hypothetical [simulatedSpot].
  static PinCliffSettlementScenario simulateAtSpot({
    required List<PinCliffZone> zones,
    required double simulatedSpot,
    double? availableBuyingPower,
  }) {
    var netShares = 0;
    var notional = 0.0;
    var regTMargin = 0.0;
    var spreadMaxLoss = 0.0;
    var inAnyZone = false;

    for (final zone in zones) {
      spreadMaxLoss += zone.spreadMaxLoss;
      if (zone.containsSpot(simulatedSpot)) {
        inAnyZone = true;
        final shares = zone.contracts * 100;
        if (zone.optionType == 'put') {
          netShares += shares;
          final legNotional = zone.shortStrike * shares;
          notional += legNotional;
          regTMargin += legNotional * longRegTMaintenanceRate;
        } else {
          netShares -= shares;
          final legNotional = simulatedSpot * shares;
          notional += legNotional;
          regTMargin += legNotional * shortRegTMaintenanceRate;
        }
      }
    }

    final jump = max(0.0, regTMargin - spreadMaxLoss);
    final deficit = availableBuyingPower != null
        ? max(0.0, regTMargin - availableBuyingPower)
        : 0.0;

    return PinCliffSettlementScenario(
      simulatedSpot: simulatedSpot,
      isInPinCliffZone: inAnyZone,
      projectedUnhedgedShares: netShares,
      projectedShareNotional: notional,
      regTMaintenanceMargin: regTMargin,
      definedSpreadMaxLoss: spreadMaxLoss,
      marginJump: jump,
      buyingPowerDeficit: deficit,
    );
  }

  static bool _isShortLeg(OptionLeg leg) {
    final posType = (leg.positionType ?? '').toLowerCase();
    final side = (leg.side ?? '').toLowerCase();
    return posType == 'short' || side == 'sell';
  }
}
