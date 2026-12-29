import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/indicator_collinearity_service.dart';

class FactorCollinearityHeatmapWidget extends StatefulWidget {
  final IndicatorCollinearityResult? analysis;
  final Map<String, bool>? enabledIndicators;
  final Map<String, double>? indicatorWinRates;
  final String symbol;

  const FactorCollinearityHeatmapWidget({
    super.key,
    this.analysis,
    this.enabledIndicators,
    this.indicatorWinRates,
    this.symbol = 'SPY',
  });

  /// Opens the Signal Collinearity heatmap in a scrollable bottom sheet.
  static Future<void> showSheet(
    BuildContext context, {
    Map<String, bool>? enabledIndicators,
    String symbol = 'SPY',
    IndicatorCollinearityResult? analysis,
    Map<String, double>? indicatorWinRates,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          minChildSize: 0.45,
          maxChildSize: 0.95,
          builder: (_, scrollController) {
            return SingleChildScrollView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: FactorCollinearityHeatmapWidget(
                analysis: analysis,
                enabledIndicators: enabledIndicators,
                indicatorWinRates: indicatorWinRates,
                symbol: symbol,
              ),
            );
          },
        );
      },
    );
  }

  @override
  State<FactorCollinearityHeatmapWidget> createState() =>
      _FactorCollinearityHeatmapWidgetState();
}

class _FactorCollinearityHeatmapWidgetState
    extends State<FactorCollinearityHeatmapWidget> {
  IndicatorCluster? _selectedCluster;
  int? _selectedRow;
  int? _selectedCol;
  bool _isRefreshing = false;

  late IndicatorCollinearityResult _effectiveAnalysis;

  Future<void> _refreshLive() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    final live = await IndicatorCollinearityService.fetchForSymbol(
      widget.symbol,
    );
    if (!mounted) return;
    setState(() {
      _effectiveAnalysis = live;
      _selectedRow = null;
      _selectedCol = null;
      _isRefreshing = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _effectiveAnalysis =
        widget.analysis ?? IndicatorCollinearityService.defaultBaseline();
  }

  @override
  void didUpdateWidget(covariant FactorCollinearityHeatmapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.analysis != oldWidget.analysis) {
      _effectiveAnalysis =
          widget.analysis ?? IndicatorCollinearityService.defaultBaseline();
      _selectedRow = null;
      _selectedCol = null;
    }
  }

  Color _correlationColor(double r, ColorScheme colorScheme) {
    final absR = r.abs().clamp(0.0, 1.0);
    if (r >= 0) {
      return Color.lerp(
            colorScheme.surfaceContainerHighest,
            Colors.red.shade600,
            absR,
          ) ??
          colorScheme.surfaceContainerHighest;
    }
    return Color.lerp(
          colorScheme.surfaceContainerHighest,
          Colors.blue.shade600,
          absR,
        ) ??
        colorScheme.surfaceContainerHighest;
  }

  List<int> _visibleIndices() {
    final indices = <int>[];
    for (var i = 0; i < _effectiveAnalysis.keys.length; i++) {
      if (_selectedCluster == null ||
          _effectiveAnalysis.clusters[i] == _selectedCluster) {
        indices.add(i);
      }
    }
    return indices;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final visible = _visibleIndices();

    final selectedWarnings = widget.enabledIndicators != null
        ? IndicatorCollinearityService.detectSelectedCollinearity(
            widget.enabledIndicators!,
            _effectiveAnalysis,
          )
        : const <CollinearPair>[];

    final topOrthogonal = IndicatorCollinearityService.rankFactorsByAlpha(
      _effectiveAnalysis,
      indicatorWinRates: widget.indicatorWinRates,
    ).take(3).toList();

    return Semantics(
      container: true,
      label: 'Signal Collinearity and Alpha Redundancy Heatmap for '
          '${widget.symbol}. Overall redundancy '
          '${_effectiveAnalysis.overallRedundancyScore} percent.',
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.16),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.grid_on_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Signal Collinearity & VIF (${widget.symbol})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Redundancy ${_effectiveAnalysis.overallRedundancyScore}%',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Refresh live collinearity',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  icon: _isRefreshing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 18),
                  onPressed: _isRefreshing ? null : _refreshLive,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Pairwise Pearson correlation across 19 indicators grouped into 5 '
              'orthogonal clusters. Pairs above 0.80 inflate conviction without '
              'new information.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (selectedWarnings.isNotEmpty) ...[
              const SizedBox(height: 10),
              _buildWarningBanner(context, selectedWarnings),
            ],
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: const Text('All (19)'),
                      selected: _selectedCluster == null,
                      onSelected: (_) {
                        setState(() {
                          _selectedCluster = null;
                          _selectedRow = null;
                          _selectedCol = null;
                        });
                      },
                    ),
                  ),
                  ...IndicatorCluster.values.map((cluster) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(cluster.displayName),
                        selected: _selectedCluster == cluster,
                        onSelected: (_) {
                          setState(() {
                            _selectedCluster = cluster;
                            _selectedRow = null;
                            _selectedCol = null;
                          });
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 10),
            _buildLegendBar(context),
            const SizedBox(height: 8),
            _buildHeatmapGrid(context, visible),
            if (_selectedRow != null && _selectedCol != null) ...[
              const SizedBox(height: 10),
              _buildInspectorCard(context, _selectedRow!, _selectedCol!),
            ],
            if (topOrthogonal.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Most Orthogonal Factors',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: topOrthogonal.map((m) {
                  final winRate = widget.indicatorWinRates?[m.key];
                  final winSuffix = winRate != null
                      ? ' · ${(winRate * 100).round()}% Win'
                      : '';
                  return Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      '${m.label} (${m.cluster.displayName} · VIF ${m.vif.toStringAsFixed(1)}$winSuffix)',
                      style: const TextStyle(fontSize: 11),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildWarningBanner(
    BuildContext context,
    List<CollinearPair> warnings,
  ) {
    final theme = Theme.of(context);
    final top = warnings.first;
    return Semantics(
      container: true,
      label: 'Multicollinearity warning: ${warnings.length} selected indicator '
          'pair above 0.80 correlation. Top pair ${top.labelA} and '
          '${top.labelB} at ${top.correlation.toStringAsFixed(2)}.',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Colors.amber.shade700.withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: Colors.amber.shade800,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Multicollinearity Warning: ${warnings.length} active ${warnings.length == 1 ? 'pair exceeds' : 'pairs exceed'} '
                '|r| > 0.80 (e.g. ${top.labelA} & ${top.labelB}: '
                '${top.correlation.toStringAsFixed(2)}).',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: theme.brightness == Brightness.dark
                      ? Colors.amber.shade200
                      : Colors.amber.shade900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendBar(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Row(
      children: [
        Text(
          '-1.0 Inverse',
          style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Container(
            height: 8,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: LinearGradient(
                colors: [
                  Colors.blue.shade600,
                  colorScheme.surfaceContainerHighest,
                  Colors.red.shade600,
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          '+1.0 Redundant',
          style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildHeatmapGrid(BuildContext context, List<int> visible) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    const cellSize = 24.0;
    const labelWidth = 74.0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(width: labelWidth),
              ...visible.map((colIdx) {
                final shortName = _effectiveAnalysis.labels[colIdx];
                return SizedBox(
                  width: cellSize,
                  height: 36,
                  child: Center(
                    child: RotatedBox(
                      quarterTurns: 3,
                      child: Text(
                        shortName,
                        style: const TextStyle(fontSize: 8),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
          ...visible.map((rowIdx) {
            final rowLabel = _effectiveAnalysis.labels[rowIdx];
            return Row(
              children: [
                SizedBox(
                  width: labelWidth,
                  height: cellSize,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      rowLabel,
                      style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                ...visible.map((colIdx) {
                  final r = _effectiveAnalysis.matrix[rowIdx][colIdx];
                  final isSelected =
                      _selectedRow == rowIdx && _selectedCol == colIdx;
                  final bg = _correlationColor(r, colorScheme);
                  return Semantics(
                    button: true,
                    label: '$rowLabel vs ${_effectiveAnalysis.labels[colIdx]} '
                        'correlation ${r.toStringAsFixed(2)}',
                    child: GestureDetector(
                      onTap: () {
                        setState(() {
                          _selectedRow = rowIdx;
                          _selectedCol = colIdx;
                        });
                      },
                      child: Container(
                        width: cellSize,
                        height: cellSize,
                        margin: const EdgeInsets.all(0.5),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(3),
                          border: isSelected
                              ? Border.all(
                                  color: colorScheme.onSurface,
                                  width: 1.5,
                                )
                              : null,
                        ),
                        child: Center(
                          child: Text(
                            r.abs() >= 0.8 && rowIdx != colIdx ? '!' : '',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildInspectorCard(BuildContext context, int row, int col) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final labelA = _effectiveAnalysis.labels[row];
    final labelB = _effectiveAnalysis.labels[col];
    final clusterA = _effectiveAnalysis.clusters[row];
    final clusterB = _effectiveAnalysis.clusters[col];
    final r = _effectiveAnalysis.matrix[row][col];
    final metricA = _effectiveAnalysis.metrics[row];
    final isRedundant = row != col &&
        r.abs() > IndicatorCollinearityService.highCollinearityThreshold;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$labelA (${clusterA.displayName}) × $labelB (${clusterB.displayName})',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Pearson r: ${r.toStringAsFixed(2)} · '
            '$labelA VIF: ${metricA.vif.toStringAsFixed(2)} · '
            'Orthogonality: ${metricA.orthogonalityScore}/100'
            '${isRedundant ? ' · Redundant (>0.80)' : ''}',
            style: theme.textTheme.bodySmall?.copyWith(
              color:
                  isRedundant ? Colors.redAccent : colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
