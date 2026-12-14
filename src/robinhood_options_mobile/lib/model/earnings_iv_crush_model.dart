import 'package:material_ui/material_ui.dart';

/// Performance vs consensus expectations for a reported quarter.
enum EarningsBeatMiss {
  beat,
  miss,
  inline,
}

extension EarningsBeatMissX on EarningsBeatMiss {
  String get label {
    switch (this) {
      case EarningsBeatMiss.beat:
        return 'Beat';
      case EarningsBeatMiss.miss:
        return 'Miss';
      case EarningsBeatMiss.inline:
        return 'In-Line';
    }
  }

  Color color(BuildContext context) {
    switch (this) {
      case EarningsBeatMiss.beat:
        return Colors.green;
      case EarningsBeatMiss.miss:
        return Theme.of(context).colorScheme.error;
      case EarningsBeatMiss.inline:
        return Colors.amber.shade700;
    }
  }
}

/// Categorization of how severe the IV crush is anticipated to be.
enum EarningsIvCrushRiskTier {
  low,
  moderate,
  high,
  extreme,
}

extension EarningsIvCrushRiskTierX on EarningsIvCrushRiskTier {
  String get label {
    switch (this) {
      case EarningsIvCrushRiskTier.low:
        return 'Low Crush Risk';
      case EarningsIvCrushRiskTier.moderate:
        return 'Moderate IV Crush';
      case EarningsIvCrushRiskTier.high:
        return 'High IV Crush';
      case EarningsIvCrushRiskTier.extreme:
        return 'Extreme IV Crush Imminent';
    }
  }

  String get shortLabel {
    switch (this) {
      case EarningsIvCrushRiskTier.low:
        return 'Low';
      case EarningsIvCrushRiskTier.moderate:
        return 'Moderate';
      case EarningsIvCrushRiskTier.high:
        return 'High';
      case EarningsIvCrushRiskTier.extreme:
        return 'Extreme';
    }
  }

  String get description {
    switch (this) {
      case EarningsIvCrushRiskTier.low:
        return 'Options implied volatility is near baseline historical levels. Post-earnings IV drop is projected to be mild (<30%).';
      case EarningsIvCrushRiskTier.moderate:
        return 'Moderate IV elevation ahead of earnings. Expect typical post-earnings IV contraction of 30%–45%.';
      case EarningsIvCrushRiskTier.high:
        return 'Significant IV run-up ahead of release. Expect steep post-announcement IV collapse of 45%–60%. Holding long unhedged options carries high volatility decay risk.';
      case EarningsIvCrushRiskTier.extreme:
        return 'Massive volatility premium priced in (>60% drop expected). Implied moves historically exceed actual results, favoring premium selling strategies.';
    }
  }

  Color color(BuildContext context) {
    switch (this) {
      case EarningsIvCrushRiskTier.low:
        return Colors.green;
      case EarningsIvCrushRiskTier.moderate:
        return Colors.amber.shade700;
      case EarningsIvCrushRiskTier.high:
        return Colors.deepOrange;
      case EarningsIvCrushRiskTier.extreme:
        return Theme.of(context).colorScheme.error;
    }
  }

  IconData get icon {
    switch (this) {
      case EarningsIvCrushRiskTier.low:
        return Icons.check_circle_outline_rounded;
      case EarningsIvCrushRiskTier.moderate:
        return Icons.info_outline_rounded;
      case EarningsIvCrushRiskTier.high:
        return Icons.warning_amber_rounded;
      case EarningsIvCrushRiskTier.extreme:
        return Icons.bolt_rounded;
    }
  }
}

/// Tactical recommendation for trading the earnings event based on the straddle pricing and historical distribution.
enum StraddleStrategyRecommendation {
  sellStraddleOrSpread,
  buyStraddleOrStrangle,
  neutralWait,
}

extension StraddleStrategyRecommendationX on StraddleStrategyRecommendation {
  String get label {
    switch (this) {
      case StraddleStrategyRecommendation.sellStraddleOrSpread:
        return 'Sell Premium / Iron Condor';
      case StraddleStrategyRecommendation.buyStraddleOrStrangle:
        return 'Buy Straddle / Long Volatility';
      case StraddleStrategyRecommendation.neutralWait:
        return 'Neutral / Directional Play';
    }
  }

  Color color(BuildContext context) {
    switch (this) {
      case StraddleStrategyRecommendation.sellStraddleOrSpread:
        return Colors.purple;
      case StraddleStrategyRecommendation.buyStraddleOrStrangle:
        return Colors.teal;
      case StraddleStrategyRecommendation.neutralWait:
        return Theme.of(context).colorScheme.primary;
    }
  }

  IconData get icon {
    switch (this) {
      case StraddleStrategyRecommendation.sellStraddleOrSpread:
        return Icons.compress_rounded;
      case StraddleStrategyRecommendation.buyStraddleOrStrangle:
        return Icons.expand_rounded;
      case StraddleStrategyRecommendation.neutralWait:
        return Icons.horizontal_rule_rounded;
    }
  }
}

/// A historical quarter report record comparing pre-earnings implied move vs actual move.
class EarningsQuarterRecord {
  final String quarterLabel;
  final DateTime reportDate;
  final String? timing; // 'am' (BMO), 'pm' (AMC), or null
  final double? epsEstimate;
  final double? epsActual;
  final double? epsSurprisePct;
  final double?
      preEarningsIv; // e.g. 0.85 (85%) when historical IV is available
  final double?
      postEarningsIv; // e.g. 0.42 (42%) when historical IV is available
  final double? ivCrushPct; // e.g. 50.58% drop when historical IV is available
  final double?
      impliedMovePct; // e.g. 7.5% when historical or current implied move applies
  final double
      actualMovePct; // e.g. 3.8% (absolute 1-day close-to-close magnitude)
  final double
      moveDirection; // e.g. +3.8% or -3.8% (signed 1-day close-to-close)
  final double? closeToCloseMovePct; // signed 1-day close-to-close %
  final double? openToCloseMovePct; // signed reaction-day open-to-close %
  final bool impliedOverpriced; // true if impliedMovePct > actualMovePct
  final bool hasRealizedBarData;
  final EarningsBeatMiss beatMiss;

  const EarningsQuarterRecord({
    required this.quarterLabel,
    required this.reportDate,
    this.timing,
    this.epsEstimate,
    this.epsActual,
    this.epsSurprisePct,
    this.preEarningsIv,
    this.postEarningsIv,
    this.ivCrushPct,
    this.impliedMovePct,
    required this.actualMovePct,
    required this.moveDirection,
    this.closeToCloseMovePct,
    this.openToCloseMovePct,
    required this.impliedOverpriced,
    this.hasRealizedBarData = true,
    required this.beatMiss,
  });

  factory EarningsQuarterRecord.fromJson(Map<String, dynamic> json) {
    return EarningsQuarterRecord(
      quarterLabel: json['quarterLabel'] as String,
      reportDate: DateTime.parse(json['reportDate'] as String),
      timing: json['timing'] as String?,
      epsEstimate: (json['epsEstimate'] as num?)?.toDouble(),
      epsActual: (json['epsActual'] as num?)?.toDouble(),
      epsSurprisePct: (json['epsSurprisePct'] as num?)?.toDouble(),
      preEarningsIv: (json['preEarningsIv'] as num?)?.toDouble(),
      postEarningsIv: (json['postEarningsIv'] as num?)?.toDouble(),
      ivCrushPct: (json['ivCrushPct'] as num?)?.toDouble(),
      impliedMovePct: (json['impliedMovePct'] as num?)?.toDouble(),
      actualMovePct: (json['actualMovePct'] as num?)?.toDouble() ?? 0.0,
      moveDirection: (json['moveDirection'] as num?)?.toDouble() ?? 0.0,
      closeToCloseMovePct: (json['closeToCloseMovePct'] as num?)?.toDouble(),
      openToCloseMovePct: (json['openToCloseMovePct'] as num?)?.toDouble(),
      impliedOverpriced: json['impliedOverpriced'] as bool? ?? false,
      hasRealizedBarData: json['hasRealizedBarData'] as bool? ?? true,
      beatMiss: EarningsBeatMiss.values.firstWhere(
        (e) => e.name == json['beatMiss'],
        orElse: () => EarningsBeatMiss.inline,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'quarterLabel': quarterLabel,
        'reportDate': reportDate.toIso8601String(),
        'timing': timing,
        'epsEstimate': epsEstimate,
        'epsActual': epsActual,
        'epsSurprisePct': epsSurprisePct,
        'preEarningsIv': preEarningsIv,
        'postEarningsIv': postEarningsIv,
        'ivCrushPct': ivCrushPct,
        'impliedMovePct': impliedMovePct,
        'actualMovePct': actualMovePct,
        'moveDirection': moveDirection,
        'closeToCloseMovePct': closeToCloseMovePct,
        'openToCloseMovePct': openToCloseMovePct,
        'impliedOverpriced': impliedOverpriced,
        'hasRealizedBarData': hasRealizedBarData,
        'beatMiss': beatMiss.name,
      };
}

/// Aggregate quantitative statistics for historical earnings moves and IV crush.
class EarningsIvCrushSummary {
  final int quartersAnalyzed;
  final int quartersWithRealizedMoves;
  final double averageImpliedMovePct;
  final double averageActualMovePct;
  final double impliedVsActualSpread; // averageImplied - averageActual
  final double
      overpricingRatePct; // % quarters where implied > actual (crush frequency)
  final double averageIvCrushPct; // average % drop in IV when available
  final bool hasIvCrushData;
  final double crushProbabilityScore; // 0-100 score
  final EarningsIvCrushRiskTier riskTier;
  final double maxHistoricalMovePct;
  final double minHistoricalMovePct;
  final int upMovesCount;
  final int downMovesCount;

  const EarningsIvCrushSummary({
    required this.quartersAnalyzed,
    this.quartersWithRealizedMoves = 0,
    required this.averageImpliedMovePct,
    required this.averageActualMovePct,
    required this.impliedVsActualSpread,
    required this.overpricingRatePct,
    required this.averageIvCrushPct,
    this.hasIvCrushData = false,
    required this.crushProbabilityScore,
    required this.riskTier,
    required this.maxHistoricalMovePct,
    required this.minHistoricalMovePct,
    required this.upMovesCount,
    required this.downMovesCount,
  });

  factory EarningsIvCrushSummary.fromJson(Map<String, dynamic> json) {
    return EarningsIvCrushSummary(
      quartersAnalyzed: json['quartersAnalyzed'] as int,
      quartersWithRealizedMoves: json['quartersWithRealizedMoves'] as int? ?? 0,
      averageImpliedMovePct: (json['averageImpliedMovePct'] as num).toDouble(),
      averageActualMovePct: (json['averageActualMovePct'] as num).toDouble(),
      impliedVsActualSpread: (json['impliedVsActualSpread'] as num).toDouble(),
      overpricingRatePct: (json['overpricingRatePct'] as num).toDouble(),
      averageIvCrushPct: (json['averageIvCrushPct'] as num).toDouble(),
      hasIvCrushData: json['hasIvCrushData'] as bool? ?? false,
      crushProbabilityScore: (json['crushProbabilityScore'] as num).toDouble(),
      riskTier: EarningsIvCrushRiskTier.values.firstWhere(
        (e) => e.name == json['riskTier'],
        orElse: () => EarningsIvCrushRiskTier.moderate,
      ),
      maxHistoricalMovePct: (json['maxHistoricalMovePct'] as num).toDouble(),
      minHistoricalMovePct: (json['minHistoricalMovePct'] as num).toDouble(),
      upMovesCount: json['upMovesCount'] as int? ?? 0,
      downMovesCount: json['downMovesCount'] as int? ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'quartersAnalyzed': quartersAnalyzed,
        'quartersWithRealizedMoves': quartersWithRealizedMoves,
        'averageImpliedMovePct': averageImpliedMovePct,
        'averageActualMovePct': averageActualMovePct,
        'impliedVsActualSpread': impliedVsActualSpread,
        'overpricingRatePct': overpricingRatePct,
        'averageIvCrushPct': averageIvCrushPct,
        'hasIvCrushData': hasIvCrushData,
        'crushProbabilityScore': crushProbabilityScore,
        'riskTier': riskTier.name,
        'maxHistoricalMovePct': maxHistoricalMovePct,
        'minHistoricalMovePct': minHistoricalMovePct,
        'upMovesCount': upMovesCount,
        'downMovesCount': downMovesCount,
      };
}

/// Front-month At-The-Money (ATM) straddle pricing and expected value estimation.
class StraddlePricingEstimate {
  final double spotPrice;
  final double atmStrike;
  final double callPrice;
  final double putPrice;
  final double straddleCost;
  final double straddleCostPct; // (straddleCost / spotPrice) * 100
  final double impliedMoveDollars; // 0.84 * straddleCost
  final double impliedMovePct; // (0.84 * straddleCost / spotPrice) * 100
  final double expectedLowerPrice; // spotPrice - impliedMoveDollars
  final double expectedUpperPrice; // spotPrice + impliedMoveDollars
  final double upperBreakeven;
  final double lowerBreakeven;
  final double? expectedPostEarningsIv;
  final double longStraddleEv; // dollar expected return for long straddle
  final double shortStraddleEv; // dollar expected return for short straddle
  final double sellerWinProbability; // % of quarters where move < implied
  final double buyerWinProbability; // % of quarters where move > implied
  final int sampleSize;
  final bool isEstimatedFromIv;
  final StraddleStrategyRecommendation recommendedStrategy;
  final String recommendationReason;

  const StraddlePricingEstimate({
    required this.spotPrice,
    required this.atmStrike,
    required this.callPrice,
    required this.putPrice,
    required this.straddleCost,
    required this.straddleCostPct,
    this.impliedMoveDollars = 0.0,
    required this.impliedMovePct,
    this.expectedLowerPrice = 0.0,
    this.expectedUpperPrice = 0.0,
    required this.upperBreakeven,
    required this.lowerBreakeven,
    this.expectedPostEarningsIv,
    required this.longStraddleEv,
    required this.shortStraddleEv,
    required this.sellerWinProbability,
    required this.buyerWinProbability,
    this.sampleSize = 0,
    this.isEstimatedFromIv = false,
    required this.recommendedStrategy,
    required this.recommendationReason,
  });

  factory StraddlePricingEstimate.fromJson(Map<String, dynamic> json) {
    final spot = (json['spotPrice'] as num).toDouble();
    final straddleCost = (json['straddleCost'] as num).toDouble();
    final impliedDollars = (json['impliedMoveDollars'] as num?)?.toDouble() ??
        double.parse((0.84 * straddleCost).toStringAsFixed(2));
    return StraddlePricingEstimate(
      spotPrice: spot,
      atmStrike: (json['atmStrike'] as num).toDouble(),
      callPrice: (json['callPrice'] as num).toDouble(),
      putPrice: (json['putPrice'] as num).toDouble(),
      straddleCost: straddleCost,
      straddleCostPct: (json['straddleCostPct'] as num).toDouble(),
      impliedMoveDollars: impliedDollars,
      impliedMovePct: (json['impliedMovePct'] as num).toDouble(),
      expectedLowerPrice: (json['expectedLowerPrice'] as num?)?.toDouble() ??
          double.parse((spot - impliedDollars).toStringAsFixed(2)),
      expectedUpperPrice: (json['expectedUpperPrice'] as num?)?.toDouble() ??
          double.parse((spot + impliedDollars).toStringAsFixed(2)),
      upperBreakeven: (json['upperBreakeven'] as num).toDouble(),
      lowerBreakeven: (json['lowerBreakeven'] as num).toDouble(),
      expectedPostEarningsIv:
          (json['expectedPostEarningsIv'] as num?)?.toDouble(),
      longStraddleEv: (json['longStraddleEv'] as num).toDouble(),
      shortStraddleEv: (json['shortStraddleEv'] as num).toDouble(),
      sellerWinProbability: (json['sellerWinProbability'] as num).toDouble(),
      buyerWinProbability: (json['buyerWinProbability'] as num).toDouble(),
      sampleSize: json['sampleSize'] as int? ?? 0,
      isEstimatedFromIv: json['isEstimatedFromIv'] as bool? ?? false,
      recommendedStrategy: StraddleStrategyRecommendation.values.firstWhere(
        (e) => e.name == json['recommendedStrategy'],
        orElse: () => StraddleStrategyRecommendation.sellStraddleOrSpread,
      ),
      recommendationReason: json['recommendationReason'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'spotPrice': spotPrice,
        'atmStrike': atmStrike,
        'callPrice': callPrice,
        'putPrice': putPrice,
        'straddleCost': straddleCost,
        'straddleCostPct': straddleCostPct,
        'impliedMoveDollars': impliedMoveDollars,
        'impliedMovePct': impliedMovePct,
        'expectedLowerPrice': expectedLowerPrice,
        'expectedUpperPrice': expectedUpperPrice,
        'upperBreakeven': upperBreakeven,
        'lowerBreakeven': lowerBreakeven,
        'expectedPostEarningsIv': expectedPostEarningsIv,
        'longStraddleEv': longStraddleEv,
        'shortStraddleEv': shortStraddleEv,
        'sellerWinProbability': sellerWinProbability,
        'buyerWinProbability': buyerWinProbability,
        'sampleSize': sampleSize,
        'isEstimatedFromIv': isEstimatedFromIv,
        'recommendedStrategy': recommendedStrategy.name,
        'recommendationReason': recommendationReason,
      };
}

/// Comprehensive analysis object containing empirical history, summary metrics, and straddle estimation.
class EarningsIvCrushAnalysis {
  final String symbol;
  final double spotPrice;
  final DateTime? nextEarningsDate;
  final int? daysToEarnings;
  final double currentIv;
  final double? postEarningsEstimatedIv;
  final EarningsIvCrushSummary summary;
  final List<EarningsQuarterRecord> quarters;
  final StraddlePricingEstimate? straddleEstimate;
  final DateTime updatedAt;

  const EarningsIvCrushAnalysis({
    required this.symbol,
    required this.spotPrice,
    this.nextEarningsDate,
    this.daysToEarnings,
    required this.currentIv,
    this.postEarningsEstimatedIv,
    required this.summary,
    required this.quarters,
    this.straddleEstimate,
    required this.updatedAt,
  });

  factory EarningsIvCrushAnalysis.fromJson(Map<String, dynamic> json) {
    return EarningsIvCrushAnalysis(
      symbol: json['symbol'] as String,
      spotPrice: (json['spotPrice'] as num).toDouble(),
      nextEarningsDate: json['nextEarningsDate'] != null
          ? DateTime.parse(json['nextEarningsDate'] as String)
          : null,
      daysToEarnings: json['daysToEarnings'] as int?,
      currentIv: (json['currentIv'] as num).toDouble(),
      postEarningsEstimatedIv:
          (json['postEarningsEstimatedIv'] as num?)?.toDouble(),
      summary: EarningsIvCrushSummary.fromJson(
          json['summary'] as Map<String, dynamic>),
      quarters: (json['quarters'] as List<dynamic>)
          .map((e) => EarningsQuarterRecord.fromJson(e as Map<String, dynamic>))
          .toList(),
      straddleEstimate: json['straddleEstimate'] != null
          ? StraddlePricingEstimate.fromJson(
              json['straddleEstimate'] as Map<String, dynamic>)
          : null,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'spotPrice': spotPrice,
        'nextEarningsDate': nextEarningsDate?.toIso8601String(),
        'daysToEarnings': daysToEarnings,
        'currentIv': currentIv,
        'postEarningsEstimatedIv': postEarningsEstimatedIv,
        'summary': summary.toJson(),
        'quarters': quarters.map((e) => e.toJson()).toList(),
        'straddleEstimate': straddleEstimate?.toJson(),
        'updatedAt': updatedAt.toIso8601String(),
      };
}

/// Alias matching #301 acceptance outline naming.
typedef EarningsMoveAnalysis = EarningsIvCrushAnalysis;
