import 'trade_strategy_config.dart';

/// Ordered stages of an automated trade's decision and execution lifecycle.
enum TradeLifecycleStage {
  signalQualification,
  regimeAndGex,
  reasoningAndRiskGuard,
  executionAndSlippage,
  exitBracketState;

  String get label {
    switch (this) {
      case TradeLifecycleStage.signalQualification:
        return '1. Signal Qualification';
      case TradeLifecycleStage.regimeAndGex:
        return '2. Regime & GEX Context';
      case TradeLifecycleStage.reasoningAndRiskGuard:
        return '3. Reasoning & RiskGuard';
      case TradeLifecycleStage.executionAndSlippage:
        return '4. Execution & Slippage';
      case TradeLifecycleStage.exitBracketState:
        return '5. Exit Bracket State';
    }
  }
}

/// Visual status for a single lifecycle milestone.
enum TradeLifecycleStageStatus {
  passed,
  warning,
  blocked,
  pending,
  active,
  completed;

  String get label {
    switch (this) {
      case TradeLifecycleStageStatus.passed:
        return 'Passed';
      case TradeLifecycleStageStatus.warning:
        return 'Caution';
      case TradeLifecycleStageStatus.blocked:
        return 'Blocked';
      case TradeLifecycleStageStatus.pending:
        return 'Pending';
      case TradeLifecycleStageStatus.active:
        return 'Active';
      case TradeLifecycleStageStatus.completed:
        return 'Completed';
    }
  }
}

/// Orthogonal indicator cluster breakdown for Stage 1 audit.
class IndicatorClusterSummary {
  final String clusterName;
  final int bullishCount;
  final int bearishCount;
  final int neutralCount;
  final List<String> activeKeys;

  const IndicatorClusterSummary({
    required this.clusterName,
    required this.bullishCount,
    required this.bearishCount,
    required this.neutralCount,
    this.activeKeys = const [],
  });

  int get totalCount => bullishCount + bearishCount + neutralCount;

  String get dominantSignal {
    if (bullishCount > bearishCount && bullishCount >= neutralCount) {
      return 'BUY';
    }
    if (bearishCount > bullishCount && bearishCount >= neutralCount) {
      return 'SELL';
    }
    return 'HOLD';
  }
}

/// Single structured milestone persisted in `auto_trade_history['lifecycleEvents']`
/// and rendered inside [TradeLifecycleTimelineCard].
class TradeLifecycleMilestone {
  final TradeLifecycleStage stage;
  final TradeLifecycleStageStatus status;
  final String title;
  final String summary;
  final String? timestampIso;
  final Map<String, dynamic> metrics;

  const TradeLifecycleMilestone({
    required this.stage,
    required this.status,
    required this.title,
    required this.summary,
    this.timestampIso,
    this.metrics = const {},
  });

  Map<String, dynamic> toJson() {
    return {
      'stage': stage.name,
      'status': status.name,
      'title': title,
      'summary': summary,
      if (timestampIso != null) 'timestamp': timestampIso,
      if (metrics.isNotEmpty) 'metrics': metrics,
    };
  }

  factory TradeLifecycleMilestone.fromJson(Map<String, dynamic> json) {
    final stageName = json['stage'] as String?;
    final statusName = json['status'] as String?;
    final stage = TradeLifecycleStage.values.firstWhere(
      (s) => s.name == stageName,
      orElse: () => TradeLifecycleStage.signalQualification,
    );
    final status = TradeLifecycleStageStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => TradeLifecycleStageStatus.pending,
    );
    final rawMetrics = json['metrics'];
    return TradeLifecycleMilestone(
      stage: stage,
      status: status,
      title: json['title'] as String? ?? stage.label,
      summary: json['summary'] as String? ?? '',
      timestampIso: json['timestamp'] as String?,
      metrics:
          rawMetrics is Map ? Map<String, dynamic>.from(rawMetrics) : const {},
    );
  }
}

/// Complete hydrated 5-stage audit model for an executed, rejected, exited, or
/// pending automated trade.
class TradeLifecycleAudit {
  final String symbol;
  final String action;
  final int quantity;
  final double? signalPrice;
  final double? liveQuotePrice;
  final double? fillPrice;
  final double? slippageBps;
  final int? signalStrength;
  final List<IndicatorClusterSummary> clusters;
  final String? macroStatus;
  final String? macroReason;
  final String? gexPositioning;
  final double? gammaFlip;
  final double? pTrans;
  final double? nTrans;
  final String? reasoningText;
  final Map<String, dynamic>? sizingSummary;
  final bool? riskGuardApproved;
  final String? riskGuardReason;
  final Map<String, dynamic>? riskGuardMetrics;
  final double? stopLossPrice;
  final double? takeProfitPrice;
  final double? highestPrice;
  final List<int> executedStages;
  final int totalStages;
  final String? exitReason;
  final double? realizedPnL;
  final bool isOpenPosition;
  final bool isPendingProposal;
  final bool isRejected;
  final List<TradeLifecycleMilestone> milestones;

  const TradeLifecycleAudit({
    required this.symbol,
    required this.action,
    required this.quantity,
    this.signalPrice,
    this.liveQuotePrice,
    this.fillPrice,
    this.slippageBps,
    this.signalStrength,
    this.clusters = const [],
    this.macroStatus,
    this.macroReason,
    this.gexPositioning,
    this.gammaFlip,
    this.pTrans,
    this.nTrans,
    this.reasoningText,
    this.sizingSummary,
    this.riskGuardApproved,
    this.riskGuardReason,
    this.riskGuardMetrics,
    this.stopLossPrice,
    this.takeProfitPrice,
    this.highestPrice,
    this.executedStages = const [],
    this.totalStages = 0,
    this.exitReason,
    this.realizedPnL,
    this.isOpenPosition = false,
    this.isPendingProposal = false,
    this.isRejected = false,
    this.milestones = const [],
  });

  static const Map<String, String> _indicatorToCluster = {
    'priceMovement': 'Trend',
    'marketDirection': 'Trend',
    'macd': 'Trend',
    'adx': 'Trend',
    'ichimoku': 'Trend',
    'parabolicSar': 'Trend',
    'momentum': 'Momentum',
    'stochastic': 'Momentum',
    'williamsR': 'Momentum',
    'cci': 'Momentum',
    'roc': 'Momentum',
    'bollingerBands': 'Volatility',
    'atr': 'Volatility',
    'volume': 'Volume',
    'obv': 'Volume',
    'vwap': 'Volume',
    'chaikinMoneyFlow': 'Volume',
    'fibonacciRetracement': 'Structure',
    'fibonacciRetracements': 'Structure',
    'pivotPoints': 'Structure',
    'gammaExposure': 'Structure',
  };

  static const List<String> _clusterOrder = [
    'Trend',
    'Momentum',
    'Volatility',
    'Volume',
    'Structure',
  ];

  /// Signed fill slippage in basis points (bps).
  ///
  /// Positive bps indicates adverse slippage (paid above [signalPrice] on BUY,
  /// or sold below [signalPrice] on SELL). Negative bps indicates price
  /// improvement.
  static double? calculateSlippageBps({
    required String action,
    required double? signalPrice,
    required double? fillPrice,
  }) {
    if (signalPrice == null ||
        !signalPrice.isFinite ||
        signalPrice <= 0 ||
        fillPrice == null ||
        !fillPrice.isFinite ||
        fillPrice <= 0) {
      return null;
    }
    final sideSign = action.trim().toUpperCase() == 'SELL' ? -1.0 : 1.0;
    return sideSign * ((fillPrice - signalPrice) / signalPrice) * 10000.0;
  }

  /// Formats slippage in bps (e.g. `+4.2 bps` or `-1.8 bps`).
  static String formatSlippageBps(double bps) {
    final rounded = bps.abs() < 0.05 ? 0.0 : bps;
    final prefix = rounded > 0 ? '+' : '';
    return '$prefix${rounded.toStringAsFixed(1)} bps';
  }

  static List<IndicatorClusterSummary> summarizeClusters(
      Map<String, dynamic>? indicators) {
    if (indicators == null || indicators.isEmpty) return const [];
    final buckets =
        <String, ({int buy, int sell, int hold, List<String> keys})>{
      for (final name in _clusterOrder)
        name: (buy: 0, sell: 0, hold: 0, keys: <String>[]),
    };

    indicators.forEach((key, value) {
      final cluster = _indicatorToCluster[key] ?? 'Structure';
      String? signal;
      if (value is Map) {
        signal = value['signal']?.toString().toUpperCase();
      } else if (value is String) {
        signal = value.toUpperCase();
      }
      final prev = buckets[cluster]!;
      final nextKeys = [...prev.keys, key];
      if (signal == 'BUY') {
        buckets[cluster] = (
          buy: prev.buy + 1,
          sell: prev.sell,
          hold: prev.hold,
          keys: nextKeys,
        );
      } else if (signal == 'SELL') {
        buckets[cluster] = (
          buy: prev.buy,
          sell: prev.sell + 1,
          hold: prev.hold,
          keys: nextKeys,
        );
      } else {
        buckets[cluster] = (
          buy: prev.buy,
          sell: prev.sell,
          hold: prev.hold + 1,
          keys: nextKeys,
        );
      }
    });

    return _clusterOrder
        .map((name) {
          final b = buckets[name]!;
          return IndicatorClusterSummary(
            clusterName: name,
            bullishCount: b.buy,
            bearishCount: b.sell,
            neutralCount: b.hold,
            activeKeys: b.keys,
          );
        })
        .where((summary) => summary.totalCount > 0)
        .toList();
  }

  /// Builds serializable lifecycle milestone maps for Firestore persistence.
  static List<Map<String, dynamic>> buildLifecycleEventMaps({
    required Map<String, dynamic> trade,
    Map<String, dynamic>? activeTrackedBuy,
    TradeStrategyConfig? strategyConfig,
    bool isPendingProposal = false,
  }) {
    final audit = TradeLifecycleAudit.fromTradeMap(
      trade,
      activeTrackedBuy: activeTrackedBuy,
      strategyConfig: strategyConfig,
      isPendingProposal: isPendingProposal,
    );
    return audit.milestones.map((m) => m.toJson()).toList();
  }

  static double? _toDouble(dynamic value) {
    if (value is num && value.isFinite) return value.toDouble();
    if (value is String) {
      final parsed = double.tryParse(value);
      if (parsed != null && parsed.isFinite) return parsed;
    }
    return null;
  }

  static int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num && value.isFinite) return value.toInt();
    return null;
  }

  static Map<String, dynamic>? _asStringMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static String? _formatTimestampIso(dynamic timestamp) {
    if (timestamp is String && timestamp.isNotEmpty) return timestamp;
    if (timestamp is int) {
      return DateTime.fromMillisecondsSinceEpoch(timestamp).toIso8601String();
    }
    return null;
  }

  factory TradeLifecycleAudit.fromTradeMap(
    Map<String, dynamic> trade, {
    Map<String, dynamic>? activeTrackedBuy,
    TradeStrategyConfig? strategyConfig,
    bool isPendingProposal = false,
  }) {
    final symbol = (trade['symbol'] as String? ?? 'N/A').toUpperCase();
    final action = (trade['action'] as String? ?? 'BUY').toUpperCase();
    final quantity = _toInt(trade['quantity']) ?? 0;
    final isRejected =
        trade['rejected'] == true || trade['status'] == 'rejected';

    final proposal = _asStringMap(trade['proposal']);
    final signal = _asStringMap(trade['signal']);
    final assessment = _asStringMap(trade['assessment']);
    final multiIndicatorResult = _asStringMap(
          proposal?['multiIndicatorResult'],
        ) ??
        _asStringMap(signal?['multiIndicatorResult']);
    final indicators = _asStringMap(multiIndicatorResult?['indicators']) ??
        _asStringMap(signal?['indicators']);

    final signalStrength = _toInt(multiIndicatorResult?['signalStrength']) ??
        _toInt(signal?['signalStrength']) ??
        _toInt(trade['confidence']);
    final clusters = summarizeClusters(indicators);

    final macroMap = _asStringMap(multiIndicatorResult?['macroAssessment']) ??
        _asStringMap(trade['macroAssessment']) ??
        _asStringMap(signal?['macroAssessment']);
    final macroStatus =
        macroMap?['status']?.toString() ?? trade['macroStatus']?.toString();
    final macroReason = macroMap?['reason']?.toString();

    final gexMap = _asStringMap(multiIndicatorResult?['gexData']) ??
        _asStringMap(trade['gexData']) ??
        _asStringMap(signal?['gexData']);
    final gexPositioning = gexMap?['positioning']?.toString() ??
        gexMap?['dealerPositioning']?.toString();
    final gammaFlip = _toDouble(gexMap?['gammaFlip'] ?? gexMap?['flip']);
    final pTrans = _toDouble(gexMap?['pTrans']);
    final nTrans = _toDouble(gexMap?['nTrans']);

    final reasoningText = proposal?['reason']?.toString() ??
        trade['reason']?.toString() ??
        trade['rejectionReason']?.toString();
    final sizingSummary = _asStringMap(proposal?['dynamicSizingDetails']);
    final riskGuardApproved = assessment?['approved'] as bool?;
    final riskGuardReason = assessment?['reason']?.toString();
    final riskGuardMetrics = _asStringMap(assessment?['metrics']);

    final fillPrice = _toDouble(
      trade['fillPrice'] ??
          trade['price'] ??
          trade['exitPrice'] ??
          trade['entryPrice'],
    );
    final signalPrice = _toDouble(trade['signalPrice']) ??
        _toDouble(proposal?['price']) ??
        _toDouble(signal?['currentPrice']) ??
        fillPrice;
    final liveQuotePrice = _toDouble(trade['liveQuotePrice']);
    final storedSlippage = _toDouble(trade['slippageBps']);
    final slippageBps = storedSlippage ??
        (isPendingProposal || isRejected
            ? null
            : calculateSlippageBps(
                action: action,
                signalPrice: signalPrice,
                fillPrice: fillPrice,
              ));

    final realizedPnL = _toDouble(trade['profitLoss']);
    final exitReason = action == 'SELL'
        ? (trade['reason'] as String? ?? trade['rejectionReason'] as String?)
        : null;

    final tracked = activeTrackedBuy;
    final isOpenPosition =
        !isPendingProposal && !isRejected && action == 'BUY' && tracked != null;

    final baseEntry =
        _toDouble(tracked?['entryPrice']) ?? fillPrice ?? signalPrice;
    double? stopLossPrice = _toDouble(
      trade['stopLossPrice'] ?? tracked?['stopLossPrice'],
    );
    double? takeProfitPrice = _toDouble(
      trade['takeProfitPrice'] ?? tracked?['takeProfitPrice'],
    );
    if (baseEntry != null && baseEntry > 0 && strategyConfig != null) {
      stopLossPrice ??=
          baseEntry * (1.0 - (strategyConfig.stopLossPercent / 100.0));
      takeProfitPrice ??=
          baseEntry * (1.0 + (strategyConfig.takeProfitPercent / 100.0));
    }

    final highestPrice = _toDouble(
      tracked?['highestPrice'] ?? trade['highestPrice'],
    );
    final rawStages =
        (tracked?['executedStages'] ?? trade['executedStages']) as List?;
    final executedStages =
        rawStages?.whereType<num>().map((e) => e.toInt()).toList() ??
            const <int>[];
    final totalStages =
        strategyConfig != null && strategyConfig.enablePartialExits
            ? strategyConfig.exitStages.length
            : (executedStages.isNotEmpty ? executedStages.length : 0);

    final timestampIso = _formatTimestampIso(trade['timestamp']);

    // Prefer persisted lifecycleEvents if present, otherwise synthesize.
    final rawEvents = trade['lifecycleEvents'];
    final List<TradeLifecycleMilestone> milestones;
    if (rawEvents is List && rawEvents.isNotEmpty) {
      milestones = rawEvents
          .whereType<Map>()
          .map((e) =>
              TradeLifecycleMilestone.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } else {
      milestones = _synthesizeMilestones(
        action: action,
        quantity: quantity,
        signalStrength: signalStrength,
        clusters: clusters,
        macroStatus: macroStatus,
        gexPositioning: gexPositioning,
        reasoningText: reasoningText,
        riskGuardApproved: riskGuardApproved,
        riskGuardReason: riskGuardReason,
        signalPrice: signalPrice,
        liveQuotePrice: liveQuotePrice,
        fillPrice: fillPrice,
        slippageBps: slippageBps,
        stopLossPrice: stopLossPrice,
        takeProfitPrice: takeProfitPrice,
        executedStages: executedStages,
        totalStages: totalStages,
        exitReason: exitReason,
        realizedPnL: realizedPnL,
        isOpenPosition: isOpenPosition,
        isPendingProposal: isPendingProposal,
        isRejected: isRejected,
        timestampIso: timestampIso,
      );
    }

    return TradeLifecycleAudit(
      symbol: symbol,
      action: action,
      quantity: quantity,
      signalPrice: signalPrice,
      liveQuotePrice: liveQuotePrice,
      fillPrice: fillPrice,
      slippageBps: slippageBps,
      signalStrength: signalStrength,
      clusters: clusters,
      macroStatus: macroStatus,
      macroReason: macroReason,
      gexPositioning: gexPositioning,
      gammaFlip: gammaFlip,
      pTrans: pTrans,
      nTrans: nTrans,
      reasoningText: reasoningText,
      sizingSummary: sizingSummary,
      riskGuardApproved: riskGuardApproved,
      riskGuardReason: riskGuardReason,
      riskGuardMetrics: riskGuardMetrics,
      stopLossPrice: stopLossPrice,
      takeProfitPrice: takeProfitPrice,
      highestPrice: highestPrice,
      executedStages: executedStages,
      totalStages: totalStages,
      exitReason: exitReason,
      realizedPnL: realizedPnL,
      isOpenPosition: isOpenPosition,
      isPendingProposal: isPendingProposal,
      isRejected: isRejected,
      milestones: milestones,
    );
  }

  static List<TradeLifecycleMilestone> _synthesizeMilestones({
    required String action,
    required int quantity,
    required int? signalStrength,
    required List<IndicatorClusterSummary> clusters,
    required String? macroStatus,
    required String? gexPositioning,
    required String? reasoningText,
    required bool? riskGuardApproved,
    required String? riskGuardReason,
    required double? signalPrice,
    required double? liveQuotePrice,
    required double? fillPrice,
    required double? slippageBps,
    required double? stopLossPrice,
    required double? takeProfitPrice,
    required List<int> executedStages,
    required int totalStages,
    required String? exitReason,
    required double? realizedPnL,
    required bool isOpenPosition,
    required bool isPendingProposal,
    required bool isRejected,
    required String? timestampIso,
  }) {
    final totalIndicators =
        clusters.fold<int>(0, (sum, c) => sum + c.totalCount);
    final stage1Summary = signalStrength != null
        ? 'Signal strength $signalStrength% across $totalIndicators active indicators.'
        : (totalIndicators > 0
            ? 'Evaluated $totalIndicators technical indicators across ${clusters.length} clusters.'
            : 'Signal criteria satisfied for $action evaluation.');

    final macroLabel = _humanizeMacroStatus(macroStatus);
    final gexLabel = gexPositioning ?? 'Neutral / Uncached';
    final stage2Status = macroStatus?.toUpperCase() == 'RISK_OFF'
        ? TradeLifecycleStageStatus.warning
        : TradeLifecycleStageStatus.passed;
    final stage2Summary = 'Macro regime: $macroLabel • Dealer GEX: $gexLabel.';

    final stage3Status = riskGuardApproved == false
        ? TradeLifecycleStageStatus.blocked
        : TradeLifecycleStageStatus.passed;
    final stage3Summary = riskGuardReason ??
        reasoningText ??
        (riskGuardApproved == false
            ? 'Blocked by RiskGuard portfolio checks.'
            : 'Passed RiskGuard concentration and position sizing checks.');

    final TradeLifecycleStageStatus stage4Status;
    final String stage4Summary;
    if (isRejected) {
      stage4Status = TradeLifecycleStageStatus.blocked;
      stage4Summary = 'Manually rejected before brokerage submission.';
    } else if (isPendingProposal) {
      stage4Status = TradeLifecycleStageStatus.pending;
      stage4Summary =
          'Awaiting user approval & <=3% live-quote check ($quantity sh).';
    } else {
      stage4Status = TradeLifecycleStageStatus.completed;
      final slippageText =
          slippageBps != null ? ' (${formatSlippageBps(slippageBps)})' : '';
      stage4Summary = 'Executed $action $quantity shares$slippageText.';
    }

    final TradeLifecycleStageStatus stage5Status;
    final String stage5Summary;
    if (isRejected) {
      stage5Status = TradeLifecycleStageStatus.blocked;
      stage5Summary = 'No exit bracket deployed.';
    } else if (action == 'SELL' && exitReason != null) {
      stage5Status = TradeLifecycleStageStatus.completed;
      stage5Summary = exitReason;
    } else if (isOpenPosition) {
      stage5Status = TradeLifecycleStageStatus.active;
      final tiers = totalStages > 0
          ? ' • Tiers ${executedStages.length}/$totalStages'
          : '';
      stage5Summary = 'TP/SL bracket actively monitored$tiers.';
    } else if (isPendingProposal &&
        (stopLossPrice != null || takeProfitPrice != null)) {
      stage5Status = TradeLifecycleStageStatus.pending;
      stage5Summary = 'Projected SL/TP bracket armed upon fill.';
    } else {
      stage5Status = action == 'BUY'
          ? TradeLifecycleStageStatus.completed
          : TradeLifecycleStageStatus.passed;
      stage5Summary = action == 'BUY'
          ? 'Position closed or no longer in active monitor.'
          : 'Exit order settled.';
    }

    return [
      TradeLifecycleMilestone(
        stage: TradeLifecycleStage.signalQualification,
        status: TradeLifecycleStageStatus.passed,
        title: TradeLifecycleStage.signalQualification.label,
        summary: stage1Summary,
        timestampIso: timestampIso,
        metrics: {
          if (signalStrength != null) 'signalStrength': signalStrength,
          'indicatorCount': totalIndicators,
        },
      ),
      TradeLifecycleMilestone(
        stage: TradeLifecycleStage.regimeAndGex,
        status: stage2Status,
        title: TradeLifecycleStage.regimeAndGex.label,
        summary: stage2Summary,
        timestampIso: timestampIso,
        metrics: {
          if (macroStatus != null) 'macroStatus': macroStatus,
          if (gexPositioning != null) 'gexPositioning': gexPositioning,
        },
      ),
      TradeLifecycleMilestone(
        stage: TradeLifecycleStage.reasoningAndRiskGuard,
        status: stage3Status,
        title: TradeLifecycleStage.reasoningAndRiskGuard.label,
        summary: stage3Summary,
        timestampIso: timestampIso,
        metrics: {
          if (riskGuardApproved != null) 'approved': riskGuardApproved,
        },
      ),
      TradeLifecycleMilestone(
        stage: TradeLifecycleStage.executionAndSlippage,
        status: stage4Status,
        title: TradeLifecycleStage.executionAndSlippage.label,
        summary: stage4Summary,
        timestampIso: timestampIso,
        metrics: {
          if (signalPrice != null) 'signalPrice': signalPrice,
          if (liveQuotePrice != null) 'liveQuotePrice': liveQuotePrice,
          if (fillPrice != null) 'fillPrice': fillPrice,
          if (slippageBps != null) 'slippageBps': slippageBps,
        },
      ),
      TradeLifecycleMilestone(
        stage: TradeLifecycleStage.exitBracketState,
        status: stage5Status,
        title: TradeLifecycleStage.exitBracketState.label,
        summary: stage5Summary,
        timestampIso: timestampIso,
        metrics: {
          if (stopLossPrice != null) 'stopLossPrice': stopLossPrice,
          if (takeProfitPrice != null) 'takeProfitPrice': takeProfitPrice,
          if (realizedPnL != null) 'realizedPnL': realizedPnL,
          if (executedStages.isNotEmpty) 'executedStages': executedStages,
        },
      ),
    ];
  }

  static String _humanizeMacroStatus(String? raw) {
    if (raw == null || raw.trim().isEmpty) return 'N/A';
    final normalized = raw.trim().toUpperCase();
    switch (normalized) {
      case 'RISK_OFF':
        return 'Risk-Off';
      case 'RISK_ON':
        return 'Risk-On';
      case 'NEUTRAL':
        return 'Neutral';
      case 'MIXED':
        return 'Mixed';
      case 'BULLISH':
        return 'Bullish';
      case 'BEARISH':
        return 'Bearish';
      default:
        return normalized
            .split('_')
            .where((part) => part.isNotEmpty)
            .map(
              (part) =>
                  '${part[0]}${part.length > 1 ? part.substring(1).toLowerCase() : ''}',
            )
            .join(' ');
    }
  }
}
