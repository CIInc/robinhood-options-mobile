import 'dart:math' as math;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/pairs_trading_service.dart';
import 'package:robinhood_options_mobile/services/smart_order_router_service.dart';

/// Interactive monitor for cointegrated sector pairs and market-neutral
/// statistical arbitrage Z-score spread signals.
class PairsCointegrationMonitorWidget extends StatefulWidget {
  final List<PairsCointegrationResult>? initialResults;
  final bool isPaperMode;
  final bool isMarginAccount;
  final double? legNotionalUsd;

  /// Portfolio tickers held by the user; matching pairs are prioritized first.
  final Set<String> heldSymbols;

  /// Optional symbol to auto-select its best matching peer pair on mount.
  final String? initialSymbolFilter;

  /// Connected brokerage routing profiles used by SmartOrderRouterService to
  /// recommend the lowest-cost venue for the short leg.
  final List<BrokerRoutingProfile> brokerProfiles;

  /// Optional map of `pairId -> entryBeta` for open pairs to surface
  /// rolling β-drift rebalance warnings (`>= 15%` shift).
  final Map<String, double> entryHedgeRatioByPair;

  /// Optional override for fetching live cointegration metrics (used in tests).
  final Future<PairsCointegrationResult?> Function(
    String symbolA,
    String symbolB,
    int windowSize,
  )? liveFetcher;

  const PairsCointegrationMonitorWidget({
    super.key,
    this.initialResults,
    this.isPaperMode = true,
    this.isMarginAccount = false,
    this.legNotionalUsd,
    this.heldSymbols = const {},
    this.initialSymbolFilter,
    this.brokerProfiles = const [],
    this.entryHedgeRatioByPair = const {},
    this.liveFetcher,
  });

  @override
  State<PairsCointegrationMonitorWidget> createState() =>
      _PairsCointegrationMonitorWidgetState();
}

class _PairsCointegrationMonitorWidgetState
    extends State<PairsCointegrationMonitorWidget> {
  static const List<int> _windowOptions = [30, 60, 90, 120];
  static const List<int> _legASharePresets = [10, 50, 100];

  late List<PairsCointegrationResult> _results;
  int _selectedIndex = 0;
  int _windowSize = 60;
  int _legAShares = 50;
  int? _inspectedIndex;
  bool _isRefreshing = false;
  bool _isLiveData = false;
  bool _showBacktest = false;
  List<SectorPairPreset> _customPairs = const [];
  String? _statusMessage;

  Future<void> _loadSavedCustomPairs() async {
    try {
      final saved = await PairsTradingService.loadCustomPairs();
      if (!mounted || saved.isEmpty) return;
      setState(() => _customPairs = saved);
    } catch (_) {
      // Ignore storage errors in restricted environments.
    }
  }

  Future<void> _persistCustomPair(String symbolA, String symbolB) async {
    final normA = symbolA.trim().toUpperCase();
    final normB = symbolB.trim().toUpperCase();
    final preset = SectorPairPreset(
      symbolA: normA,
      symbolB: normB,
      sectorLabel: 'Custom',
    );
    final updated = [
      ..._customPairs.where((p) => p.pairId != preset.pairId),
      preset,
    ];
    setState(() => _customPairs = updated);
    try {
      await PairsTradingService.saveCustomPairs(updated);
    } catch (_) {}
  }

  List<PairsCointegrationResult> _prepareResults(
      List<PairsCointegrationResult> raw) {
    return PairsTradingService.prioritizeForHoldings(raw, widget.heldSymbols);
  }

  @override
  void initState() {
    super.initState();
    _results = _prepareResults(
      widget.initialResults ??
          PairsTradingService.evaluateDemoPairs(windowSize: _windowSize),
    );
    if (widget.initialSymbolFilter != null &&
        widget.initialSymbolFilter!.trim().isNotEmpty) {
      final peer = PairsTradingService.findPeerResult(
        widget.initialSymbolFilter!,
        _results,
      );
      if (peer != null) {
        final idx = _results.indexWhere((r) => r.pairId == peer.pairId);
        if (idx >= 0) _selectedIndex = idx;
      }
    }
    _loadSavedCustomPairs();
  }

  @override
  void didUpdateWidget(covariant PairsCointegrationMonitorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialResults != oldWidget.initialResults) {
      _results = widget.initialResults ??
          PairsTradingService.evaluateDemoPairs(windowSize: _windowSize);
      if (_selectedIndex >= _results.length) {
        _selectedIndex = 0;
      }
      _inspectedIndex = null;
    }
  }

  Future<PairsCointegrationResult?> _fetchLivePair(
    String symbolA,
    String symbolB,
    int windowSize,
  ) async {
    if (widget.liveFetcher != null) {
      return widget.liveFetcher!(symbolA, symbolB, windowSize);
    }
    final callable = FirebaseFunctions.instance.httpsCallable(
      'analyzePairsCointegration',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 20)),
    );
    final response = await callable.call<Map<dynamic, dynamic>>({
      'symbolA': symbolA,
      'symbolB': symbolB,
      'windowSize': windowSize,
    });
    final data = Map<String, dynamic>.from(response.data);
    return PairsCointegrationResult.fromJson(data);
  }

  Future<void> _refreshActivePair({String? customA, String? customB}) async {
    if (_isRefreshing || _results.isEmpty) return;
    final active = _results[_selectedIndex.clamp(0, _results.length - 1)];
    final symbolA = (customA ?? active.symbolA).trim().toUpperCase();
    final symbolB = (customB ?? active.symbolB).trim().toUpperCase();

    setState(() {
      _isRefreshing = true;
      _statusMessage = null;
    });

    try {
      final fetched = await _fetchLivePair(symbolA, symbolB, _windowSize);
      if (!mounted) return;
      if (fetched == null) {
        setState(() {
          _statusMessage = 'Insufficient live data for $symbolA/$symbolB.';
          _isRefreshing = false;
        });
        return;
      }
      final existingIdx = _results.indexWhere(
        (r) => r.pairId == fetched.pairId,
      );
      setState(() {
        if (existingIdx >= 0) {
          _results = List<PairsCointegrationResult>.from(_results)
            ..[existingIdx] = fetched;
          _selectedIndex = existingIdx;
        } else {
          _results = List<PairsCointegrationResult>.from(_results)
            ..add(fetched);
          _selectedIndex = _results.length - 1;
        }
        _inspectedIndex = null;
        _isLiveData = true;
        _statusMessage = 'Updated $symbolA/$symbolB (${_windowSize}d live).';
        _isRefreshing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Live fetch unavailable; showing Demo data.';
        _isRefreshing = false;
      });
    }
  }

  void _changeWindowSize(int nextWindow) {
    if (_windowSize == nextWindow) return;
    setState(() {
      _windowSize = nextWindow;
      _inspectedIndex = null;
      if (widget.initialResults == null && !_isLiveData) {
        _results =
            PairsTradingService.evaluateDemoPairs(windowSize: nextWindow);
      }
    });
    if (_isLiveData) {
      _refreshActivePair();
    }
  }

  Future<void> _showCustomPairDialog(BuildContext context) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _CustomPairDialog(),
    );

    if (result != null && mounted) {
      final (legA, legB) = result;
      await _persistCustomPair(legA, legB);
      await _refreshActivePair(
        customA: legA,
        customB: legB,
      );
    }
  }

  Color _signalColor(BuildContext context, PairsSignal signal) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (signal) {
      case PairsSignal.longSpread:
        return isDark ? Colors.green.shade400 : Colors.green.shade600;
      case PairsSignal.shortSpread:
        return isDark ? Colors.orange.shade400 : Colors.orange.shade700;
      case PairsSignal.unwindMeanReversion:
        return scheme.primary;
      case PairsSignal.stopLossDivergence:
        return scheme.error;
      case PairsSignal.neutral:
        return scheme.outline;
    }
  }

  void _showStagePairSheet(
    BuildContext context,
    PairsCointegrationResult active,
    PairsExecutionGuardResult guard,
    int legBShares,
    double borrowFeeApr,
  ) {
    final isShortA = active.signal == PairsSignal.shortSpread;
    final legASide = isShortA ? 'Short' : 'Long';
    final legBSide = isShortA ? 'Long' : 'Short';
    final shortSymbol = isShortA ? active.symbolA : active.symbolB;
    final notional = widget.legNotionalUsd ?? 2500.0;
    final sorDecision = widget.brokerProfiles.isNotEmpty
        ? SmartOrderRouterService.recommendShortLegBroker(
            symbol: shortSymbol,
            notionalValue: notional,
            brokers: widget.brokerProfiles,
          )
        : null;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;
        bool showBalances = false;
        try {
          showBalances = Provider.of<AccountStore>(ctx).showBalances;
        } catch (_) {
          showBalances = false;
        }
        final notionalLabel = showBalances
            ? '\$${notional.toStringAsFixed(0)}/leg'
            : '\$••••/leg';
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stage Dual-Leg Pair: ${active.pairId}',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  '${active.signal.label} · Z = '
                  '${active.zScore >= 0 ? "+" : ""}'
                  '${active.zScore.toStringAsFixed(2)}σ · $notionalLabel',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color:
                        scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Leg A: $legASide $_legAShares ${active.symbolA}',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Leg B: $legBSide $legBShares ${active.symbolB} '
                        '(β = ${active.hedgeRatio.toStringAsFixed(2)})',
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Est. short borrow ($shortSymbol): '
                        '${borrowFeeApr.toStringAsFixed(2)}% APR'
                        '${sorDecision?.recommended != null ? " · Best venue: ${sorDecision!.recommended!.profile.brokerLabel}" : ""}',
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  guard.reason,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: guard.allowed
                        ? Colors.green.shade700
                        : scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Close'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: guard.allowed
                            ? () {
                                Navigator.of(ctx).pop();
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      widget.isPaperMode
                                          ? 'Staged ${active.pairId} in Paper '
                                              'simulation (atomic dual-leg).'
                                          : 'Pre-flight check passed for '
                                              '${active.pairId}. Review in '
                                              'Automated Trading.',
                                    ),
                                  ),
                                );
                              }
                            : null,
                        child: Text(
                          widget.isPaperMode ? 'Stage Paper' : 'Queue Review',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showInfoDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pairs Cointegration (StatArb)'),
        content: const Text(
          'Runs a rolling Engle-Granger regression (A = α + β·B) and '
          'Augmented Dickey-Fuller (ADF) stationarity test on the spread '
          'residual S_t.\n\n'
          '• Entry: |Z| ≥ 2.0σ (Long/Short Spread)\n'
          '• Unwind: |Z| ≤ 0.25σ (mean reversion)\n'
          '• Stop-Loss: |Z| ≥ 3.5σ (divergence abort)\n\n'
          'Live short legs require an enabled margin account, borrow '
          'availability, and fee rates within your configured APR cap.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _updateInspection(Offset localPosition, double chartWidth, int len) {
    if (len < 2 || chartWidth <= 0) return;
    final plotWidth = math.max(1.0, chartWidth - _ZScoreSpreadPainter.labelPad);
    final fraction = (localPosition.dx / plotWidth).clamp(0.0, 1.0);
    final idx = (fraction * (len - 1)).round().clamp(0, len - 1);
    if (idx != _inspectedIndex) {
      setState(() => _inspectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    bool showBalances = false;
    try {
      showBalances = Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
      showBalances = false;
    }

    if (_results.isEmpty) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No cointegrated sector pairs available.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      );
    }

    final active = _results[_selectedIndex.clamp(0, _results.length - 1)];
    final preset = PairsTradingService.defaultPairs
        .cast<SectorPairPreset?>()
        .firstWhere((p) => p?.pairId == active.pairId, orElse: () => null);
    final borrowFeeApr = preset?.typicalBorrowFeeApr ?? 0.5;
    final guard = PairsTradingService.validatePairsEntry(
      result: active,
      isPaperMode: widget.isPaperMode,
      isMarginAccount: widget.isMarginAccount,
      shortLegBorrowAvailable: true,
      borrowFeeAprPercent: borrowFeeApr,
    );
    final entryBeta = widget.entryHedgeRatioByPair[active.pairId];
    final betaDrift = entryBeta != null
        ? PairsTradingService.evaluateBetaDrift(
            pairId: active.pairId,
            entryBeta: entryBeta,
            currentBeta: active.hedgeRatio,
            legAShares: _legAShares,
          )
        : null;
    final sigColor = _signalColor(context, active.signal);
    final notionalText = widget.legNotionalUsd == null
        ? null
        : (showBalances
            ? '\$${widget.legNotionalUsd!.toStringAsFixed(0)}/leg'
            : '\$••••/leg');
    final legBShares = PairsTradingService.computeHedgeLegBShares(
      _legAShares,
      active.hedgeRatio,
    );
    final isActionableEntry = active.signal == PairsSignal.longSpread ||
        active.signal == PairsSignal.shortSpread;
    final legADir = active.signal == PairsSignal.shortSpread ? 'Short' : 'Long';
    final legBDir = legADir == 'Long' ? 'Short' : 'Long';
    final sizingText = isActionableEntry
        ? '$legADir $_legAShares ${active.symbolA}  /  '
            '$legBDir $legBShares ${active.symbolB} '
            '(β = ${active.hedgeRatio.toStringAsFixed(2)})'
        : 'Ratio: $_legAShares ${active.symbolA} : '
            '$legBShares ${active.symbolB} '
            '(β = ${active.hedgeRatio.toStringAsFixed(2)})';
    final inspectedZ = (_inspectedIndex != null &&
            _inspectedIndex! < active.zScoreSeries.length)
        ? active.zScoreSeries[_inspectedIndex!]
        : null;

    final semanticsSummary =
        '${active.pairId} pair, ${active.isCointegrated ? "cointegrated" : "not cointegrated"}, '
        'Z-score ${active.zScore.toStringAsFixed(2)}, '
        'signal ${active.signal.label}, '
        'hedge ratio ${active.hedgeRatio.toStringAsFixed(2)}, '
        'ADF t-stat ${active.adfTStat.toStringAsFixed(2)}, '
        '${guard.reason}';

    return Semantics(
      container: true,
      label: semanticsSummary,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.compare_arrows_rounded,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Pairs Monitor',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      _isLiveData ? 'Live' : 'Demo',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: _isLiveData
                            ? (isDark
                                ? Colors.green.shade300
                                : Colors.green.shade700)
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: _isRefreshing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    tooltip: 'Refresh Live Cointegration',
                    visualDensity: VisualDensity.compact,
                    onPressed: _isRefreshing ? null : _refreshActivePair,
                  ),
                  IconButton(
                    icon: const Icon(Icons.info_outline, size: 18),
                    tooltip: 'About Pairs Cointegration',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showInfoDialog(context),
                  ),
                ],
              ),
              if (_statusMessage != null) ...[
                const SizedBox(height: 2),
                Text(
                  _statusMessage!,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ...List.generate(_results.length, (i) {
                    final item = _results[i];
                    final selected = i == _selectedIndex;
                    final dotColor = _signalColor(context, item.signal);
                    return ChoiceChip(
                      selected: selected,
                      showCheckmark: false,
                      onSelected: (_) => setState(() {
                        _selectedIndex = i;
                        _inspectedIndex = null;
                      }),
                      visualDensity: VisualDensity.compact,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            item.pairId,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 14),
                    label: Text(
                      'Custom',
                      style: theme.textTheme.labelSmall,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showCustomPairDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  _LegendDot(
                    color: _signalColor(context, PairsSignal.longSpread),
                    label: 'Long',
                  ),
                  _LegendDot(
                    color: _signalColor(context, PairsSignal.shortSpread),
                    label: 'Short',
                  ),
                  _LegendDot(
                    color: _signalColor(
                      context,
                      PairsSignal.unwindMeanReversion,
                    ),
                    label: 'Unwind',
                  ),
                  _LegendDot(
                    color: _signalColor(
                      context,
                      PairsSignal.stopLossDivergence,
                    ),
                    label: 'Stop',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Window:',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  ..._windowOptions.map((w) {
                    final selected = _windowSize == w;
                    return ChoiceChip(
                      selected: selected,
                      onSelected: (_) => _changeWindowSize(w),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      label: Text(
                        '${w}d',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                    );
                  }),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: sigColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: sigColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      active.signal.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: sigColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    'Z = ${active.zScore >= 0 ? "+" : ""}'
                    '${active.zScore.toStringAsFixed(2)}σ',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: sigColor,
                    ),
                  ),
                  if (notionalText != null)
                    Text(
                      notionalText,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                inspectedZ != null
                    ? 'Bar ${_inspectedIndex! + 1}/${active.zScoreSeries.length}: '
                        'Z = ${inspectedZ >= 0 ? "+" : ""}'
                        '${inspectedZ.toStringAsFixed(2)}σ (tap bar again to clear)'
                    : active.legInstruction,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (active.zScoreSeries.length >= 2)
                LayoutBuilder(
                  builder: (ctx, constraints) => GestureDetector(
                    onTapUp: (d) {
                      final len = active.zScoreSeries.length;
                      if (len < 2 || constraints.maxWidth <= 0) return;
                      final plotWidth = math.max(
                        1.0,
                        constraints.maxWidth - _ZScoreSpreadPainter.labelPad,
                      );
                      final fraction =
                          (d.localPosition.dx / plotWidth).clamp(0.0, 1.0);
                      final idx =
                          (fraction * (len - 1)).round().clamp(0, len - 1);
                      setState(() {
                        _inspectedIndex = _inspectedIndex == idx ? null : idx;
                      });
                    },
                    onHorizontalDragUpdate: (d) => _updateInspection(
                      d.localPosition,
                      constraints.maxWidth,
                      active.zScoreSeries.length,
                    ),
                    child: SizedBox(
                      height: 92,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _ZScoreSpreadPainter(
                          series: active.zScoreSeries,
                          inspectedIndex: _inspectedIndex,
                          lineColor: scheme.primary,
                          entryColor: Colors.orange.shade600,
                          stopColor: scheme.error,
                          meanColor: scheme.outline,
                          labelColor: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  _MetricChip(
                    label: 'Hedge β',
                    value: active.hedgeRatio.toStringAsFixed(2),
                  ),
                  _MetricChip(
                    label: 'ADF τ-stat',
                    value: '${active.adfTStat.toStringAsFixed(2)} '
                        '(${active.significanceLabel})',
                    valueColor: active.isCointegrated
                        ? (isDark
                            ? Colors.green.shade400
                            : Colors.green.shade700)
                        : scheme.error,
                  ),
                  _MetricChip(
                    label: 'Half-Life',
                    value: active.halfLifeDays == null
                        ? '—'
                        : '${active.halfLifeDays!.toStringAsFixed(1)}d',
                  ),
                  _MetricChip(
                    label: 'Corr (r)',
                    value: active.correlation.toStringAsFixed(2),
                  ),
                  _MetricChip(
                    label: 'Borrow Fee',
                    value: '${borrowFeeApr.toStringAsFixed(2)}% APR',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Hedge Sizing:',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        ..._legASharePresets.map((qty) {
                          final selected = _legAShares == qty;
                          return ChoiceChip(
                            selected: selected,
                            onSelected: (_) =>
                                setState(() => _legAShares = qty),
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            labelPadding:
                                const EdgeInsets.symmetric(horizontal: 6),
                            label: Text(
                              '$qty sh',
                              style: theme.textTheme.labelSmall,
                            ),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      sizingText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: () =>
                        setState(() => _showBacktest = !_showBacktest),
                    icon: Icon(
                      _showBacktest
                          ? Icons.show_chart_rounded
                          : Icons.history_rounded,
                      size: 16,
                    ),
                    label: Text(_showBacktest ? 'Hide Backtest' : 'Backtest'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _showStagePairSheet(
                      context,
                      active,
                      guard,
                      legBShares,
                      borrowFeeApr,
                    ),
                    icon: const Icon(Icons.layers_outlined, size: 16),
                    label: const Text('Stage Pair'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ],
              ),
              if (_showBacktest) ...[
                const SizedBox(height: 10),
                _PairsBacktestSummary(
                  result: PairsTradingService.runDemoBacktest(
                    active.symbolA,
                    active.symbolB,
                    windowSize: _windowSize,
                  ),
                ),
              ],
              if (betaDrift != null && betaDrift.requiresRebalance) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'β Drift Alert: ${betaDrift.driftPercent >= 0 ? "+" : ""}'
                    '${betaDrift.driftPercent.toStringAsFixed(1)}% '
                    '(${betaDrift.entryBeta.toStringAsFixed(2)} → '
                    '${betaDrift.currentBeta.toStringAsFixed(2)}). '
                    'Resize Leg B: ${betaDrift.entryLegBShares} → '
                    '${betaDrift.currentLegBShares} sh.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isDark
                          ? Colors.orange.shade200
                          : Colors.orange.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: guard.allowed
                      ? Colors.green.withValues(alpha: 0.08)
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      guard.allowed
                          ? Icons.verified_user_outlined
                          : Icons.shield_outlined,
                      size: 16,
                      color: guard.allowed
                          ? (isDark
                              ? Colors.green.shade300
                              : Colors.green.shade700)
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        guard.reason,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: guard.allowed
                              ? (isDark
                                  ? Colors.green.shade200
                                  : Colors.green.shade800)
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PairsBacktestSummary extends StatelessWidget {
  final PairsBacktestResult? result;

  const _PairsBacktestSummary({required this.result});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = result;
    if (r == null) {
      return Text(
        'Insufficient history for rolling backtest.',
        style: theme.textTheme.bodySmall,
      );
    }
    final retColor =
        r.totalReturnPercent >= 0 ? Colors.green.shade700 : scheme.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Rolling ${r.windowSize}d StatArb Backtest (Demo)',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _MetricChip(
                label: 'Return',
                value: '${r.totalReturnPercent >= 0 ? "+" : ""}'
                    '${r.totalReturnPercent.toStringAsFixed(1)}%',
                valueColor: retColor,
              ),
              _MetricChip(
                label: 'Win Rate',
                value: '${(r.winRate * 100).toStringAsFixed(0)}%',
              ),
              _MetricChip(
                label: 'Trades',
                value: '${r.tradeCount}',
              ),
              _MetricChip(
                label: 'Max DD',
                value: '${r.maxDrawdownPercent.toStringAsFixed(1)}%',
              ),
              _MetricChip(
                label: 'Sharpe',
                value: r.sharpeRatio.toStringAsFixed(2),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontSize: 10,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _MetricChip extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _MetricChip({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 76),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _ZScoreSpreadPainter extends CustomPainter {
  static const double labelPad = 42.0;

  final List<double> series;
  final int? inspectedIndex;
  final Color lineColor;
  final Color entryColor;
  final Color stopColor;
  final Color meanColor;
  final Color labelColor;

  const _ZScoreSpreadPainter({
    required this.series,
    this.inspectedIndex,
    required this.lineColor,
    required this.entryColor,
    required this.stopColor,
    required this.meanColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2 || size.width <= labelPad || size.height <= 0) return;

    final plotWidth = size.width - labelPad;
    const minZ = -4.0;
    const maxZ = 4.0;
    double yForZ(double z) {
      final clamped = z.clamp(minZ, maxZ);
      return size.height * (1.0 - (clamped - minZ) / (maxZ - minZ));
    }

    void drawBand(double z, Color color, String text, {bool dashed = true}) {
      final y = yForZ(z);
      final paint = Paint()
        ..color = color.withValues(alpha: dashed ? 0.45 : 0.35)
        ..strokeWidth = 1.0;
      if (!dashed) {
        canvas.drawLine(Offset(0, y), Offset(plotWidth, y), paint);
      } else {
        const dashW = 5.0;
        const gapW = 4.0;
        double x = 0;
        while (x < plotWidth) {
          canvas.drawLine(
            Offset(x, y),
            Offset(math.min(plotWidth, x + dashW), y),
            paint,
          );
          x += dashW + gapW;
        }
      }

      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: labelColor,
            fontSize: 9,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          plotWidth + 8,
          (y - tp.height / 2)
              .clamp(0.0, math.max(0.0, size.height - tp.height)),
        ),
      );
    }

    drawBand(3.5, stopColor, '+3.5σ');
    drawBand(2.0, entryColor, '+2.0σ');
    drawBand(0.0, meanColor, '0', dashed: false);
    drawBand(-2.0, entryColor, '-2.0σ');
    drawBand(-3.5, stopColor, '-3.5σ');

    final path = Path();
    for (var i = 0; i < series.length; i++) {
      final x = plotWidth * (i / (series.length - 1));
      final y = yForZ(series[i]);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final lastX = plotWidth;
    final lastY = yForZ(series.last);
    canvas.drawCircle(
      Offset(lastX, lastY),
      3.5,
      Paint()..color = lineColor,
    );

    if (inspectedIndex != null &&
        inspectedIndex! >= 0 &&
        inspectedIndex! < series.length) {
      final ix = plotWidth * (inspectedIndex! / (series.length - 1));
      final iy = yForZ(series[inspectedIndex!]);
      canvas.drawLine(
        Offset(ix, 0),
        Offset(ix, size.height),
        Paint()
          ..color = labelColor.withValues(alpha: 0.5)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        Offset(ix, iy),
        4.5,
        Paint()..color = entryColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ZScoreSpreadPainter oldDelegate) {
    return oldDelegate.series != series ||
        oldDelegate.inspectedIndex != inspectedIndex ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.entryColor != entryColor ||
        oldDelegate.stopColor != stopColor ||
        oldDelegate.labelColor != labelColor;
  }
}

/// Stateful wrapper so [TextEditingController]s are disposed only after the
/// dialog exit animation completes and its [TextFormField]s unmount.
class _CustomPairDialog extends StatefulWidget {
  const _CustomPairDialog();

  @override
  State<_CustomPairDialog> createState() => _CustomPairDialogState();
}

class _CustomPairDialogState extends State<_CustomPairDialog> {
  final _controllerA = TextEditingController();
  final _controllerB = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  static final _tickerRegex = RegExp(r'^[A-Za-z.-]{1,10}$');

  @override
  void dispose() {
    _controllerA.dispose();
    _controllerB.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Custom Pair'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _controllerA,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Leg A Ticker',
                hintText: 'e.g. QQQ',
              ),
              validator: (v) {
                final val = (v ?? '').trim();
                if (!_tickerRegex.hasMatch(val)) return 'Invalid ticker';
                return null;
              },
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _controllerB,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Leg B Ticker',
                hintText: 'e.g. SPY',
              ),
              validator: (v) {
                final val = (v ?? '').trim();
                if (!_tickerRegex.hasMatch(val)) return 'Invalid ticker';
                if (val.toUpperCase() ==
                    _controllerA.text.trim().toUpperCase()) {
                  return 'Tickers must differ';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(
                (_controllerA.text, _controllerB.text),
              );
            }
          },
          child: const Text('Analyze'),
        ),
      ],
    );
  }
}
