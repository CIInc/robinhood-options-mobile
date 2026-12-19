import 'dart:math' as math;

import 'package:robinhood_options_mobile/model/multi_leg_order_entry.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/pin_cliff_models.dart';
import 'package:robinhood_options_mobile/services/delta_neutral_service.dart';

/// Normalized representation of a single option leg for payoff plotting.
class SpreadPayoffLeg {
  final bool isCall;
  final bool isLong;
  final double strike;
  final int quantity;

  /// Per-share option entry price / mark premium (optional when
  /// [SpreadPayoffCurve.compute] receives a net entry cashflow override).
  final double entryPrice;

  /// Calendar days to expiration from "now".
  final int dte;

  /// Annualized implied volatility (e.g. `0.30` for 30%).
  final double impliedVolatility;

  const SpreadPayoffLeg({
    required this.isCall,
    required this.isLong,
    required this.strike,
    required this.quantity,
    this.entryPrice = 0.0,
    this.dte = 30,
    this.impliedVolatility = 0.30,
  });

  /// Builds normalized legs from a [MultiLegOrderEntry] order ticket.
  static List<SpreadPayoffLeg> fromMultiLegOrder(
    MultiLegOrderEntry order, {
    double defaultIv = 0.30,
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final today =
        DateTime(effectiveNow.year, effectiveNow.month, effectiveNow.day);
    final orderQty = math.max(1, order.quantity);

    return order.legs.where((leg) => leg.strike > 0).map((leg) {
      final expDay = DateTime(
        leg.expirationDate.year,
        leg.expirationDate.month,
        leg.expirationDate.day,
      );
      final dte = math.max(0, expDay.difference(today).inDays);
      return SpreadPayoffLeg(
        isCall: leg.isCall,
        isLong: leg.isBuy,
        strike: leg.strike,
        quantity: orderQty * math.max(1, leg.ratio),
        entryPrice: leg.premium,
        dte: dte,
        impliedVolatility: defaultIv,
      );
    }).toList();
  }

  /// Builds normalized legs from an existing [OptionAggregatePosition].
  static List<SpreadPayoffLeg> fromOptionPosition(
    OptionAggregatePosition position, {
    double defaultIv = 0.30,
    DateTime? now,
  }) {
    final effectiveNow = now ?? DateTime.now();
    final today =
        DateTime(effectiveNow.year, effectiveNow.month, effectiveNow.day);
    final baseContracts = math.max(1, (position.quantity ?? 1).abs().round());

    return position.legs.where((leg) => (leg.strikePrice ?? 0) > 0).map((leg) {
      final exp = leg.expirationDate;
      final dte = exp == null
          ? 0
          : math.max(
              0,
              DateTime(exp.year, exp.month, exp.day).difference(today).inDays,
            );
      return SpreadPayoffLeg(
        isCall: leg.optionType.toLowerCase() == 'call',
        isLong: !_isShortOptionLeg(leg),
        strike: leg.strikePrice!,
        quantity: baseContracts * math.max(1, leg.ratioQuantity),
        entryPrice: 0.0,
        dte: dte,
        impliedVolatility: defaultIv,
      );
    }).toList();
  }

  static bool _isShortOptionLeg(OptionLeg leg) {
    final pt = leg.positionType?.toLowerCase();
    if (pt == 'short') return true;
    if (pt == 'long') return false;
    final side = leg.side?.toLowerCase();
    return side == 'sell';
  }
}

/// A single sampled point along the underlying price axis.
class SpreadPayoffPoint {
  final double spot;
  final double expirationPnl;
  final double nowPnl;
  final double midPnl;

  const SpreadPayoffPoint({
    required this.spot,
    required this.expirationPnl,
    required this.nowPnl,
    required this.midPnl,
  });
}

/// Precomputed multi-leg expiration vs. Black-Scholes T+0 / T+N payoff data.
class SpreadPayoffCurve {
  final List<SpreadPayoffLeg> legs;
  final List<SpreadPayoffPoint> points;
  final double spotPrice;
  final double minSpot;
  final double maxSpot;
  final double minPnl;
  final double maxPnl;
  final double? maxProfit; // null if unbounded upward/downward
  final double? maxLoss; // null if unbounded
  final List<double> breakevens;
  final List<PinCliffZone> pinCliffZones;
  final int nearestDte;
  final int midDaysRemaining;

  const SpreadPayoffCurve({
    required this.legs,
    required this.points,
    required this.spotPrice,
    required this.minSpot,
    required this.maxSpot,
    required this.minPnl,
    required this.maxPnl,
    required this.maxProfit,
    required this.maxLoss,
    required this.breakevens,
    required this.pinCliffZones,
    required this.nearestDte,
    required this.midDaysRemaining,
  });

  /// Computes a payoff curve for [legs] centered around strikes & [spotPrice].
  ///
  /// When [netEntryCreditTotal] is supplied (positive = net credit received,
  /// negative = net debit paid, in total dollars including `100x` multiplier),
  /// it overrides per-leg `entryPrice` for computing exact P&L relative to
  /// total entry cost (useful for [OptionAggregatePosition]).
  factory SpreadPayoffCurve.compute({
    required List<SpreadPayoffLeg> legs,
    required double spotPrice,
    double? netEntryCreditTotal,
    List<PinCliffZone>? pinCliffZones,
    double riskFreeRate = DeltaNeutralService.defaultRiskFreeRate,
    int sampleCount = 81,
  }) {
    final validLegs =
        legs.where((l) => l.strike > 0 && l.quantity > 0).toList();
    if (validLegs.isEmpty) {
      final base = spotPrice > 0 ? spotPrice : 100.0;
      return SpreadPayoffCurve(
        legs: const [],
        points: const [],
        spotPrice: base,
        minSpot: base * 0.9,
        maxSpot: base * 1.1,
        minPnl: -100,
        maxPnl: 100,
        maxProfit: 0,
        maxLoss: 0,
        breakevens: const [],
        pinCliffZones: const [],
        nearestDte: 0,
        midDaysRemaining: 0,
      );
    }

    final strikes = validLegs.map((l) => l.strike).toList()..sort();
    final minStrike = strikes.first;
    final maxStrike = strikes.last;
    final effectiveSpot =
        spotPrice > 0 ? spotPrice : (minStrike + maxStrike) / 2.0;

    final span = math.max(maxStrike - minStrike, effectiveSpot * 0.12);
    final pad = math.max(2.0, span * 0.45);
    final minSpot = math.max(0.01, math.min(minStrike, effectiveSpot) - pad);
    final maxSpot = math.max(maxStrike, effectiveSpot) + pad;

    final nearestDte = validLegs.map((l) => l.dte).reduce(math.min);
    final midElapsed = nearestDte > 1 ? nearestDte / 2.0 : 0.0;
    final midDaysRemaining = math.max(0, (nearestDte - midElapsed).round());

    final double baseEntryCredit = netEntryCreditTotal ??
        validLegs.fold<double>(
          0.0,
          (sum, leg) =>
              sum +
              (leg.isLong ? -leg.entryPrice : leg.entryPrice) *
                  leg.quantity *
                  100.0,
        );

    final count = math.max(25, sampleCount);
    final step = (maxSpot - minSpot) / (count - 1);

    // Ensure exact strikes are included so corners of the expiration payoff
    // line render crisply without rounding off peak profit/loss.
    final sampleSpots = <double>{
      for (int i = 0; i < count; i++) minSpot + i * step,
      for (final s in strikes)
        if (s >= minSpot && s <= maxSpot) s,
      if (effectiveSpot >= minSpot && effectiveSpot <= maxSpot) effectiveSpot,
    }.toList()
      ..sort();

    final points = <SpreadPayoffPoint>[];
    double minPnl = double.infinity;
    double maxPnl = double.negativeInfinity;

    for (final s in sampleSpots) {
      final expVal = _expirationPayoff(validLegs, s) + baseEntryCredit;
      final nowVal = _theoreticalValue(
            validLegs,
            s,
            elapsedDays: 0.0,
            riskFreeRate: riskFreeRate,
          ) +
          baseEntryCredit;
      final midVal = _theoreticalValue(
            validLegs,
            s,
            elapsedDays: midElapsed,
            riskFreeRate: riskFreeRate,
          ) +
          baseEntryCredit;

      minPnl = math.min(minPnl, math.min(expVal, math.min(nowVal, midVal)));
      maxPnl = math.max(maxPnl, math.max(expVal, math.max(nowVal, midVal)));

      points.add(
        SpreadPayoffPoint(
          spot: s,
          expirationPnl: expVal,
          nowPnl: nowVal,
          midPnl: midVal,
        ),
      );
    }

    if (minPnl == maxPnl) {
      minPnl -= 100.0;
      maxPnl += 100.0;
    }

    // Include 0 baseline inside range so profit/loss areas are anchored cleanly.
    minPnl = math.min(minPnl, 0.0);
    maxPnl = math.max(maxPnl, 0.0);

    final breakevens = _findBreakevens(points);
    final zones = pinCliffZones ?? _detectPinCliffZones(validLegs);

    // Check upper call tail slope to determine whether profit/loss is unbounded.
    final upCallSlope = validLegs
        .where((l) => l.isCall)
        .fold<int>(0, (sum, l) => sum + (l.isLong ? l.quantity : -l.quantity));

    final expPnls = points.map((p) => p.expirationPnl);
    final sampledMaxProfit = expPnls.reduce(math.max);
    final sampledMinPnl = expPnls.reduce(math.min);

    final unboundedProfit = upCallSlope > 0;
    final unboundedLoss = upCallSlope < 0;

    return SpreadPayoffCurve(
      legs: validLegs,
      points: points,
      spotPrice: effectiveSpot,
      minSpot: minSpot,
      maxSpot: maxSpot,
      minPnl: minPnl,
      maxPnl: maxPnl,
      maxProfit: unboundedProfit ? null : sampledMaxProfit,
      maxLoss: unboundedLoss
          ? null
          : sampledMinPnl < 0
              ? sampledMinPnl.abs()
              : 0.0,
      breakevens: breakevens,
      pinCliffZones: zones,
      nearestDte: nearestDte,
      midDaysRemaining: midDaysRemaining,
    );
  }

  /// Evaluates exact expiration P&L and theoretical T+0 / T+Mid P&L at [spot]
  /// using linear interpolation over [points].
  SpreadPayoffPoint interpolateAt(double spot) {
    if (points.isEmpty) {
      return SpreadPayoffPoint(
        spot: spot,
        expirationPnl: 0,
        nowPnl: 0,
        midPnl: 0,
      );
    }
    if (spot <= points.first.spot) return points.first;
    if (spot >= points.last.spot) return points.last;

    for (int i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      if (spot <= b.spot) {
        final denom = b.spot - a.spot;
        final t = denom <= 0 ? 0.0 : (spot - a.spot) / denom;
        return SpreadPayoffPoint(
          spot: spot,
          expirationPnl:
              a.expirationPnl + (b.expirationPnl - a.expirationPnl) * t,
          nowPnl: a.nowPnl + (b.nowPnl - a.nowPnl) * t,
          midPnl: a.midPnl + (b.midPnl - a.midPnl) * t,
        );
      }
    }
    return points.last;
  }

  /// Computes net credit (`+`) or net debit (`-`) in total dollars from an
  /// [OptionAggregatePosition] using `averageOpenPrice` and `direction`.
  static double netEntryCreditFromPosition(OptionAggregatePosition position) {
    final qty = (position.quantity ?? 1).abs();
    final avgOpen = (position.averageOpenPrice ?? 0.0).abs();
    // Robinhood/Schwab OptionAggregatePosition.averageOpenPrice is already per
    // contract (100x). Treat negative or credit direction as positive inflow.
    final isCredit = position.direction.toLowerCase() == 'credit';
    return isCredit ? avgOpen * qty : -avgOpen * qty;
  }

  static double _expirationPayoff(List<SpreadPayoffLeg> legs, double spot) {
    double total = 0.0;
    for (final leg in legs) {
      final intrinsic = leg.isCall
          ? math.max(0.0, spot - leg.strike)
          : math.max(0.0, leg.strike - spot);
      final sign = leg.isLong ? 1.0 : -1.0;
      total += sign * intrinsic * leg.quantity * 100.0;
    }
    return total;
  }

  static double _theoreticalValue(
    List<SpreadPayoffLeg> legs,
    double spot, {
    required double elapsedDays,
    required double riskFreeRate,
  }) {
    double total = 0.0;
    for (final leg in legs) {
      final remainingDays = leg.dte - elapsedDays;
      final double optionPrice;
      if (remainingDays <= 0.05) {
        optionPrice = leg.isCall
            ? math.max(0.0, spot - leg.strike)
            : math.max(0.0, leg.strike - spot);
      } else {
        final greeks = DeltaNeutralService.calculateBlackScholesGreeks(
          spotPrice: spot,
          strikePrice: leg.strike,
          timeToExpirationYears: remainingDays / 365.0,
          volatility: leg.impliedVolatility,
          riskFreeRate: riskFreeRate,
          isCall: leg.isCall,
        );
        optionPrice = greeks['price'] ?? 0.0;
      }
      final sign = leg.isLong ? 1.0 : -1.0;
      total += sign * optionPrice * leg.quantity * 100.0;
    }
    return total;
  }

  static List<double> _findBreakevens(List<SpreadPayoffPoint> points) {
    final result = <double>[];
    for (int i = 1; i < points.length; i++) {
      final a = points[i - 1];
      final b = points[i];
      if ((a.expirationPnl < 0 && b.expirationPnl >= 0) ||
          (a.expirationPnl > 0 && b.expirationPnl <= 0)) {
        final denom = b.expirationPnl - a.expirationPnl;
        if (denom.abs() > 1e-9) {
          final t = -a.expirationPnl / denom;
          final be = a.spot + t * (b.spot - a.spot);
          if (result.isEmpty || (be - result.last).abs() > 0.01) {
            result.add(be);
          }
        }
      }
    }
    return result;
  }

  static List<PinCliffZone> _detectPinCliffZones(List<SpreadPayoffLeg> legs) {
    final zones = <PinCliffZone>[];
    for (final isCall in const [true, false]) {
      final shorts =
          legs.where((l) => l.isCall == isCall && !l.isLong).toList();
      final longs = legs.where((l) => l.isCall == isCall && l.isLong).toList();
      if (shorts.isEmpty || longs.isEmpty) continue;

      for (final sLeg in shorts) {
        SpreadPayoffLeg? wing;
        for (final lLeg in longs) {
          final isCalendar = lLeg.dte > sLeg.dte;
          final validWing = isCalendar
              ? (isCall
                  ? lLeg.strike >= sLeg.strike
                  : lLeg.strike <= sLeg.strike)
              : (isCall
                  ? lLeg.strike > sLeg.strike
                  : lLeg.strike < sLeg.strike);
          if (!validWing) continue;
          if (wing == null ||
              (lLeg.strike - sLeg.strike).abs() <
                  (wing.strike - sLeg.strike).abs()) {
            wing = lLeg;
          }
        }
        if (wing == null) continue;
        final width = (wing.strike - sLeg.strike).abs();
        final residual = math.max(0, wing.dte - sLeg.dte);
        zones.add(
          PinCliffZone(
            optionType: isCall ? 'call' : 'put',
            shortStrike: sLeg.strike,
            longStrike: wing.strike,
            contracts: sLeg.quantity,
            spreadMaxLoss: width * 100.0 * sLeg.quantity,
            isCalendarOrDiagonal: residual > 0,
            residualWingDte: residual,
          ),
        );
      }
    }
    return zones;
  }
}
