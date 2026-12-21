import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart';

/// Single OHLCV bar for fast on-device mini-backtest simulation.
class MiniBacktestBar {
  final DateTime date;
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  const MiniBacktestBar({
    required this.date,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });
}

/// Summary score card metrics from an on-device 60-day mini-backtest.
class MiniBacktestMetrics {
  final double winRatePercent;
  final double profitFactor;
  final double maxDrawdownPercent;
  final int numberOfTrades;
  final int winningTrades;
  final int losingTrades;
  final double totalReturnPercent;
  final int barsEvaluated;
  final String dataSourceLabel;

  const MiniBacktestMetrics({
    required this.winRatePercent,
    required this.profitFactor,
    required this.maxDrawdownPercent,
    required this.numberOfTrades,
    required this.winningTrades,
    required this.losingTrades,
    required this.totalReturnPercent,
    required this.barsEvaluated,
    this.dataSourceLabel = 'Cached S&P 500 (SPY) 60d',
  });

  String get formattedWinRate => '${winRatePercent.toStringAsFixed(1)}%';

  String get formattedProfitFactor {
    if (numberOfTrades == 0) return '—';
    if (profitFactor >= 99.9) return '∞';
    return profitFactor.toStringAsFixed(2);
  }

  String get formattedMaxDrawdown =>
      '-${maxDrawdownPercent.toStringAsFixed(1)}%';

  String get formattedTotalReturn {
    final prefix = totalReturnPercent >= 0 ? '+' : '';
    return '$prefix${totalReturnPercent.toStringAsFixed(1)}%';
  }

  String get semanticsSummary => '60-day mini-backtest on $dataSourceLabel: '
      'Win rate $formattedWinRate, '
      'Profit factor $formattedProfitFactor, '
      'Max drawdown $formattedMaxDrawdown, '
      '$numberOfTrades trades, '
      'Total return $formattedTotalReturn.';
}

/// Fast, zero-network on-device 60-day mini-backtester over cached S&P 500 bars.
///
/// Uses index-bounded loops and scalar rolling state to avoid per-bar list
/// allocations during simulation.
class MiniBacktestService {
  static List<MiniBacktestBar>? _cachedSpyBars;
  static bool _hasLiveCache = false;
  static DateTime? _liveCacheFetchedAt;
  static Future<bool>? _inFlightHydration;
  static const Duration _liveCacheTtl = Duration(hours: 6);

  /// Replaces the in-memory cached 60-day S&P 500 bars (e.g., from live cache
  /// or tests).
  static void setCachedBars(List<MiniBacktestBar>? bars) {
    _hasLiveCache = bars != null && bars.isNotEmpty;
    _liveCacheFetchedAt = _hasLiveCache ? DateTime.now() : null;
    _cachedSpyBars =
        bars == null ? null : List<MiniBacktestBar>.unmodifiable(bars);
  }

  /// Whether cached bars were explicitly hydrated from live/test data rather
  /// than the deterministic representative fallback series.
  static bool get hasLiveCache => _hasLiveCache;

  /// Fetches and caches the latest ~60 daily `SPY` bars from Yahoo Finance.
  ///
  /// Uses a 6-hour in-memory TTL and deduplicates concurrent requests. Fails
  /// soft (returning `false`) so the deterministic fallback remains available
  /// offline or in tests.
  static Future<bool> hydrateLiveSpyBars({YahooService? yahooService}) {
    final now = DateTime.now();
    if (_hasLiveCache &&
        _liveCacheFetchedAt != null &&
        now.difference(_liveCacheFetchedAt!) < _liveCacheTtl) {
      return Future.value(true);
    }
    final inFlight = _inFlightHydration;
    if (inFlight != null) return inFlight;

    final future = () async {
      try {
        final service = yahooService ?? YahooService();
        final candles = await service.getHistoricals('SPY', '3mo', '1d');
        final bars = <MiniBacktestBar>[];
        for (final c in candles) {
          final date = c.beginsAt;
          final open = c.openPrice;
          final close = c.closePrice;
          final high = c.highPrice;
          final low = c.lowPrice;
          if (date == null ||
              open == null ||
              close == null ||
              high == null ||
              low == null ||
              close <= 0) {
            continue;
          }
          bars.add(MiniBacktestBar(
            date: date,
            open: open,
            high: high,
            low: low,
            close: close,
            volume: c.volume.toDouble(),
          ));
        }
        if (bars.length < 20) return false;
        final recent = bars.length > 60 ? bars.sublist(bars.length - 60) : bars;
        setCachedBars(recent);
        return true;
      } catch (e) {
        debugPrint('MiniBacktestService: live SPY hydration failed: $e');
        return false;
      } finally {
        _inFlightHydration = null;
      }
    }();
    _inFlightHydration = future;
    return future;
  }

  /// Returns cached 60-day S&P 500 (`SPY`) daily bars, seeding a deterministic
  /// representative series when no live cache has been hydrated yet.
  static List<MiniBacktestBar> getCachedSpyBars() {
    return _cachedSpyBars ??= _buildDeterministicSpy60dBars();
  }

  /// Runs a fast on-device mini-backtest for [config] against [bars] (defaults
  /// to the cached 60-day S&P 500 series).
  static MiniBacktestMetrics runMiniBacktest(
    TradeStrategyConfig config, {
    List<MiniBacktestBar>? bars,
    String? dataSourceLabel,
  }) {
    final series = bars ?? getCachedSpyBars();
    final effectiveLabel = dataSourceLabel ??
        ((bars != null || _hasLiveCache)
            ? 'Cached S&P 500 (SPY) 60d'
            : 'Simulated S&P 500 (SPY) 60d');
    final n = series.length;
    if (n < 5) {
      return MiniBacktestMetrics(
        winRatePercent: 0,
        profitFactor: 0,
        maxDrawdownPercent: 0,
        numberOfTrades: 0,
        winningTrades: 0,
        losingTrades: 0,
        totalReturnPercent: 0,
        barsEvaluated: n,
        dataSourceLabel: effectiveLabel,
      );
    }

    final initialCapital =
        (config.initialCapital != null && config.initialCapital! > 0)
            ? config.initialCapital!
            : 10000.0;
    final stopLossFrac = config.stopLossPercent.clamp(0.5, 25.0) / 100.0;
    final takeProfitFrac = config.takeProfitPercent.clamp(1.0, 100.0) / 100.0;
    final trailingFrac = config.trailingStopPercent.clamp(0.5, 25.0) / 100.0;
    final concentrationCap = config.maxPortfolioConcentration.clamp(0.05, 0.50);

    // Clamp indicator periods relative to the available 60-day series length so
    // signals still fire meaningfully inside the compact window.
    final fastLen = config.smaPeriodFast.clamp(2, math.max(3, n ~/ 5)).toInt();
    final slowLen = config.smaPeriodSlow
        .clamp(fastLen + 1, math.max(fastLen + 2, n ~/ 3))
        .toInt();
    final rsiLen = config.rsiPeriod.clamp(5, math.max(6, n ~/ 3)).toInt();
    final rocLen = config.rocPeriod.clamp(2, math.max(3, n ~/ 4)).toInt();

    final useRsi = config.enabledIndicators['momentum'] == true;
    final useSma = config.enabledIndicators['marketDirection'] == true;
    final useRoc = config.enabledIndicators['roc'] == true;
    final usePrice = config.enabledIndicators['priceMovement'] == true;
    final activeIndicatorCount = (useRsi ? 1 : 0) +
        (useSma ? 1 : 0) +
        (useRoc ? 1 : 0) +
        (usePrice ? 1 : 0);

    double cash = initialCapital;
    int positionShares = 0;
    double entryPrice = 0;
    double peakPriceSinceEntry = 0;
    double equityPeak = initialCapital;
    double maxDrawdownFrac = 0;

    double grossProfit = 0;
    double grossLoss = 0;
    int wins = 0;
    int losses = 0;

    // Rolling scalar state for SMA fast / slow (O(1) per bar)
    double fastSum = 0;
    double slowSum = 0;

    // Rolling scalar state for Wilder RSI (O(1) per bar)
    double avgGain = 0;
    double avgLoss = 0;
    double currentRsi = 50.0;

    void closePosition(double exitPrice) {
      if (positionShares <= 0) return;
      final pnl = (exitPrice - entryPrice) * positionShares;
      cash += exitPrice * positionShares;
      if (pnl >= 0) {
        grossProfit += pnl;
        wins++;
      } else {
        grossLoss += pnl.abs();
        losses++;
      }
      positionShares = 0;
      entryPrice = 0;
      peakPriceSinceEntry = 0;
    }

    for (var i = 0; i < n; i++) {
      final bar = series[i];
      final close = bar.close;

      // Update rolling SMAs in O(1)
      fastSum += close;
      if (i >= fastLen) fastSum -= series[i - fastLen].close;
      slowSum += close;
      if (i >= slowLen) slowSum -= series[i - slowLen].close;

      // Update rolling Wilder RSI in O(1)
      if (i > 0) {
        final delta = close - series[i - 1].close;
        final gain = delta > 0 ? delta : 0.0;
        final loss = delta < 0 ? -delta : 0.0;
        if (i <= rsiLen) {
          avgGain += gain / rsiLen;
          avgLoss += loss / rsiLen;
        } else {
          avgGain = ((avgGain * (rsiLen - 1)) + gain) / rsiLen;
          avgLoss = ((avgLoss * (rsiLen - 1)) + loss) / rsiLen;
        }
        if (avgLoss <= 1e-12) {
          currentRsi = avgGain > 0 ? 100.0 : 50.0;
        } else {
          final rs = avgGain / avgLoss;
          currentRsi = 100.0 - (100.0 / (1.0 + rs));
        }
      }

      // Check exits when in a position
      if (positionShares > 0) {
        if (bar.high > peakPriceSinceEntry) {
          peakPriceSinceEntry = bar.high;
        }
        final stopPrice = entryPrice * (1.0 - stopLossFrac);
        final targetPrice = entryPrice * (1.0 + takeProfitFrac);
        final trailingPrice = config.trailingStopEnabled
            ? peakPriceSinceEntry * (1.0 - trailingFrac)
            : -1.0;

        if (bar.low <= stopPrice) {
          closePosition(stopPrice);
        } else if (config.trailingStopEnabled && bar.low <= trailingPrice) {
          closePosition(trailingPrice);
        } else if (bar.high >= targetPrice) {
          closePosition(targetPrice);
        } else if (config.rsiExitEnabled &&
            i >= rsiLen &&
            currentRsi >= config.rsiExitThreshold) {
          closePosition(close);
        }
      }

      // Evaluate entries when flat and warm-up completed
      final warmup = math.max(slowLen, rsiLen);
      if (positionShares == 0 && i >= warmup && i < n - 1 && close > 0) {
        final fastSma = fastSum / fastLen;
        final slowSma = slowSum / slowLen;
        final prevClose = series[math.max(0, i - rocLen)].close;
        final rocPct =
            prevClose > 0 ? ((close - prevClose) / prevClose) * 100 : 0.0;

        int matched = 0;
        int checked = 0;

        if (useSma || activeIndicatorCount == 0) {
          checked++;
          if (fastSma >= slowSma) matched++;
        }
        if (useRsi || activeIndicatorCount == 0) {
          checked++;
          if (currentRsi >= 38.0 && currentRsi <= 68.0) matched++;
        }
        if (useRoc) {
          checked++;
          if (rocPct > 0.0) matched++;
        }
        if (usePrice) {
          checked++;
          if (close > series[i - 1].close) matched++;
        }

        final score = checked > 0 ? (matched / checked) * 100.0 : 0.0;
        final passesAll =
            !config.requireAllIndicatorsGreen || matched == checked;
        final passesStrength = score >= config.minSignalStrength;

        if (passesAll && passesStrength) {
          final currentEquity = cash;
          final maxAllocDollars = currentEquity * concentrationCap;
          int sharesToBuy;
          if (config.isDynamicSizing) {
            final riskDollars =
                currentEquity * config.riskPerTrade.clamp(0.0025, 0.05);
            final riskPerShare = math.max(close * stopLossFrac, 0.01);
            final byRisk = (riskDollars / riskPerShare).floor();
            final byAlloc = (maxAllocDollars / close).floor();
            sharesToBuy = math.min(byRisk, byAlloc);
          } else {
            final byAlloc = (maxAllocDollars / close).floor();
            sharesToBuy = math.min(config.tradeQuantity.clamp(1, 500), byAlloc);
          }
          sharesToBuy =
              math.min(sharesToBuy, config.maxPositionSize.clamp(1, 1000));
          final affordable = (cash / close).floor();
          sharesToBuy = math.min(sharesToBuy, affordable);

          if (sharesToBuy >= 1) {
            positionShares = sharesToBuy;
            entryPrice = close;
            peakPriceSinceEntry = close;
            cash -= sharesToBuy * close;
          }
        }
      }

      // Mark-to-market equity & drawdown
      final equity = cash + (positionShares * close);
      if (equity > equityPeak) {
        equityPeak = equity;
      }
      if (equityPeak > 0) {
        final dd = (equityPeak - equity) / equityPeak;
        if (dd > maxDrawdownFrac) {
          maxDrawdownFrac = dd;
        }
      }
    }

    // Close any open trade at final close so metrics reflect realized outcomes
    if (positionShares > 0) {
      closePosition(series.last.close);
    }

    final totalTrades = wins + losses;
    final winRate = totalTrades > 0 ? (wins / totalTrades) * 100.0 : 0.0;
    final profitFactor = totalTrades == 0
        ? 0.0
        : (grossLoss <= 1e-9
            ? (grossProfit > 0 ? 99.9 : 0.0)
            : grossProfit / grossLoss);
    final totalReturnPct = ((cash - initialCapital) / initialCapital) * 100.0;

    return MiniBacktestMetrics(
      winRatePercent: winRate.clamp(0.0, 100.0),
      profitFactor: profitFactor.clamp(0.0, 99.9),
      maxDrawdownPercent: (maxDrawdownFrac * 100.0).clamp(0.0, 100.0),
      numberOfTrades: totalTrades,
      winningTrades: wins,
      losingTrades: losses,
      totalReturnPercent: totalReturnPct,
      barsEvaluated: n,
      dataSourceLabel: effectiveLabel,
    );
  }

  /// Deterministic 60-trading-day representative SPY series containing a modest
  /// rally, pullback, consolidation, and rebound so strategy changes produce
  /// realistic comparative Win Rate, Profit Factor, and Max Drawdown metrics.
  static List<MiniBacktestBar> _buildDeterministicSpy60dBars() {
    const returns = <double>[
      0.004,
      0.006,
      -0.003,
      0.008,
      0.005,
      -0.002,
      0.009,
      -0.004,
      0.003,
      0.007,
      -0.011,
      -0.014,
      -0.008,
      0.002,
      -0.016,
      -0.009,
      0.006,
      0.011,
      0.008,
      0.004,
      0.007,
      -0.005,
      0.010,
      0.006,
      0.003,
      -0.007,
      0.009,
      0.012,
      -0.003,
      0.005,
      -0.012,
      -0.015,
      -0.006,
      -0.010,
      0.004,
      0.009,
      0.013,
      0.006,
      -0.004,
      0.008,
      0.005,
      0.010,
      -0.002,
      0.004,
      -0.009,
      0.007,
      0.011,
      0.006,
      -0.005,
      0.009,
      0.004,
      -0.008,
      -0.011,
      0.005,
      0.010,
      0.008,
      -0.003,
      0.006,
      0.007,
      0.004,
    ];
    final bars = <MiniBacktestBar>[];
    final start = DateTime(2026, 9, 25);
    double price = 560.0;
    for (var i = 0; i < returns.length; i++) {
      final r = returns[i];
      final open = price;
      final close = open * (1.0 + r);
      final wick = open * (0.006 + ((i % 3) * 0.002));
      final high = math.max(open, close) + wick;
      final low = math.min(open, close) - wick;
      bars.add(MiniBacktestBar(
        date: start.add(Duration(days: i)),
        open: open,
        high: high,
        low: low,
        close: close,
        volume: 55000000.0 + ((i % 7) * 4200000.0),
      ));
      price = close;
    }
    return List<MiniBacktestBar>.unmodifiable(bars);
  }
}
