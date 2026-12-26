import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

/// Actionable signal derived from the normalized spread Z-score.
enum PairsSignal {
  longSpread,
  shortSpread,
  unwindMeanReversion,
  stopLossDivergence,
  neutral;

  String get label {
    switch (this) {
      case PairsSignal.longSpread:
        return 'LONG SPREAD';
      case PairsSignal.shortSpread:
        return 'SHORT SPREAD';
      case PairsSignal.unwindMeanReversion:
        return 'UNWIND';
      case PairsSignal.stopLossDivergence:
        return 'STOP-LOSS';
      case PairsSignal.neutral:
        return 'NEUTRAL';
    }
  }

  String get wireValue {
    switch (this) {
      case PairsSignal.longSpread:
        return 'LONG_SPREAD';
      case PairsSignal.shortSpread:
        return 'SHORT_SPREAD';
      case PairsSignal.unwindMeanReversion:
        return 'UNWIND_MEAN_REVERSION';
      case PairsSignal.stopLossDivergence:
        return 'STOP_LOSS_DIVERGENCE';
      case PairsSignal.neutral:
        return 'NEUTRAL';
    }
  }

  static PairsSignal fromWire(String? value) {
    switch (value) {
      case 'LONG_SPREAD':
        return PairsSignal.longSpread;
      case 'SHORT_SPREAD':
        return PairsSignal.shortSpread;
      case 'UNWIND_MEAN_REVERSION':
        return PairsSignal.unwindMeanReversion;
      case 'STOP_LOSS_DIVERGENCE':
        return PairsSignal.stopLossDivergence;
      default:
        return PairsSignal.neutral;
    }
  }
}

/// Curated liquid sector pair definition.
class SectorPairPreset {
  final String symbolA;
  final String symbolB;
  final String sectorLabel;
  final double typicalBorrowFeeApr;

  const SectorPairPreset({
    required this.symbolA,
    required this.symbolB,
    required this.sectorLabel,
    this.typicalBorrowFeeApr = 0.5,
  });

  String get pairId => '$symbolA/$symbolB';
}

/// Result of Engle-Granger two-step cointegration and ADF stationarity test.
class PairsCointegrationResult {
  final String symbolA;
  final String symbolB;
  final int sampleSize;
  final double hedgeRatio;
  final double intercept;
  final double spreadMean;
  final double spreadStdDev;
  final double currentSpread;
  final double zScore;
  final double adfTStat;
  final double adfPValueApprox;
  final bool isCointegrated;
  final double? halfLifeDays;
  final double correlation;
  final PairsSignal signal;
  final List<double> zScoreSeries;

  const PairsCointegrationResult({
    required this.symbolA,
    required this.symbolB,
    required this.sampleSize,
    required this.hedgeRatio,
    required this.intercept,
    required this.spreadMean,
    required this.spreadStdDev,
    required this.currentSpread,
    required this.zScore,
    required this.adfTStat,
    required this.adfPValueApprox,
    required this.isCointegrated,
    required this.halfLifeDays,
    required this.correlation,
    required this.signal,
    this.zScoreSeries = const [],
  });

  String get pairId => '$symbolA/$symbolB';

  String get significanceLabel {
    if (adfPValueApprox <= 0.01) return 'p ≤ 0.01';
    if (adfPValueApprox <= 0.05) return 'p ≤ 0.05';
    if (adfPValueApprox <= 0.10) return 'p ≤ 0.10';
    return 'p > 0.10';
  }

  /// Human-readable directional leg summary for the current signal.
  String get legInstruction {
    switch (signal) {
      case PairsSignal.longSpread:
        return 'Long $symbolA / Short $symbolB';
      case PairsSignal.shortSpread:
        return 'Short $symbolA / Long $symbolB';
      case PairsSignal.unwindMeanReversion:
        return 'Close both legs (mean reversion)';
      case PairsSignal.stopLossDivergence:
        return 'Abort / close both legs (stop-loss)';
      case PairsSignal.neutral:
        return 'Await ±2.0σ divergence';
    }
  }

  Map<String, dynamic> toJson() => {
        'symbolA': symbolA,
        'symbolB': symbolB,
        'sampleSize': sampleSize,
        'hedgeRatio': hedgeRatio,
        'intercept': intercept,
        'spreadMean': spreadMean,
        'spreadStdDev': spreadStdDev,
        'currentSpread': currentSpread,
        'zScore': zScore,
        'adfTStat': adfTStat,
        'adfPValueApprox': adfPValueApprox,
        'isCointegrated': isCointegrated,
        'halfLifeDays': halfLifeDays,
        'correlation': correlation,
        'signal': signal.wireValue,
        'zScoreSeries': zScoreSeries,
      };

  factory PairsCointegrationResult.fromJson(Map<String, dynamic> json) {
    double numOrZero(dynamic v) {
      if (v is num && v.isFinite) return v.toDouble();
      return 0.0;
    }

    final rawHalfLife = json['halfLifeDays'];
    final rawSeries = json['zScoreSeries'];
    return PairsCointegrationResult(
      symbolA: (json['symbolA'] ?? 'A').toString().toUpperCase(),
      symbolB: (json['symbolB'] ?? 'B').toString().toUpperCase(),
      sampleSize: (json['sampleSize'] as num?)?.toInt() ?? 0,
      hedgeRatio: numOrZero(json['hedgeRatio']),
      intercept: numOrZero(json['intercept']),
      spreadMean: numOrZero(json['spreadMean']),
      spreadStdDev: numOrZero(json['spreadStdDev']),
      currentSpread: numOrZero(json['currentSpread']),
      zScore: numOrZero(json['zScore']),
      adfTStat: numOrZero(json['adfTStat']),
      adfPValueApprox: json['adfPValueApprox'] is num &&
              (json['adfPValueApprox'] as num).isFinite
          ? (json['adfPValueApprox'] as num).toDouble()
          : 0.5,
      isCointegrated: json['isCointegrated'] == true,
      halfLifeDays:
          rawHalfLife is num && rawHalfLife.isFinite && rawHalfLife > 0
              ? rawHalfLife.toDouble()
              : null,
      correlation: numOrZero(json['correlation']),
      signal: PairsSignal.fromWire(json['signal'] as String?),
      zScoreSeries: rawSeries is List
          ? rawSeries
              .whereType<num>()
              .map((e) => e.toDouble())
              .where((e) => e.isFinite)
              .toList(growable: false)
          : const [],
    );
  }
}

/// Pre-flight execution guard outcome for a dual-leg pairs trade.
class PairsExecutionGuardResult {
  final bool allowed;
  final String reason;
  final bool simulatedPaperMode;

  const PairsExecutionGuardResult({
    required this.allowed,
    required this.reason,
    this.simulatedPaperMode = false,
  });
}

/// Outcome of a deterministic historical StatArb pairs backtest simulation.
class PairsBacktestResult {
  final String symbolA;
  final String symbolB;
  final int windowSize;
  final int barsEvaluated;
  final int tradeCount;
  final int winCount;
  final double winRate;
  final double totalReturnPercent;
  final double maxDrawdownPercent;
  final double sharpeRatio;
  final List<double> equityCurve;

  const PairsBacktestResult({
    required this.symbolA,
    required this.symbolB,
    required this.windowSize,
    required this.barsEvaluated,
    required this.tradeCount,
    required this.winCount,
    required this.winRate,
    required this.totalReturnPercent,
    required this.maxDrawdownPercent,
    required this.sharpeRatio,
    this.equityCurve = const [],
  });

  String get pairId => '$symbolA/$symbolB';
}

/// Result of an atomic dual-leg pairs execution attempt.
class PairsExecutionOutcome {
  final bool succeeded;
  final bool rolledBackLegA;
  final String message;
  final String? legAOrderId;
  final String? legBOrderId;

  const PairsExecutionOutcome({
    required this.succeeded,
    this.rolledBackLegA = false,
    required this.message,
    this.legAOrderId,
    this.legBOrderId,
  });
}

/// Result of comparing a pair's current rolling hedge ratio against entry β.
class BetaDriftAssessment {
  final String pairId;
  final double entryBeta;
  final double currentBeta;
  final double driftPercent;
  final bool requiresRebalance;
  final int legAShares;
  final int entryLegBShares;
  final int currentLegBShares;

  const BetaDriftAssessment({
    required this.pairId,
    required this.entryBeta,
    required this.currentBeta,
    required this.driftPercent,
    required this.requiresRebalance,
    required this.legAShares,
    required this.entryLegBShares,
    required this.currentLegBShares,
  });

  int get rebalanceShareDelta => currentLegBShares - entryLegBShares;
}

/// Deterministic on-device Engle-Granger cointegration, ADF stationarity,
/// spread Z-score signal, and borrow/margin guard engine.
class PairsTradingService {
  const PairsTradingService._();

  static const double defaultEntryZScore = 2.0;
  static const double defaultUnwindZScore = 0.25;
  static const double defaultStopLossZScore = 3.5;
  static const double defaultMaxBorrowFeeAprPercent = 10.0;
  static const double defaultMaxLegSlippagePercent = 1.0;

  static const List<SectorPairPreset> defaultPairs = [
    SectorPairPreset(
      symbolA: 'NVDA',
      symbolB: 'AMD',
      sectorLabel: 'Semiconductors',
      typicalBorrowFeeApr: 0.35,
    ),
    SectorPairPreset(
      symbolA: 'XOM',
      symbolB: 'CVX',
      sectorLabel: 'Energy',
      typicalBorrowFeeApr: 0.25,
    ),
    SectorPairPreset(
      symbolA: 'GOOGL',
      symbolB: 'META',
      sectorLabel: 'Communication',
      typicalBorrowFeeApr: 0.30,
    ),
    SectorPairPreset(
      symbolA: 'SPY',
      symbolB: 'IWM',
      sectorLabel: 'Index ETFs',
      typicalBorrowFeeApr: 0.45,
    ),
    SectorPairPreset(
      symbolA: 'MSFT',
      symbolB: 'AAPL',
      sectorLabel: 'Mega-Cap Tech',
      typicalBorrowFeeApr: 0.25,
    ),
    SectorPairPreset(
      symbolA: 'JPM',
      symbolB: 'BAC',
      sectorLabel: 'Financials',
      typicalBorrowFeeApr: 0.30,
    ),
  ];

  /// Classifies a spread Z-score into a market-neutral StatArb signal.
  static PairsSignal classifySignal(
    double zScore, {
    double entryZScore = defaultEntryZScore,
    double unwindZScore = defaultUnwindZScore,
    double stopLossZScore = defaultStopLossZScore,
  }) {
    if (!zScore.isFinite) return PairsSignal.neutral;
    final absZ = zScore.abs();
    if (absZ >= stopLossZScore) return PairsSignal.stopLossDivergence;
    if (zScore <= -entryZScore) return PairsSignal.longSpread;
    if (zScore >= entryZScore) return PairsSignal.shortSpread;
    if (absZ <= unwindZScore) return PairsSignal.unwindMeanReversion;
    return PairsSignal.neutral;
  }

  /// Computes Engle-Granger two-step cointegration and ADF t-stat over the
  /// trailing [windowSize] observations. Uses O(1) auxiliary space for the
  /// regression passes; optionally records [zScoreSeries] for chart display.
  static PairsCointegrationResult? computeCointegration(
    List<double> pricesA,
    List<double> pricesB, {
    String symbolA = 'A',
    String symbolB = 'B',
    int windowSize = 60,
    double entryZScore = defaultEntryZScore,
    double unwindZScore = defaultUnwindZScore,
    double stopLossZScore = defaultStopLossZScore,
    bool includeZScoreSeries = true,
  }) {
    final minLen = math.min(pricesA.length, pricesB.length);
    if (minLen < 20 || windowSize < 20) return null;

    final startIdx = math.max(0, minLen - windowSize);
    if (minLen - startIdx < 20) return null;

    // Pass 1: OLS (A = intercept + hedgeRatio * B) and Pearson correlation.
    double sumX = 0;
    double sumY = 0;
    double sumXY = 0;
    double sumX2 = 0;
    double sumY2 = 0;
    int validCount = 0;

    for (var i = startIdx; i < minLen; i++) {
      final a = pricesA[i];
      final b = pricesB[i];
      if (!a.isFinite || !b.isFinite) continue;
      sumX += b;
      sumY += a;
      sumXY += b * a;
      sumX2 += b * b;
      sumY2 += a * a;
      validCount++;
    }

    if (validCount < 20) return null;

    final meanX = sumX / validCount;
    final meanY = sumY / validCount;
    final varXNum = sumX2 - validCount * meanX * meanX;
    final varYNum = sumY2 - validCount * meanY * meanY;
    final covNum = sumXY - validCount * meanX * meanY;

    if (varXNum <= 1e-12) return null;

    final hedgeRatio = covNum / varXNum;
    final intercept = meanY - hedgeRatio * meanX;
    final corrDen = math.sqrt(math.max(0.0, varXNum * varYNum));
    final correlation = corrDen > 1e-12 ? (covNum / corrDen) : 0.0;

    // Pass 2: Spread mean & std dev.
    double sumS = 0;
    double sumS2 = 0;
    double currentSpread = 0;
    int sCount = 0;

    for (var i = startIdx; i < minLen; i++) {
      final a = pricesA[i];
      final b = pricesB[i];
      if (!a.isFinite || !b.isFinite) continue;
      final s = a - (intercept + hedgeRatio * b);
      sumS += s;
      sumS2 += s * s;
      currentSpread = s;
      sCount++;
    }

    final spreadMean = sumS / sCount;
    final spreadVar = math.max(0.0, sumS2 / sCount - spreadMean * spreadMean);
    final spreadStdDev = math.sqrt(spreadVar);
    final zScore = spreadStdDev > 1e-12
        ? (currentSpread - spreadMean) / spreadStdDev
        : 0.0;

    // Pass 3: ADF regression (dS_t = c + gamma * S_{t-1} + e_t) and optional
    // Z-score series extraction.
    double? prevS;
    int adfN = 0;
    double sumLag = 0;
    double sumDiff = 0;
    double sumLag2 = 0;
    double sumLagDiff = 0;
    final series = includeZScoreSeries ? <double>[] : const <double>[];

    for (var i = startIdx; i < minLen; i++) {
      final a = pricesA[i];
      final b = pricesB[i];
      if (!a.isFinite || !b.isFinite) continue;
      final s = a - (intercept + hedgeRatio * b);
      if (includeZScoreSeries) {
        series
            .add(spreadStdDev > 1e-12 ? (s - spreadMean) / spreadStdDev : 0.0);
      }
      if (prevS != null) {
        final ds = s - prevS;
        sumLag += prevS;
        sumDiff += ds;
        sumLag2 += prevS * prevS;
        sumLagDiff += prevS * ds;
        adfN++;
      }
      prevS = s;
    }

    double adfTStat = 0.0;
    double? halfLifeDays;

    if (adfN >= 10) {
      final meanLag = sumLag / adfN;
      final meanDiff = sumDiff / adfN;
      final sxx = sumLag2 - adfN * meanLag * meanLag;
      final sxy = sumLagDiff - adfN * meanLag * meanDiff;

      if (sxx > 1e-12) {
        final gamma = sxy / sxx;
        final adfIntercept = meanDiff - gamma * meanLag;

        double rss = 0;
        double? prev;
        for (var i = startIdx; i < minLen; i++) {
          final a = pricesA[i];
          final b = pricesB[i];
          if (!a.isFinite || !b.isFinite) continue;
          final s = a - (intercept + hedgeRatio * b);
          if (prev != null) {
            final ds = s - prev;
            final err = ds - (adfIntercept + gamma * prev);
            rss += err * err;
          }
          prev = s;
        }

        final dof = math.max(1, adfN - 2);
        final sigma2 = rss / dof;
        final seGamma = math.sqrt(math.max(0.0, sigma2 / sxx));
        if (seGamma > 1e-12) {
          adfTStat = gamma / seGamma;
        } else if (gamma < 0) {
          adfTStat = -10.0;
        }

        if (gamma < 0 && gamma > -2) {
          final phi = 1.0 + gamma;
          if (phi > 0 && phi < 1) {
            final hl = -math.ln2 / math.log(phi);
            if (hl.isFinite && hl > 0) {
              halfLifeDays = hl;
            }
          }
        }
      }
    }

    // MacKinnon Engle-Granger critical values (2 variables, with constant).
    double adfPValueApprox = 0.50;
    if (adfTStat <= -3.90) {
      adfPValueApprox = 0.01;
    } else if (adfTStat <= -3.34) {
      adfPValueApprox = 0.05;
    } else if (adfTStat <= -3.04) {
      adfPValueApprox = 0.10;
    } else if (adfTStat <= -2.50) {
      adfPValueApprox = 0.25;
    }

    final isCointegrated = adfTStat <= -3.34;
    final signal = classifySignal(
      zScore,
      entryZScore: entryZScore,
      unwindZScore: unwindZScore,
      stopLossZScore: stopLossZScore,
    );

    return PairsCointegrationResult(
      symbolA: symbolA.trim().toUpperCase(),
      symbolB: symbolB.trim().toUpperCase(),
      sampleSize: validCount,
      hedgeRatio: hedgeRatio,
      intercept: intercept,
      spreadMean: spreadMean,
      spreadStdDev: spreadStdDev,
      currentSpread: currentSpread,
      zScore: zScore,
      adfTStat: adfTStat,
      adfPValueApprox: adfPValueApprox,
      isCointegrated: isCointegrated,
      halfLifeDays: halfLifeDays,
      correlation: correlation,
      signal: signal,
      zScoreSeries: series,
    );
  }

  /// Validates borrow availability, margin eligibility, and slippage guard
  /// before allowing a dual-leg statistical arbitrage entry.
  ///
  /// In Paper mode ([isPaperMode] == true), live margin/borrow blocks are
  /// bypassed and flagged as simulated while still enforcing cointegration
  /// and slippage sanity checks.
  static PairsExecutionGuardResult validatePairsEntry({
    required PairsCointegrationResult result,
    required bool isPaperMode,
    required bool isMarginAccount,
    required bool shortLegBorrowAvailable,
    required double borrowFeeAprPercent,
    double entryZScore = defaultEntryZScore,
    double maxBorrowFeeAprPercent = defaultMaxBorrowFeeAprPercent,
    double legSlippagePercent = 0.0,
    double maxLegSlippagePercent = defaultMaxLegSlippagePercent,
  }) {
    if (!result.isCointegrated) {
      return const PairsExecutionGuardResult(
        allowed: false,
        reason: 'Pair is not statistically cointegrated (ADF p > 0.05).',
      );
    }

    if (result.signal != PairsSignal.longSpread &&
        result.signal != PairsSignal.shortSpread) {
      final threshold = entryZScore.isFinite ? entryZScore.abs() : 2.0;
      return PairsExecutionGuardResult(
        allowed: false,
        reason: 'Signal is ${result.signal.label}; requires '
            '±${threshold.toStringAsFixed(1)}σ entry.',
      );
    }

    if (!legSlippagePercent.isFinite ||
        legSlippagePercent.abs() > maxLegSlippagePercent) {
      return PairsExecutionGuardResult(
        allowed: false,
        reason: 'Estimated leg slippage exceeds '
            '${maxLegSlippagePercent.toStringAsFixed(2)}% cap.',
      );
    }

    if (isPaperMode) {
      return const PairsExecutionGuardResult(
        allowed: true,
        simulatedPaperMode: true,
        reason: 'Simulated Paper mode — live margin/borrow checks bypassed.',
      );
    }

    if (!isMarginAccount) {
      return const PairsExecutionGuardResult(
        allowed: false,
        reason: 'Live short leg requires an enabled margin account.',
      );
    }

    if (!shortLegBorrowAvailable) {
      return const PairsExecutionGuardResult(
        allowed: false,
        reason: 'Short leg is currently hard-to-borrow / unavailable.',
      );
    }

    if (!borrowFeeAprPercent.isFinite ||
        borrowFeeAprPercent < 0 ||
        borrowFeeAprPercent > maxBorrowFeeAprPercent) {
      return PairsExecutionGuardResult(
        allowed: false,
        reason: 'Borrow fee exceeds '
            '${maxBorrowFeeAprPercent.toStringAsFixed(1)}% APR limit.',
      );
    }

    return const PairsExecutionGuardResult(
      allowed: true,
      reason: 'Margin, borrow availability, and fee checks passed.',
    );
  }

  /// Computes the integer hedge-ratio share count for Leg B given [legAShares]
  /// and the OLS [hedgeRatio] (β). Always returns a non-negative integer.
  static int computeHedgeLegBShares(int legAShares, double hedgeRatio) {
    if (legAShares <= 0 || !hedgeRatio.isFinite) return 0;
    return (legAShares * hedgeRatio.abs()).round();
  }

  static const String _customPairsPrefsKey = 'pairs_custom_watchlist_v1';
  static const double defaultBetaDriftThresholdPercent = 15.0;

  /// Loads user-saved custom sector pairs from [SharedPreferences].
  static Future<List<SectorPairPreset>> loadCustomPairs({
    SharedPreferences? prefs,
  }) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final raw = store.getString(_customPairsPrefsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <SectorPairPreset>[];
      for (final item in decoded) {
        if (item is! Map) continue;
        final a = (item['symbolA'] ?? '').toString().trim().toUpperCase();
        final b = (item['symbolB'] ?? '').toString().trim().toUpperCase();
        if (a.isEmpty || b.isEmpty || a == b) continue;
        out.add(SectorPairPreset(
          symbolA: a,
          symbolB: b,
          sectorLabel: (item['sectorLabel'] ?? 'Custom').toString(),
          typicalBorrowFeeApr: (item['typicalBorrowFeeApr'] is num &&
                  (item['typicalBorrowFeeApr'] as num).isFinite)
              ? (item['typicalBorrowFeeApr'] as num).toDouble()
              : 0.5,
        ));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Persists [pairs] to [SharedPreferences] for custom pair alerts/watchlist.
  static Future<void> saveCustomPairs(
    List<SectorPairPreset> pairs, {
    SharedPreferences? prefs,
  }) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final payload = pairs
        .map((p) => {
              'symbolA': p.symbolA.trim().toUpperCase(),
              'symbolB': p.symbolB.trim().toUpperCase(),
              'sectorLabel': p.sectorLabel,
              'typicalBorrowFeeApr': p.typicalBorrowFeeApr,
            })
        .toList(growable: false);
    await store.setString(_customPairsPrefsKey, jsonEncode(payload));
  }

  /// Evaluates whether a pair's rolling hedge ratio β has drifted materially
  /// from [entryBeta] (default threshold: `>= 15%`), returning Leg B resize
  /// guidance to preserve market neutrality.
  static BetaDriftAssessment? evaluateBetaDrift({
    required String pairId,
    required double entryBeta,
    required double currentBeta,
    int legAShares = 50,
    double thresholdPercent = defaultBetaDriftThresholdPercent,
  }) {
    if (!entryBeta.isFinite ||
        !currentBeta.isFinite ||
        entryBeta.abs() <= 1e-6 ||
        legAShares <= 0) {
      return null;
    }
    final driftPct = ((currentBeta - entryBeta) / entryBeta.abs()) * 100.0;
    final requiresRebalance = driftPct.abs() >= thresholdPercent;
    return BetaDriftAssessment(
      pairId: pairId,
      entryBeta: entryBeta,
      currentBeta: currentBeta,
      driftPercent: driftPct,
      requiresRebalance: requiresRebalance,
      legAShares: legAShares,
      entryLegBShares: computeHedgeLegBShares(legAShares, entryBeta),
      currentLegBShares: computeHedgeLegBShares(legAShares, currentBeta),
    );
  }

  /// Prioritizes [results] containing any ticker in [heldSymbols] first while
  /// preserving relative order within held and non-held groups.
  static List<PairsCointegrationResult> prioritizeForHoldings(
    List<PairsCointegrationResult> results,
    Set<String> heldSymbols,
  ) {
    if (heldSymbols.isEmpty || results.length <= 1) return results;
    final normalized = heldSymbols.map((s) => s.trim().toUpperCase()).toSet();
    final matched = <PairsCointegrationResult>[];
    final rest = <PairsCointegrationResult>[];
    for (final r in results) {
      if (normalized.contains(r.symbolA) || normalized.contains(r.symbolB)) {
        matched.add(r);
      } else {
        rest.add(r);
      }
    }
    return [...matched, ...rest];
  }

  /// Finds the best matching pairs evaluation for [symbol] (preferring
  /// cointegrated pairs and larger |Z| divergence).
  static PairsCointegrationResult? findPeerResult(
    String symbol,
    List<PairsCointegrationResult> results,
  ) {
    final target = symbol.trim().toUpperCase();
    if (target.isEmpty) return null;
    PairsCointegrationResult? best;
    for (final r in results) {
      if (r.symbolA != target && r.symbolB != target) continue;
      if (best == null) {
        best = r;
        continue;
      }
      if (r.isCointegrated && !best.isCointegrated) {
        best = r;
      } else if (r.isCointegrated == best.isCointegrated &&
          r.zScore.abs() > best.zScore.abs()) {
        best = r;
      }
    }
    return best;
  }

  /// Runs a deterministic on-device rolling StatArb backtest across [pricesA]
  /// and [pricesB], net of annualized [borrowFeeAprPercent] and per-leg
  /// [slippageBps]. Uses bounded loops and scalar trade state.
  static PairsBacktestResult? runPairsBacktest(
    List<double> pricesA,
    List<double> pricesB, {
    String symbolA = 'A',
    String symbolB = 'B',
    int windowSize = 30,
    double entryZScore = defaultEntryZScore,
    double unwindZScore = defaultUnwindZScore,
    double stopLossZScore = defaultStopLossZScore,
    double borrowFeeAprPercent = 0.5,
    double slippageBps = 5.0,
  }) {
    final minLen = math.min(pricesA.length, pricesB.length);
    if (minLen < windowSize + 5 || windowSize < 20) return null;

    double equity = 1.0;
    double peak = 1.0;
    double maxDd = 0.0;
    int positionDir = 0; // +1 long spread, -1 short spread, 0 flat
    double entrySpreadReturnBase = 1.0;
    double entryA = 0.0;
    double entryB = 0.0;
    double entryBeta = 1.0;
    int entryBar = 0;
    int tradeCount = 0;
    int winCount = 0;

    final curve = <double>[1.0];
    final barReturns = <double>[];
    final slipFraction = math.max(0.0, slippageBps) / 10000.0;
    final dailyBorrow = math.max(0.0, borrowFeeAprPercent) / 100.0 / 252.0;

    for (var end = windowSize; end < minLen; end++) {
      final aNow = pricesA[end];
      final bNow = pricesB[end];
      if (!aNow.isFinite || !bNow.isFinite || aNow <= 0 || bNow <= 0) continue;

      final eval = computeCointegration(
        pricesA.sublist(end - windowSize + 1, end + 1),
        pricesB.sublist(end - windowSize + 1, end + 1),
        symbolA: symbolA,
        symbolB: symbolB,
        windowSize: windowSize,
        entryZScore: entryZScore,
        unwindZScore: unwindZScore,
        stopLossZScore: stopLossZScore,
        includeZScoreSeries: false,
      );
      if (eval == null) continue;

      final prevEq = equity;
      if (positionDir == 0) {
        if (eval.isCointegrated &&
            (eval.signal == PairsSignal.longSpread ||
                eval.signal == PairsSignal.shortSpread)) {
          positionDir = eval.signal == PairsSignal.longSpread ? 1 : -1;
          entryA = aNow;
          entryB = bNow;
          entryBeta = eval.hedgeRatio.abs().clamp(0.1, 10.0);
          entrySpreadReturnBase = math.max(1e-6, entryA + entryBeta * entryB);
          entryBar = end;
          equity *= (1.0 - slipFraction);
        }
      } else {
        final shouldExit = eval.signal == PairsSignal.unwindMeanReversion ||
            eval.signal == PairsSignal.stopLossDivergence ||
            !eval.isCointegrated ||
            (positionDir == 1 && eval.signal == PairsSignal.shortSpread) ||
            (positionDir == -1 && eval.signal == PairsSignal.longSpread) ||
            end == minLen - 1;

        if (shouldExit) {
          final pnlA = (aNow - entryA) * positionDir;
          final pnlB = (bNow - entryB) * (-positionDir * entryBeta);
          final heldDays = math.max(1, end - entryBar);
          final borrowCost = entrySpreadReturnBase * dailyBorrow * heldDays;
          final rawRet = (pnlA + pnlB - borrowCost) / entrySpreadReturnBase;
          final clampedRet = rawRet.isFinite ? rawRet.clamp(-0.95, 2.0) : 0.0;
          equity *= (1.0 + clampedRet - slipFraction);
          if (clampedRet - slipFraction > 0) winCount++;
          tradeCount++;
          positionDir = 0;
        }
      }

      if (!equity.isFinite || equity <= 0.01) equity = 0.01;
      if (equity > peak) peak = equity;
      final dd = peak > 0 ? (peak - equity) / peak : 0.0;
      if (dd > maxDd) maxDd = dd;
      barReturns.add(prevEq > 0 ? (equity - prevEq) / prevEq : 0.0);
      curve.add(equity);
    }

    double sharpe = 0.0;
    if (barReturns.length >= 2) {
      double sumR = 0.0;
      for (final r in barReturns) {
        sumR += r;
      }
      final meanR = sumR / barReturns.length;
      double varSum = 0.0;
      for (final r in barReturns) {
        final d = r - meanR;
        varSum += d * d;
      }
      final stdR = math.sqrt(varSum / barReturns.length);
      if (stdR > 1e-12) {
        sharpe = (meanR / stdR) * math.sqrt(252.0);
      }
    }

    return PairsBacktestResult(
      symbolA: symbolA.trim().toUpperCase(),
      symbolB: symbolB.trim().toUpperCase(),
      windowSize: windowSize,
      barsEvaluated: minLen - windowSize,
      tradeCount: tradeCount,
      winCount: winCount,
      winRate: tradeCount > 0 ? winCount / tradeCount : 0.0,
      totalReturnPercent: (equity - 1.0) * 100.0,
      maxDrawdownPercent: maxDd * 100.0,
      sharpeRatio: sharpe.isFinite ? sharpe : 0.0,
      equityCurve: curve,
    );
  }

  /// Generates a deterministic Demo backtest result for [pairId].
  static PairsBacktestResult? runDemoBacktest(
    String symbolA,
    String symbolB, {
    int windowSize = 30,
  }) {
    final normA = symbolA.trim().toUpperCase();
    final normB = symbolB.trim().toUpperCase();
    final presetIdx = defaultPairs.indexWhere(
      (p) => p.symbolA == normA && p.symbolB == normB,
    );
    final phase = presetIdx >= 0 ? presetIdx * 0.7 : 0.35;
    final beta = presetIdx == 1
        ? 0.78
        : presetIdx == 2
            ? 0.30
            : presetIdx == 3
                ? 2.45
                : presetIdx == 4
                    ? 1.82
                    : presetIdx == 5
                        ? 5.10
                        : 0.86;
    final baseB = presetIdx == 2 ? 580.0 : (presetIdx == 5 ? 45.0 : 160.0);
    final borrowApr =
        presetIdx >= 0 ? defaultPairs[presetIdx].typicalBorrowFeeApr : 0.5;

    final bars = math.max(90, windowSize + 60);
    final a = <double>[];
    final b = <double>[];
    var priceB = baseB;
    var spread = 0.0;
    for (var i = 0; i < bars; i++) {
      final u1 = math.sin(i * 12.9898 + phase * 78.233) * 43758.5453;
      final u2 = math.cos(i * 4.1414 + phase * 19.71) * 19341.1234;
      final n1 = (u1 - u1.floorToDouble()) - 0.5;
      final n2 = (u2 - u2.floorToDouble()) - 0.5;
      priceB = math.max(1.0, priceB + (n1 + n2) * (baseB * 0.015));
      spread = 0.10 * spread + (n1 - n2) * (baseB * 0.025);
      b.add(priceB);
      a.add(6.0 + beta * priceB + spread);
    }

    return runPairsBacktest(
      a,
      b,
      symbolA: normA,
      symbolB: normB,
      windowSize: math.min(windowSize, 60),
      borrowFeeAprPercent: borrowApr,
    );
  }

  /// Generates deterministic Demo Mode cointegration evaluations for all
  /// curated sector pairs so the monitor renders realistic offline analytics.
  static List<PairsCointegrationResult> evaluateDemoPairs({
    int windowSize = 60,
  }) {
    final specs = <({
      SectorPairPreset preset,
      double baseB,
      double beta,
      double alpha,
      double spreadAmp,
      double terminalShock,
      double phase,
    })>[
      (
        preset: defaultPairs[0],
        baseB: 155.0,
        beta: 0.86,
        alpha: 4.5,
        spreadAmp: 1.4,
        terminalShock: -3.2,
        phase: 0.0,
      ),
      (
        preset: defaultPairs[1],
        baseB: 148.0,
        beta: 0.78,
        alpha: 3.2,
        spreadAmp: 1.2,
        terminalShock: 2.9,
        phase: 0.8,
      ),
      (
        preset: defaultPairs[2],
        baseB: 580.0,
        beta: 0.30,
        alpha: 12.0,
        spreadAmp: 1.5,
        terminalShock: 0.15,
        phase: 1.4,
      ),
      (
        preset: defaultPairs[3],
        baseB: 225.0,
        beta: 2.45,
        alpha: 18.0,
        spreadAmp: 2.2,
        terminalShock: 1.9,
        phase: 2.1,
      ),
      (
        preset: defaultPairs[4],
        baseB: 230.0,
        beta: 1.82,
        alpha: 10.0,
        spreadAmp: 1.9,
        terminalShock: -1.4,
        phase: 2.8,
      ),
      (
        preset: defaultPairs[5],
        baseB: 45.0,
        beta: 5.10,
        alpha: 8.0,
        spreadAmp: 1.6,
        terminalShock: 6.2,
        phase: 3.5,
      ),
    ];

    final out = <PairsCointegrationResult>[];
    for (final spec in specs) {
      final a = <double>[];
      final b = <double>[];
      var priceB = spec.baseB;
      var spread = 0.0;
      for (var i = 0; i < windowSize; i++) {
        // Deterministic pseudo-random normal-like shock (Box-Muller free).
        final u1 = math.sin(i * 12.9898 + spec.phase * 78.233) * 43758.5453;
        final u2 = math.cos(i * 4.1414 + spec.phase * 19.71) * 19341.1234;
        final n1 = (u1 - u1.floorToDouble()) - 0.5;
        final n2 = (u2 - u2.floorToDouble()) - 0.5;
        final drift = (n1 + n2) * (spec.baseB * 0.018);
        priceB = math.max(1.0, priceB + drift);

        // Mean-reverting OU/AR(1) spread (phi ~ 0.10 keeps chart organic
        // while staying statistically cointegrated at p <= 0.05 on 60d window).
        final eps = (n1 - n2) * spec.spreadAmp * 1.5;
        spread = 0.10 * spread + eps;
        if (i >= windowSize - 2) {
          spread = i == windowSize - 1
              ? spec.terminalShock
              : spec.terminalShock * 0.75;
        }
        b.add(priceB);
        a.add(spec.alpha + spec.beta * priceB + spread);
      }
      final result = computeCointegration(
        a,
        b,
        symbolA: spec.preset.symbolA,
        symbolB: spec.preset.symbolB,
        windowSize: windowSize,
      );
      if (result != null) out.add(result);
    }
    return out;
  }
}
