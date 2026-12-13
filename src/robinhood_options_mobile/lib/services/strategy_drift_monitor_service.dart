import 'dart:math' as math;

import 'package:robinhood_options_mobile/model/backtesting_models.dart';
import 'package:robinhood_options_mobile/model/strategy_archetype.dart';

/// Realized execution statistics computed from closed auto-trade history.
class RealizedExecutionMetrics {
  final int completedTrades;
  final int winningTrades;
  final int losingTrades;
  final double winRate;
  final double winRatePercent;
  final double profitFactor;
  final double maxDrawdownPercent;
  final double? avgSlippageBps;
  final double netPnL;

  const RealizedExecutionMetrics({
    required this.completedTrades,
    required this.winningTrades,
    required this.losingTrades,
    required this.winRate,
    required this.winRatePercent,
    required this.profitFactor,
    required this.maxDrawdownPercent,
    required this.avgSlippageBps,
    required this.netPnL,
  });
}

/// Walk-forward or backtest baseline metrics used for drift comparison.
class DriftBaselineMetrics {
  final String label;
  final double winRatePercent;
  final double profitFactor;
  final double maxDrawdownPercent;

  const DriftBaselineMetrics({
    required this.label,
    required this.winRatePercent,
    required this.profitFactor,
    required this.maxDrawdownPercent,
  });

  factory DriftBaselineMetrics.fromBacktest(BacktestResult result) {
    final wf = result.walkForwardValidation?.outOfSample;
    final wfWinRate = wf != null
        ? (wf.winRate <= 1.0 ? wf.winRate * 100.0 : wf.winRate)
        : (result.winRate <= 1.0 ? result.winRate * 100.0 : result.winRate);
    return DriftBaselineMetrics(
      label: result.templateName ?? 'Backtest',
      winRatePercent: wfWinRate,
      profitFactor: wf?.profitFactor ?? result.profitFactor,
      maxDrawdownPercent: wf?.maxDrawdownPercent ?? result.maxDrawdownPercent,
    );
  }

  factory DriftBaselineMetrics.fromArchetype(StrategyArchetype archetype) {
    final wf = archetype.walkForwardMetrics;
    return DriftBaselineMetrics(
      label: archetype.name,
      winRatePercent: wf.winRate <= 1.0 ? wf.winRate * 100.0 : wf.winRate,
      profitFactor: wf.profitFactor,
      maxDrawdownPercent: wf.maxDrawdownPercent,
    );
  }
}

/// Paper-to-Live Promotion Readiness Gate evaluation (#337).
class PromotionReadinessReport {
  static const int minCompletedTrades = 25;
  static const double minProfitFactor = 1.35;
  static const double minWinRatePercent = 50.0;
  static const double maxAllowedDrawdownPercent = 10.0;

  final RealizedExecutionMetrics metrics;
  final bool hasMinTrades;
  final bool hasMinProfitFactor;
  final bool hasMinWinRate;
  final bool hasMaxDrawdown;

  const PromotionReadinessReport({
    required this.metrics,
    required this.hasMinTrades,
    required this.hasMinProfitFactor,
    required this.hasMinWinRate,
    required this.hasMaxDrawdown,
  });

  bool get isReady =>
      hasMinTrades && hasMinProfitFactor && hasMinWinRate && hasMaxDrawdown;

  int get passedCount =>
      (hasMinTrades ? 1 : 0) +
      (hasMinProfitFactor ? 1 : 0) +
      (hasMinWinRate ? 1 : 0) +
      (hasMaxDrawdown ? 1 : 0);
}

/// Comparison between realized Paper/Live execution and a walk-forward baseline.
class ExecutionDriftReport {
  final RealizedExecutionMetrics realized;
  final DriftBaselineMetrics baseline;
  final double winRateDeltaPercent;
  final double profitFactorDelta;
  final double drawdownDeltaPercent;
  final double winRateZScore;
  final bool isDrifting;
  final String statusLabel;

  const ExecutionDriftReport({
    required this.realized,
    required this.baseline,
    required this.winRateDeltaPercent,
    required this.profitFactorDelta,
    required this.drawdownDeltaPercent,
    required this.winRateZScore,
    required this.isDrifting,
    required this.statusLabel,
  });
}

/// Evaluates realized auto-trade execution against walk-forward backtest
/// baselines and enforces Paper-to-Live promotion readiness gates (#337).
class StrategyDriftMonitorService {
  /// Computes realized metrics from [history], optionally filtered by
  /// [paperMode] (`true` = Paper, `false` = Live, `null` = all).
  static RealizedExecutionMetrics computeRealizedMetrics(
    List<Map<String, dynamic>> history, {
    bool? paperMode,
    double initialCapital = 10000.0,
  }) {
    final closedTrades = <Map<String, dynamic>>[];
    for (final raw in history) {
      if (paperMode != null) {
        final isPaper = raw['paperMode'] as bool? ?? false;
        if (isPaper != paperMode) continue;
      }
      final pnl = raw['profitLoss'];
      if (pnl is num) {
        closedTrades.add(raw);
      }
    }

    if (closedTrades.isEmpty) {
      return const RealizedExecutionMetrics(
        completedTrades: 0,
        winningTrades: 0,
        losingTrades: 0,
        winRate: 0.0,
        winRatePercent: 0.0,
        profitFactor: 0.0,
        maxDrawdownPercent: 0.0,
        avgSlippageBps: null,
        netPnL: 0.0,
      );
    }

    // Sort chronologically for accurate drawdown curve.
    closedTrades.sort((a, b) {
      final tsA = DateTime.tryParse(a['timestamp']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final tsB = DateTime.tryParse(b['timestamp']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return tsA.compareTo(tsB);
    });

    int wins = 0;
    int losses = 0;
    double grossProfit = 0.0;
    double grossLoss = 0.0;
    double netPnL = 0.0;
    double equity = initialCapital > 0 ? initialCapital : 10000.0;
    double peak = equity;
    double maxDrawdownPct = 0.0;
    double slippageSum = 0.0;
    int slippageCount = 0;

    for (final trade in closedTrades) {
      final pnl = (trade['profitLoss'] as num).toDouble();
      netPnL += pnl;
      if (pnl > 0) {
        wins++;
        grossProfit += pnl;
      } else if (pnl < 0) {
        losses++;
        grossLoss += pnl.abs();
      }
      equity += pnl;
      if (equity > peak) peak = equity;
      if (peak > 0) {
        final ddPct = ((peak - equity) / peak) * 100.0;
        if (ddPct > maxDrawdownPct) maxDrawdownPct = ddPct;
      }
      final bps = trade['slippageBps'];
      if (bps is num && bps.isFinite) {
        slippageSum += bps.toDouble();
        slippageCount++;
      }
    }

    final total = closedTrades.length;
    final winRate = wins / total;
    final profitFactor = grossLoss > 0
        ? grossProfit / grossLoss
        : (grossProfit > 0 ? 9.99 : 0.0);

    return RealizedExecutionMetrics(
      completedTrades: total,
      winningTrades: wins,
      losingTrades: losses,
      winRate: winRate,
      winRatePercent: winRate * 100.0,
      profitFactor: profitFactor,
      maxDrawdownPercent: maxDrawdownPct,
      avgSlippageBps: slippageCount > 0 ? slippageSum / slippageCount : null,
      netPnL: netPnL,
    );
  }

  /// Evaluates Paper-to-Live promotion readiness against `#337` thresholds.
  static PromotionReadinessReport evaluatePromotionReadiness(
    List<Map<String, dynamic>> history, {
    bool? paperMode = true,
  }) {
    final metrics = computeRealizedMetrics(history, paperMode: paperMode);
    return PromotionReadinessReport(
      metrics: metrics,
      hasMinTrades: metrics.completedTrades >=
          PromotionReadinessReport.minCompletedTrades,
      hasMinProfitFactor:
          metrics.profitFactor >= PromotionReadinessReport.minProfitFactor,
      hasMinWinRate:
          metrics.winRatePercent >= PromotionReadinessReport.minWinRatePercent,
      hasMaxDrawdown: metrics.maxDrawdownPercent <=
          PromotionReadinessReport.maxAllowedDrawdownPercent,
    );
  }

  /// Evaluates realized execution drift against a walk-forward [baseline].
  static ExecutionDriftReport evaluateDrift(
    RealizedExecutionMetrics realized,
    DriftBaselineMetrics baseline,
  ) {
    final winDelta = realized.winRatePercent - baseline.winRatePercent;
    final pfDelta = realized.profitFactor - baseline.profitFactor;
    final ddDelta = realized.maxDrawdownPercent - baseline.maxDrawdownPercent;

    final p = (baseline.winRatePercent / 100.0).clamp(0.05, 0.95);
    double zScore = 0.0;
    if (realized.completedTrades >= 5) {
      final se = math.sqrt((p * (1.0 - p)) / realized.completedTrades);
      if (se > 0) {
        zScore = (realized.winRate - p) / se;
      }
    }

    final severeDrawdown = realized.completedTrades >= 5 &&
        realized.maxDrawdownPercent >
            math.max(10.0, baseline.maxDrawdownPercent * 2.0);
    final severeWinRateDrop = realized.completedTrades >= 5 && zScore <= -2.0;
    final isDrifting = severeWinRateDrop || severeDrawdown;

    final String statusLabel;
    if (realized.completedTrades < 5) {
      statusLabel = 'Warming Up (${realized.completedTrades}/5 trades)';
    } else if (isDrifting) {
      statusLabel = 'Drift Detected (>2σ)';
    } else if (zScore <= -1.0 || pfDelta <= -0.35 || ddDelta >= 3.0) {
      statusLabel = 'Watch';
    } else {
      statusLabel = 'Aligned';
    }

    return ExecutionDriftReport(
      realized: realized,
      baseline: baseline,
      winRateDeltaPercent: winDelta,
      profitFactorDelta: pfDelta,
      drawdownDeltaPercent: ddDelta,
      winRateZScore: zScore,
      isDrifting: isDrifting,
      statusLabel: statusLabel,
    );
  }
}
