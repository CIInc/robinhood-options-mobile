import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/group_analysis.dart';

/// Lifecycle status of a verifiable `%`-only thesis outcome.
enum ThesisOutcomeStatus {
  active,
  targetReached,
  invalidated,
  expired;

  String get label {
    switch (this) {
      case ThesisOutcomeStatus.active:
        return 'Active';
      case ThesisOutcomeStatus.targetReached:
        return 'Target Reached';
      case ThesisOutcomeStatus.invalidated:
        return 'Invalidated';
      case ThesisOutcomeStatus.expired:
        return 'Expired';
    }
  }
}

/// Strictly `%`-only evaluation result for a shared [GroupAnalysisPost].
///
/// Contains zero dollar balances, share counts, or tax-lot exposure so social
/// surfaces never leak private portfolio size.
class ThesisOutcomeResult {
  final ThesisOutcomeStatus status;
  final double returnPercent;
  final double? spyReturnPercent;
  final double? alphaVsSpyPercent;
  final double? targetPercent;
  final double? invalidationPercent;
  final DateTime horizonEnd;
  final DateTime? quoteTimestamp;
  final bool isStaleQuote;

  const ThesisOutcomeResult({
    required this.status,
    required this.returnPercent,
    this.spyReturnPercent,
    this.alphaVsSpyPercent,
    this.targetPercent,
    this.invalidationPercent,
    required this.horizonEnd,
    this.quoteTimestamp,
    required this.isStaleQuote,
  });

  static String formatSignedPercent(double value) {
    final rounded = double.parse(value.toStringAsFixed(1));
    if (rounded == 0.0) return '0.0%';
    final sign = rounded > 0 ? '+' : '';
    return '$sign${rounded.toStringAsFixed(1)}%';
  }

  String get formattedReturn => formatSignedPercent(returnPercent);

  String? get formattedSpyReturn =>
      spyReturnPercent != null ? formatSignedPercent(spyReturnPercent!) : null;

  String? get formattedAlphaVsSpy => alphaVsSpyPercent != null
      ? '${formatSignedPercent(alphaVsSpyPercent!)} vs SPY'
      : null;

  String provenanceLabel({DateTime? now}) {
    final ts = quoteTimestamp;
    if (ts == null) return 'Quote time unavailable';
    final effectiveNow = now ?? DateTime.now();
    final age = effectiveNow.difference(ts);
    if (age.isNegative || age.inMinutes < 1) return 'Quote just now';
    if (age.inMinutes < 60) return 'Quote ${age.inMinutes}m ago';
    if (age.inHours < 24) return 'Quote ${age.inHours}h ago';
    return 'Stale quote (${DateFormat.MMMd().format(ts)})';
  }

  /// Consolidated spoken screen-reader announcement containing `%` only.
  String semanticsLabel(String symbol, {DateTime? now}) {
    final alphaPart =
        formattedAlphaVsSpy != null ? ', alpha ${formattedAlphaVsSpy!}' : '';
    final targetPart = targetPercent != null
        ? ', target ${formatSignedPercent(targetPercent!.abs())}'
        : '';
    final invPart = invalidationPercent != null
        ? ', invalidation ${formatSignedPercent(-invalidationPercent!.abs())}'
        : '';
    return 'Thesis outcome for $symbol: ${status.label}, '
        'return $formattedReturn$alphaPart$targetPart$invPart. '
        '${provenanceLabel(now: now)}. Non-advisory percentage-only benchmark.';
  }
}

/// Pure, deterministic `%`-only evaluator for [GroupAnalysisPost] outcomes.
class ThesisOutcomeTrackerService {
  const ThesisOutcomeTrackerService._();

  static const Duration staleQuoteThreshold = Duration(hours: 24);

  /// Horizon duration derived from [GroupAnalysisTimeHorizon].
  static Duration horizonDuration(GroupAnalysisTimeHorizon horizon) {
    switch (horizon) {
      case GroupAnalysisTimeHorizon.shortTerm:
        return const Duration(days: 30);
      case GroupAnalysisTimeHorizon.mediumTerm:
        return const Duration(days: 180);
      case GroupAnalysisTimeHorizon.longTerm:
        return const Duration(days: 365);
    }
  }

  /// Evaluates directional `%` return, `SPY`-relative alpha, and lifecycle
  /// status for [post]. Returns `null` when reference or current quote data is
  /// missing or non-positive.
  static ThesisOutcomeResult? evaluate({
    required GroupAnalysisPost post,
    double? currentPrice,
    double? currentSpyPrice,
    DateTime? quoteTimestamp,
    DateTime? now,
  }) {
    final refPrice = post.entryReferencePrice ?? post.entryTarget;
    if (refPrice == null ||
        !refPrice.isFinite ||
        refPrice <= 0 ||
        currentPrice == null ||
        !currentPrice.isFinite ||
        currentPrice <= 0) {
      return null;
    }

    final effectiveNow = now ?? DateTime.now();
    final rawReturnPct = ((currentPrice - refPrice) / refPrice) * 100.0;
    final directionalReturnPct =
        post.sentiment == GroupAnalysisSentiment.bearish
            ? -rawReturnPct
            : rawReturnPct;

    double? targetPct =
        (post.targetPercent != null && post.targetPercent!.isFinite)
            ? post.targetPercent!.abs()
            : null;
    if (targetPct == null &&
        post.targetPrice != null &&
        post.targetPrice!.isFinite &&
        post.targetPrice! > 0) {
      final rawTarget = ((post.targetPrice! - refPrice) / refPrice) * 100.0;
      targetPct = (post.sentiment == GroupAnalysisSentiment.bearish
              ? -rawTarget
              : rawTarget)
          .abs();
    }

    double? invalidationPct =
        (post.invalidationPercent != null && post.invalidationPercent!.isFinite)
            ? post.invalidationPercent!.abs()
            : null;
    if (invalidationPct == null &&
        post.stopLoss != null &&
        post.stopLoss!.isFinite &&
        post.stopLoss! > 0) {
      final rawStop = ((post.stopLoss! - refPrice) / refPrice) * 100.0;
      invalidationPct = (post.sentiment == GroupAnalysisSentiment.bearish
              ? -rawStop
              : rawStop)
          .abs();
    }

    double? spyReturnPct;
    double? alphaVsSpyPct;
    final spyEntry = post.spyEntryPrice;
    if (spyEntry != null &&
        spyEntry.isFinite &&
        spyEntry > 0 &&
        currentSpyPrice != null &&
        currentSpyPrice.isFinite &&
        currentSpyPrice > 0) {
      spyReturnPct = ((currentSpyPrice - spyEntry) / spyEntry) * 100.0;
      alphaVsSpyPct = directionalReturnPct - spyReturnPct;
    }

    final entryStart = post.entryTimestamp ?? post.createdAt;
    final horizonEnd = entryStart.add(horizonDuration(post.timeHorizon));

    final ThesisOutcomeStatus status;
    if (targetPct != null && directionalReturnPct >= targetPct) {
      status = ThesisOutcomeStatus.targetReached;
    } else if (invalidationPct != null &&
        directionalReturnPct <= -invalidationPct) {
      status = ThesisOutcomeStatus.invalidated;
    } else if (effectiveNow.isAfter(horizonEnd)) {
      status = ThesisOutcomeStatus.expired;
    } else {
      status = ThesisOutcomeStatus.active;
    }

    final isStale = quoteTimestamp == null ||
        effectiveNow.difference(quoteTimestamp) > staleQuoteThreshold;

    return ThesisOutcomeResult(
      status: status,
      returnPercent: directionalReturnPct,
      spyReturnPercent: spyReturnPct,
      alphaVsSpyPercent: alphaVsSpyPct,
      targetPercent: targetPct,
      invalidationPercent: invalidationPct,
      horizonEnd: horizonEnd,
      quoteTimestamp: quoteTimestamp,
      isStaleQuote: isStale,
    );
  }
}
