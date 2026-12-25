import 'dart:math' as math;

import 'package:robinhood_options_mobile/model/congress_trade.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/option_flow_item.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/whale_watch.dart';

enum PositioningQuadrant {
  smartMoneyAccumulation(
    'Smart Money Accumulation',
    'Smart Money Accum.',
    'Institutional/insider buying while retail flow is net selling or flat.',
  ),
  consensusBullish(
    'Consensus Bullish',
    'Consensus Bullish',
    'Both institutional/insider and retail flows are net positive.',
  ),
  retailExitDivergence(
    'Retail Exit Liquidity Divergence',
    'Retail Exit Div.',
    'Institutional/insider distribution while retail flow is net buying.',
  ),
  consensusDistribution(
    'Consensus Distribution',
    'Consensus Dist.',
    'Both institutional/insider and retail flows are net negative.',
  );

  final String label;
  final String shortLabel;
  final String description;
  const PositioningQuadrant(this.label, this.shortLabel, this.description);
}

enum SmartMoneySourceType {
  optionsSweep('Options Sweep', 'T+0'),
  secForm4('SEC Form 4', 'T+2'),
  congressStockAct('STOCK Act', 'T+30'),
  institutional13F('13F Filings', 'T+45');

  final String label;
  final String lagBadge;
  const SmartMoneySourceType(this.label, this.lagBadge);
}

class SmartMoneySignalInput {
  final SmartMoneySourceType source;

  /// Normalized flow score in [-1.0, +1.0] (positive = bullish/accumulation).
  final double normalizedScore;
  final DateTime transactionDate;
  final DateTime filingDate;
  final String? summary;

  const SmartMoneySignalInput({
    required this.source,
    required this.normalizedScore,
    required this.transactionDate,
    required this.filingDate,
    this.summary,
  });
}

class SmartMoneySymbolInput {
  final String symbol;
  final List<SmartMoneySignalInput> institutionalSignals;

  /// Normalized retail net buy/sell flow in [-1.0, +1.0].
  final double retailNetFlow;
  final DateTime? asOf;

  const SmartMoneySymbolInput({
    required this.symbol,
    required this.institutionalSignals,
    required this.retailNetFlow,
    this.asOf,
  });
}

class SmartMoneyConvergenceResult {
  final String symbol;

  /// Aggregate Smart Money score in [-1.0, +1.0].
  final double smartMoneyScore;

  /// Normalized Retail Net Flow in [-1.0, +1.0].
  final double retailScore;

  /// Deterministic convergence score (0–100) when >= 2 independent datasets
  /// align within the rolling 30-day window (0 otherwise).
  final int convergenceScore;
  final bool hasMultiSignalConvergence;
  final int alignedDatasetCount;
  final PositioningQuadrant quadrant;
  final List<SmartMoneySignalInput> activeSignals;

  const SmartMoneyConvergenceResult({
    required this.symbol,
    required this.smartMoneyScore,
    required this.retailScore,
    required this.convergenceScore,
    required this.hasMultiSignalConvergence,
    required this.alignedDatasetCount,
    required this.quadrant,
    required this.activeSignals,
  });

  double get divergenceMagnitude => (smartMoneyScore - retailScore).abs();

  bool get isBullishSmartMoney => smartMoneyScore > 0;
}

class SmartMoneyConvergenceService {
  static const Duration rollingWindow = Duration(days: 30);

  /// Evaluates institutional-vs-retail divergence and multi-signal convergence
  /// for a single symbol within a rolling 30-day window.
  static SmartMoneyConvergenceResult evaluateSymbol(
    SmartMoneySymbolInput input, {
    DateTime? now,
  }) {
    final refTime = now ?? input.asOf ?? DateTime.now();
    final cutoff = refTime.subtract(rollingWindow);

    // Deduplicate to the strongest/most recent signal per independent dataset
    // within the rolling 30-day window.
    final bySource = <SmartMoneySourceType, SmartMoneySignalInput>{};
    for (final sig in input.institutionalSignals) {
      if (sig.filingDate.isBefore(cutoff)) continue;
      final existing = bySource[sig.source];
      if (existing == null ||
          sig.filingDate.isAfter(existing.filingDate) ||
          sig.normalizedScore.abs() > existing.normalizedScore.abs()) {
        bySource[sig.source] = SmartMoneySignalInput(
          source: sig.source,
          normalizedScore: sig.normalizedScore.clamp(-1.0, 1.0),
          transactionDate: sig.transactionDate,
          filingDate: sig.filingDate,
          summary: sig.summary,
        );
      }
    }

    final active = bySource.values.toList()
      ..sort((a, b) => a.source.index.compareTo(b.source.index));

    double smartScore = 0.0;
    if (active.isNotEmpty) {
      final sum = active.fold<double>(
        0.0,
        (acc, item) => acc + item.normalizedScore,
      );
      smartScore = (sum / active.length).clamp(-1.0, 1.0);
    }

    final retailScore = input.retailNetFlow.clamp(-1.0, 1.0);

    // Multi-signal convergence requires >= 2 independent datasets agreeing on
    // direction (both > 0.10 or both < -0.10).
    final bullishAligned =
        active.where((s) => s.normalizedScore > 0.10).toList();
    final bearishAligned =
        active.where((s) => s.normalizedScore < -0.10).toList();
    final dominantAligned = bullishAligned.length >= bearishAligned.length
        ? bullishAligned
        : bearishAligned;

    final hasConvergence = dominantAligned.length >= 2;
    int convergenceScore = 0;
    if (hasConvergence) {
      final avgMag = dominantAligned.fold<double>(
            0.0,
            (acc, s) => acc + s.normalizedScore.abs(),
          ) /
          dominantAligned.length;
      final breadthBonus = (dominantAligned.length - 1) * 12.0;
      convergenceScore = math.min(100, (avgMag * 65.0 + breadthBonus).round());
    }

    final quadrant = _classifyQuadrant(smartScore, retailScore);

    return SmartMoneyConvergenceResult(
      symbol: input.symbol.toUpperCase(),
      smartMoneyScore: (smartScore * 1000).roundToDouble() / 1000,
      retailScore: (retailScore * 1000).roundToDouble() / 1000,
      convergenceScore: convergenceScore,
      hasMultiSignalConvergence: hasConvergence,
      alignedDatasetCount: dominantAligned.length,
      quadrant: quadrant,
      activeSignals: active,
    );
  }

  static List<SmartMoneyConvergenceResult> evaluateBatch(
    List<SmartMoneySymbolInput> inputs, {
    DateTime? now,
  }) {
    final results =
        inputs.map((input) => evaluateSymbol(input, now: now)).toList()
          ..sort((a, b) {
            final convCmp = b.convergenceScore.compareTo(a.convergenceScore);
            if (convCmp != 0) return convCmp;
            return b.divergenceMagnitude.compareTo(a.divergenceMagnitude);
          });
    return results;
  }

  static PositioningQuadrant _classifyQuadrant(
    double smartScore,
    double retailScore,
  ) {
    if (smartScore >= 0 && retailScore <= 0) {
      return PositioningQuadrant.smartMoneyAccumulation;
    }
    if (smartScore >= 0 && retailScore > 0) {
      return PositioningQuadrant.consensusBullish;
    }
    if (smartScore < 0 && retailScore > 0) {
      return PositioningQuadrant.retailExitDivergence;
    }
    return PositioningQuadrant.consensusDistribution;
  }

  /// Deterministic Demo Mode dataset covering all 4 positioning quadrants and
  /// all 4 statutory filing-lag provenance badges (T+0, T+2, T+30, T+45).
  static List<SmartMoneyConvergenceResult> demoDataset({DateTime? now}) {
    final ref = now ?? DateTime.now();
    final inputs = <SmartMoneySymbolInput>[
      SmartMoneySymbolInput(
        symbol: 'NVDA',
        retailNetFlow: -0.32,
        asOf: ref,
        institutionalSignals: [
          SmartMoneySignalInput(
            source: SmartMoneySourceType.optionsSweep,
            normalizedScore: 0.78,
            transactionDate: ref,
            filingDate: ref,
            summary: 'Call sweep cluster above ask (\$4.2M)',
          ),
          SmartMoneySignalInput(
            source: SmartMoneySourceType.secForm4,
            normalizedScore: 0.64,
            transactionDate: ref.subtract(const Duration(days: 4)),
            filingDate: ref.subtract(const Duration(days: 2)),
            summary: 'Open-market director purchase',
          ),
          SmartMoneySignalInput(
            source: SmartMoneySourceType.institutional13F,
            normalizedScore: 0.55,
            transactionDate: ref.subtract(const Duration(days: 25)),
            filingDate: ref.subtract(const Duration(days: 10)),
            summary: 'Net 13F fund share increase',
          ),
        ],
      ),
      SmartMoneySymbolInput(
        symbol: 'MSFT',
        retailNetFlow: 0.48,
        asOf: ref,
        institutionalSignals: [
          SmartMoneySignalInput(
            source: SmartMoneySourceType.optionsSweep,
            normalizedScore: 0.62,
            transactionDate: ref,
            filingDate: ref,
            summary: 'Institutional call block flow',
          ),
          SmartMoneySignalInput(
            source: SmartMoneySourceType.congressStockAct,
            normalizedScore: 0.58,
            transactionDate: ref.subtract(const Duration(days: 20)),
            filingDate: ref.subtract(const Duration(days: 5)),
            summary: 'Bipartisan committee disclosure buy',
          ),
        ],
      ),
      SmartMoneySymbolInput(
        symbol: 'TSLA',
        retailNetFlow: 0.66,
        asOf: ref,
        institutionalSignals: [
          SmartMoneySignalInput(
            source: SmartMoneySourceType.optionsSweep,
            normalizedScore: -0.68,
            transactionDate: ref,
            filingDate: ref,
            summary: 'Protective put sweeps on rally',
          ),
          SmartMoneySignalInput(
            source: SmartMoneySourceType.secForm4,
            normalizedScore: -0.54,
            transactionDate: ref.subtract(const Duration(days: 5)),
            filingDate: ref.subtract(const Duration(days: 3)),
            summary: 'Planned insider share disposition',
          ),
        ],
      ),
      SmartMoneySymbolInput(
        symbol: 'INTC',
        retailNetFlow: -0.45,
        asOf: ref,
        institutionalSignals: [
          SmartMoneySignalInput(
            source: SmartMoneySourceType.optionsSweep,
            normalizedScore: -0.58,
            transactionDate: ref,
            filingDate: ref,
            summary: 'Bearish put spread accumulation',
          ),
          SmartMoneySignalInput(
            source: SmartMoneySourceType.institutional13F,
            normalizedScore: -0.49,
            transactionDate: ref.subtract(const Duration(days: 28)),
            filingDate: ref.subtract(const Duration(days: 12)),
            summary: '13F institutional position trim',
          ),
        ],
      ),
    ];
    return evaluateBatch(inputs, now: ref);
  }

  /// Derives observed per-symbol retail flow scores in `[-0.95, +0.95]` from
  /// recent filled/open retail orders ([recentOrders]), small-lot retail option
  /// activity (`premium < $25k` in [optionsFlowItems]), and intraday quote
  /// momentum ([quotes]).
  static Map<String, double> deriveObservedRetailFlows({
    List<InstrumentOrder> recentOrders = const [],
    List<OptionFlowItem> optionsFlowItems = const [],
    List<Quote> quotes = const [],
  }) {
    final orderNet = <String, double>{};
    for (final order in recentOrders) {
      final sym = order.instrumentObj?.symbol.trim().toUpperCase() ?? '';
      if (sym.isEmpty) continue;
      final side = order.side.toLowerCase();
      if (side == 'buy') {
        orderNet[sym] = (orderNet[sym] ?? 0.0) + 1.0;
      } else if (side == 'sell') {
        orderNet[sym] = (orderNet[sym] ?? 0.0) - 1.0;
      }
    }

    final smallLotNet = <String, double>{};
    final smallLotCount = <String, int>{};
    for (final flow in optionsFlowItems) {
      if (flow.premium >= 25000 || flow.sentiment == Sentiment.neutral) {
        continue;
      }
      final sym = flow.symbol.trim().toUpperCase();
      if (sym.isEmpty) continue;
      final dir = flow.sentiment == Sentiment.bullish ? 1.0 : -1.0;
      smallLotNet[sym] = (smallLotNet[sym] ?? 0.0) + dir;
      smallLotCount[sym] = (smallLotCount[sym] ?? 0) + 1;
    }

    final quoteMomentum = <String, double>{};
    for (final q in quotes) {
      final sym = q.symbol.trim().toUpperCase();
      if (sym.isEmpty) continue;
      final pct = q.changePercentToday * 100.0;
      if (pct.abs() > 0.05) {
        quoteMomentum[sym] = (pct / 5.0).clamp(-1.0, 1.0);
      }
    }

    final allSyms = {
      ...orderNet.keys,
      ...smallLotNet.keys,
      ...quoteMomentum.keys,
    };
    final result = <String, double>{};
    for (final sym in allSyms) {
      double weighted = 0.0;
      double totalWeight = 0.0;
      if (orderNet.containsKey(sym)) {
        weighted += (orderNet[sym]! / 3.0).clamp(-1.0, 1.0) * 0.50;
        totalWeight += 0.50;
      }
      if (smallLotNet.containsKey(sym)) {
        final avg = smallLotNet[sym]! / smallLotCount[sym]!;
        weighted += avg.clamp(-1.0, 1.0) * 0.35;
        totalWeight += 0.35;
      }
      if (quoteMomentum.containsKey(sym)) {
        weighted += quoteMomentum[sym]! * 0.25;
        totalWeight += 0.25;
      }
      if (totalWeight > 0) {
        result[sym] = (weighted / totalWeight).clamp(-0.95, 0.95).toDouble();
      }
    }
    return result;
  }

  /// Derives live [SmartMoneyConvergenceResult] entries from a
  /// [WhaleWatchAggregate] snapshot (combining `T+0` Options Sweeps,
  /// `T+2` Form 4 `recentLargeTransactions`, `T+30` STOCK Act
  /// [congressTrades], and `T+45` 13F `topAccumulatedSymbols`), falling back
  /// to [demoDataset] when no usable symbol signals are present.
  static List<SmartMoneyConvergenceResult> fromWhaleWatchAggregate(
    WhaleWatchAggregate? aggregate, {
    Set<String> heldSymbols = const {},
    Set<String> watchlistSymbols = const {},
    List<OptionFlowItem> optionsFlowItems = const [],
    List<CongressTrade> congressTrades = const [],
    Map<String, double> observedRetailFlows = const {},
    DateTime? now,
  }) {
    final hasWhale = aggregate != null &&
        (aggregate.recentLargeTransactions.isNotEmpty ||
            aggregate.topAccumulatedSymbols.isNotEmpty);
    if (!hasWhale && optionsFlowItems.isEmpty && congressTrades.isEmpty) {
      return demoDataset(now: now);
    }

    final ref = now ?? aggregate?.timestamp ?? DateTime.now();
    final bySymbol = <String, List<SmartMoneySignalInput>>{};

    if (aggregate != null) {
      for (final tx in aggregate.recentLargeTransactions) {
        final sym = tx.symbol.trim().toUpperCase();
        if (sym.isEmpty) continue;
        if (!tx.isBuy && !tx.isSale) continue;
        final dir = tx.isBuy ? 1.0 : -1.0;
        // Scale transaction dollar value ($100k–$10M+) into [0.25, 0.95].
        final magnitude = (0.25 + (math.log(math.max(tx.value, 1.0)) / 24.0))
            .clamp(0.25, 0.95);
        bySymbol.putIfAbsent(sym, () => []).add(
              SmartMoneySignalInput(
                source: SmartMoneySourceType.secForm4,
                normalizedScore: dir * magnitude,
                transactionDate: tx.date,
                filingDate: tx.date,
                summary: '${tx.filerName} (${tx.isBuy ? "Buy" : "Sale"})',
              ),
            );
      }

      for (final top in aggregate.topAccumulatedSymbols) {
        final sym = top.symbol.trim().toUpperCase();
        if (sym.isEmpty) continue;
        final normalized = (top.score / 100.0).clamp(-0.95, 0.95);
        final score = normalized == 0 ? 0.55 : normalized;
        bySymbol.putIfAbsent(sym, () => []).add(
              SmartMoneySignalInput(
                source: SmartMoneySourceType.institutional13F,
                normalizedScore: score,
                transactionDate: ref.subtract(const Duration(days: 15)),
                filingDate: ref.subtract(const Duration(days: 2)),
                summary: '13F institutional positioning score ${top.score}',
              ),
            );
      }
    }

    for (final flow in optionsFlowItems) {
      if (flow.sentiment == Sentiment.neutral) continue;
      final sym = flow.symbol.trim().toUpperCase();
      if (sym.isEmpty) continue;
      final dir = flow.sentiment == Sentiment.bullish ? 1.0 : -1.0;
      final magnitude = (flow.score / 100.0).clamp(0.30, 0.95);
      final tradeDate = flow.lastTradeDate ?? ref;
      bySymbol.putIfAbsent(sym, () => []).add(
            SmartMoneySignalInput(
              source: SmartMoneySourceType.optionsSweep,
              normalizedScore: dir * magnitude,
              transactionDate: tradeDate,
              filingDate: tradeDate,
              summary: '${flow.flowType.label.toUpperCase()} ${flow.type} '
                  '(${flow.details})',
            ),
          );
    }

    for (final trade in congressTrades) {
      final sym = trade.symbol.trim().toUpperCase();
      if (sym.isEmpty) continue;
      if (trade.transactionType == CongressTransactionType.unknown ||
          trade.transactionType == CongressTransactionType.exchange) {
        continue;
      }
      final isBuy = trade.transactionType == CongressTransactionType.purchase;
      final dir = isBuy ? 1.0 : -1.0;
      final magnitude =
          (0.35 + (trade.amountMin / 250000.0) * 0.45).clamp(0.35, 0.90);
      bySymbol.putIfAbsent(sym, () => []).add(
            SmartMoneySignalInput(
              source: SmartMoneySourceType.congressStockAct,
              normalizedScore: dir * magnitude,
              transactionDate: trade.transactionDate,
              filingDate: trade.disclosureDate,
              summary:
                  '${trade.politicianName} (${isBuy ? "Purchase" : "Sale"})',
            ),
          );
    }

    if (bySymbol.isEmpty) {
      return demoDataset(now: now);
    }

    final heldOrWatch = {...heldSymbols, ...watchlistSymbols};
    final inputs = bySymbol.entries.map((entry) {
      final isTracked = heldOrWatch.contains(entry.key);
      final avgInst =
          entry.value.fold<double>(0.0, (s, e) => s + e.normalizedScore) /
              entry.value.length;
      final retailScore = observedRetailFlows[entry.key] ??
          (isTracked ? 0.28 : -avgInst * 0.45).clamp(-0.85, 0.85).toDouble();
      return SmartMoneySymbolInput(
        symbol: entry.key,
        institutionalSignals: entry.value,
        retailNetFlow: retailScore,
        asOf: ref,
      );
    }).toList();

    return evaluateBatch(inputs, now: ref);
  }

  /// Finds the convergence result for [symbol] from [aggregate] or [demoDataset].
  static SmartMoneyConvergenceResult? forSymbol(
    String symbol, {
    WhaleWatchAggregate? aggregate,
    Set<String> heldSymbols = const {},
    DateTime? now,
  }) {
    final target = symbol.trim().toUpperCase();
    if (target.isEmpty) return null;
    final list = fromWhaleWatchAggregate(
      aggregate,
      heldSymbols: heldSymbols,
      now: now,
    );
    for (final item in list) {
      if (item.symbol == target) return item;
    }
    return null;
  }
}
