import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:robinhood_options_mobile/model/backtesting_models.dart';

/// Single dated equity observation normalized to UTC midnight.
class StrategyEquityPoint {
  final DateTime date;
  final double equity;

  const StrategyEquityPoint({
    required this.date,
    required this.equity,
  });
}

/// Named strategy equity curve consumed by [StrategyPortfolioBlenderService].
class StrategyEquitySeries {
  final String id;
  final String label;
  final List<StrategyEquityPoint> points;

  const StrategyEquitySeries({
    required this.id,
    required this.label,
    required this.points,
  });

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _formatRange(DateTime start, DateTime end) {
    final sMon = _months[start.month - 1];
    final eMon = _months[end.month - 1];
    final yr = end.year % 100;
    if (start.year == end.year && start.month == end.month) {
      return "$sMon '$yr";
    }
    if (start.year == end.year) {
      return "$sMon–$eMon '$yr";
    }
    return "$sMon '${start.year % 100}–$eMon '$yr";
  }

  /// Converts a saved [BacktestResult] into a normalized [StrategyEquitySeries].
  factory StrategyEquitySeries.fromBacktestResult(
    BacktestResult result, {
    required String id,
    String? fallbackLabel,
  }) {
    final rawName = result.templateName?.trim();
    final symLabel = result.config.symbolFilter.isNotEmpty
        ? result.config.symbolFilter.first.toUpperCase()
        : 'Multi';

    final parsed = <StrategyEquityPoint>[];
    for (final row in result.equityCurve) {
      final rawTs = row['timestamp'];
      final rawEq = row['equity'];
      final date = _parseUtcDay(rawTs);
      final eq = rawEq is num ? rawEq.toDouble() : double.nan;
      if (date != null && eq.isFinite && eq > 0) {
        parsed.add(StrategyEquityPoint(date: date, equity: eq));
      }
    }
    parsed.sort((a, b) => a.date.compareTo(b.date));

    final rangeSuffix = parsed.length >= 2
        ? ' · ${_formatRange(parsed.first.date, parsed.last.date)}'
        : '';
    final label = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : (fallbackLabel ?? '$symLabel$rangeSuffix');

    return StrategyEquitySeries(id: id, label: label, points: parsed);
  }

  static DateTime? _parseUtcDay(dynamic raw) {
    DateTime? dt;
    if (raw is DateTime) {
      dt = raw.toUtc();
    } else if (raw is Timestamp) {
      dt = raw.toDate().toUtc();
    } else if (raw is num && raw.isFinite) {
      final intVal = raw.toInt();
      final ms = intVal > 100000000000 ? intVal : intVal * 1000;
      dt = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    } else if (raw is String) {
      dt = DateTime.tryParse(raw)?.toUtc();
    }
    if (dt == null) return null;
    return DateTime.utc(dt.year, dt.month, dt.day);
  }
}

/// Output of combining 2+ aligned strategy equity curves with custom weights.
class BlendedPortfolioResult {
  final List<StrategyEquitySeries> strategies;
  final List<DateTime> alignedDates;
  final Map<String, double> normalizedWeights;
  final List<double> blendedCurve; // Base-100 indexed
  final Map<String, List<double>> individualCurves; // Base-100 indexed
  final double totalReturnPercent;
  final double annualizedReturnPercent;
  final double annualizedVolatilityPercent;
  final double maxDrawdownPercent;
  final double sharpeRatio;
  final double sortinoRatio;
  final double avgIndividualMaxDrawdownPercent;
  final double bestIndividualSharpeRatio;
  final List<List<double>> correlationMatrix;
  final double maxOffDiagonalCorrelation;
  final bool hasShortOverlapWarning;
  final bool hasHighCorrelationWarning;
  final List<String> warnings;

  const BlendedPortfolioResult({
    required this.strategies,
    required this.alignedDates,
    required this.normalizedWeights,
    required this.blendedCurve,
    required this.individualCurves,
    required this.totalReturnPercent,
    required this.annualizedReturnPercent,
    required this.annualizedVolatilityPercent,
    required this.maxDrawdownPercent,
    required this.sharpeRatio,
    required this.sortinoRatio,
    required this.avgIndividualMaxDrawdownPercent,
    required this.bestIndividualSharpeRatio,
    required this.correlationMatrix,
    required this.maxOffDiagonalCorrelation,
    required this.hasShortOverlapWarning,
    required this.hasHighCorrelationWarning,
    required this.warnings,
  });

  int get overlapDays => alignedDates.length;

  /// Positive when blended max drawdown is smaller than average individual.
  double get drawdownReductionPercent =>
      avgIndividualMaxDrawdownPercent - maxDrawdownPercent;

  /// Positive when blended Sharpe beats the best single selected strategy.
  double get sharpeDeltaVsBest => sharpeRatio - bestIndividualSharpeRatio;
}

/// Deterministic on-device multi-strategy backtest combiner and return
/// correlation blender.
class StrategyPortfolioBlenderService {
  const StrategyPortfolioBlenderService._();

  static const int minRecommendedOverlapDays = 30;
  static const double highCorrelationThreshold = 0.75;
  static const double _tradingDaysPerYear = 252.0;

  /// Normalizes non-negative finite weights to sum to `1.0`.
  /// Falls back to equal weights when all raw weights are `<= 0` or non-finite.
  static Map<String, double> normalizeWeights(
    List<String> strategyIds,
    Map<String, double> rawWeights,
  ) {
    if (strategyIds.isEmpty) return const {};
    double total = 0.0;
    final sanitized = <String, double>{};
    for (final id in strategyIds) {
      final raw = rawWeights[id] ?? 0.0;
      final clean = (raw.isFinite && raw > 0) ? raw : 0.0;
      sanitized[id] = clean;
      total += clean;
    }
    if (total <= 1e-12) {
      final eq = 1.0 / strategyIds.length;
      return {for (final id in strategyIds) id: eq};
    }
    return {for (final id in strategyIds) id: sanitized[id]! / total};
  }

  /// Combines 2+ [strategies] over their strict UTC day-level date
  /// intersection. Returns `null` if fewer than 2 strategies or fewer than 2
  /// overlapping dates exist.
  static BlendedPortfolioResult? blend({
    required List<StrategyEquitySeries> strategies,
    required Map<String, double> rawWeights,
    double riskFreeRateAnnual = 0.0,
  }) {
    if (strategies.length < 2) return null;

    // Build day -> equity lookup per strategy (last observation wins per day).
    final maps = <Map<DateTime, double>>[];
    for (final s in strategies) {
      final m = <DateTime, double>{};
      for (final p in s.points) {
        if (!p.equity.isFinite || p.equity <= 0) continue;
        final day = DateTime.utc(p.date.year, p.date.month, p.date.day);
        m[day] = p.equity;
      }
      if (m.length < 2) return null;
      maps.add(m);
    }

    // Strict date intersection across all selected strategies.
    var common = maps.first.keys.toSet();
    for (var i = 1; i < maps.length; i++) {
      common = common.intersection(maps[i].keys.toSet());
    }
    final alignedDates = common.toList()..sort();
    if (alignedDates.length < 2) return null;

    final ids = strategies.map((s) => s.id).toList(growable: false);
    final weights = normalizeWeights(ids, rawWeights);

    // Base-100 individual curves and daily return series.
    final individualCurves = <String, List<double>>{};
    final returnSeries = <List<double>>[];

    for (var sIdx = 0; sIdx < strategies.length; sIdx++) {
      final m = maps[sIdx];
      final baseEq = m[alignedDates.first]!;
      final indexed = <double>[];
      final rets = <double>[];
      double? prev;
      for (final d in alignedDates) {
        final eq = m[d]!;
        indexed.add((eq / baseEq) * 100.0);
        if (prev != null && prev > 0) {
          final r = (eq - prev) / prev;
          rets.add(r.isFinite ? r : 0.0);
        }
        prev = eq;
      }
      individualCurves[strategies[sIdx].id] = indexed;
      returnSeries.add(rets);
    }

    // Daily rebalanced blended curve (base 100).
    final blendedCurve = <double>[100.0];
    final blendedReturns = <double>[];
    for (var t = 0; t < alignedDates.length - 1; t++) {
      double dayRet = 0.0;
      for (var sIdx = 0; sIdx < strategies.length; sIdx++) {
        final w = weights[strategies[sIdx].id] ?? 0.0;
        dayRet += w * returnSeries[sIdx][t];
      }
      if (!dayRet.isFinite) dayRet = 0.0;
      blendedReturns.add(dayRet);
      final nextVal = blendedCurve.last * (1.0 + dayRet);
      blendedCurve.add(nextVal.isFinite && nextVal > 0 ? nextVal : 0.0);
    }

    final totalReturnPct = (blendedCurve.last - 100.0);
    final periods = blendedReturns.length;
    final years = periods / _tradingDaysPerYear;
    final annReturn = (years > 0 && blendedCurve.last > 0)
        ? (math.pow(blendedCurve.last / 100.0, 1.0 / years).toDouble() - 1.0) *
            100.0
        : 0.0;

    final meanRet = blendedReturns.isEmpty
        ? 0.0
        : blendedReturns.reduce((a, b) => a + b) / blendedReturns.length;
    double sumSq = 0.0;
    double downsideSumSq = 0.0;
    final dailyRf = riskFreeRateAnnual / _tradingDaysPerYear;

    for (final r in blendedReturns) {
      final diff = r - meanRet;
      sumSq += diff * diff;
      final excess = r - dailyRf;
      if (excess < 0) {
        downsideSumSq += excess * excess;
      }
    }

    final variance = periods > 1 ? sumSq / (periods - 1) : 0.0;
    final dailyStd = math.sqrt(math.max(0.0, variance));
    final annVolPct = dailyStd * math.sqrt(_tradingDaysPerYear) * 100.0;

    final sharpe = dailyStd > 1e-12
        ? ((meanRet - dailyRf) / dailyStd) * math.sqrt(_tradingDaysPerYear)
        : 0.0;

    final downsideDev = periods > 0 ? math.sqrt(downsideSumSq / periods) : 0.0;
    final sortino = downsideDev > 1e-12
        ? ((meanRet - dailyRf) / downsideDev) * math.sqrt(_tradingDaysPerYear)
        : 0.0;

    // Max drawdown % over blended curve.
    double computeMaxDd(List<double> curve) {
      double pk = curve.first;
      double ddMax = 0.0;
      for (final v in curve) {
        if (v > pk) pk = v;
        if (pk > 0) {
          final dd = ((pk - v) / pk) * 100.0;
          if (dd > ddMax) ddMax = dd;
        }
      }
      return ddMax;
    }

    final maxDdPct = computeMaxDd(blendedCurve);

    // Individual drawdown & Sharpe benchmarks for diversification comparison.
    double ddSum = 0.0;
    double bestIndSharpe = double.negativeInfinity;
    for (var sIdx = 0; sIdx < strategies.length; sIdx++) {
      final curve = individualCurves[strategies[sIdx].id]!;
      ddSum += computeMaxDd(curve);
      final rets = returnSeries[sIdx];
      if (rets.isNotEmpty) {
        final mu = rets.reduce((a, b) => a + b) / rets.length;
        double sq = 0.0;
        for (final r in rets) {
          final d = r - mu;
          sq += d * d;
        }
        final v = rets.length > 1 ? sq / (rets.length - 1) : 0.0;
        final sd = math.sqrt(math.max(0.0, v));
        final sr = sd > 1e-12
            ? ((mu - dailyRf) / sd) * math.sqrt(_tradingDaysPerYear)
            : 0.0;
        if (sr > bestIndSharpe) bestIndSharpe = sr;
      }
    }
    final avgIndMaxDd =
        strategies.isNotEmpty ? ddSum / strategies.length : maxDdPct;
    if (!bestIndSharpe.isFinite) bestIndSharpe = 0.0;

    // Pairwise Pearson return correlation matrix.
    final k = strategies.length;
    final corr = List.generate(k, (_) => List<double>.filled(k, 0.0));
    double maxOffDiag = double.negativeInfinity;
    for (var i = 0; i < k; i++) {
      corr[i][i] = 1.0;
      for (var j = i + 1; j < k; j++) {
        final r = _pearson(returnSeries[i], returnSeries[j]);
        corr[i][j] = r;
        corr[j][i] = r;
        if (r > maxOffDiag) maxOffDiag = r;
      }
    }
    if (!maxOffDiag.isFinite) maxOffDiag = 0.0;

    final hasShortOverlap = alignedDates.length < minRecommendedOverlapDays;
    final hasHighCorr = maxOffDiag >= highCorrelationThreshold;
    final warnings = <String>[];
    if (hasShortOverlap) {
      warnings.add(
        'Short overlap window (${alignedDates.length} days; < '
        '$minRecommendedOverlapDays recommended). Metrics may be noisy.',
      );
    }
    if (hasHighCorr) {
      warnings.add(
        'High strategy correlation (r = ${maxOffDiag.toStringAsFixed(2)}). '
        'Diversification benefit may be limited.',
      );
    }

    return BlendedPortfolioResult(
      strategies: strategies,
      alignedDates: alignedDates,
      normalizedWeights: weights,
      blendedCurve: blendedCurve,
      individualCurves: individualCurves,
      totalReturnPercent: totalReturnPct.isFinite ? totalReturnPct : 0.0,
      annualizedReturnPercent: annReturn.isFinite ? annReturn : 0.0,
      annualizedVolatilityPercent: annVolPct.isFinite ? annVolPct : 0.0,
      maxDrawdownPercent: maxDdPct.isFinite ? maxDdPct : 0.0,
      sharpeRatio: sharpe.isFinite ? sharpe : 0.0,
      sortinoRatio: sortino.isFinite ? sortino : 0.0,
      avgIndividualMaxDrawdownPercent: avgIndMaxDd.isFinite ? avgIndMaxDd : 0.0,
      bestIndividualSharpeRatio: bestIndSharpe.isFinite ? bestIndSharpe : 0.0,
      correlationMatrix: corr,
      maxOffDiagonalCorrelation: maxOffDiag.isFinite ? maxOffDiag : 0.0,
      hasShortOverlapWarning: hasShortOverlap,
      hasHighCorrelationWarning: hasHighCorr,
      warnings: warnings,
    );
  }

  static double _pearson(List<double> x, List<double> y) {
    final n = math.min(x.length, y.length);
    if (n < 2) return 0.0;
    double sumX = 0, sumY = 0, sumXY = 0, sumX2 = 0, sumY2 = 0;
    for (var i = 0; i < n; i++) {
      final xi = x[i];
      final yi = y[i];
      sumX += xi;
      sumY += yi;
      sumXY += xi * yi;
      sumX2 += xi * xi;
      sumY2 += yi * yi;
    }
    final num = n * sumXY - sumX * sumY;
    final den = math.sqrt(
      math.max(0.0, (n * sumX2 - sumX * sumX) * (n * sumY2 - sumY * sumY)),
    );
    if (den <= 1e-12) return 0.0;
    return (num / den).clamp(-1.0, 1.0);
  }

  /// Generates 3 deterministic Demo Mode strategy equity curves (90 days) for
  /// previewing the blender when fewer than 2 saved backtest runs exist.
  static List<StrategyEquitySeries> demoStrategies() {
    final start = DateTime.utc(2026, 9, 1);
    const days = 90;

    List<StrategyEquityPoint> build(double Function(int i) stepRet) {
      var eq = 10000.0;
      final out = <StrategyEquityPoint>[];
      for (var i = 0; i < days; i++) {
        if (i > 0) {
          eq *= (1.0 + stepRet(i));
        }
        out.add(StrategyEquityPoint(
          date: start.add(Duration(days: i)),
          equity: eq,
        ));
      }
      return out;
    }

    return [
      StrategyEquitySeries(
        id: 'demo_momentum',
        label: 'Momentum Breakout',
        points: build(
          (i) =>
              0.0018 + math.sin(i * 0.28) * 0.014 + math.cos(i * 0.11) * 0.006,
        ),
      ),
      StrategyEquitySeries(
        id: 'demo_mean_rev',
        label: 'Mean Reversion',
        points: build(
          (i) =>
              0.0011 - math.sin(i * 0.28) * 0.008 + math.sin(i * 0.45) * 0.005,
        ),
      ),
      StrategyEquitySeries(
        id: 'demo_income',
        label: 'Options Income',
        points: build(
          (i) =>
              0.0009 + math.cos(i * 0.33) * 0.004 - math.sin(i * 0.17) * 0.002,
        ),
      ),
    ];
  }
}
