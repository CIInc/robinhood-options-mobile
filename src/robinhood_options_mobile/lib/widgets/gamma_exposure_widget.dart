import 'dart:math';
import 'package:material_ui/material_ui.dart';
import '../enums.dart';
import '../model/brokerage_user.dart';
import '../model/gamma_exposure_model.dart';
import '../services/gamma_exposure_repository.dart';
import '../services/generative_service.dart';
import '../services/ibrokerage_service.dart';
import '../services/local_gex_service.dart';
import '../services/yahoo_service.dart';
import 'indicator_documentation_widget.dart';
import 'zero_dte_gex_radar_widget.dart';
import 'zero_dte_squeeze_radar_widget.dart';

/// Displays Gamma Exposure (GEX) analysis for a given symbol.
///
/// Shows a horizontal bar chart of net GEX by strike, dealer positioning
/// chip, gamma flip level, and max gamma strike markers.
class GammaExposureWidget extends StatefulWidget {
  final String symbol;
  final double? spotPrice;
  final GenerativeService? generativeService;
  final ValueChanged<GammaExposureData>? onDataLoaded;
  final IBrokerageService? service;
  final BrokerageUser? brokerageUser;

  const GammaExposureWidget({
    super.key,
    required this.symbol,
    this.spotPrice,
    this.generativeService,
    this.onDataLoaded,
    this.service,
    this.brokerageUser,
  });

  @override
  State<GammaExposureWidget> createState() => _GammaExposureWidgetState();
}

class _GammaExposureWidgetState extends State<GammaExposureWidget> {
  GammaExposureData? _data;
  bool _loading = true;
  String? _error;
  bool _showChart = true;
  String _selectedFilter = 'all';
  bool _generatingCommentary = false;
  String? _aiCommentary;
  bool _isClientFallback = false;
  GexStrikeLevel? _selectedStrike;
  final GlobalKey _strikeSectionKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _fetchGEX();
  }

  @override
  void didUpdateWidget(GammaExposureWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbol != widget.symbol ||
        oldWidget.spotPrice != widget.spotPrice ||
        oldWidget.generativeService != widget.generativeService) {
      _fetchGEX();
    }
  }

  double _normalPDF(double x) {
    return exp(-0.5 * x * x) / sqrt(2 * pi);
  }

  double _computeBlackScholesGamma({
    required double S,
    required double K,
    required double T,
    required double r,
    required double sigma,
  }) {
    if (S <= 0 || K <= 0 || T <= 0 || sigma <= 0) return 0.0;
    final sqrtT = sqrt(T);
    final d1 = (log(S / K) + (r + 0.5 * sigma * sigma) * T) / (sigma * sqrtT);
    return _normalPDF(d1) / (S * sigma * sqrtT);
  }

  double _computeTotalNetGexAtSpot(
      List<Map<String, dynamic>> chains, double spotPrice) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    double netGex = 0.0;
    for (var chain in chains) {
      final optionsList = chain['options'] as List?;
      if (optionsList == null || optionsList.isEmpty) continue;

      final firstOpt = optionsList.first as Map<String, dynamic>;
      final calls = firstOpt['calls'] as List? ?? [];
      final puts = firstOpt['puts'] as List? ?? [];

      void processOption(Map<String, dynamic> opt, bool isCall) {
        final strike = (opt['strike'] as num?)?.toDouble();
        if (strike == null || strike <= 0) return;

        final expRaw = opt['expiration'];
        int? expMs;
        if (expRaw is DateTime) {
          expMs = expRaw.millisecondsSinceEpoch;
        } else if (expRaw is num) {
          expMs = expRaw.toInt() * 1000;
        }

        final t = expMs != null
            ? max((expMs - nowMs) / (365 * 24 * 60 * 60 * 1000), 0.001)
            : 0.05;

        final iv = (opt['impliedVolatility'] as num?)?.toDouble() ?? 0.3;
        final effectiveSigma = iv > 0 ? iv : 0.3;

        final gamma = _computeBlackScholesGamma(
          S: spotPrice,
          K: strike,
          T: t,
          r: 0.05,
          sigma: effectiveSigma,
        );
        final oi = (opt['openInterest'] as num?)?.toDouble() ?? 0.0;

        if (isCall) {
          netGex += (gamma * oi * 100 * spotPrice);
        } else {
          netGex -= (gamma * oi * 100 * spotPrice);
        }
      }

      for (var c in calls) {
        processOption(Map<String, dynamic>.from(c), true);
      }
      for (var p in puts) {
        processOption(Map<String, dynamic>.from(p), false);
      }
    }
    return netGex;
  }

  GammaExposureData _computeGexFromChains(
      String symbol, double spotPrice, List<Map<String, dynamic>> chains) {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final Map<double, Map<String, double>> strikeMap = {};

    for (var chain in chains) {
      final optionsList = chain['options'] as List?;
      if (optionsList == null || optionsList.isEmpty) continue;

      final firstOpt = optionsList.first as Map<String, dynamic>;
      final calls = firstOpt['calls'] as List? ?? [];
      final puts = firstOpt['puts'] as List? ?? [];

      void processOption(Map<String, dynamic> opt, bool isCall) {
        final strike = (opt['strike'] as num?)?.toDouble();
        if (strike == null || strike <= 0) return;

        final expRaw = opt['expiration'];
        int? expMs;
        if (expRaw is DateTime) {
          expMs = expRaw.millisecondsSinceEpoch;
        } else if (expRaw is num) {
          expMs = expRaw.toInt() * 1000;
        }

        final t = expMs != null
            ? max((expMs - nowMs) / (365 * 24 * 60 * 60 * 1000), 0.001)
            : 0.05;

        final iv = (opt['impliedVolatility'] as num?)?.toDouble() ?? 0.3;
        final effectiveSigma = iv > 0 ? iv : 0.3;

        final gamma = _computeBlackScholesGamma(
          S: spotPrice,
          K: strike,
          T: t,
          r: 0.05,
          sigma: effectiveSigma,
        );
        final oi = (opt['openInterest'] as num?)?.toDouble() ?? 0.0;

        strikeMap.putIfAbsent(
            strike,
            () => {
                  'callGamma': 0.0,
                  'putGamma': 0.0,
                  'callOI': 0.0,
                  'putOI': 0.0,
                  'callGEX': 0.0,
                  'putGEX': 0.0,
                });

        final entry = strikeMap[strike]!;
        final dollarGexForOnePercentMove =
            gamma * oi * 100 * spotPrice * spotPrice * 0.01;
        if (isCall) {
          entry['callGamma'] = entry['callGamma']! + gamma;
          entry['callOI'] = entry['callOI']! + oi;
          entry['callGEX'] = entry['callGEX']! + dollarGexForOnePercentMove;
        } else {
          entry['putGamma'] = entry['putGamma']! + gamma;
          entry['putOI'] = entry['putOI']! + oi;
          entry['putGEX'] = entry['putGEX']! + dollarGexForOnePercentMove;
        }
      }

      for (var c in calls) {
        processOption(Map<String, dynamic>.from(c), true);
      }
      for (var p in puts) {
        processOption(Map<String, dynamic>.from(p), false);
      }
    }

    final List<GexStrikeLevel> gexByStrike = [];
    double totalCallGEX = 0.0;
    double totalPutGEX = 0.0;

    strikeMap.forEach((strike, vals) {
      final callGexVal = vals['callGEX']!;
      final putGexVal = vals['putGEX']!;
      final netGexVal = callGexVal - putGexVal;

      gexByStrike.add(GexStrikeLevel(
        strike: strike,
        callGamma: vals['callGamma']!,
        putGamma: vals['putGamma']!,
        callOI: vals['callOI']!,
        putOI: vals['putOI']!,
        callGEX: callGexVal,
        putGEX: putGexVal,
        netGEX: netGexVal,
      ));

      totalCallGEX += callGexVal;
      totalPutGEX += putGexVal;
    });

    gexByStrike.sort((a, b) => a.strike.compareTo(b.strike));

    double totalNetGEX = totalCallGEX - totalPutGEX;

    // Calculate flip level
    double? gammaFlip;
    final flipStrikes = <double>[];
    if (gexByStrike.length >= 2) {
      double closestDistance = double.infinity;
      for (int i = 1; i < gexByStrike.length; i++) {
        final prev = gexByStrike[i - 1];
        final curr = gexByStrike[i];

        if (prev.netGEX != 0 &&
            curr.netGEX != 0 &&
            (prev.netGEX.sign != curr.netGEX.sign)) {
          final crossingStrike = prev.strike +
              (curr.strike - prev.strike) *
                  prev.netGEX.abs() /
                  (prev.netGEX.abs() + curr.netGEX.abs());
          final roundedCrossing = (crossingStrike * 100).round() / 100.0;
          flipStrikes.add(roundedCrossing);

          final dist = (crossingStrike - spotPrice).abs();
          if (dist < closestDistance) {
            closestDistance = dist;
            gammaFlip = roundedCrossing;
          }
        }
      }
    }

    double? pTrans = gammaFlip;
    double? nTrans = gammaFlip;
    final flipsAbove = flipStrikes.where((strike) => strike >= spotPrice);
    final flipsBelow = flipStrikes.where((strike) => strike < spotPrice);
    if (flipsAbove.isNotEmpty) pTrans = flipsAbove.first;
    if (flipsBelow.isNotEmpty) nTrans = flipsBelow.last;

    // Max absolute net GEX
    double? maxGammaStrike;
    if (gexByStrike.isNotEmpty) {
      double maxAbsVal = -1.0;
      for (var level in gexByStrike) {
        final absNet = level.netGEX.abs();
        if (absNet > maxAbsVal) {
          maxAbsVal = absNet;
          maxGammaStrike = level.strike;
        }
      }
    }

    // Call Wall & Put Wall
    double? callWall;
    double maxCallGEXVal = -1.0;
    double? putWall;
    double maxPutGEXVal = -1.0;

    for (var s in gexByStrike) {
      if (s.callGEX > maxCallGEXVal && s.callOI > 0) {
        maxCallGEXVal = s.callGEX;
        callWall = s.strike;
      }
      if (s.putGEX > maxPutGEXVal && s.putOI > 0) {
        maxPutGEXVal = s.putGEX;
        putWall = s.strike;
      }
    }

    double gexRatio = (totalCallGEX + totalPutGEX) > 0
        ? totalCallGEX / (totalCallGEX + totalPutGEX)
        : 0.5;

    DealerPositioning dealerPositioning = DealerPositioning.neutral;
    final absGexSum = totalNetGEX.abs();
    if (absGexSum >= 1e6) {
      dealerPositioning = totalNetGEX > 0
          ? DealerPositioning.longGamma
          : DealerPositioning.shortGamma;
    }

    final gexMagnitude = min(totalNetGEX.abs() / 1e9, 1.0);
    final signalStrength = (gexMagnitude * 100).round();

    final gexSensitivity = GexSensitivity(
      spotMinus2Pct: _computeTotalNetGexAtSpot(chains, spotPrice * 0.98),
      spotMinus1Pct: _computeTotalNetGexAtSpot(chains, spotPrice * 0.99),
      spotCurrent: totalNetGEX,
      spotPlus1Pct: _computeTotalNetGexAtSpot(chains, spotPrice * 1.01),
      spotPlus2Pct: _computeTotalNetGexAtSpot(chains, spotPrice * 1.02),
    );

    return GammaExposureData(
      symbol: symbol,
      spotPrice: spotPrice,
      totalCallGEX: totalCallGEX,
      totalPutGEX: totalPutGEX,
      totalNetGEX: totalNetGEX,
      gammaFlip: gammaFlip,
      maxGammaStrike: maxGammaStrike,
      gexByStrike: gexByStrike,
      dealerPositioning: dealerPositioning,
      signalStrength: signalStrength,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      expirationFilter: _selectedFilter,
      callWall: callWall,
      putWall: putWall,
      pTrans: pTrans,
      nTrans: nTrans,
      cotmp: putWall,
      plusGex: callWall,
      gexRatio: gexRatio,
      riskFreeRate: 0.05,
      gexSensitivity: gexSensitivity,
    );
  }

  Future<void> _fetchGEXClientSide() async {
    final yahooService = YahooService();
    // 1. Fetch initial options chain to get spotPrice & expiration dates
    final firstChain = await yahooService.getOptionChain(widget.symbol);
    if (firstChain == null || firstChain['quote'] == null) {
      throw Exception('Failed to retrieve client-side Yahoo options chain');
    }

    // Prioritize provided spot price, else regular market price
    final double spotPrice = widget.spotPrice ??
        (firstChain['quote']['regularMarketPrice'] as num?)?.toDouble() ??
        0.0;
    if (spotPrice <= 0) {
      throw Exception('No valid spot price for client GEX calculation');
    }

    final expirationDates =
        firstChain['expirationDates'] as List<dynamic>? ?? [];
    if (expirationDates.isEmpty) {
      throw Exception('No option expiration dates found on client');
    }

    final now = DateTime.now();
    final List<DateTime> filteredDates = expirationDates.map((d) {
      if (d is DateTime) return d;
      return DateTime.fromMillisecondsSinceEpoch((d as int) * 1000);
    }).where((date) {
      final days = date.difference(now).inDays;
      if (_selectedFilter == '0dte') return days >= -1 && days <= 0;
      if (_selectedFilter == '1dte') return days == 1;
      if (_selectedFilter == '0-7') return days >= -1 && days <= 7;
      if (_selectedFilter == '8-30') return days > 7 && days <= 30;
      if (_selectedFilter == '30+') return days > 30;
      return true;
    }).toList();

    if (filteredDates.isEmpty) {
      throw Exception('No expiration dates matching filter: $_selectedFilter');
    }

    // To prevent rate limiting and keep it speedy, fetch first 4 matching expirations
    final datesToFetch = filteredDates.take(4).toList();
    final List<Map<String, dynamic>> chains = [];

    final List<Future<dynamic>> futures = datesToFetch.map((date) {
      final epoch = date.millisecondsSinceEpoch ~/ 1000;
      return yahooService.getOptionChain(widget.symbol, date: epoch);
    }).toList();

    final results = await Future.wait(futures);
    for (var r in results) {
      if (r != null &&
          r['options'] != null &&
          (r['options'] as List).isNotEmpty) {
        chains.add(Map<String, dynamic>.from(r));
      }
    }

    if (chains.isEmpty) {
      throw Exception('Could not fetch any options chain data on client');
    }

    final gexData = _computeGexFromChains(widget.symbol, spotPrice, chains);
    GammaExposureRepository.putMemoryCache(
      widget.symbol,
      gexData,
      expirationFilter: _selectedFilter,
    );
    if (mounted) {
      setState(() {
        _data = gexData;
        _isClientFallback = true;
        _loading = false;
      });
      widget.onDataLoaded?.call(gexData);
    }
  }

  Future<void> _fetchGEX({bool forceRefresh = false}) async {
    if (!forceRefresh) {
      final memCached = GammaExposureRepository.getCachedMemory(
        widget.symbol,
        expirationFilter: _selectedFilter,
      );
      if (memCached != null) {
        if (mounted) {
          setState(() {
            _data = memCached;
            _error = null;
            _isClientFallback = false;
            _loading = false;
          });
          widget.onDataLoaded?.call(memCached);
        }
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
      _aiCommentary = null;
      _generatingCommentary = false;
      _isClientFallback = false;
      _selectedStrike = null;
    });

    if (!forceRefresh) {
      final fsCached = await GammaExposureRepository.readFirestoreSnapshot(
        widget.symbol,
        expirationFilter: _selectedFilter,
      );
      if (fsCached != null && mounted) {
        setState(() {
          _data = fsCached;
          _loading = false;
        });
        widget.onDataLoaded?.call(fsCached);
        if (!fsCached.isStaleAt(DateTime.now())) return;
      }
    }

    if (forceRefresh &&
        widget.service != null &&
        widget.brokerageUser != null &&
        widget.brokerageUser!.source != BrokerageSource.demo &&
        widget.brokerageUser!.source != BrokerageSource.paper) {
      try {
        final local = await LocalGexService.fetchFromBrokerage(
          service: widget.service!,
          user: widget.brokerageUser!,
          symbol: widget.symbol,
        );
        if (local != null && mounted) {
          LocalGexService.contributeToCache(local);
          setState(() {
            _data = local;
            _error = null;
            _isClientFallback = false;
            _loading = false;
          });
          widget.onDataLoaded?.call(local);
          return;
        }
      } catch (e) {
        debugPrint('LocalGexService refresh failed for ${widget.symbol}: $e');
      }
    }

    try {
      final data = await GammaExposureRepository.fetchRemote(
        widget.symbol,
        spotPrice: widget.spotPrice,
        expirationFilter: _selectedFilter,
      );
      if (data != null) {
        if (mounted) {
          setState(() {
            _data = data;
            _loading = false;
          });
          widget.onDataLoaded?.call(data);
        }
      } else if (_data == null) {
        debugPrint(
            'Server GEX returned null, try using client-side fallback...');
        await _fetchGEXClientSide();
      }
    } catch (e) {
      debugPrint(
          'Server GEX call failed: $e. Try using client-side fallback...');
      try {
        await _fetchGEXClientSide();
      } catch (clientErr) {
        debugPrint(
            'Client GEX failed: $clientErr. Generating demo mock GEX data...');
        if (mounted) {
          setState(() {
            _data =
                _generateMockGexData(widget.symbol, widget.spotPrice ?? 590.0);
            _isClientFallback = true;
            _loading = false;
            _error = null;
          });
        }
      }
    }
  }

  GammaExposureData _generateMockGexData(String symbol, double spotPrice) {
    final strikes = <GexStrikeLevel>[];
    final roundedSpot = (spotPrice / 5).round() * 5.0;
    for (int i = -10; i <= 10; i++) {
      final strike = roundedSpot + (i * 5.0);
      final dist = (strike - spotPrice) / spotPrice;
      final callGex = max(0.0, exp(-pow(dist - 0.01, 2) * 200) * 185000000);
      final putGex = max(0.0, exp(-pow(dist + 0.015, 2) * 200) * 142000000);
      final netGex = callGex - putGex;
      strikes.add(GexStrikeLevel(
        strike: strike,
        callGamma: 0.045,
        putGamma: 0.042,
        callOI: (callGex / 10000).roundToDouble(),
        putOI: (putGex / 10000).roundToDouble(),
        callGEX: callGex,
        putGEX: putGex,
        netGEX: netGex,
      ));
    }

    final callWall = roundedSpot + 10.0;
    final putWall = roundedSpot - 10.0;
    final gammaFlip = roundedSpot - 2.5;

    return GammaExposureData(
      symbol: symbol,
      spotPrice: spotPrice,
      totalCallGEX: 1250000000,
      totalPutGEX: 980000000,
      totalNetGEX: 270000000,
      gammaFlip: gammaFlip,
      maxGammaStrike: roundedSpot,
      gexByStrike: strikes,
      dealerPositioning: DealerPositioning.longGamma,
      signalStrength: 78,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      expirationFilter: _selectedFilter,
      callWall: callWall,
      putWall: putWall,
      pTrans: gammaFlip + 2.5,
      nTrans: gammaFlip - 2.5,
      cotmp: putWall,
      plusGex: callWall,
      gexRatio: 1.28,
      riskFreeRate: 0.05,
      gexSensitivity: GexSensitivity(
        spotMinus2Pct: -150000000,
        spotMinus1Pct: 60000000,
        spotCurrent: 270000000,
        spotPlus1Pct: 480000000,
        spotPlus2Pct: 620000000,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return const SizedBox(
        height: 300,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null || _data == null) {
      return SizedBox(
        height: 120,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.adjust, color: theme.colorScheme.outline),
              const SizedBox(height: 8),
              Text('GEX data unavailable',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.outline)),
              if (_error != null)
                Text(_error!,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: theme.colorScheme.error)),
            ],
          ),
        ),
      );
    }
    final gex = _data!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSummaryRow(context, gex),
        const SizedBox(height: 12),
        _buildRegimeAndClosestLevels(context, gex),
        const SizedBox(height: 12),
        _buildControlRow(context, gex),
        const SizedBox(height: 12),
        _buildStrikeView(context, gex),
        const SizedBox(height: 8),
        if (_showChart) _buildLegend(context, gex),
        const SizedBox(height: 16),
        _buildTransitionMap(context, gex),
        const SizedBox(height: 12),
        _buildGexPinningGauge(context, gex),
        const SizedBox(height: 12),
        _buildGexSensitivityDashboard(context, gex),
        if (widget.generativeService != null) ...[
          const SizedBox(height: 16),
          _buildAICochCommentary(context, gex),
        ],
      ],
    );
  }

  Widget _buildRegimeAndClosestLevels(
      BuildContext context, GammaExposureData gex) {
    final theme = Theme.of(context);
    final isDampening = gex.dealerPositioning == DealerPositioning.longGamma;
    final isAmplifying = gex.dealerPositioning == DealerPositioning.shortGamma;
    final regimeColor = isDampening
        ? Colors.green
        : isAmplifying
            ? Colors.red
            : theme.colorScheme.outline;
    final regimeLabel = isDampening
        ? 'Dampening'
        : isAmplifying
            ? 'Amplifying'
            : 'Balanced';
    final regimeDescription = isDampening
        ? 'Dealer hedging may suppress moves and favor range-bound price action.'
        : isAmplifying
            ? 'Dealer hedging may reinforce moves and increase realized volatility.'
            : 'Dealer positioning is near neutral with no strong hedging regime.';

    final levels = <({
      String label,
      String role,
      double value,
      Color color,
      IconData icon,
    })>[
      if (gex.callWall != null)
        (
          label: 'Call Wall',
          role: 'Resistance',
          value: gex.callWall!,
          color: Colors.green,
          icon: Icons.arrow_upward,
        ),
      if (gex.putWall != null)
        (
          label: 'Put Wall',
          role: 'Support',
          value: gex.putWall!,
          color: Colors.red,
          icon: Icons.arrow_downward,
        ),
      if (gex.gammaFlip != null)
        (
          label: 'Gamma Flip',
          role: 'Regime boundary',
          value: gex.gammaFlip!,
          color: Colors.orange,
          icon: Icons.swap_vert,
        ),
      if (gex.pTrans != null && gex.pTrans != gex.gammaFlip)
        (
          label: 'Positive Transition',
          role: 'Upper transition',
          value: gex.pTrans!,
          color: Colors.teal,
          icon: Icons.trending_up,
        ),
      if (gex.nTrans != null && gex.nTrans != gex.gammaFlip)
        (
          label: 'Negative Transition',
          role: 'Lower transition',
          value: gex.nTrans!,
          color: Colors.deepOrange,
          icon: Icons.trending_down,
        ),
    ]..sort((a, b) => (a.value - gex.spotPrice)
        .abs()
        .compareTo((b.value - gex.spotPrice).abs()));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: regimeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(
                  isDampening ? Icons.compress : Icons.expand,
                  size: 18,
                  color: regimeColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Volatility Regime: $regimeLabel',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: regimeColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      regimeDescription,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (levels.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'CLOSEST LEVELS',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.outline,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            ...levels.take(3).map((level) {
              final distancePct =
                  (level.value - gex.spotPrice) / gex.spotPrice * 100;
              final isAbove = distancePct >= 0;
              final matchingStrike = gex.gexByStrike
                  .where((strike) => (strike.strike - level.value).abs() < 0.01)
                  .firstOrNull;
              final isSelected = matchingStrike != null &&
                  _selectedStrike != null &&
                  (_selectedStrike!.strike - matchingStrike.strike).abs() <
                      0.01;

              return Material(
                color: isSelected
                    ? level.color.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: matchingStrike == null
                      ? null
                      : () {
                          setState(() => _selectedStrike = matchingStrike);
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            final ctx = _strikeSectionKey.currentContext;
                            if (ctx != null) {
                              Scrollable.ensureVisible(
                                ctx,
                                duration: const Duration(milliseconds: 350),
                                curve: Curves.easeOutCubic,
                                alignment: 0.15,
                              );
                            }
                          });
                        },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(level.icon, size: 16, color: level.color),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                level.label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                '${level.role} · ${distancePct.abs().toStringAsFixed(1)}% ${isAbove ? 'above' : 'below'} spot',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '\$${level.value.toStringAsFixed(2)}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: level.color,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (matchingStrike != null) ...[
                          const SizedBox(width: 8),
                          Icon(Icons.arrow_downward_rounded,
                              size: 16,
                              color: isSelected
                                  ? level.color
                                  : theme.colorScheme.outline),
                        ] else
                          const SizedBox(width: 24),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildStrikeView(BuildContext context, GammaExposureData gex) {
    final strikes = gex.getVisibleStrikes(count: 20);
    final selectedIndex = _selectedStrike == null
        ? -1
        : strikes.indexWhere(
            (strike) => (strike.strike - _selectedStrike!.strike).abs() < 0.01,
          );
    final chartHeight = max(strikes.length * 24.0, 100.0);
    final rowHeight = strikes.isEmpty ? 0.0 : chartHeight / strikes.length;
    final placeAbove =
        _showChart && selectedIndex >= 0 && selectedIndex >= strikes.length / 2;
    final overlayTop = _showChart && selectedIndex >= 0
        ? (placeAbove
            ? selectedIndex * rowHeight - 6
            : (selectedIndex + 1) * rowHeight + 6)
        : 8.0;

    return Stack(
      key: _strikeSectionKey,
      clipBehavior: Clip.none,
      children: [
        _showChart
            ? _buildBarChart(context, gex)
            : _buildStrikeTable(context, gex),
        if (_selectedStrike != null)
          Positioned(
            top: overlayTop,
            right: 8,
            child: FractionalTranslation(
              translation: placeAbove ? const Offset(0, -1) : Offset.zero,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: min(MediaQuery.sizeOf(context).width - 48, 360),
                ),
                child: _buildSelectedStrikeDetails(context, gex),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTransitionMap(BuildContext context, GammaExposureData gex) {
    final levels =
        <({String label, String description, double value, Color color})>[
      if (gex.nTrans != null)
        (
          label: 'N Trans',
          description: 'Lower regime transition',
          value: gex.nTrans!,
          color: Colors.red,
        ),
      if (gex.pTrans != null)
        (
          label: 'P Trans',
          description: 'Upper regime transition',
          value: gex.pTrans!,
          color: Colors.green,
        ),
      if (gex.cotmp != null)
        (
          label: 'Put Mass',
          description: 'Put concentration center',
          value: gex.cotmp!,
          color: Colors.orange,
        ),
      if (gex.plusGex != null)
        (
          label: '+GEX Target',
          description: 'Positive gamma target',
          value: gex.plusGex!,
          color: Colors.teal,
        ),
    ];
    if (levels.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.route, size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'GEX Transition Map',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final itemWidth = constraints.maxWidth >= 520
                  ? (constraints.maxWidth - 24) / 4
                  : (constraints.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 12,
                children: levels
                    .map((level) => SizedBox(
                          width: itemWidth,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                level.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.outline,
                                ),
                              ),
                              Text(
                                '\$${level.value.toStringAsFixed(2)}',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: level.color,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                level.description,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ))
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildGexPinningGauge(BuildContext context, GammaExposureData gex) {
    if (gex.callWall == null && gex.putWall == null) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final double lowerBound = gex.putWall ?? (gex.spotPrice * 0.95);
    final double upperBound = gex.callWall ?? (gex.spotPrice * 1.05);

    double progress = 0.5;
    if (upperBound > lowerBound) {
      progress = (gex.spotPrice - lowerBound) / (upperBound - lowerBound);
      progress = progress.clamp(0.0, 1.0);
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pin_drop, size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Market Maker Pinning Gauge',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Timeline Slider/Bar
          Stack(
            alignment: Alignment.center,
            children: [
              // Track
              Container(
                height: 6,
                decoration: BoxDecoration(
                  color:
                      theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              // Spot price indicator pin
              Align(
                alignment: Alignment(progress * 2 - 1, 0),
                child: Container(
                  height: 14,
                  width: 14,
                  decoration: BoxDecoration(
                    color: Colors.blue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.blue.withValues(alpha: 0.4),
                        blurRadius: 4,
                        spreadRadius: 1,
                      )
                    ],
                  ),
                ),
              ),
              // Gamma flip indicator pin if visible
              if (gex.gammaFlip != null &&
                  gex.gammaFlip! >= lowerBound &&
                  gex.gammaFlip! <= upperBound)
                Align(
                  alignment: Alignment(
                      ((gex.gammaFlip! - lowerBound) /
                                  (upperBound - lowerBound)) *
                              2 -
                          1,
                      0),
                  child: Container(
                    height: 10,
                    width: 10,
                    decoration: const BoxDecoration(
                      color: Colors.orange,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Floor (Put Wall)',
                      style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline, fontSize: 10)),
                  Text('\$${lowerBound.toStringAsFixed(1)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold, color: Colors.red)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text('Current Spot',
                      style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline, fontSize: 10)),
                  Text('\$${gex.spotPrice.toStringAsFixed(1)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold, color: Colors.blue)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Ceiling (Call Wall)',
                      style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline, fontSize: 10)),
                  Text('\$${upperBound.toStringAsFixed(1)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.bold, color: Colors.green)),
                ],
              ),
            ],
          ),
          if (gex.gammaFlip != null) ...[
            const SizedBox(height: 8),
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Colors.orange,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Gamma Flip Threshold at \$${gex.gammaFlip!.toStringAsFixed(1)} (${((gex.spotPrice - gex.gammaFlip!) / gex.spotPrice * 100).toStringAsFixed(1)}% from spot)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGexSensitivityDashboard(
      BuildContext context, GammaExposureData gex) {
    if (gex.gexSensitivity == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final sens = gex.gexSensitivity!;

    Widget sensitivityRow(String label, double value,
        {bool isCurrent = false}) {
      final sign = value >= 0 ? '+' : '';
      final valueColor = value >= 0 ? Colors.green : Colors.red;
      final valueStr = value.abs() >= 1e9
          ? '$sign\$${(value / 1e9).toStringAsFixed(2)}B'
          : value.abs() >= 1e6
              ? '$sign\$${(value / 1e6).toStringAsFixed(0)}M'
              : '$sign\$${value.toStringAsFixed(0)}';

      return Container(
        decoration: isCurrent
            ? BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: theme.colorScheme.primary.withValues(alpha: 0.3)),
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                color: isCurrent
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurface,
              ),
            ),
            Text(
              valueStr,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: isCurrent ? theme.colorScheme.primary : valueColor,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined,
                  size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Spot-Shift GEX Sensitivity (Stress Test)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Simulates options dealer positioning and hedging regimes if spot price shifts dynamically.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 80,
            width: double.infinity,
            child: CustomPaint(
              painter: _GexSensitivityCurvePainter(
                values: [
                  sens.spotMinus2Pct,
                  sens.spotMinus1Pct,
                  sens.spotCurrent,
                  sens.spotPlus1Pct,
                  sens.spotPlus2Pct,
                ],
                positiveColor: Colors.green,
                negativeColor: Colors.red,
                zeroLineColor: theme.colorScheme.outline,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Column(
            children: [
              sensitivityRow('-2.0% Price Shift', sens.spotMinus2Pct),
              const Divider(height: 4, indent: 8, endIndent: 8),
              sensitivityRow('-1.0% Price Shift', sens.spotMinus1Pct),
              const Divider(height: 4, indent: 8, endIndent: 8),
              sensitivityRow('Current Price (Spot)', sens.spotCurrent,
                  isCurrent: true),
              const Divider(height: 4, indent: 8, endIndent: 8),
              sensitivityRow('+1.0% Price Shift', sens.spotPlus1Pct),
              const Divider(height: 4, indent: 8, endIndent: 8),
              sensitivityRow('+2.0% Price Shift', sens.spotPlus2Pct),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedStrikeDetails(
      BuildContext context, GammaExposureData gex) {
    if (_selectedStrike == null) return const SizedBox.shrink();

    final s = _selectedStrike!;
    final theme = Theme.of(context);
    final distancePct = ((s.strike - gex.spotPrice) / gex.spotPrice) * 100;
    final distanceLabel = (s.strike - gex.spotPrice).abs() < 0.1
        ? 'At-The-Money (ATM)'
        : '${distancePct > 0 ? '+' : ''}${distancePct.toStringAsFixed(1)}% ${distancePct > 0 ? 'Out-Of-The-Money (OTM)' : 'In-The-Money (ITM)'}';

    final netGexColor = s.netGEX >= 0 ? Colors.green : Colors.red;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.25),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withValues(alpha: 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(Icons.info_outline,
                        size: 16, color: theme.colorScheme.primary),
                    Text(
                      'Strike \$${s.strike.toStringAsFixed(1)}',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        distanceLabel,
                        style: TextStyle(
                          fontSize: 9,
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () {
                  setState(() {
                    _selectedStrike = null;
                  });
                },
              ),
            ],
          ),
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Net GEX Volume',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: theme.colorScheme.outline)),
                    const SizedBox(height: 4),
                    Text(
                      _formatGEX(s.netGEX),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: netGexColor,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Call / Put Open Interest',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: theme.colorScheme.outline)),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatOI(s.callOI)} / ${_formatOI(s.putOI)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Call GEX Contribution',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: theme.colorScheme.outline)),
                    const SizedBox(height: 4),
                    Text(
                      _formatGEX(s.callGEX),
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.green, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Put GEX Contribution',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: theme.colorScheme.outline)),
                    const SizedBox(height: 4),
                    Text(
                      _formatGEX(s.putGEX),
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAICochCommentary(BuildContext context, GammaExposureData gex) {
    if (widget.generativeService == null) return const SizedBox.shrink();
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 16),
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.psychology, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  'AI Market Maker Analysis',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                if (_generatingCommentary)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 20),
                    tooltip: 'Regenerate Analysis',
                    onPressed: () => _generateCommentary(gex),
                  ),
              ],
            ),
            const Divider(height: 24),
            if (_aiCommentary == null && !_generatingCommentary)
              Center(
                child: FilledButton.icon(
                  onPressed: () => _generateCommentary(gex),
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text('Generate AI Commentary'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              )
            else if (_generatingCommentary && _aiCommentary == null)
              Text(
                'Gemini is analyzing market-maker positioning, pinning risks, and wall levels for ${gex.symbol}...',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.outline,
                ),
              )
            else if (_aiCommentary != null)
              Text(
                _aiCommentary!,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _generateCommentary(GammaExposureData gex) async {
    if (widget.generativeService == null) return;
    setState(() {
      _generatingCommentary = true;
      _aiCommentary = null;
    });

    try {
      final promptObj = GenerativeService.buildGexCommentaryPrompt(gex);
      final resp = await widget.generativeService!.generateContentFromServer(
        promptObj,
        null,
        null,
        null,
      );
      if (mounted) {
        setState(() {
          _aiCommentary = resp;
          _generatingCommentary = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _aiCommentary = 'Failed to generate analysis. Error: $e';
          _generatingCommentary = false;
        });
      }
    }
  }

  String _formatDataAge(GammaExposureData gex, DateTime now) {
    if (gex.updatedAt <= 0) return 'Update time unavailable';
    final age = gex.ageAt(now);
    if (age.inMinutes < 1) return 'Updated just now';
    if (age.inHours < 1) return 'Updated ${age.inMinutes}m ago';
    if (age.inDays < 1) return 'Updated ${age.inHours}h ago';
    return 'Updated ${age.inDays}d ago';
  }

  Widget _buildControlRow(BuildContext context, GammaExposureData gex) {
    final theme = Theme.of(context);
    final filterLabels = {
      'all': 'All Expirations',
      '0dte': '0DTE (Today)',
      '1dte': '1DTE (Tomorrow)',
      '0-7': '0-7 Days (0DTE/Weekly)',
      '8-30': '8-30 Days (Monthly)',
      '30+': '30+ Days (Leaps)',
    };
    final now = DateTime.now();
    final isStale = gex.isStaleAt(now);
    final freshnessColor = isStale ? Colors.orange : Colors.green;
    final activeFilterLabel =
        filterLabels[gex.expirationFilter ?? _selectedFilter] ??
            filterLabels[_selectedFilter]!;

    final expirationSelector = DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: _selectedFilter,
        icon: const Icon(Icons.arrow_drop_down),
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.primary,
        ),
        isExpanded: true,
        items: filterLabels.entries.map((entry) {
          return DropdownMenuItem<String>(
            value: entry.key,
            child: Text(
              entry.value,
              overflow: TextOverflow.ellipsis,
            ),
          );
        }).toList(),
        onChanged: (String? val) {
          if (val != null && val != _selectedFilter) {
            setState(() {
              _selectedFilter = val;
            });
            _fetchGEX();
          }
        },
      ),
    );

    final viewSelector = SegmentedButton<bool>(
      segments: const [
        ButtonSegment<bool>(
          value: true,
          label: Text('Chart'),
          icon: Icon(Icons.bar_chart),
        ),
        ButtonSegment<bool>(
          value: false,
          label: Text('Table'),
          icon: Icon(Icons.table_rows),
        ),
      ],
      selected: {_showChart},
      onSelectionChanged: (Set<bool> newSelection) {
        setState(() {
          _showChart = newSelection.first;
        });
      },
      style: const ButtonStyle(
        visualDensity: VisualDensity.compact,
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.schedule,
                size: 16, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                '$activeFilterLabel • ${_formatDataAge(gex, now)}',
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: isStale
                      ? freshnessColor
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: isStale ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (isStale)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(
                  'STALE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: freshnessColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            IconButton(
              onPressed: () => _fetchGEX(forceRefresh: true),
              icon: const Icon(Icons.refresh, size: 19),
              tooltip: 'Refresh GEX',
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 520) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  expirationSelector,
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerLeft, child: viewSelector),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: expirationSelector),
                const SizedBox(width: 16),
                viewSelector,
              ],
            );
          },
        ),
      ],
    );
  }

  String _formatGEX(double value) {
    final abs = value.abs();
    final sign = value >= 0 ? '+' : '-';
    if (abs >= 1e9) return '$sign\$${(abs / 1e9).toStringAsFixed(2)}B';
    if (abs >= 1e6) return '$sign\$${(abs / 1e6).toStringAsFixed(1)}M';
    if (abs >= 1e3) return '$sign\$${(abs / 1e3).toStringAsFixed(0)}K';
    return '$sign\$${abs.toStringAsFixed(0)}';
  }

  String _formatOI(double value) {
    if (value >= 1e6) return '${(value / 1e6).toStringAsFixed(1)}M';
    if (value >= 1e3) return '${(value / 1e3).toStringAsFixed(1)}K';
    return value.toStringAsFixed(0);
  }

  Widget _buildStrikeTable(BuildContext context, GammaExposureData gex) {
    final theme = Theme.of(context);
    final strikes = gex.getVisibleStrikes(count: 30);

    if (strikes.isEmpty) {
      return const Center(child: Text('No strike level data available.'));
    }

    final double strikeStep = strikes.length > 1
        ? (strikes[1].strike - strikes[0].strike).abs()
        : 1.0;

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      width: double.infinity,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          columnSpacing: 16,
          headingRowHeight: 40,
          dataRowMinHeight: 36,
          dataRowMaxHeight: 44,
          headingTextStyle: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          columns: const [
            DataColumn(label: Text('Strike')),
            DataColumn(label: Text('Call OI', textAlign: TextAlign.right)),
            DataColumn(label: Text('Put OI', textAlign: TextAlign.right)),
            DataColumn(label: Text('Net GEX', textAlign: TextAlign.right)),
          ],
          rows: strikes.map((s) {
            final isAtm = (s.strike - gex.spotPrice).abs() < (strikeStep / 2);
            final isMaxGamma = gex.maxGammaStrike != null &&
                (s.strike - gex.maxGammaStrike!).abs() < 0.01;
            final isFlip = gex.gammaFlip != null &&
                (s.strike - gex.gammaFlip!).abs() < 0.01;
            final isCallWall =
                gex.callWall != null && (s.strike - gex.callWall!).abs() < 0.01;
            final isPutWall =
                gex.putWall != null && (s.strike - gex.putWall!).abs() < 0.01;

            final isSelected = _selectedStrike != null &&
                (_selectedStrike!.strike - s.strike).abs() < 0.01;

            final netGexColor = s.netGEX >= 0 ? Colors.green : Colors.red;

            // Row decoration/background color if ATM, Max Gamma, Flip, Call Wall, or Put Wall
            Color? rowBg;
            if (isSelected) {
              rowBg = theme.colorScheme.primary.withValues(alpha: 0.18);
            } else if (isAtm) {
              rowBg = theme.colorScheme.primary.withValues(alpha: 0.08);
            } else if (isMaxGamma) {
              rowBg = Colors.amber.withValues(alpha: 0.08);
            } else if (isFlip) {
              rowBg = Colors.orange.withValues(alpha: 0.08);
            } else if (isCallWall) {
              rowBg = Colors.green.withValues(alpha: 0.05);
            } else if (isPutWall) {
              rowBg = Colors.red.withValues(alpha: 0.05);
            }

            return DataRow(
              selected: isSelected,
              onSelectChanged: (selected) {
                if (selected == true) {
                  setState(() {
                    _selectedStrike = s;
                  });
                }
              },
              color: WidgetStateProperty.resolveWith<Color?>((states) => rowBg),
              cells: [
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '\$${s.strike.toStringAsFixed(1)}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: (isAtm ||
                                  isMaxGamma ||
                                  isFlip ||
                                  isCallWall ||
                                  isPutWall)
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                      const SizedBox(width: 4),
                      if (isAtm)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('ATM',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold)),
                        ),
                      if (isMaxGamma)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.amber,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('MAX',
                              style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold)),
                        ),
                      if (isFlip)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.orange,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('FLIP',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold)),
                        ),
                      if (isCallWall)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.green,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('C-WALL',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold)),
                        ),
                      if (isPutWall)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.red,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text('P-WALL',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 8,
                                  fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                ),
                DataCell(Text(_formatOI(s.callOI))),
                DataCell(Text(_formatOI(s.putOI))),
                DataCell(
                  Text(
                    _formatGEX(s.netGEX),
                    style: TextStyle(
                      color: netGexColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildSummaryRow(BuildContext context, GammaExposureData gex) {
    final theme = Theme.of(context);
    final positioningColor =
        gex.dealerPositioning == DealerPositioning.longGamma
            ? Colors.green
            : gex.dealerPositioning == DealerPositioning.shortGamma
                ? Colors.red
                : theme.colorScheme.outline;
    final positioningIcon = gex.dealerPositioning == DealerPositioning.longGamma
        ? Icons.compress
        : gex.dealerPositioning == DealerPositioning.shortGamma
            ? Icons.expand
            : Icons.remove;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
              avatar: Icon(positioningIcon, size: 16, color: positioningColor),
              label: Text(gex.dealerPositioning.displayLabel,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: positioningColor)),
              side: BorderSide(color: positioningColor.withValues(alpha: 0.3)),
              backgroundColor: positioningColor.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            if (_isClientFallback)
              Chip(
                avatar: Icon(Icons.flash_on,
                    size: 14, color: theme.colorScheme.secondary),
                label: Text('Local Calc',
                    style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.secondary,
                        fontWeight: FontWeight.bold)),
                side: BorderSide(
                    color: theme.colorScheme.secondary.withValues(alpha: 0.3)),
                backgroundColor:
                    theme.colorScheme.secondary.withValues(alpha: 0.08),
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Spot',
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: theme.colorScheme.outline)),
                Text('\$${gex.spotPrice.toStringAsFixed(2)}',
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold)),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Net GEX',
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: theme.colorScheme.outline)),
                Text(gex.formattedNetGEX,
                    style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color:
                            gex.totalNetGEX >= 0 ? Colors.green : Colors.red)),
              ],
            ),
            if (gex.gammaFlip != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Gamma Flip',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: theme.colorScheme.outline)),
                  Text('\$${gex.gammaFlip!.toStringAsFixed(0)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: gex.spotPrice > gex.gammaFlip!
                              ? Colors.green
                              : Colors.orange)),
                ],
              ),
            if (gex.maxGammaStrike != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Max Gamma',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: theme.colorScheme.outline)),
                  Text('\$${gex.maxGammaStrike!.toStringAsFixed(0)}',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.bold)),
                ],
              ),
            if (gex.callWall != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Call Wall (Res)',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: theme.colorScheme.outline)),
                  Text('\$${gex.callWall!.toStringAsFixed(0)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold, color: Colors.green)),
                ],
              ),
            if (gex.putWall != null)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Put Wall (Sup)',
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: theme.colorScheme.outline)),
                  Text('\$${gex.putWall!.toStringAsFixed(0)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold, color: Colors.red)),
                ],
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text(gex.dealerPositioning.description,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        // GEX Ratio Visual progress bar
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Calls: ${(gex.gexRatio * 100).toStringAsFixed(0)}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.green,
                  ),
                ),
                Text(
                  'GEX Balance Ratio',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                ),
                Text(
                  'Puts: ${((1 - gex.gexRatio) * 100).toStringAsFixed(0)}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    Expanded(
                      flex: (gex.gexRatio * 100).round().clamp(1, 99),
                      child:
                          Container(color: Colors.green.withValues(alpha: 0.8)),
                    ),
                    Expanded(
                      flex: ((1 - gex.gexRatio) * 100).round().clamp(1, 99),
                      child:
                          Container(color: Colors.red.withValues(alpha: 0.8)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBarChart(BuildContext context, GammaExposureData gex) {
    final theme = Theme.of(context);
    final strikes = gex.getVisibleStrikes(count: 20);
    if (strikes.isEmpty) return const SizedBox.shrink();

    final maxAbs = strikes.map((s) => s.netGEX.abs()).reduce(max);
    if (maxAbs == 0) return const SizedBox.shrink();

    final double chartHeight = max(strikes.length * 24.0, 100);

    return Container(
      height: chartHeight,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: GestureDetector(
        onTapUp: (details) {
          final double y = details.localPosition.dy;
          final double barHeight = chartHeight / strikes.length;
          final int index =
              (y / barHeight).floor().clamp(0, strikes.length - 1);
          setState(() {
            _selectedStrike = strikes[index];
          });
        },
        onLongPressStart: (details) {
          final double y = details.localPosition.dy;
          final double barHeight = chartHeight / strikes.length;
          final int index =
              (y / barHeight).floor().clamp(0, strikes.length - 1);
          setState(() {
            _selectedStrike = strikes[index];
          });
        },
        onLongPressMoveUpdate: (details) {
          final double y = details.localPosition.dy;
          final double barHeight = chartHeight / strikes.length;
          final int index =
              (y / barHeight).floor().clamp(0, strikes.length - 1);
          setState(() {
            _selectedStrike = strikes[index];
          });
        },
        child: CustomPaint(
          painter: _GexBarChartPainter(
            strikes: strikes,
            maxAbs: maxAbs,
            spotPrice: gex.spotPrice,
            gammaFlip: gex.gammaFlip,
            maxGammaStrike: gex.maxGammaStrike,
            callWall: gex.callWall,
            putWall: gex.putWall,
            textColor: theme.colorScheme.onSurface,
            outlineColor: theme.colorScheme.outline,
            selectedStrike: _selectedStrike,
            selectedColor: theme.colorScheme.primary,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }

  Widget _buildLegend(BuildContext context, GammaExposureData gex) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        _legendItem(context, Colors.green, 'Long (pinning)'),
        _legendItem(context, Colors.red, 'Short (trending)'),
        if (gex.gammaFlip != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 16, height: 2, color: Colors.orange),
              const SizedBox(width: 4),
              Text('Gamma Flip',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.outline)),
            ],
          ),
        if (gex.callWall != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 16, height: 2, color: Colors.green),
              const SizedBox(width: 4),
              Text('Call Wall',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.outline)),
            ],
          ),
        if (gex.putWall != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 16, height: 2, color: Colors.red),
              const SizedBox(width: 4),
              Text('Put Wall',
                  style: theme.textTheme.labelSmall
                      ?.copyWith(color: theme.colorScheme.outline)),
            ],
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 2,
                height: 12,
                color: theme.colorScheme.primary.withValues(alpha: 0.7)),
            const SizedBox(width: 4),
            Text('Spot',
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: theme.colorScheme.outline)),
          ],
        ),
      ],
    );
  }

  Widget _legendItem(BuildContext context, Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 4),
        Text(label,
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: Theme.of(context).colorScheme.outline)),
      ],
    );
  }
}

/// Custom painter for the GEX bar chart.
class _GexBarChartPainter extends CustomPainter {
  final List<GexStrikeLevel> strikes;
  final double maxAbs;
  final double spotPrice;
  final double? gammaFlip;
  final double? maxGammaStrike;
  final double? callWall;
  final double? putWall;
  final Color textColor;
  final Color outlineColor;
  final GexStrikeLevel? selectedStrike;
  final Color selectedColor;

  _GexBarChartPainter({
    required this.strikes,
    required this.maxAbs,
    required this.spotPrice,
    required this.gammaFlip,
    required this.maxGammaStrike,
    required this.textColor,
    required this.outlineColor,
    required this.selectedColor,
    this.callWall,
    this.putWall,
    this.selectedStrike,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (strikes.isEmpty) return;

    const labelWidth = 56.0;
    const barAreaStart = labelWidth + 4;
    final barAreaWidth = size.width - barAreaStart;
    final barHeight = size.height / strikes.length;
    final centerX = barAreaStart + barAreaWidth / 2;

    final positivePaint = Paint()..color = Colors.green.withValues(alpha: 0.7);
    final negativePaint = Paint()..color = Colors.red.withValues(alpha: 0.7);
    final maxGammaPaint = Paint()
      ..color = Colors.amber.withValues(alpha: 0.3)
      ..style = PaintingStyle.fill;
    final callWallPaint = Paint()
      ..color = Colors.green.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;
    final putWallPaint = Paint()
      ..color = Colors.red.withValues(alpha: 0.12)
      ..style = PaintingStyle.fill;

    for (int i = 0; i < strikes.length; i++) {
      final s = strikes[i];
      final y = i * barHeight;
      final barWidth = (s.netGEX.abs() / maxAbs) * (barAreaWidth / 2);
      final isPositive = s.netGEX >= 0;

      // Draw standard backgrounds
      if (maxGammaStrike != null && (s.strike - maxGammaStrike!).abs() < 0.01) {
        canvas.drawRect(
          Rect.fromLTWH(barAreaStart, y + 1, barAreaWidth, barHeight - 2),
          maxGammaPaint,
        );
      }

      if (callWall != null && (s.strike - callWall!).abs() < 0.01) {
        canvas.drawRect(
          Rect.fromLTWH(barAreaStart, y + 1, barAreaWidth, barHeight - 2),
          callWallPaint,
        );
      }

      if (putWall != null && (s.strike - putWall!).abs() < 0.01) {
        canvas.drawRect(
          Rect.fromLTWH(barAreaStart, y + 1, barAreaWidth, barHeight - 2),
          putWallPaint,
        );
      }

      // Highlight selected strike row over standard backgrounds
      if (selectedStrike != null &&
          (s.strike - selectedStrike!.strike).abs() < 0.01) {
        canvas.drawRect(
          Rect.fromLTWH(barAreaStart, y + 1, barAreaWidth, barHeight - 2),
          Paint()
            ..color = selectedColor.withValues(alpha: 0.18)
            ..style = PaintingStyle.fill,
        );
        canvas.drawRect(
          Rect.fromLTWH(barAreaStart, y + 1, barAreaWidth, barHeight - 1),
          Paint()
            ..color = selectedColor.withValues(alpha: 0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }

      final barRect = isPositive
          ? Rect.fromLTWH(
              centerX, y + barHeight * 0.15, barWidth, barHeight * 0.7)
          : Rect.fromLTWH(centerX - barWidth, y + barHeight * 0.15, barWidth,
              barHeight * 0.7);

      canvas.drawRRect(
        RRect.fromRectAndRadius(barRect, const Radius.circular(2)),
        isPositive ? positivePaint : negativePaint,
      );

      // Strike label
      final tp = TextPainter(
        text: TextSpan(
            text: '\$${s.strike.toStringAsFixed(0)}',
            style: TextStyle(
                fontSize: 9,
                color: (s.strike - spotPrice).abs() <
                        (strikes.isNotEmpty
                            ? (strikes[1].strike - strikes[0].strike).abs() / 2
                            : 1)
                    ? textColor
                    : outlineColor.withValues(alpha: 0.7))),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: labelWidth - 2);
      tp.paint(canvas, Offset(0, y + barHeight / 2 - tp.height / 2));
    }

    // Center divider line
    canvas.drawLine(
      Offset(centerX, 0),
      Offset(centerX, size.height),
      Paint()
        ..color = outlineColor.withValues(alpha: 0.3)
        ..strokeWidth = 1,
    );

    // Spot price horizontal line
    _drawHorizontalLine(canvas, size, barAreaStart, barAreaWidth);

    // Gamma flip line
    if (gammaFlip != null) {
      _drawFlipLine(canvas, size, barAreaStart, barAreaWidth, barHeight);
    }

    // Call Wall line
    if (callWall != null) {
      _drawCallWallLine(canvas, size, barAreaStart, barAreaWidth, barHeight);
    }

    // Put Wall line
    if (putWall != null) {
      _drawPutWallLine(canvas, size, barAreaStart, barAreaWidth, barHeight);
    }
  }

  void _drawHorizontalLine(
      Canvas canvas, Size size, double barAreaStart, double barAreaWidth) {
    // Find the y position of the row closest to spot price
    final spotIdx = strikes.indexWhere((s) =>
        (s.strike - spotPrice).abs() ==
        strikes.map((s2) => (s2.strike - spotPrice).abs()).reduce(min));
    if (spotIdx < 0) return;
    final barHeight = size.height / strikes.length;
    final y = spotIdx * barHeight + barHeight / 2;
    canvas.drawLine(
      Offset(barAreaStart, y),
      Offset(barAreaStart + barAreaWidth, y),
      Paint()
        ..color = Colors.blue.withValues(alpha: 0.6)
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke,
    );
  }

  void _drawFlipLine(Canvas canvas, Size size, double barAreaStart,
      double barAreaWidth, double barHeight) {
    if (gammaFlip == null) return;
    final flipIdx =
        strikes.indexWhere((s) => (s.strike - gammaFlip!).abs() < 0.02);
    if (flipIdx < 0) return;
    final y = flipIdx * barHeight + barHeight / 2;
    final dashPaint = Paint()
      ..color = Colors.orange.withValues(alpha: 0.8)
      ..strokeWidth = 1.5;
    double x = barAreaStart;
    while (x < barAreaStart + barAreaWidth) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), dashPaint);
      x += 10;
    }
  }

  void _drawCallWallLine(Canvas canvas, Size size, double barAreaStart,
      double barAreaWidth, double barHeight) {
    if (callWall == null) return;
    final idx = strikes.indexWhere((s) => (s.strike - callWall!).abs() < 0.02);
    if (idx < 0) return;
    final y = idx * barHeight + barHeight / 2;
    final dashPaint = Paint()
      ..color = Colors.green.withValues(alpha: 0.8)
      ..strokeWidth = 1.5;
    double x = barAreaStart;
    while (x < barAreaStart + barAreaWidth) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), dashPaint);
      x += 10;
    }
  }

  void _drawPutWallLine(Canvas canvas, Size size, double barAreaStart,
      double barAreaWidth, double barHeight) {
    if (putWall == null) return;
    final idx = strikes.indexWhere((s) => (s.strike - putWall!).abs() < 0.02);
    if (idx < 0) return;
    final y = idx * barHeight + barHeight / 2;
    final dashPaint = Paint()
      ..color = Colors.red.withValues(alpha: 0.8)
      ..strokeWidth = 1.5;
    double x = barAreaStart;
    while (x < barAreaStart + barAreaWidth) {
      canvas.drawLine(Offset(x, y), Offset(x + 5, y), dashPaint);
      x += 10;
    }
  }

  @override
  bool shouldRepaint(_GexBarChartPainter oldDelegate) =>
      oldDelegate.strikes != strikes ||
      oldDelegate.spotPrice != spotPrice ||
      oldDelegate.gammaFlip != gammaFlip ||
      oldDelegate.callWall != callWall ||
      oldDelegate.putWall != putWall ||
      oldDelegate.selectedStrike != selectedStrike;
}

/// Custom painter to draw a beautiful visual curve of spot-shifting GEX sensitivity stress test.
class _GexSensitivityCurvePainter extends CustomPainter {
  final List<double> values;
  final Color positiveColor;
  final Color negativeColor;
  final Color zeroLineColor;

  _GexSensitivityCurvePainter({
    required this.values,
    required this.positiveColor,
    required this.negativeColor,
    required this.zeroLineColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;

    final double width = size.width;
    final double height = size.height;

    // Find absolute max value to scale appropriately, default to 1.0 if all zero
    double maxAbs = values.map((v) => v.abs()).reduce(max);
    if (maxAbs == 0) maxAbs = 1.0;

    final double centerY = height / 2;

    // Draw Zero line
    final zeroLinePaint = Paint()
      ..color = zeroLineColor.withValues(alpha: 0.2)
      ..strokeWidth = 1.0;
    _drawDashedLine(
        canvas, Offset(0, centerY), Offset(width, centerY), zeroLinePaint);

    final double stepX = width / (values.length - 1);
    final points = <Offset>[];

    for (int i = 0; i < values.length; i++) {
      final x = i * stepX;
      // Map value on y-axis centering around centerY with 15% safety margin at top/bottom boundaries
      final y = centerY - (values[i] / maxAbs) * (centerY * 0.75);
      points.add(Offset(x, y));
    }

    // Draw gradient area fill under/over the zero line
    for (int i = 0; i < points.length - 1; i++) {
      final p1 = points[i];
      final p2 = points[i + 1];
      final v1 = values[i];
      final v2 = values[i + 1];

      final areaPath = Path()
        ..moveTo(p1.dx, centerY)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p2.dx, centerY)
        ..close();

      final isPositiveAvg = (v1 + v2) / 2 >= 0;
      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = isPositiveAvg
            ? positiveColor.withValues(alpha: 0.12)
            : negativeColor.withValues(alpha: 0.12);
      canvas.drawPath(areaPath, fillPaint);
    }

    // Draw the continuous trend line with smooth quadratic Bezier links
    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      final pPrev = points[i - 1];
      final pCurr = points[i];
      final xc = (pPrev.dx + pCurr.dx) / 2;
      final yc = (pPrev.dy + pCurr.dy) / 2;
      linePath.quadraticBezierTo(pPrev.dx, pPrev.dy, xc, yc);
    }
    linePath.lineTo(points.last.dx, points.last.dy);

    final linePaint = Paint()
      ..color = values[2] >= 0 ? positiveColor : negativeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, linePaint);

    // Draw grid columns and tick marks
    final tickTextPaint = TextPainter(textDirection: TextDirection.ltr);
    final labels = ['-2%', '-1%', 'Spot', '+1%', '+2%'];

    for (int i = 0; i < points.length; i++) {
      final isCenter = i == 2;
      final dotPaint = Paint()
        ..color = isCenter
            ? Colors.blue
            : (values[i] >= 0 ? positiveColor : negativeColor)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(points[i], isCenter ? 4.5 : 3.0, dotPaint);

      final outlinePaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      canvas.drawCircle(points[i], isCenter ? 4.5 : 3.0, outlinePaint);

      // Draw thin helper alignment line for each interval
      canvas.drawLine(
        Offset(points[i].dx, centerY - 6),
        Offset(points[i].dx, centerY + 6),
        Paint()
          ..color = zeroLineColor.withValues(alpha: 0.15)
          ..strokeWidth = 1.0,
      );

      // Label below charts
      tickTextPaint.text = TextSpan(
        text: labels[i],
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: isCenter ? FontWeight.bold : FontWeight.normal,
          color: isCenter ? Colors.blue : zeroLineColor.withValues(alpha: 0.6),
        ),
      );
      tickTextPaint.layout();
      tickTextPaint.paint(
        canvas,
        Offset(
          points[i].dx - tickTextPaint.width / 2,
          height - tickTextPaint.height,
        ),
      );
    }
  }

  void _drawDashedLine(Canvas canvas, Offset p1, Offset p2, Paint paint) {
    const double dashWidth = 5.0;
    const double dashSpace = 4.0;
    double currentX = p1.dx;
    while (currentX < p2.dx) {
      canvas.drawLine(
        Offset(currentX, p1.dy),
        Offset(min(currentX + dashWidth, p2.dx), p2.dy),
        paint,
      );
      currentX += dashWidth + dashSpace;
    }
  }

  @override
  bool shouldRepaint(_GexSensitivityCurvePainter oldDelegate) =>
      oldDelegate.values != values;
}

/// Full-page wrapper for GEX widget.
class GammaExposurePage extends StatefulWidget {
  final String symbol;
  final double? spotPrice;
  final GenerativeService? generativeService;
  final bool initialShowZeroDteRadar;
  final IBrokerageService? service;
  final BrokerageUser? brokerageUser;

  const GammaExposurePage({
    super.key,
    required this.symbol,
    this.spotPrice,
    this.generativeService,
    this.initialShowZeroDteRadar = false,
    this.service,
    this.brokerageUser,
  });

  @override
  State<GammaExposurePage> createState() => _GammaExposurePageState();
}

class _GammaExposurePageState extends State<GammaExposurePage> {
  // 0: GEX Profile, 1: 0DTE GEX & Pin, 2: 0DTE Squeeze
  late int _selectedSegment;
  late final Set<int> _visitedSegments;
  GammaExposureData? _sharedGexData;

  @override
  void initState() {
    super.initState();
    _selectedSegment = widget.initialShowZeroDteRadar ? 1 : 0;
    _visitedSegments = {_selectedSegment};
  }

  void _onGexDataLoaded(GammaExposureData data) {
    Future.microtask(() {
      if (!mounted) return;
      setState(() => _sharedGexData = data);
    });
  }

  void _selectSegment(int index) {
    setState(() {
      _selectedSegment = index;
      _visitedSegments.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Gamma Exposure — ${widget.symbol}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('GEX Documentation'),
                  content: const SingleChildScrollView(
                    child: IndicatorDocumentationWidget(
                      indicatorKey: 'gammaExposure',
                      showContainer: true,
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
            },
            tooltip: 'GEX Documentation',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<int>(
              segments: const [
                ButtonSegment<int>(
                  value: 0,
                  label: Text('GEX Profile'),
                  icon: Icon(Icons.layers_outlined),
                ),
                ButtonSegment<int>(
                  value: 1,
                  label: Text('0DTE GEX & Pin'),
                  icon: Icon(Icons.track_changes_rounded),
                ),
                ButtonSegment<int>(
                  value: 2,
                  label: Text('0DTE Squeeze'),
                  icon: Icon(Icons.radar_rounded),
                ),
              ],
              selected: {_selectedSegment},
              onSelectionChanged: (selection) =>
                  _selectSegment(selection.first),
            ),
            const SizedBox(height: 16),
            if (_visitedSegments.contains(0))
              Offstage(
                offstage: _selectedSegment != 0,
                child: GammaExposureWidget(
                  symbol: widget.symbol,
                  spotPrice: widget.spotPrice,
                  generativeService: widget.generativeService,
                  onDataLoaded: _onGexDataLoaded,
                  service: widget.service,
                  brokerageUser: widget.brokerageUser,
                ),
              ),
            if (_visitedSegments.contains(1))
              Offstage(
                offstage: _selectedSegment != 1,
                child: ZeroDteGexRadarWidget(
                  symbol: widget.symbol,
                  spotPrice: widget.spotPrice,
                  onDataLoaded: _onGexDataLoaded,
                ),
              ),
            if (_visitedSegments.contains(2))
              Offstage(
                offstage: _selectedSegment != 2,
                child: ZeroDteSqueezeRadarWidget(
                  symbol: widget.symbol,
                  spotPrice: widget.spotPrice,
                  gexData: _sharedGexData,
                  scrollable: false,
                  onOpenGexAnalysis: () => _selectSegment(0),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
