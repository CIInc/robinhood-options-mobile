import 'dart:math' as math;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/pairs_trading_service.dart';

/// Interactive monitor for cointegrated sector pairs and market-neutral
/// statistical arbitrage Z-score spread signals.
class PairsCointegrationMonitorWidget extends StatefulWidget {
  final List<PairsCointegrationResult>? initialResults;
  final bool isPaperMode;
  final bool isMarginAccount;
  final double? legNotionalUsd;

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
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _results = widget.initialResults ??
        PairsTradingService.evaluateDemoPairs(windowSize: _windowSize);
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
    final controllerA = TextEditingController();
    final controllerB = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final tickerRegex = RegExp(r'^[A-Za-z.-]{1,10}$');

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Custom Pair'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: controllerA,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Leg A Ticker',
                  hintText: 'e.g. QQQ',
                ),
                validator: (v) {
                  final val = (v ?? '').trim();
                  if (!tickerRegex.hasMatch(val)) return 'Invalid ticker';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: controllerB,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Leg B Ticker',
                  hintText: 'e.g. SPY',
                ),
                validator: (v) {
                  final val = (v ?? '').trim();
                  if (!tickerRegex.hasMatch(val)) return 'Invalid ticker';
                  if (val.toUpperCase() ==
                      controllerA.text.trim().toUpperCase()) {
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
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(ctx).pop(true);
              }
            },
            child: const Text('Analyze'),
          ),
        ],
      ),
    );

    if (submitted == true && mounted) {
      await _refreshActivePair(
        customA: controllerA.text,
        customB: controllerB.text,
      );
    }
    controllerA.dispose();
    controllerB.dispose();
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
    final showBalances = context.watch<AccountStore?>()?.showBalances ?? true;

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
    final legADir = active.signal == PairsSignal.shortSpread ? 'Short' : 'Long';
    final legBDir = legADir == 'Long' ? 'Short' : 'Long';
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
                      onSelected: (_) => setState(() {
                        _selectedIndex = i;
                        _inspectedIndex = null;
                      }),
                      visualDensity: VisualDensity.compact,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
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
                        '${inspectedZ.toStringAsFixed(2)}σ (tap chart to clear)'
                    : active.legInstruction,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (active.zScoreSeries.length >= 2)
                LayoutBuilder(
                  builder: (ctx, constraints) => GestureDetector(
                    onTapDown: (d) => _updateInspection(
                      d.localPosition,
                      constraints.maxWidth,
                      active.zScoreSeries.length,
                    ),
                    onHorizontalDragUpdate: (d) => _updateInspection(
                      d.localPosition,
                      constraints.maxWidth,
                      active.zScoreSeries.length,
                    ),
                    onTap: () {
                      if (_inspectedIndex != null) {
                        setState(() => _inspectedIndex = null);
                      }
                    },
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
                      '$legADir $_legAShares ${active.symbolA}  /  '
                      '$legBDir $legBShares ${active.symbolB} '
                      '(β = ${active.hedgeRatio.toStringAsFixed(2)})',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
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
