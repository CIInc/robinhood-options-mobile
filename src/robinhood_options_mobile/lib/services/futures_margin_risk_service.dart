import 'dart:math' as math;

/// Margin health classification for futures positions.
enum FuturesMarginHealthStatus {
  healthy,
  caution,
  marginCallRisk,
}

extension FuturesMarginHealthStatusLabel on FuturesMarginHealthStatus {
  String get label {
    switch (this) {
      case FuturesMarginHealthStatus.healthy:
        return 'Healthy';
      case FuturesMarginHealthStatus.caution:
        return 'Caution';
      case FuturesMarginHealthStatus.marginCallRisk:
        return 'Margin Call Risk';
    }
  }
}

/// Actionable alert surfaced when margin utilization approaches thresholds.
class FuturesMarginAlert {
  final FuturesMarginHealthStatus severity;
  final String title;
  final String message;

  const FuturesMarginAlert({
    required this.severity,
    required this.title,
    required this.message,
  });
}

/// SPAN-style margin and risk breakdown for a single futures contract position.
class FuturesPositionMarginRisk {
  final String contractId;
  final String rootSymbol;
  final double signedQuantity;
  final double multiplier;
  final double markPrice;
  final double notionalValue;
  final double initialMargin;
  final double maintenanceMargin;
  final double scanRisk;
  final double liquidationDistancePoints;
  final double liquidationDistancePercent;
  final double delta;
  final double gamma;
  final double vega;
  final double theta;

  const FuturesPositionMarginRisk({
    required this.contractId,
    required this.rootSymbol,
    required this.signedQuantity,
    required this.multiplier,
    required this.markPrice,
    required this.notionalValue,
    required this.initialMargin,
    required this.maintenanceMargin,
    required this.scanRisk,
    required this.liquidationDistancePoints,
    required this.liquidationDistancePercent,
    required this.delta,
    required this.gamma,
    required this.vega,
    required this.theta,
  });
}

/// Portfolio-level aggregated SPAN margin and risk snapshot for futures.
class FuturesPortfolioMarginRisk {
  final double totalNotional;
  final double totalInitialMargin;
  final double totalMaintenanceMargin;
  final double totalScanRisk;
  final double availableEquity;
  final bool hasAvailableEquity;
  final double excessLiquidity;

  /// Ratio of [totalInitialMargin] to [availableEquity] (`0.0`–`1.0+`).
  final double utilizationRatio;

  /// Estimated adverse portfolio move (%) to breach maintenance margin.
  final double liquidationDistancePercent;

  final double totalDelta;
  final double totalGamma;
  final double totalVega;
  final double totalTheta;

  final FuturesMarginHealthStatus status;
  final List<FuturesMarginAlert> alerts;
  final List<FuturesPositionMarginRisk> positions;
  final Map<String, double> marginByRootSymbol;

  const FuturesPortfolioMarginRisk({
    required this.totalNotional,
    required this.totalInitialMargin,
    required this.totalMaintenanceMargin,
    required this.totalScanRisk,
    required this.availableEquity,
    this.hasAvailableEquity = true,
    required this.excessLiquidity,
    required this.utilizationRatio,
    required this.liquidationDistancePercent,
    required this.totalDelta,
    required this.totalGamma,
    required this.totalVega,
    required this.totalTheta,
    required this.status,
    required this.alerts,
    required this.positions,
    required this.marginByRootSymbol,
  });

  bool get isEmpty => positions.isEmpty;
}

/// Pure, on-device SPAN-style margin and risk calculator for futures positions.
///
/// Uses exchange-like scan-range scenario modeling (worst-case price shock
/// across symmetric scenarios) with fallback to broker-provided
/// `marginRequirement` values when available.
class FuturesMarginRiskService {
  const FuturesMarginRiskService._();

  static const double cautionUtilizationThreshold = 0.65;
  static const double marginCallUtilizationThreshold = 0.85;
  static const double defaultMaintenanceFactor = 0.90;
  static const double defaultScanRangePercent = 0.06;

  /// Typical CME/ICE initial scan-range approximations by root symbol.
  static const Map<String, double> _scanRangeByRoot = {
    'ES': 0.055,
    'MES': 0.055,
    'NQ': 0.070,
    'MNQ': 0.070,
    'RTY': 0.075,
    'M2K': 0.075,
    'YM': 0.055,
    'MYM': 0.055,
    'CL': 0.090,
    'MCL': 0.090,
    'GC': 0.055,
    'MGC': 0.055,
    'SI': 0.085,
    'NG': 0.140,
    'ZB': 0.035,
    'ZN': 0.020,
    'ZC': 0.060,
    'ZW': 0.070,
    'BTC': 0.250,
    'MBT': 0.250,
    'ETH': 0.300,
    'MET': 0.300,
  };

  /// Computes a full portfolio-level SPAN-style margin and risk snapshot.
  ///
  /// [availableEquity] represents the futures account equity or buying power
  /// buffer available to support maintenance margin. When omitted or non-finite,
  /// it falls back to `totalOpenPnl` + `totalInitialMargin` if positive, else
  /// `0.0`.
  static FuturesPortfolioMarginRisk calculatePortfolioRisk(
    List<dynamic> rawPositions, {
    double? availableEquity,
    double maintenanceFactor = defaultMaintenanceFactor,
    double? overrideScanRangePercent,
  }) {
    final safeMaintFactor = maintenanceFactor.isFinite
        ? maintenanceFactor.clamp(0.5, 1.0)
        : defaultMaintenanceFactor;

    final positionRisks = <FuturesPositionMarginRisk>[];
    final marginByRoot = <String, double>{};

    var totalNotional = 0.0;
    var totalInitial = 0.0;
    var totalMaint = 0.0;
    var totalScan = 0.0;
    var totalDelta = 0.0;
    var totalGamma = 0.0;
    var totalVega = 0.0;
    var totalTheta = 0.0;

    for (final raw in rawPositions) {
      if (raw is! Map) continue;
      final contractMap =
          raw['contract'] is Map ? raw['contract'] as Map : null;
      final productMap = raw['product'] is Map ? raw['product'] as Map : null;

      final contractId = raw['contractId']?.toString() ??
          contractMap?['symbol']?.toString() ??
          'UNKNOWN';
      final rootSymbol = (contractMap?['rootSymbol'] ??
              productMap?['symbol'] ??
              raw['rootSymbol'] ??
              contractId)
          .toString()
          .toUpperCase();

      final signedQty = _parseDouble(raw['quantity']);
      final multiplier = _parsePositiveDouble(
        raw['multiplier'] ??
            contractMap?['multiplier'] ??
            productMap?['multiplier'],
        fallback: 1.0,
      );
      final markPrice = _parsePositiveDouble(
        raw['markPrice'] ??
            raw['currentPrice'] ??
            raw['lastPrice'] ??
            raw['averagePrice'],
        fallback: 0.0,
      );

      final rawNotional = _parseDouble(raw['notionalValue']);
      final notional = rawNotional.abs() > 0
          ? rawNotional.abs()
          : (signedQty.abs() * markPrice * multiplier);

      // SPAN-style scan risk: worst-case symmetric price shock scenario.
      final scanRangePct = _finiteOr(
        overrideScanRangePercent ?? _scanRangeByRoot[rootSymbol],
        defaultScanRangePercent,
      ).clamp(0.01, 0.50);
      final computedScanRisk = notional * scanRangePct;

      final brokerMargin = _parseDouble(raw['marginRequirement']).abs();
      final initialMargin = brokerMargin > 0
          ? math.max(brokerMargin, computedScanRisk * 0.5)
          : computedScanRisk;
      final maintenanceMargin = initialMargin * safeMaintFactor;

      // Outright futures are linear instruments (delta = signedQty * multiplier,
      // gamma/vega/theta = 0 unless supplied by an options-on-futures feed).
      final delta = raw.containsKey('delta')
          ? _parseDouble(raw['delta'])
          : signedQty * multiplier;
      final gamma = _parseDouble(raw['gamma']);
      final vega = _parseDouble(raw['vega']);
      final theta = _parseDouble(raw['theta']);

      final posExcess = math.max(0.0, initialMargin - maintenanceMargin);
      final denomPoints = signedQty.abs() * multiplier;
      final liqPoints = denomPoints > 0 ? posExcess / denomPoints : 0.0;
      final liqPercent = notional > 0 ? (posExcess / notional) * 100.0 : 0.0;

      positionRisks.add(
        FuturesPositionMarginRisk(
          contractId: contractId,
          rootSymbol: rootSymbol,
          signedQuantity: signedQty,
          multiplier: multiplier,
          markPrice: markPrice,
          notionalValue: _safeFinite(notional),
          initialMargin: _safeFinite(initialMargin),
          maintenanceMargin: _safeFinite(maintenanceMargin),
          scanRisk: _safeFinite(computedScanRisk),
          liquidationDistancePoints: _safeFinite(liqPoints),
          liquidationDistancePercent: _safeFinite(liqPercent),
          delta: _safeFinite(delta),
          gamma: _safeFinite(gamma),
          vega: _safeFinite(vega),
          theta: _safeFinite(theta),
        ),
      );

      totalNotional += _safeFinite(notional);
      totalInitial += _safeFinite(initialMargin);
      totalMaint += _safeFinite(maintenanceMargin);
      totalScan += _safeFinite(computedScanRisk);
      totalDelta += _safeFinite(delta);
      totalGamma += _safeFinite(gamma);
      totalVega += _safeFinite(vega);
      totalTheta += _safeFinite(theta);
      marginByRoot[rootSymbol] =
          (marginByRoot[rootSymbol] ?? 0.0) + _safeFinite(initialMargin);
    }

    final hasEquity = availableEquity != null && availableEquity.isFinite;
    final resolvedEquity = hasEquity ? math.max(0.0, availableEquity) : 0.0;

    final excessLiquidity =
        hasEquity ? _safeFinite(resolvedEquity - totalMaint) : 0.0;
    final utilizationRatio = hasEquity
        ? (resolvedEquity > 0
            ? _safeFinite(totalInitial / resolvedEquity)
            : (totalInitial > 0 ? 1.0 : 0.0))
        : 0.0;
    final liqDistancePct = hasEquity && totalNotional > 0 && excessLiquidity > 0
        ? _safeFinite((excessLiquidity / totalNotional) * 100.0)
        : 0.0;

    final status = hasEquity
        ? _classifyHealth(
            totalInitialMargin: totalInitial,
            utilizationRatio: utilizationRatio,
            excessLiquidity: excessLiquidity,
          )
        : FuturesMarginHealthStatus.healthy;

    final alerts = hasEquity
        ? _buildAlerts(
            status: status,
            utilizationRatio: utilizationRatio,
            excessLiquidity: excessLiquidity,
            liquidationDistancePercent: liqDistancePct,
            totalInitialMargin: totalInitial,
          )
        : const <FuturesMarginAlert>[];

    return FuturesPortfolioMarginRisk(
      totalNotional: _safeFinite(totalNotional),
      totalInitialMargin: _safeFinite(totalInitial),
      totalMaintenanceMargin: _safeFinite(totalMaint),
      totalScanRisk: _safeFinite(totalScan),
      availableEquity: _safeFinite(resolvedEquity),
      hasAvailableEquity: hasEquity,
      excessLiquidity: excessLiquidity,
      utilizationRatio: utilizationRatio,
      liquidationDistancePercent: liqDistancePct,
      totalDelta: _safeFinite(totalDelta),
      totalGamma: _safeFinite(totalGamma),
      totalVega: _safeFinite(totalVega),
      totalTheta: _safeFinite(totalTheta),
      status: status,
      alerts: alerts,
      positions: positionRisks,
      marginByRootSymbol: marginByRoot,
    );
  }

  static FuturesMarginHealthStatus _classifyHealth({
    required double totalInitialMargin,
    required double utilizationRatio,
    required double excessLiquidity,
  }) {
    if (totalInitialMargin <= 0) {
      return FuturesMarginHealthStatus.healthy;
    }
    if (excessLiquidity <= 0 ||
        utilizationRatio >= marginCallUtilizationThreshold) {
      return FuturesMarginHealthStatus.marginCallRisk;
    }
    if (utilizationRatio >= cautionUtilizationThreshold) {
      return FuturesMarginHealthStatus.caution;
    }
    return FuturesMarginHealthStatus.healthy;
  }

  static List<FuturesMarginAlert> _buildAlerts({
    required FuturesMarginHealthStatus status,
    required double utilizationRatio,
    required double excessLiquidity,
    required double liquidationDistancePercent,
    required double totalInitialMargin,
  }) {
    if (totalInitialMargin <= 0) return const [];
    final utilPct = (utilizationRatio * 100.0).toStringAsFixed(1);
    final liqPct = liquidationDistancePercent.toStringAsFixed(1);

    switch (status) {
      case FuturesMarginHealthStatus.marginCallRisk:
        return [
          FuturesMarginAlert(
            severity: status,
            title: excessLiquidity <= 0
                ? 'Maintenance Margin Breached'
                : 'High Margin Call Risk',
            message: excessLiquidity <= 0
                ? 'Equity is below maintenance margin. Reduce exposure or add funds immediately.'
                : 'Margin utilization is $utilPct% with ~$liqPct% buffer before maintenance breach.',
          ),
        ];
      case FuturesMarginHealthStatus.caution:
        return [
          FuturesMarginAlert(
            severity: status,
            title: 'Elevated Margin Utilization',
            message:
                'Margin utilization is $utilPct% (~$liqPct% move to maintenance breach). Monitor closely.',
          ),
        ];
      case FuturesMarginHealthStatus.healthy:
        return const [];
    }
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    final parsed =
        value is num ? value.toDouble() : double.tryParse(value.toString());
    return (parsed != null && parsed.isFinite) ? parsed : 0.0;
  }

  static double _parsePositiveDouble(dynamic value,
      {required double fallback}) {
    final parsed = _parseDouble(value);
    return parsed > 0 ? parsed : fallback;
  }

  static double _finiteOr(double? value, double fallback) {
    return (value != null && value.isFinite) ? value : fallback;
  }

  static double _safeFinite(double value) => value.isFinite ? value : 0.0;
}
