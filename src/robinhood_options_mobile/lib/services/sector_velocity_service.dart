/// Classification of a symbol's underlying SPDR sector relative to SPY.
enum SectorAlignment {
  leading,
  neutral,
  lagging;

  String get label {
    switch (this) {
      case SectorAlignment.leading:
        return 'Sector Leading';
      case SectorAlignment.neutral:
        return 'Sector Neutral';
      case SectorAlignment.lagging:
        return 'Sector Lagging';
    }
  }

  static SectorAlignment fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    if (normalized.contains('lead')) return SectorAlignment.leading;
    if (normalized.contains('lag')) return SectorAlignment.lagging;
    return SectorAlignment.neutral;
  }
}

/// Velocity and relative-return metrics for one SPDR sector ETF vs. SPY.
class SectorVelocityItem {
  final String etf;
  final String sectorName;
  final double return5d;
  final double return20d;
  final double relative5dVsSpy;
  final double relative20dVsSpy;
  final double velocityScore;
  final SectorAlignment alignment;

  const SectorVelocityItem({
    required this.etf,
    required this.sectorName,
    required this.return5d,
    required this.return20d,
    required this.relative5dVsSpy,
    required this.relative20dVsSpy,
    required this.velocityScore,
    required this.alignment,
  });

  Map<String, dynamic> toMap() => {
        'etf': etf,
        'sectorName': sectorName,
        'return5d': return5d,
        'return20d': return20d,
        'relative5dVsSpy': relative5dVsSpy,
        'relative20dVsSpy': relative20dVsSpy,
        'velocityScore': velocityScore,
        'alignment': alignment.name,
      };

  factory SectorVelocityItem.fromMap(Map<String, dynamic> map) {
    return SectorVelocityItem(
      etf: map['etf']?.toString() ?? '',
      sectorName: map['sectorName']?.toString() ?? '',
      return5d: (map['return5d'] as num?)?.toDouble() ?? 0.0,
      return20d: (map['return20d'] as num?)?.toDouble() ?? 0.0,
      relative5dVsSpy: (map['relative5dVsSpy'] as num?)?.toDouble() ?? 0.0,
      relative20dVsSpy: (map['relative20dVsSpy'] as num?)?.toDouble() ?? 0.0,
      velocityScore: (map['velocityScore'] as num?)?.toDouble() ?? 0.0,
      alignment: SectorAlignment.fromString(map['alignment']?.toString()),
    );
  }
}

/// Cross-asset breadth & 11-sector relative velocity snapshot.
class SectorBreadthSnapshot {
  final List<SectorVelocityItem> sectors;
  final double spyReturn5d;
  final double spyReturn20d;
  final double breadthPositive20dRatio;
  final double breadthOutperformingSpyRatio;
  final DateTime computedAtUtc;
  final String source;

  const SectorBreadthSnapshot({
    required this.sectors,
    required this.spyReturn5d,
    required this.spyReturn20d,
    required this.breadthPositive20dRatio,
    required this.breadthOutperformingSpyRatio,
    required this.computedAtUtc,
    this.source = 'SPDR 11-Sector Relative Velocity',
  });

  SectorVelocityItem? findByEtf(String etf) {
    final key = etf.trim().toUpperCase();
    for (final s in sectors) {
      if (s.etf == key) return s;
    }
    return null;
  }

  Map<String, dynamic> toMap() => {
        'sectors': sectors.map((s) => s.toMap()).toList(),
        'spyReturn5d': spyReturn5d,
        'spyReturn20d': spyReturn20d,
        'breadthPositive20dRatio': breadthPositive20dRatio,
        'breadthOutperformingSpyRatio': breadthOutperformingSpyRatio,
        'computedAtMs': computedAtUtc.toUtc().millisecondsSinceEpoch,
        'source': source,
      };

  factory SectorBreadthSnapshot.fromMap(Map<String, dynamic> map) {
    final rawSectors = map['sectors'];
    final parsedSectors = rawSectors is List
        ? rawSectors
            .whereType<Map>()
            .map(
                (e) => SectorVelocityItem.fromMap(Map<String, dynamic>.from(e)))
            .toList()
        : <SectorVelocityItem>[];
    final ms = (map['computedAtMs'] as num?)?.toInt();
    return SectorBreadthSnapshot(
      sectors: parsedSectors,
      spyReturn5d: (map['spyReturn5d'] as num?)?.toDouble() ?? 0.0,
      spyReturn20d: (map['spyReturn20d'] as num?)?.toDouble() ?? 0.0,
      breadthPositive20dRatio:
          (map['breadthPositive20dRatio'] as num?)?.toDouble() ?? 0.0,
      breadthOutperformingSpyRatio:
          (map['breadthOutperformingSpyRatio'] as num?)?.toDouble() ?? 0.0,
      computedAtUtc: ms != null
          ? DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
          : DateTime.now().toUtc(),
      source: map['source']?.toString() ?? 'SPDR 11-Sector Relative Velocity',
    );
  }
}

/// Result of evaluating an equity BUY signal against its sector velocity.
class SectorGateResult {
  final bool isBlocked;
  final SectorAlignment alignment;
  final String? sectorEtf;
  final String? sectorName;
  final double? velocityScore;
  final String? rejectionReason;

  const SectorGateResult({
    required this.isBlocked,
    required this.alignment,
    this.sectorEtf,
    this.sectorName,
    this.velocityScore,
    this.rejectionReason,
  });
}

/// Pure, O(1)-auxiliary-space service for 11-sector SPDR ETF relative velocity
/// and cross-asset market breadth pre-entry gating.
class SectorVelocityService {
  static const Map<String, String> spdrSectorEtfs = {
    'XLK': 'Technology',
    'XLF': 'Financials',
    'XLE': 'Energy',
    'XLV': 'Health Care',
    'XLY': 'Consumer Discretionary',
    'XLP': 'Consumer Staples',
    'XLI': 'Industrials',
    'XLU': 'Utilities',
    'XLB': 'Materials',
    'XLRE': 'Real Estate',
    'XLC': 'Communication Services',
  };

  static const Map<String, String> _symbolToEtf = {
    'AAPL': 'XLK',
    'MSFT': 'XLK',
    'NVDA': 'XLK',
    'AVGO': 'XLK',
    'AMD': 'XLK',
    'ADBE': 'XLK',
    'CRM': 'XLK',
    'ORCL': 'XLK',
    'INTC': 'XLK',
    'QCOM': 'XLK',
    'JPM': 'XLF',
    'BAC': 'XLF',
    'WFC': 'XLF',
    'GS': 'XLF',
    'MS': 'XLF',
    'BLK': 'XLF',
    'V': 'XLF',
    'MA': 'XLF',
    'XOM': 'XLE',
    'CVX': 'XLE',
    'COP': 'XLE',
    'SLB': 'XLE',
    'UNH': 'XLV',
    'LLY': 'XLV',
    'JNJ': 'XLV',
    'ABBV': 'XLV',
    'MRK': 'XLV',
    'PFE': 'XLV',
    'AMZN': 'XLY',
    'TSLA': 'XLY',
    'HD': 'XLY',
    'MCD': 'XLY',
    'NKE': 'XLY',
    'LOW': 'XLY',
    'PG': 'XLP',
    'KO': 'XLP',
    'PEP': 'XLP',
    'WMT': 'XLP',
    'COST': 'XLP',
    'CAT': 'XLI',
    'BA': 'XLI',
    'HON': 'XLI',
    'UPS': 'XLI',
    'GE': 'XLI',
    'RTX': 'XLI',
    'NEE': 'XLU',
    'DUK': 'XLU',
    'SO': 'XLU',
    'LIN': 'XLB',
    'APD': 'XLB',
    'SHW': 'XLB',
    'PLD': 'XLRE',
    'AMT': 'XLRE',
    'EQIX': 'XLRE',
    'GOOGL': 'XLC',
    'GOOG': 'XLC',
    'META': 'XLC',
    'NFLX': 'XLC',
    'DIS': 'XLC',
    'TMUS': 'XLC',
  };

  /// Computes N-bar return using O(1) space without slicing [closes].
  static double computePeriodReturn(List<double> closes, int lookbackBars) {
    if (closes.length <= lookbackBars || lookbackBars <= 0) return 0.0;
    final last = closes[closes.length - 1];
    final prev = closes[closes.length - 1 - lookbackBars];
    if (!last.isFinite || !prev.isFinite || prev <= 0) return 0.0;
    return (last - prev) / prev;
  }

  /// Resolves a stock/ETF symbol or sector string to one of the 11 SPDR ETFs.
  static String? resolveSectorEtf({
    required String symbol,
    String? sectorHint,
  }) {
    final upperSym = symbol.trim().toUpperCase();
    if (spdrSectorEtfs.containsKey(upperSym)) return upperSym;
    if (_symbolToEtf.containsKey(upperSym)) return _symbolToEtf[upperSym];

    final hint = (sectorHint ?? '').trim().toLowerCase();
    if (hint.isEmpty) return null;
    if (hint.contains('tech') ||
        hint.contains('software') ||
        hint.contains('semi')) {
      return 'XLK';
    }
    if (hint.contains('financ') ||
        hint.contains('bank') ||
        hint.contains('insur')) {
      return 'XLF';
    }
    if (hint.contains('energy') ||
        hint.contains('oil') ||
        hint.contains('gas')) {
      return 'XLE';
    }
    if (hint.contains('health') ||
        hint.contains('biotech') ||
        hint.contains('pharma')) {
      return 'XLV';
    }
    if (hint.contains('discretion') ||
        hint.contains('retail') ||
        hint.contains('auto')) {
      return 'XLY';
    }
    if (hint.contains('staple') ||
        hint.contains('beverage') ||
        hint.contains('food')) {
      return 'XLP';
    }
    if (hint.contains('industr') ||
        hint.contains('aero') ||
        hint.contains('defense')) {
      return 'XLI';
    }
    if (hint.contains('utilit')) return 'XLU';
    if (hint.contains('material') ||
        hint.contains('chem') ||
        hint.contains('metal')) {
      return 'XLB';
    }
    if (hint.contains('real estate') || hint.contains('reit')) return 'XLRE';
    if (hint.contains('communicat') ||
        hint.contains('media') ||
        hint.contains('telecom')) {
      return 'XLC';
    }
    return null;
  }

  /// Computes a [SectorBreadthSnapshot] from daily close series keyed by ETF
  /// symbol (`SPY` + any subset of the 11 SPDR sector ETFs).
  static SectorBreadthSnapshot computeSnapshot({
    required List<double> spyCloses,
    required Map<String, List<double>> sectorCloses,
    DateTime? now,
    String source = 'SPDR 11-Sector Relative Velocity',
  }) {
    final spy5d = computePeriodReturn(spyCloses, 5);
    final spy20d = computePeriodReturn(spyCloses, 20);
    final rawItems = <SectorVelocityItem>[];

    for (final entry in spdrSectorEtfs.entries) {
      final closes = sectorCloses[entry.key];
      if (closes == null || closes.length < 6) continue;
      final r5 = computePeriodReturn(closes, 5);
      final r20 = computePeriodReturn(closes, 20);
      final rel5 = r5 - spy5d;
      final rel20 = r20 - spy20d;
      final score = 0.6 * rel5 + 0.4 * rel20;
      rawItems.add(SectorVelocityItem(
        etf: entry.key,
        sectorName: entry.value,
        return5d: r5,
        return20d: r20,
        relative5dVsSpy: rel5,
        relative20dVsSpy: rel20,
        velocityScore: score,
        alignment: SectorAlignment.neutral,
      ));
    }

    if (rawItems.isEmpty) {
      return SectorBreadthSnapshot(
        sectors: const [],
        spyReturn5d: spy5d,
        spyReturn20d: spy20d,
        breadthPositive20dRatio: 0.0,
        breadthOutperformingSpyRatio: 0.0,
        computedAtUtc: (now ?? DateTime.now()).toUtc(),
        source: source,
      );
    }

    rawItems.sort((a, b) => b.velocityScore.compareTo(a.velocityScore));
    final count = rawItems.length;
    final topQuartileCount = count >= 4 ? (count / 4).ceil() : 1;
    final bottomQuartileStart = count >= 4 ? count - (count / 4).ceil() : count;

    var positive20d = 0;
    var outperformingSpy = 0;
    final classified = <SectorVelocityItem>[];

    for (var i = 0; i < count; i++) {
      final item = rawItems[i];
      if (item.return20d > 0) positive20d++;
      if (item.velocityScore > 0) outperformingSpy++;

      late final SectorAlignment alignment;
      if (item.velocityScore <= -0.02 || i >= bottomQuartileStart) {
        alignment = SectorAlignment.lagging;
      } else if (i < topQuartileCount && item.velocityScore > 0) {
        alignment = SectorAlignment.leading;
      } else {
        alignment = SectorAlignment.neutral;
      }

      classified.add(SectorVelocityItem(
        etf: item.etf,
        sectorName: item.sectorName,
        return5d: item.return5d,
        return20d: item.return20d,
        relative5dVsSpy: item.relative5dVsSpy,
        relative20dVsSpy: item.relative20dVsSpy,
        velocityScore: item.velocityScore,
        alignment: alignment,
      ));
    }

    return SectorBreadthSnapshot(
      sectors: classified,
      spyReturn5d: spy5d,
      spyReturn20d: spy20d,
      breadthPositive20dRatio: positive20d / count,
      breadthOutperformingSpyRatio: outperformingSpy / count,
      computedAtUtc: (now ?? DateTime.now()).toUtc(),
      source: source,
    );
  }

  /// Evaluates whether a BUY entry for [symbol] should be gated or prioritized.
  static SectorGateResult evaluatePreEntryGate({
    required bool enabled,
    required String symbol,
    String? sectorHint,
    SectorBreadthSnapshot? snapshot,
  }) {
    final etf = resolveSectorEtf(symbol: symbol, sectorHint: sectorHint);
    if (etf == null || snapshot == null || snapshot.sectors.isEmpty) {
      return SectorGateResult(
        isBlocked: false,
        alignment: SectorAlignment.neutral,
        sectorEtf: etf,
        sectorName: etf != null ? spdrSectorEtfs[etf] : null,
      );
    }

    final item = snapshot.findByEtf(etf);
    if (item == null) {
      return SectorGateResult(
        isBlocked: false,
        alignment: SectorAlignment.neutral,
        sectorEtf: etf,
        sectorName: spdrSectorEtfs[etf],
      );
    }

    final isBlocked = enabled && item.alignment == SectorAlignment.lagging;
    final pct = (item.velocityScore * 100).toStringAsFixed(1);
    return SectorGateResult(
      isBlocked: isBlocked,
      alignment: item.alignment,
      sectorEtf: item.etf,
      sectorName: item.sectorName,
      velocityScore: item.velocityScore,
      rejectionReason: isBlocked
          ? 'Sector Breadth Gate: ${item.sectorName} (${item.etf}) lagging SPY ($pct% velocity)'
          : null,
    );
  }
}
