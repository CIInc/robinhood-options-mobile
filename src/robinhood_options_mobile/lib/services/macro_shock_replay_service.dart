import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';

/// Asset class bucket for a replayed position.
enum MacroShockAssetClass {
  equity('Equity'),
  option('Option'),
  futures('Futures');

  final String label;
  const MacroShockAssetClass(this.label);
}

/// Deterministic historical macro regime shock parameters.
///
/// All percentages are fractional (e.g., `-0.20` = `-20%`).
/// [ivShockPts] is an absolute implied-volatility point change (e.g. `12.0` = `+12` vol pts).
class MacroShockScenario {
  final String id;
  final String label;
  final String fullName;
  final String period;
  final String description;

  /// Broad equity index shock (fractional, e.g. -0.20 = -20%).
  final double equityShock;

  /// High-beta / growth equity multiplier applied on top of [equityShock].
  final double growthEquityMultiplier;

  /// Implied volatility shift in percentage points (e.g. 25.0 = +25 IV pts).
  final double ivShockPts;

  /// Equity index futures shock (ES, NQ, MES, MNQ, RTY, YM).
  final double indexFuturesShock;

  /// Precious metals futures shock (GC, 1OZ, MGC, SI, SIL).
  final double metalsFuturesShock;

  /// Energy futures shock (CL, MCL, NG, RB, HO).
  final double energyFuturesShock;

  /// Rates / bond futures shock (ZB, ZN, ZF, ZT, UB).
  final double ratesFuturesShock;

  /// Fallback shock for unclassified futures contracts.
  final double otherFuturesShock;

  /// Multiplier applied to baseline futures maintenance margin under stress.
  final double futuresMarginStressMultiplier;

  /// Reg-T maintenance margin ratio assumed for stressed equities (e.g. 0.30).
  final double stressedEquityMarginRatio;

  /// Optional extra margin haircut for short options under volatility spikes.
  final double shortOptionMarginStressRatio;

  const MacroShockScenario({
    required this.id,
    required this.label,
    required this.fullName,
    required this.period,
    required this.description,
    required this.equityShock,
    this.growthEquityMultiplier = 1.0,
    required this.ivShockPts,
    required this.indexFuturesShock,
    required this.metalsFuturesShock,
    required this.energyFuturesShock,
    required this.ratesFuturesShock,
    this.otherFuturesShock = 0.0,
    this.futuresMarginStressMultiplier = 1.25,
    this.stressedEquityMarginRatio = 0.30,
    this.shortOptionMarginStressRatio = 0.25,
  });

  /// Returns the directional shock for an equity symbol.
  double equityShockFor(String symbol) {
    final upper = symbol.toUpperCase();
    if (_growthSymbols.contains(upper)) {
      return equityShock * growthEquityMultiplier;
    }
    return equityShock;
  }

  /// Returns the directional shock for a futures symbol or contract code.
  double futuresShockFor(String symbol) {
    final root = MacroShockReplayService.extractFuturesRoot(symbol);
    if (_indexFuturesRoots.contains(root)) return indexFuturesShock;
    if (_metalsFuturesRoots.contains(root)) return metalsFuturesShock;
    if (_energyFuturesRoots.contains(root)) return energyFuturesShock;
    if (_ratesFuturesRoots.contains(root)) return ratesFuturesShock;
    return otherFuturesShock;
  }

  static const Set<String> _growthSymbols = {
    'NVDA',
    'AMD',
    'TSLA',
    'MSFT',
    'AAPL',
    'AMZN',
    'META',
    'GOOGL',
    'GOOG',
    'NFLX',
    'QQQ',
    'TQQQ',
    'ARKK',
    'PLTR',
    'SMCI',
    'AVGO',
    'CRM',
  };

  static const Set<String> _indexFuturesRoots = {
    'ES',
    'MES',
    'NQ',
    'MNQ',
    'YM',
    'MYM',
    'RTY',
    'M2K',
  };

  static const Set<String> _metalsFuturesRoots = {
    'GC',
    '1OZ',
    'MGC',
    'SI',
    'SIL',
    'HG',
    'MHG',
    'PL',
    'PA',
  };

  static const Set<String> _energyFuturesRoots = {
    'CL',
    'MCL',
    'NG',
    'QG',
    'RB',
    'HO',
  };

  static const Set<String> _ratesFuturesRoots = {
    'ZB',
    'ZN',
    'ZF',
    'ZT',
    'UB',
    '10Y',
    '2YY',
    '30Y',
  };
}

/// Impact of a macro shock scenario on a single position.
class MacroShockPositionImpact {
  final String symbol;
  final MacroShockAssetClass assetClass;
  final double baselineExposure;
  final double shockPnl;
  final double marginDelta;
  final String methodNote;

  const MacroShockPositionImpact({
    required this.symbol,
    required this.assetClass,
    required this.baselineExposure,
    required this.shockPnl,
    required this.marginDelta,
    required this.methodNote,
  });

  /// Return percentage relative to absolute baseline exposure.
  double get shockPercent =>
      baselineExposure.abs() > 0 ? (shockPnl / baselineExposure.abs()) : 0.0;
}

/// Aggregated portfolio-wide result for one historical macro shock scenario.
class MacroShockReplayResult {
  final MacroShockScenario scenario;
  final double baselineGrossExposure;
  final double equityPnl;
  final double optionPnl;
  final double futuresPnl;
  final double totalShockPnl;
  final double baselineMarginEstimate;
  final double stressedMarginEstimate;
  final double marginImpact;
  final List<MacroShockPositionImpact> positionImpacts;
  final int equityCount;
  final int optionCount;
  final int futuresCount;

  const MacroShockReplayResult({
    required this.scenario,
    required this.baselineGrossExposure,
    required this.equityPnl,
    required this.optionPnl,
    required this.futuresPnl,
    required this.totalShockPnl,
    required this.baselineMarginEstimate,
    required this.stressedMarginEstimate,
    required this.marginImpact,
    required this.positionImpacts,
    required this.equityCount,
    required this.optionCount,
    required this.futuresCount,
  });

  bool get hasPositions =>
      equityCount > 0 || optionCount > 0 || futuresCount > 0;

  /// Portfolio shock return % against gross absolute exposure.
  double get totalShockPercent =>
      baselineGrossExposure > 0 ? totalShockPnl / baselineGrossExposure : 0.0;

  /// Worst-hit positions ordered from largest dollar loss to smallest.
  List<MacroShockPositionImpact> worstHit({int limit = 5}) {
    if (positionImpacts.isEmpty) return const [];
    final sorted = List<MacroShockPositionImpact>.of(positionImpacts)
      ..sort((a, b) => a.shockPnl.compareTo(b.shockPnl));
    if (sorted.length <= limit) return sorted;
    return sorted.sublist(0, limit);
  }
}

/// Deterministic on-device replay engine for historical macro shock regimes.
///
/// Zero network calls; aggregates equities, options, and futures in a single
/// $O(N)$ pass while preserving signed short positions and absolute basis.
class MacroShockReplayService {
  const MacroShockReplayService._();

  static const List<MacroShockScenario> builtInScenarios = [
    MacroShockScenario(
      id: '2022_rate_hike',
      label: '2022 Rates',
      fullName: '2022 Rate-Hike Shock',
      period: 'Jan–Oct 2022',
      description:
          'Aggressive Fed tightening, equity multiple compression, and bond drawdown.',
      equityShock: -0.20,
      growthEquityMultiplier: 1.35,
      ivShockPts: 12.0,
      indexFuturesShock: -0.22,
      metalsFuturesShock: -0.05,
      energyFuturesShock: 0.14,
      ratesFuturesShock: -0.15,
      futuresMarginStressMultiplier: 1.30,
      stressedEquityMarginRatio: 0.30,
      shortOptionMarginStressRatio: 0.25,
    ),
    MacroShockScenario(
      id: 'aug_2024_vix_unwind',
      label: 'Aug 24 VIX',
      fullName: 'Aug 2024 VIX Carry Unwind',
      period: 'Aug 1–5, 2024',
      description:
          'Sharp yen-carry unwind driving an acute implied volatility spike.',
      equityShock: -0.085,
      growthEquityMultiplier: 1.25,
      ivShockPts: 25.0,
      indexFuturesShock: -0.09,
      metalsFuturesShock: -0.02,
      energyFuturesShock: -0.06,
      ratesFuturesShock: 0.03,
      futuresMarginStressMultiplier: 1.35,
      stressedEquityMarginRatio: 0.28,
      shortOptionMarginStressRatio: 0.30,
    ),
    MacroShockScenario(
      id: '2020_liquidity_shock',
      label: '2020 Crash',
      fullName: '2020 Liquidity Shock',
      period: 'Feb–Mar 2020',
      description:
          'Rapid cross-asset liquidation with extreme IV expansion and oil collapse.',
      equityShock: -0.30,
      growthEquityMultiplier: 1.15,
      ivShockPts: 40.0,
      indexFuturesShock: -0.31,
      metalsFuturesShock: -0.10,
      energyFuturesShock: -0.35,
      ratesFuturesShock: 0.08,
      futuresMarginStressMultiplier: 1.60,
      stressedEquityMarginRatio: 0.35,
      shortOptionMarginStressRatio: 0.40,
    ),
    MacroShockScenario(
      id: '2023_bank_stress',
      label: '2023 Banks',
      fullName: '2023 Regional Bank Stress',
      period: 'Mar 2023',
      description:
          'Flight-to-safety rally in gold and Treasuries alongside equity pullback.',
      equityShock: -0.07,
      growthEquityMultiplier: 0.85,
      ivShockPts: 8.0,
      indexFuturesShock: -0.075,
      metalsFuturesShock: 0.06,
      energyFuturesShock: -0.10,
      ratesFuturesShock: 0.05,
      futuresMarginStressMultiplier: 1.20,
      stressedEquityMarginRatio: 0.27,
      shortOptionMarginStressRatio: 0.20,
    ),
    MacroShockScenario(
      id: 'stagflation_oil',
      label: 'Oil Spike',
      fullName: 'Stagflation / Oil Spike',
      period: 'Illustrative Regime',
      description:
          'Commodity supply shock lifting energy and metals while pressuring equities.',
      equityShock: -0.14,
      growthEquityMultiplier: 1.20,
      ivShockPts: 15.0,
      indexFuturesShock: -0.15,
      metalsFuturesShock: 0.08,
      energyFuturesShock: 0.20,
      ratesFuturesShock: -0.08,
      futuresMarginStressMultiplier: 1.35,
      stressedEquityMarginRatio: 0.30,
      shortOptionMarginStressRatio: 0.25,
    ),
  ];

  /// Extracts a normalized futures root symbol (e.g. `/1OZJ27:XCEC` -> `1OZ`).
  static String extractFuturesRoot(String rawSymbol) {
    var cleaned = rawSymbol.trim().toUpperCase();
    if (cleaned.startsWith('/')) {
      cleaned = cleaned.substring(1);
    }
    final colonIndex = cleaned.indexOf(':');
    if (colonIndex > 0) {
      cleaned = cleaned.substring(0, colonIndex);
    }
    // Strip standard CME futures month+year suffix (e.g., F..Z + 2 digits).
    final match =
        RegExp(r'^([A-Z0-9]+?)[FGHJKMNQUVXZ]\d{2}$').firstMatch(cleaned);
    if (match != null && match.group(1) != null) {
      return match.group(1)!;
    }
    return cleaned;
  }

  /// Replays a single [scenario] across equity, option, and futures positions.
  ///
  /// When [underlyingSpotBySymbol] is supplied, options use the live underlying
  /// spot price for `dS = spot * shock` instead of falling back to strike price.
  static MacroShockReplayResult replay({
    required MacroShockScenario scenario,
    required List<InstrumentPosition> equityPositions,
    List<OptionAggregatePosition> optionPositions = const [],
    List<dynamic> futuresPositions = const [],
    Map<String, double>? underlyingSpotBySymbol,
  }) {
    var equityPnl = 0.0;
    var optionPnl = 0.0;
    var futuresPnl = 0.0;
    var baselineGrossExposure = 0.0;
    var baselineMarginEstimate = 0.0;
    var stressedMarginEstimate = 0.0;
    var equityCount = 0;
    var optionCount = 0;
    var futuresCount = 0;
    final impacts = <MacroShockPositionImpact>[];

    // 1. Equities (preserves signed marketValue for short positions)
    for (final pos in equityPositions) {
      final mv = pos.marketValue;
      if (!mv.isFinite || mv == 0) continue;
      final symbol = pos.instrumentObj?.symbol ?? 'EQ';
      final shock = scenario.equityShockFor(symbol);
      final pnl = mv * shock;
      final absMv = mv.abs();
      final baseMargin = absMv * 0.25;
      final stressedMargin = absMv * scenario.stressedEquityMarginRatio;

      equityCount++;
      equityPnl += pnl;
      baselineGrossExposure += absMv;
      baselineMarginEstimate += baseMargin;
      stressedMarginEstimate += stressedMargin;

      impacts.add(
        MacroShockPositionImpact(
          symbol: symbol,
          assetClass: MacroShockAssetClass.equity,
          baselineExposure: mv,
          shockPnl: pnl,
          marginDelta: stressedMargin - baseMargin,
          methodNote: '${(shock * 100).toStringAsFixed(1)}% spot shock',
        ),
      );
    }

    // 2. Options (Greek Taylor expansion when available, conservative fallback otherwise)
    for (final pos in optionPositions) {
      final rawQty = pos.quantity ?? 0.0;
      if (!rawQty.isFinite || rawQty == 0) continue;
      final absQty = rawQty.abs();

      final isMultiLeg = pos.legs.length >= 2;
      final isCredit = pos.direction.toLowerCase() == 'credit';
      final isShort = isCredit ||
          (rawQty < 0) ||
          (pos.legs.isNotEmpty &&
              pos.legs.first.positionType?.toLowerCase() == 'short');
      final sign = isShort ? -1.0 : 1.0;

      final mv = pos.marketValue;
      if (!mv.isFinite) continue;
      final absMv = mv.abs();
      final optMarketData = pos.optionInstrument?.optionMarketData;
      final delta = optMarketData?.delta;
      final gamma = optMarketData?.gamma;
      final vega = optMarketData?.vega;
      final strike = pos.optionInstrument?.strikePrice ??
          (pos.legs.isNotEmpty ? pos.legs.first.strikePrice : null);
      final underlyingSpot = underlyingSpotBySymbol?[pos.symbol.toUpperCase()];
      final hasLiveSpot = underlyingSpot != null &&
          underlyingSpot.isFinite &&
          underlyingSpot > 0;
      final refPrice = hasLiveSpot ? underlyingSpot : strike;
      final underlyingShock = scenario.equityShockFor(pos.symbol);

      double pnl;
      String methodNote;
      if (delta != null &&
          delta.isFinite &&
          refPrice != null &&
          refPrice.isFinite &&
          refPrice > 0) {
        final dS = refPrice * underlyingShock;
        final rawGammaTerm =
            (gamma != null && gamma.isFinite) ? 0.5 * gamma * dS * dS : 0.0;
        // Bound 2nd-order Taylor convexity for large macro shocks so
        // quadratic gamma cannot blow up far beyond spot movement.
        final gammaCap = dS.abs() * 0.5;
        final gammaTerm = rawGammaTerm.clamp(-gammaCap, gammaCap);
        final vegaTerm =
            (vega != null && vega.isFinite) ? vega * scenario.ivShockPts : 0.0;
        pnl = sign * absQty * 100.0 * ((delta * dS) + gammaTerm + vegaTerm);
        final spotSource = hasLiveSpot ? 'spot' : 'strike proxy';
        methodNote = isMultiLeg
            ? 'Spread est. (Δ/Γ/ν, $spotSource)'
            : 'Greek Taylor (Δ/Γ/ν, $spotSource)';
      } else {
        // Conservative directional/IV fallback when Greeks are unavailable.
        final optionType = pos.optionInstrument?.type.toLowerCase() ??
            (pos.legs.isNotEmpty
                ? (pos.legs.first.optionType.toLowerCase())
                : 'call');
        final directionalSign = optionType == 'put' ? -1.0 : 1.0;
        final ivLift = scenario.ivShockPts * 0.015;
        final estMove = (directionalSign * underlyingShock * 3.0) + ivLift;
        pnl = sign * absMv * estMove.clamp(-1.0, 2.5);
        methodNote = isMultiLeg
            ? 'Spread heuristic (no Greeks)'
            : 'Heuristic (no Greeks)';
      }

      if (!pnl.isFinite) continue;

      // Bound multi-leg defined-risk spread P&L by wing width when known,
      // and clamp single-leg long option loss at 100% of premium paid.
      double? spreadMaxWidth;
      if (isMultiLeg) {
        final strikes = pos.legs
            .map((l) => l.strikePrice)
            .whereType<double>()
            .where((s) => s.isFinite)
            .toList();
        if (strikes.length >= 2) {
          strikes.sort();
          final width = (strikes.last - strikes.first).abs();
          if (width > 0) {
            spreadMaxWidth = width * 100.0 * absQty;
            pnl = pnl.clamp(-spreadMaxWidth, spreadMaxWidth);
          }
        }
      }
      if (!isShort && absMv > 0 && pnl < -absMv) {
        pnl = -absMv;
      }

      // Long options are paid in full (no maintenance margin requirement).
      double baseMargin = 0.0;
      double stressedMargin = 0.0;
      if (isShort) {
        if (spreadMaxWidth != null) {
          baseMargin = spreadMaxWidth;
          stressedMargin = spreadMaxWidth;
        } else if (isMultiLeg) {
          baseMargin = absMv;
          stressedMargin =
              absMv * (1.0 + scenario.shortOptionMarginStressRatio);
        } else if (strike != null && strike.isFinite && strike > 0) {
          baseMargin = strike * 100.0 * absQty * 0.20;
          stressedMargin =
              baseMargin * (1.0 + scenario.shortOptionMarginStressRatio);
        }
      }

      optionCount++;
      optionPnl += pnl;
      baselineGrossExposure += absMv;
      baselineMarginEstimate += baseMargin;
      stressedMarginEstimate += stressedMargin;

      impacts.add(
        MacroShockPositionImpact(
          symbol: pos.symbol,
          assetClass: MacroShockAssetClass.option,
          baselineExposure: sign * absMv,
          shockPnl: pnl,
          marginDelta: stressedMargin - baseMargin,
          methodNote: methodNote,
        ),
      );
    }

    // 3. Futures (map entries matching FuturesPositionStore conventions)
    for (final raw in futuresPositions) {
      if (raw is! Map) continue;
      final symbol =
          (raw['symbol'] ?? raw['contractSymbol'] ?? 'FUT').toString().trim();
      final rawNotional =
          double.tryParse(raw['notionalValue']?.toString() ?? '') ?? 0.0;
      final rawQty = double.tryParse(raw['quantity']?.toString() ?? '') ?? 0.0;
      final side = (raw['side'] ?? '').toString().toLowerCase();
      final sideSign = side == 'short' ? -1.0 : 1.0;

      final signedNotional = rawNotional != 0
          ? (rawNotional < 0 ? rawNotional : rawNotional * sideSign)
          : rawQty.abs() *
              sideSign *
              1000.0; // minimal fallback when notional absent
      if (!signedNotional.isFinite || signedNotional == 0) continue;

      final shock = scenario.futuresShockFor(symbol);
      final pnl = signedNotional * shock;
      final absNotional = signedNotional.abs();
      final rawMargin =
          double.tryParse(raw['marginRequirement']?.toString() ?? '') ?? 0.0;
      final baseMargin = rawMargin > 0 ? rawMargin : absNotional * 0.10;
      final stressedMargin =
          baseMargin * scenario.futuresMarginStressMultiplier;

      futuresCount++;
      futuresPnl += pnl;
      baselineGrossExposure += absNotional;
      baselineMarginEstimate += baseMargin;
      stressedMarginEstimate += stressedMargin;

      impacts.add(
        MacroShockPositionImpact(
          symbol: symbol,
          assetClass: MacroShockAssetClass.futures,
          baselineExposure: signedNotional,
          shockPnl: pnl,
          marginDelta: stressedMargin - baseMargin,
          methodNote:
              '${(shock * 100).toStringAsFixed(1)}% ${extractFuturesRoot(symbol)} shock',
        ),
      );
    }

    return MacroShockReplayResult(
      scenario: scenario,
      baselineGrossExposure: baselineGrossExposure,
      equityPnl: equityPnl,
      optionPnl: optionPnl,
      futuresPnl: futuresPnl,
      totalShockPnl: equityPnl + optionPnl + futuresPnl,
      baselineMarginEstimate: baselineMarginEstimate,
      stressedMarginEstimate: stressedMarginEstimate,
      marginImpact: stressedMarginEstimate - baselineMarginEstimate,
      positionImpacts: impacts,
      equityCount: equityCount,
      optionCount: optionCount,
      futuresCount: futuresCount,
    );
  }
}
