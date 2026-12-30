/// Data freshness bucket for cached ETF constituent snapshot manifests.
enum SnapshotFreshness {
  fresh,
  aging,
  stale,
}

/// Source channel contributing to an underlying company's effective exposure.
enum ExposureSourceKind {
  directEquity,
  etfLookThrough,
  optionDeltaAdjusted,
}

/// Cached top-constituent snapshot for an ETF used in on-device look-through.
class EtfConstituentSnapshot {
  final String symbol;
  final String name;
  final String sector;
  final DateTime asOfDate;
  final String source;

  /// Fractional weights (0.0..1.0) keyed by uppercase underlying ticker.
  final Map<String, double> weights;

  /// Optional sector lookup for constituents inside this ETF.
  final Map<String, String> constituentSectors;

  /// Optional residual sector distribution (fractions summing to ~1.0) used
  /// to allocate the uncovered portion of the ETF in the Sectors breakdown.
  final Map<String, double> sectorWeights;

  const EtfConstituentSnapshot({
    required this.symbol,
    required this.name,
    required this.sector,
    required this.asOfDate,
    required this.source,
    required this.weights,
    this.constituentSectors = const {},
    this.sectorWeights = const {},
  });

  /// Total fraction of the ETF covered by explicit top constituent weights.
  double get coverageRatio {
    final sum = weights.values.fold<double>(0.0, (a, b) => a + b);
    return sum.clamp(0.0, 1.0);
  }

  /// Age of this snapshot in whole calendar days relative to [now].
  int ageDays(DateTime now) {
    final diff = now.toUtc().difference(asOfDate.toUtc()).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// Freshness tier relative to [now].
  ///
  /// - `fresh`: <= 90 days
  /// - `aging`: 91..180 days
  /// - `stale`: > 180 days
  SnapshotFreshness freshness(DateTime now) {
    final days = ageDays(now);
    if (days <= 90) return SnapshotFreshness.fresh;
    if (days <= 180) return SnapshotFreshness.aging;
    return SnapshotFreshness.stale;
  }
}

/// Single contribution line explaining where an underlying's exposure comes from.
class ExposureSourceBreakdown {
  final String sourceSymbol;
  final ExposureSourceKind kind;
  final double dollarExposure;
  final double weightPercent;
  final String? accountLabel;

  const ExposureSourceBreakdown({
    required this.sourceSymbol,
    required this.kind,
    required this.dollarExposure,
    required this.weightPercent,
    this.accountLabel,
  });
}

/// Effective look-through exposure row aggregated for one underlying ticker.
class UnderlyingLookThroughRow {
  final String symbol;
  final String sector;
  final double directDollars;
  final double etfDollars;
  final double optionDeltaDollars;
  final double totalDollarExposure;

  /// Effective percentage of total gross portfolio exposure.
  ///
  /// Uses signed dollar exposure over gross (absolute) portfolio basis so
  /// short positions remain negative and never flip percentages positive.
  final double effectiveWeightPercent;
  final List<ExposureSourceBreakdown> sources;
  final bool isUnmappedEtf;
  final bool isResidualBucket;

  /// Default single-name threshold (%) surfaced as a concentration alert.
  static const double concentrationThresholdPercent = 15.0;

  const UnderlyingLookThroughRow({
    required this.symbol,
    required this.sector,
    required this.directDollars,
    required this.etfDollars,
    required this.optionDeltaDollars,
    required this.totalDollarExposure,
    required this.effectiveWeightPercent,
    required this.sources,
    this.isUnmappedEtf = false,
    this.isResidualBucket = false,
  });

  /// True when a non-residual underlying exceeds the concentration threshold.
  bool get isHighConcentration =>
      !isResidualBucket &&
      effectiveWeightPercent.abs() >= concentrationThresholdPercent;

  /// Number of distinct contribution channels (Direct, ETF, Options Delta).
  int get activeChannelCount {
    var count = 0;
    if (directDollars.abs() > 0.005) count++;
    if (etfDollars.abs() > 0.005) count++;
    if (optionDeltaDollars.abs() > 0.005) count++;
    return count;
  }

  /// True when the underlying is held via both direct/option and an ETF or
  /// via multiple overlapping ETFs.
  bool get isOverlapping {
    final distinctSources =
        sources.map((s) => '${s.kind.name}:${s.sourceSymbol}').toSet();
    return distinctSources.length > 1;
  }
}

/// Aggregated effective sector exposure across direct, ETF, and option layers.
class SectorLookThroughRow {
  final String sector;
  final double dollarExposure;
  final double weightPercent;

  const SectorLookThroughRow({
    required this.sector,
    required this.dollarExposure,
    required this.weightPercent,
  });
}

/// Pairwise overlap metric between two held ETFs using shared constituent weights.
class FundOverlapPair {
  final String leftSymbol;
  final String rightSymbol;

  /// Sum of `min(weightLeft, weightRight)` expressed as 0..100 percent.
  final double weightedOverlapPercent;
  final List<String> sharedHoldings;

  const FundOverlapPair({
    required this.leftSymbol,
    required this.rightSymbol,
    required this.weightedOverlapPercent,
    required this.sharedHoldings,
  });
}

/// Complete on-device cross-account ETF look-through X-Ray report.
class PortfolioLookThroughReport {
  /// Sum of absolute exposures used as the weight denominator so short
  /// stock/option exposures never distort or flip percentages.
  final double totalGrossExposure;

  /// Signed net exposure across direct equities, ETFs, and option delta.
  final double totalNetExposure;
  final List<UnderlyingLookThroughRow> underlyings;
  final List<SectorLookThroughRow> sectors;
  final List<FundOverlapPair> overlapPairs;
  final List<String> heldMappedEtfs;
  final List<String> unmappedEtfs;
  final List<EtfConstituentSnapshot> usedSnapshots;
  final DateTime? oldestSnapshotDate;
  final DateTime? newestSnapshotDate;
  final SnapshotFreshness overallFreshness;
  final int includedAccountsCount;
  final int optionsIncludedCount;
  final int optionsSkippedCount;
  final int optionsSkippedMissingDelta;
  final int optionsSkippedMissingSpot;
  final int optionsPriceBackfilledCount;
  final List<String> missingSpotSymbols;
  final bool hasOptionExposure;
  final DateTime generatedAt;

  const PortfolioLookThroughReport({
    required this.totalGrossExposure,
    required this.totalNetExposure,
    required this.underlyings,
    required this.sectors,
    required this.overlapPairs,
    required this.heldMappedEtfs,
    required this.unmappedEtfs,
    required this.usedSnapshots,
    required this.oldestSnapshotDate,
    required this.newestSnapshotDate,
    required this.overallFreshness,
    required this.includedAccountsCount,
    required this.optionsIncludedCount,
    required this.optionsSkippedCount,
    this.optionsSkippedMissingDelta = 0,
    this.optionsSkippedMissingSpot = 0,
    this.optionsPriceBackfilledCount = 0,
    this.missingSpotSymbols = const [],
    required this.hasOptionExposure,
    required this.generatedAt,
  });

  bool get isEmpty => totalGrossExposure <= 0.005 || underlyings.isEmpty;
  bool get hasStaleData => overallFreshness == SnapshotFreshness.stale;
  bool get hasOverlap => overlapPairs.isNotEmpty;

  /// Number of non-residual underlyings at or above the concentration threshold.
  int get highConcentrationCount =>
      underlyings.where((r) => r.isHighConcentration).length;

  /// Top non-residual underlying concentration row, if any.
  UnderlyingLookThroughRow? get topUnderlying {
    for (final row in underlyings) {
      if (!row.isResidualBucket) return row;
    }
    return null;
  }

  /// Highest-overlap ETF pair, if at least two mapped ETFs are held.
  FundOverlapPair? get topOverlapPair =>
      overlapPairs.isNotEmpty ? overlapPairs.first : null;
}
