import 'dart:math' as math;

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
      for (var i = 0; i < windowSize; i++) {
        priceB += math.sin(i * 0.42 + spec.phase) * (spec.baseB * 0.012) +
            math.cos(i * 0.19 + spec.phase) * (spec.baseB * 0.006);
        var spread = math.sin(i * 1.25 + spec.phase) * spec.spreadAmp;
        if (i >= windowSize - 2) {
          spread = spec.terminalShock;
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
