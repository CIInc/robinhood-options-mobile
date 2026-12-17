import 'dart:math' as math;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

enum IndicatorCluster {
  trend('Trend'),
  momentum('Momentum'),
  volatility('Volatility'),
  volume('Volume'),
  structure('Structure');

  final String displayName;
  const IndicatorCluster(this.displayName);

  static IndicatorCluster fromName(String raw) {
    switch (raw.toLowerCase()) {
      case 'trend':
        return IndicatorCluster.trend;
      case 'momentum':
        return IndicatorCluster.momentum;
      case 'volatility':
        return IndicatorCluster.volatility;
      case 'volume':
        return IndicatorCluster.volume;
      case 'structure':
        return IndicatorCluster.structure;
      default:
        return IndicatorCluster.trend;
    }
  }
}

class IndicatorClusterMeta {
  final String key;
  final String label;
  final IndicatorCluster cluster;

  const IndicatorClusterMeta({
    required this.key,
    required this.label,
    required this.cluster,
  });
}

class CollinearPair {
  final String indicatorA;
  final String labelA;
  final IndicatorCluster clusterA;
  final String indicatorB;
  final String labelB;
  final IndicatorCluster clusterB;
  final double correlation;

  const CollinearPair({
    required this.indicatorA,
    required this.labelA,
    required this.clusterA,
    required this.indicatorB,
    required this.labelB,
    required this.clusterB,
    required this.correlation,
  });

  factory CollinearPair.fromMap(Map<String, dynamic> map) {
    return CollinearPair(
      indicatorA: map['indicatorA']?.toString() ?? '',
      labelA: map['labelA']?.toString() ?? '',
      clusterA: IndicatorCluster.fromName(map['clusterA']?.toString() ?? ''),
      indicatorB: map['indicatorB']?.toString() ?? '',
      labelB: map['labelB']?.toString() ?? '',
      clusterB: IndicatorCluster.fromName(map['clusterB']?.toString() ?? ''),
      correlation: (map['correlation'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class FactorOrthogonalityMetric {
  final String key;
  final String label;
  final IndicatorCluster cluster;
  final double vif;
  final double vifWeight;
  final int orthogonalityScore;
  final double maxAbsCorrelation;

  const FactorOrthogonalityMetric({
    required this.key,
    required this.label,
    required this.cluster,
    required this.vif,
    required this.vifWeight,
    required this.orthogonalityScore,
    required this.maxAbsCorrelation,
  });

  factory FactorOrthogonalityMetric.fromMap(Map<String, dynamic> map) {
    return FactorOrthogonalityMetric(
      key: map['key']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      cluster: IndicatorCluster.fromName(map['cluster']?.toString() ?? ''),
      vif: (map['vif'] as num?)?.toDouble() ?? 1.0,
      vifWeight: (map['vifWeight'] as num?)?.toDouble() ?? 1.0,
      orthogonalityScore: (map['orthogonalityScore'] as num?)?.toInt() ?? 100,
      maxAbsCorrelation: (map['maxAbsCorrelation'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class IndicatorCollinearityResult {
  final List<String> keys;
  final List<String> labels;
  final List<IndicatorCluster> clusters;
  final List<List<double>> matrix;
  final List<FactorOrthogonalityMetric> metrics;
  final List<CollinearPair> highCollinearityPairs;
  final int lookbackBars;
  final int overallRedundancyScore;

  const IndicatorCollinearityResult({
    required this.keys,
    required this.labels,
    required this.clusters,
    required this.matrix,
    required this.metrics,
    required this.highCollinearityPairs,
    required this.lookbackBars,
    required this.overallRedundancyScore,
  });

  factory IndicatorCollinearityResult.fromMap(Map<String, dynamic> map) {
    final rawKeys = (map['keys'] as List?)?.map((e) => e.toString()).toList() ??
        const <String>[];
    final rawLabels =
        (map['labels'] as List?)?.map((e) => e.toString()).toList() ??
            const <String>[];
    final rawClusters = (map['clusters'] as List?)
            ?.map((e) => IndicatorCluster.fromName(e.toString()))
            .toList() ??
        const <IndicatorCluster>[];
    final rawMatrix = (map['matrix'] as List?)
            ?.map((row) => (row as List)
                .map((v) => (v as num?)?.toDouble() ?? 0.0)
                .toList())
            .toList() ??
        const <List<double>>[];
    final rawMetrics = (map['metrics'] as List?)
            ?.whereType<Map>()
            .map((m) =>
                FactorOrthogonalityMetric.fromMap(Map<String, dynamic>.from(m)))
            .toList() ??
        const <FactorOrthogonalityMetric>[];
    final rawPairs = (map['highCollinearityPairs'] as List?)
            ?.whereType<Map>()
            .map((p) => CollinearPair.fromMap(Map<String, dynamic>.from(p)))
            .toList() ??
        const <CollinearPair>[];

    return IndicatorCollinearityResult(
      keys: rawKeys,
      labels: rawLabels,
      clusters: rawClusters,
      matrix: rawMatrix,
      metrics: rawMetrics,
      highCollinearityPairs: rawPairs,
      lookbackBars: (map['lookbackBars'] as num?)?.toInt() ?? 0,
      overallRedundancyScore:
          (map['overallRedundancyScore'] as num?)?.toInt() ?? 0,
    );
  }
}

class IndicatorCollinearityService {
  static const double highCollinearityThreshold = 0.80;

  static const List<IndicatorClusterMeta> indicatorCatalog = [
    // Trend (6)
    IndicatorClusterMeta(
        key: 'priceMovement',
        label: 'Price Action',
        cluster: IndicatorCluster.trend),
    IndicatorClusterMeta(
        key: 'marketDirection',
        label: 'Market Regime',
        cluster: IndicatorCluster.trend),
    IndicatorClusterMeta(
        key: 'macd', label: 'MACD', cluster: IndicatorCluster.trend),
    IndicatorClusterMeta(
        key: 'adx', label: 'ADX', cluster: IndicatorCluster.trend),
    IndicatorClusterMeta(
        key: 'ichimoku', label: 'Ichimoku', cluster: IndicatorCluster.trend),
    IndicatorClusterMeta(
        key: 'parabolicSar',
        label: 'Parabolic SAR',
        cluster: IndicatorCluster.trend),
    // Momentum (5)
    IndicatorClusterMeta(
        key: 'momentum', label: 'RSI', cluster: IndicatorCluster.momentum),
    IndicatorClusterMeta(
        key: 'stochastic',
        label: 'Stochastic %K',
        cluster: IndicatorCluster.momentum),
    IndicatorClusterMeta(
        key: 'williamsR',
        label: 'Williams %R',
        cluster: IndicatorCluster.momentum),
    IndicatorClusterMeta(
        key: 'cci', label: 'CCI', cluster: IndicatorCluster.momentum),
    IndicatorClusterMeta(
        key: 'roc', label: 'ROC', cluster: IndicatorCluster.momentum),
    // Volatility (2)
    IndicatorClusterMeta(
        key: 'bollingerBands',
        label: 'Bollinger Bands',
        cluster: IndicatorCluster.volatility),
    IndicatorClusterMeta(
        key: 'atr', label: 'ATR', cluster: IndicatorCluster.volatility),
    // Volume (4)
    IndicatorClusterMeta(
        key: 'volume', label: 'Volume Surge', cluster: IndicatorCluster.volume),
    IndicatorClusterMeta(
        key: 'obv', label: 'OBV', cluster: IndicatorCluster.volume),
    IndicatorClusterMeta(
        key: 'vwap', label: 'VWAP', cluster: IndicatorCluster.volume),
    IndicatorClusterMeta(
        key: 'chaikinMoneyFlow',
        label: 'Chaikin MF',
        cluster: IndicatorCluster.volume),
    // Structure (2)
    IndicatorClusterMeta(
        key: 'fibonacciRetracements',
        label: 'Fibonacci',
        cluster: IndicatorCluster.structure),
    IndicatorClusterMeta(
        key: 'pivotPoints',
        label: 'Pivot Points',
        cluster: IndicatorCluster.structure),
  ];

  static IndicatorCluster? clusterForKey(String key) {
    for (final item in indicatorCatalog) {
      if (item.key == key) return item.cluster;
    }
    return null;
  }

  static Map<IndicatorCluster, List<IndicatorClusterMeta>> groupedByCluster() {
    final grouped = <IndicatorCluster, List<IndicatorClusterMeta>>{
      for (final c in IndicatorCluster.values) c: <IndicatorClusterMeta>[],
    };
    for (final item in indicatorCatalog) {
      grouped[item.cluster]!.add(item);
    }
    return grouped;
  }

  static double computePearsonCorrelation(List<double> xs, List<double> ys) {
    final n = math.min(xs.length, ys.length);
    if (n < 2) return 0.0;

    double sumX = 0;
    double sumY = 0;
    double sumX2 = 0;
    double sumY2 = 0;
    double sumXY = 0;

    for (var i = 0; i < n; i++) {
      final x = xs[i];
      final y = ys[i];
      sumX += x;
      sumY += y;
      sumX2 += x * x;
      sumY2 += y * y;
      sumXY += x * y;
    }

    final numVal = n * sumXY - sumX * sumY;
    final varX = n * sumX2 - sumX * sumX;
    final varY = n * sumY2 - sumY * sumY;
    final denom = math.sqrt(math.max(0.0, varX) * math.max(0.0, varY));
    if (!denom.isFinite || denom <= 1e-12) {
      return 0.0;
    }
    final r = (numVal / denom).clamp(-1.0, 1.0);
    return (r * 10000).roundToDouble() / 10000;
  }

  static List<double> computeVifFromCorrelationMatrix(
      List<List<double>> matrix) {
    final n = matrix.length;
    if (n == 0) return const [];

    const reg = 1e-3;
    final aug = List<List<double>>.generate(n, (i) {
      final row = List<double>.filled(2 * n, 0.0);
      for (var j = 0; j < n; j++) {
        row[j] = matrix[i][j] + (i == j ? reg : 0.0);
      }
      row[n + i] = 1.0;
      return row;
    });

    for (var col = 0; col < n; col++) {
      var pivotRow = col;
      var maxVal = aug[col][col].abs();
      for (var r = col + 1; r < n; r++) {
        final candidate = aug[r][col].abs();
        if (candidate > maxVal) {
          maxVal = candidate;
          pivotRow = r;
        }
      }
      if (pivotRow != col) {
        final tmp = aug[col];
        aug[col] = aug[pivotRow];
        aug[pivotRow] = tmp;
      }

      final pivot = aug[col][col];
      if (pivot.abs() < 1e-12) continue;

      for (var j = 0; j < 2 * n; j++) {
        aug[col][j] /= pivot;
      }
      for (var r = 0; r < n; r++) {
        if (r == col) continue;
        final factor = aug[r][col];
        if (factor == 0.0) continue;
        for (var j = 0; j < 2 * n; j++) {
          aug[r][j] -= factor * aug[col][j];
        }
      }
    }

    return List<double>.generate(n, (i) {
      final diag = aug[i][n + i];
      final bounded = diag.isFinite ? diag.clamp(1.0, 50.0) : 1.0;
      return (bounded * 100).roundToDouble() / 100;
    });
  }

  static IndicatorCollinearityResult computeFromSignalSeries(
    Map<String, List<double>> signalSeries, {
    int lookbackBars = 60,
  }) {
    final n = indicatorCatalog.length;
    final keys = indicatorCatalog.map((m) => m.key).toList();
    final labels = indicatorCatalog.map((m) => m.label).toList();
    final clusters = indicatorCatalog.map((m) => m.cluster).toList();

    final matrix = List<List<double>>.generate(
      n,
      (_) => List<double>.filled(n, 0.0),
    );
    final highPairs = <CollinearPair>[];

    for (var i = 0; i < n; i++) {
      matrix[i][i] = 1.0;
      final xs = signalSeries[keys[i]];
      for (var j = i + 1; j < n; j++) {
        final ys = signalSeries[keys[j]];
        final r = (xs != null && ys != null)
            ? computePearsonCorrelation(xs, ys)
            : 0.0;
        matrix[i][j] = r;
        matrix[j][i] = r;

        if (r.abs() > highCollinearityThreshold) {
          highPairs.add(
            CollinearPair(
              indicatorA: keys[i],
              labelA: labels[i],
              clusterA: clusters[i],
              indicatorB: keys[j],
              labelB: labels[j],
              clusterB: clusters[j],
              correlation: r,
            ),
          );
        }
      }
    }

    highPairs.sort(
      (a, b) => b.correlation.abs().compareTo(a.correlation.abs()),
    );

    final vifs = computeVifFromCorrelationMatrix(matrix);
    final metrics = <FactorOrthogonalityMetric>[];
    var sumRedundancy = 0.0;

    for (var i = 0; i < n; i++) {
      var maxAbs = 0.0;
      for (var j = 0; j < n; j++) {
        if (i == j) continue;
        final absR = matrix[i][j].abs();
        if (absR > maxAbs) maxAbs = absR;
      }
      final vif = vifs[i];
      final vifWeight = ((1.0 / vif) * 10000).roundToDouble() / 10000;
      final orthogonalityScore = ((1.0 - maxAbs) * 100).round();
      sumRedundancy += maxAbs;

      metrics.add(
        FactorOrthogonalityMetric(
          key: keys[i],
          label: labels[i],
          cluster: clusters[i],
          vif: vif,
          vifWeight: vifWeight,
          orthogonalityScore: orthogonalityScore,
          maxAbsCorrelation: (maxAbs * 10000).roundToDouble() / 10000,
        ),
      );
    }

    return IndicatorCollinearityResult(
      keys: keys,
      labels: labels,
      clusters: clusters,
      matrix: matrix,
      metrics: metrics,
      highCollinearityPairs: highPairs,
      lookbackBars: lookbackBars,
      overallRedundancyScore: ((sumRedundancy / n) * 100).round(),
    );
  }

  /// Computes an empirical on-device baseline from close/volume bars using
  /// deterministic per-indicator factor proxies when offline.
  static IndicatorCollinearityResult computeOnDeviceFromCloses(
    List<double> closes, {
    List<double>? volumes,
    int lookbackBars = 60,
  }) {
    final len = closes.length;
    if (len < 30) {
      return defaultBaseline();
    }
    final start = math.max(20, len - lookbackBars);
    final sampleCount = len - start;
    final series = <String, List<double>>{
      for (final meta in indicatorCatalog)
        meta.key: List<double>.filled(sampleCount, 0.0),
    };

    for (var idx = 0; idx < sampleCount; idx++) {
      final i = start + idx;
      final c = closes[i];
      final c1 = closes[i - 1];
      final c5 = closes[i - 5];
      final c10 = closes[i - 10];
      final c20 = closes[i - 20];

      final r1 = c - c1;
      final r5 = c - c5;
      final r10 = c - c10;
      final r20 = c - c20;

      // Trend cluster proxies
      series['priceMovement']![idx] = r5 >= 0 ? 1.0 : -1.0;
      series['marketDirection']![idx] = r20 >= 0 ? 1.0 : -1.0;
      series['macd']![idx] = (r5 - r20 * 0.25) >= 0 ? 1.0 : -1.0;
      series['adx']![idx] = (r10.abs() > (c * 0.015)) ? 1.0 : 0.0;
      series['ichimoku']![idx] = (c > (c10 + c20) * 0.5) ? 1.0 : -1.0;
      series['parabolicSar']![idx] = r1 >= 0 ? 1.0 : -1.0;

      // Momentum cluster proxies (naturally collinear oscillators)
      final osc5 = (c - c5) / (c5 == 0 ? 1 : c5);
      final osc10 = (c - c10) / (c10 == 0 ? 1 : c10);
      series['momentum']![idx] =
          osc10 > 0.01 ? 1.0 : (osc10 < -0.01 ? -1.0 : 0.0);
      series['stochastic']![idx] =
          osc5 > 0.008 ? 1.0 : (osc5 < -0.008 ? -1.0 : 0.0);
      series['williamsR']![idx] =
          osc5 > 0.007 ? 1.0 : (osc5 < -0.007 ? -1.0 : 0.0);
      series['cci']![idx] = osc10 > 0.012 ? 1.0 : (osc10 < -0.012 ? -1.0 : 0.0);
      series['roc']![idx] = r10 >= 0 ? 1.0 : -1.0;

      // Volatility cluster proxies
      final rangeProxy = (r1.abs() / (c == 0 ? 1 : c));
      series['bollingerBands']![idx] =
          osc10 < -0.025 ? 1.0 : (osc10 > 0.025 ? -1.0 : 0.0);
      series['atr']![idx] = rangeProxy > 0.015 ? -1.0 : 0.0;

      // Volume cluster proxies
      final v = (volumes != null && i < volumes.length) ? volumes[i] : 1.0;
      final vPrev =
          (volumes != null && i - 1 < volumes.length) ? volumes[i - 1] : 1.0;
      series['volume']![idx] = v > vPrev * 1.1 ? (r1 >= 0 ? 1.0 : -1.0) : 0.0;
      series['obv']![idx] = (r1 >= 0 && v >= vPrev) ? 1.0 : -1.0;
      series['vwap']![idx] = r5 >= 0 ? 1.0 : -1.0;
      series['chaikinMoneyFlow']![idx] =
          (r1 >= 0 && v > vPrev) ? 1.0 : (r1 < 0 && v > vPrev ? -1.0 : 0.0);

      // Structure cluster proxies
      series['fibonacciRetracements']![idx] =
          (osc10 > -0.03 && osc10 < 0.0) ? 1.0 : 0.0;
      series['pivotPoints']![idx] = c > c1 ? 1.0 : -1.0;
    }

    return computeFromSignalSeries(series, lookbackBars: sampleCount);
  }

  static IndicatorCollinearityResult? _cachedDefaultBaseline;

  /// Deterministic empirical baseline over synthetic cyclical+trend bars.
  static IndicatorCollinearityResult defaultBaseline() {
    return _cachedDefaultBaseline ??= _computeDefaultBaseline();
  }

  static IndicatorCollinearityResult _computeDefaultBaseline() {
    final closes = List<double>.generate(
      70,
      (i) => 100.0 + math.sin(i / 4.0) * 5.0 + i * 0.15,
    );
    final volumes = List<double>.generate(
      70,
      (i) => 1000000.0 + (i % 5) * 120000.0,
    );
    return computeOnDeviceFromCloses(closes,
        volumes: volumes, lookbackBars: 45);
  }

  /// Returns all redundant pairs (>0.80) where both indicators are enabled.
  static List<CollinearPair> detectSelectedCollinearity(
    Map<String, bool> enabledIndicators,
    IndicatorCollinearityResult analysis,
  ) {
    return analysis.highCollinearityPairs.where((pair) {
      final aOn = enabledIndicators[pair.indicatorA] == true;
      final bOn = enabledIndicators[pair.indicatorB] == true;
      return aOn && bOn;
    }).toList();
  }

  /// Suggests redundant indicator keys to disable so no active pair exceeds
  /// |r| > 0.80, keeping the higher-orthogonality factor in each pair.
  static Set<String> suggestPrunedIndicators(
    Map<String, bool> enabledIndicators,
    IndicatorCollinearityResult analysis,
  ) {
    final scoreByKey = <String, int>{
      for (final m in analysis.metrics) m.key: m.orthogonalityScore,
    };
    final toDisable = <String>{};
    for (final pair
        in detectSelectedCollinearity(enabledIndicators, analysis)) {
      if (toDisable.contains(pair.indicatorA) ||
          toDisable.contains(pair.indicatorB)) {
        continue;
      }
      final scoreA = scoreByKey[pair.indicatorA] ?? 0;
      final scoreB = scoreByKey[pair.indicatorB] ?? 0;
      if (scoreA >= scoreB) {
        toDisable.add(pair.indicatorB);
      } else {
        toDisable.add(pair.indicatorA);
      }
    }
    return toDisable;
  }

  /// Ranks indicators by orthogonality combined with optional standalone win rate.
  static List<FactorOrthogonalityMetric> rankFactorsByAlpha(
    IndicatorCollinearityResult analysis, {
    Map<String, double>? indicatorWinRates,
  }) {
    final sorted = List<FactorOrthogonalityMetric>.from(analysis.metrics);
    sorted.sort((a, b) {
      final winA = indicatorWinRates?[a.key];
      final winB = indicatorWinRates?[b.key];
      final scoreA = winA != null
          ? a.orthogonalityScore * (0.5 + winA.clamp(0.0, 1.0))
          : a.orthogonalityScore.toDouble();
      final scoreB = winB != null
          ? b.orthogonalityScore * (0.5 + winB.clamp(0.0, 1.0))
          : b.orthogonalityScore.toDouble();
      return scoreB.compareTo(scoreA);
    });
    return sorted;
  }

  /// Fetches live 19x19 collinearity matrix from Cloud Functions when signed in.
  static Future<IndicatorCollinearityResult> fetchForSymbol(
    String symbol, {
    int lookbackBars = 60,
  }) async {
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        return defaultBaseline();
      }
      final callable = FirebaseFunctions.instance.httpsCallable(
        'getIndicatorCollinearity',
      );
      final resp = await callable.call<dynamic>({
        'symbol': symbol.trim().toUpperCase(),
        'lookbackBars': lookbackBars,
      });
      if (resp.data is Map) {
        return IndicatorCollinearityResult.fromMap(
          Map<String, dynamic>.from(resp.data as Map),
        );
      }
    } catch (_) {
      // Fall back to deterministic on-device baseline
    }
    return defaultBaseline();
  }
}
