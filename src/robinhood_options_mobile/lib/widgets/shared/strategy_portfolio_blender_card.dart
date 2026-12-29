import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/strategy_portfolio_blender_service.dart';

/// Interactive multi-strategy backtest combiner with weight sliders, overlaid
/// blended vs. individual equity curves, risk-adjusted metrics, diversification
/// delta vs. individual strategies, and pairwise return correlation matrix.
class StrategyPortfolioBlenderCard extends StatefulWidget {
  final List<StrategyEquitySeries>? strategies;
  final bool isDemoData;

  const StrategyPortfolioBlenderCard({
    super.key,
    this.strategies,
    this.isDemoData = false,
  });

  @override
  State<StrategyPortfolioBlenderCard> createState() =>
      _StrategyPortfolioBlenderCardState();
}

class _StrategyPortfolioBlenderCardState
    extends State<StrategyPortfolioBlenderCard> {
  static const List<Color> _palette = [
    Colors.teal,
    Colors.amber,
    Colors.deepPurpleAccent,
    Colors.pinkAccent,
    Colors.cyan,
  ];

  late List<StrategyEquitySeries> _available;
  late Set<String> _selectedIds;
  late Map<String, double> _weights;
  bool _usingDemo = false;
  bool _forceDemo = false;
  int? _inspectedIndex;

  List<StrategyEquitySeries> _validSavedStrategies() {
    final provided = widget.strategies;
    if (provided == null) return const [];
    return provided.where((s) => s.points.length >= 2).toList(growable: false);
  }

  bool get _hasSavedStrategies =>
      _validSavedStrategies().length >= 2 && !widget.isDemoData;

  @override
  void initState() {
    super.initState();
    _initStrategies();
  }

  bool _sameStrategyIds(
    List<StrategyEquitySeries>? a,
    List<StrategyEquitySeries>? b,
  ) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(covariant StrategyPortfolioBlenderCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameStrategyIds(widget.strategies, oldWidget.strategies) ||
        widget.isDemoData != oldWidget.isDemoData) {
      _initStrategies();
    }
  }

  void _initStrategies() {
    final valid = _validSavedStrategies();
    if (!_forceDemo && valid.length >= 2) {
      _available = valid;
      _usingDemo = widget.isDemoData;
    } else {
      _available = StrategyPortfolioBlenderService.demoStrategies();
      _usingDemo = true;
    }
    _selectedIds = _available.take(3).map((s) => s.id).toSet();
    _weights = {for (final s in _available) s.id: 1.0};
    _inspectedIndex = null;
  }

  void _toggleDemoPreview() {
    setState(() {
      _forceDemo = !_forceDemo;
      _initStrategies();
    });
  }

  void _resetEqualWeights() {
    setState(() {
      _weights = {for (final s in _available) s.id: 1.0};
    });
  }

  void _updateInspection(Offset pos, double width, int len) {
    if (len < 2 || width <= 0) return;
    final plotW = math.max(1.0, width - _BlendedEquityPainter.labelPad);
    final fraction = (pos.dx / plotW).clamp(0.0, 1.0);
    final idx = (fraction * (len - 1)).round().clamp(0, len - 1);
    if (idx != _inspectedIndex) {
      setState(() => _inspectedIndex = idx);
    }
  }

  String _formatDate(DateTime d) {
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${m[d.month - 1]} ${d.day}';
  }

  void _showInfoDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Strategy Portfolio Blender'),
        content: const Text(
          'Combines 2 or more saved backtest equity curves strictly over '
          'their overlapping UTC date intersection, rebalanced daily with '
          'your normalized allocation weights.\n\n'
          '• Sharpe & Sortino assume a 0% risk-free rate (annualized ×√252).\n'
          '• Diversification chips compare Blended Max DD vs. average '
          'individual Max DD and Blended Sharpe vs. best individual Sharpe.\n'
          '• Warnings appear when overlapping history is under 30 days or '
          'when pairwise return correlation reaches r ≥ 0.75.\n\n'
          'All calculations run on-device. Metrics are descriptive historical '
          'analytics, not investment advice.',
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final selected =
        _available.where((s) => _selectedIds.contains(s.id)).toList();
    final blended = StrategyPortfolioBlenderService.blend(
      strategies: selected,
      rawWeights: _weights,
    );
    final inspectedIdx = (_inspectedIndex != null &&
            blended != null &&
            _inspectedIndex! < blended.blendedCurve.length)
        ? _inspectedIndex
        : null;

    final semanticsLabel = blended == null
        ? 'Strategy Portfolio Blender. Select at least 2 overlapping strategies.'
        : 'Strategy Portfolio Blender, ${selected.length} strategies, '
            'overlap ${blended.overlapDays} days, '
            'total return ${blended.totalReturnPercent.toStringAsFixed(1)}%, '
            'max drawdown ${blended.maxDrawdownPercent.toStringAsFixed(1)}%, '
            'Sharpe ${blended.sharpeRatio.toStringAsFixed(2)}.';

    return Semantics(
      container: true,
      label: semanticsLabel,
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
                  Icon(Icons.auto_graph_rounded,
                      size: 18, color: scheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Strategy Blender',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_hasSavedStrategies)
                    ActionChip(
                      label: Text(
                        _forceDemo ? 'Back to Saved' : 'Demo',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                      onPressed: _toggleDemoPreview,
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _usingDemo ? 'Demo' : 'Saved',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.info_outline, size: 18),
                    tooltip: 'About Strategy Blender',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showInfoDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ...List.generate(_available.length, (i) {
                    final s = _available[i];
                    final isSelected = _selectedIds.contains(s.id);
                    final color = _palette[i % _palette.length];
                    return FilterChip(
                      selected: isSelected,
                      visualDensity: VisualDensity.compact,
                      avatar: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      label: Text(
                        s.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      onSelected: (next) {
                        if (!next && _selectedIds.length <= 2) return;
                        setState(() {
                          if (next) {
                            _selectedIds.add(s.id);
                          } else {
                            _selectedIds.remove(s.id);
                          }
                          _inspectedIndex = null;
                        });
                      },
                    );
                  }),
                  ActionChip(
                    label: Text(
                      'Equal Weight',
                      style: theme.textTheme.labelSmall,
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: _resetEqualWeights,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (blended == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select at least 2 strategies with overlapping dates '
                        'to blend equity curves.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      if (_hasSavedStrategies) ...[
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _toggleDemoPreview,
                          icon: const Icon(Icons.auto_graph_rounded, size: 16),
                          label: const Text('Preview Demo Curves'),
                        ),
                      ],
                    ],
                  ),
                )
              else ...[
                // Weight sliders
                for (var i = 0; i < selected.length; i++)
                  Builder(
                    builder: (context) {
                      final s = selected[i];
                      final norm = blended.normalizedWeights[s.id] ?? 0.0;
                      final pct = (norm * 100.0).toStringAsFixed(0);
                      final raw = (_weights[s.id] ?? 1.0).clamp(0.0, 5.0);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  s.label,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '$pct%',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ),
                          SliderTheme(
                            data: SliderTheme.of(context).copyWith(
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 7,
                              ),
                            ),
                            child: Slider(
                              value: raw,
                              min: 0.0,
                              max: 5.0,
                              divisions: 20,
                              label: '$pct%',
                              semanticFormatterCallback: (_) =>
                                  '${s.label} allocation $pct percent',
                              onChanged: (val) =>
                                  setState(() => _weights[s.id] = val),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                // Inline curve legend + inspection readout
                const SizedBox(height: 2),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                            width: 12, height: 2.5, color: scheme.primary),
                        const SizedBox(width: 4),
                        Text(
                          'Blended',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    for (var i = 0; i < selected.length; i++)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _palette[(_available.indexWhere(
                                    (a) => a.id == selected[i].id,
                                  )) %
                                  _palette.length],
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _CorrelationMatrixTable.shortLabel(
                              selected[i].label,
                            ),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                if (inspectedIdx != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${_formatDate(blended.alignedDates[inspectedIdx])}: '
                    'Blended ${(blended.blendedCurve[inspectedIdx] - 100.0) >= 0 ? "+" : ""}'
                    '${(blended.blendedCurve[inspectedIdx] - 100.0).toStringAsFixed(1)}% '
                    '(tap chart to clear)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                LayoutBuilder(
                  builder: (ctx, constraints) => GestureDetector(
                    onTapDown: (d) => _updateInspection(
                      d.localPosition,
                      constraints.maxWidth,
                      blended.blendedCurve.length,
                    ),
                    onHorizontalDragUpdate: (d) => _updateInspection(
                      d.localPosition,
                      constraints.maxWidth,
                      blended.blendedCurve.length,
                    ),
                    onTap: () {
                      if (_inspectedIndex != null) {
                        setState(() => _inspectedIndex = null);
                      }
                    },
                    child: SizedBox(
                      height: 116,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _BlendedEquityPainter(
                          blendedCurve: blended.blendedCurve,
                          individualCurves: selected
                              .map(
                                (s) =>
                                    blended.individualCurves[s.id] ?? const [],
                              )
                              .toList(),
                          individualColors: List.generate(
                            selected.length,
                            (i) {
                              final origIdx = _available
                                  .indexWhere((a) => a.id == selected[i].id);
                              return _palette[(origIdx >= 0 ? origIdx : i) %
                                  _palette.length];
                            },
                          ),
                          inspectedIndex: inspectedIdx,
                          blendedColor: scheme.primary,
                          gridColor: scheme.outlineVariant,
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
                    _StatItem(
                      label: 'Blended Return',
                      value:
                          '${blended.totalReturnPercent >= 0 ? "+" : ""}${blended.totalReturnPercent.toStringAsFixed(1)}%',
                      color: blended.totalReturnPercent >= 0
                          ? (isDark
                              ? Colors.green.shade400
                              : Colors.green.shade700)
                          : scheme.error,
                    ),
                    _StatItem(
                      label: 'Volatility',
                      value:
                          '${blended.annualizedVolatilityPercent.toStringAsFixed(1)}%',
                    ),
                    _StatItem(
                      label: 'Max DD',
                      value:
                          '-${blended.maxDrawdownPercent.toStringAsFixed(1)}%',
                      color: scheme.error,
                    ),
                    _StatItem(
                      label: 'Sharpe',
                      value: blended.sharpeRatio.toStringAsFixed(2),
                    ),
                    _StatItem(
                      label: 'Sortino',
                      value: blended.sortinoRatio.toStringAsFixed(2),
                    ),
                    _StatItem(
                      label: 'Overlap',
                      value: '${blended.overlapDays}d',
                    ),
                  ],
                ),
                // Diversification benefit callout vs individual strategies
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _DeltaBadge(
                      label: 'DD vs Avg Ind.',
                      value:
                          '${blended.drawdownReductionPercent >= 0 ? "-" : "+"}${blended.drawdownReductionPercent.abs().toStringAsFixed(1)}pp',
                      isPositive: blended.drawdownReductionPercent >= 0,
                    ),
                    _DeltaBadge(
                      label: 'Sharpe vs Best',
                      value:
                          '${blended.sharpeDeltaVsBest >= 0 ? "+" : ""}${blended.sharpeDeltaVsBest.toStringAsFixed(2)}',
                      isPositive: blended.sharpeDeltaVsBest >= 0,
                    ),
                  ],
                ),
                // Pairwise Correlation Matrix
                const SizedBox(height: 12),
                Text(
                  'Return Correlation Matrix',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: _CorrelationMatrixTable(
                    labels: selected.map((s) => s.label).toList(),
                    matrix: blended.correlationMatrix,
                  ),
                ),
                // Caveat / Warning Banners
                if (blended.warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final msg in blended.warnings)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 16,
                              color: isDark
                                  ? Colors.amber.shade300
                                  : Colors.orange.shade800,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                msg,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: isDark
                                      ? Colors.amber.shade100
                                      : Colors.orange.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DeltaBadge extends StatelessWidget {
  final String label;
  final String value;
  final bool isPositive;

  const _DeltaBadge({
    required this.label,
    required this.value,
    required this.isPositive,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isPositive
        ? (isDark ? Colors.green.shade300 : Colors.green.shade800)
        : (isDark ? Colors.orange.shade300 : Colors.orange.shade900);
    final bg = (isPositive ? Colors.green : Colors.orange)
        .withValues(alpha: isDark ? 0.16 : 0.10);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 10.5,
            ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;

  const _StatItem({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 74),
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
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _CorrelationMatrixTable extends StatelessWidget {
  final List<String> labels;
  final List<List<double>> matrix;

  const _CorrelationMatrixTable({
    required this.labels,
    required this.matrix,
  });

  static String shortLabel(String s) {
    final trimmed = s.trim();
    final parts = trimmed
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty && p != '·' && p != '-' && p != '–')
        .toList();
    if (parts.isEmpty) return trimmed;
    if (parts.length >= 2 && parts[0].length <= 4 && parts[1].isNotEmpty) {
      final combined =
          '${parts[0]} ${parts[1].substring(0, math.min(3, parts[1].length))}.';
      if (combined.length <= 10) return combined;
    }
    final first = parts.first;
    if (first.length <= 8) return first;
    return '${first.substring(0, 7)}.';
  }

  Color _cellColor(BuildContext context, double r, bool isDiag) {
    final scheme = Theme.of(context).colorScheme;
    if (isDiag) return scheme.surfaceContainerHighest;
    if (r >= StrategyPortfolioBlenderService.highCorrelationThreshold) {
      return Colors.red.withValues(alpha: 0.24);
    }
    if (r >= 0.35) {
      return Colors.orange.withValues(alpha: 0.16);
    }
    if (r <= -0.15) {
      return Colors.green.withValues(alpha: 0.22);
    }
    return Colors.teal.withValues(alpha: 0.10);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Table(
      defaultColumnWidth: const FixedColumnWidth(72),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox(height: 24),
            for (final label in labels)
              Tooltip(
                message: label,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                  child: Text(
                    shortLabel(label),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
        for (var i = 0; i < labels.length; i++)
          TableRow(
            children: [
              Tooltip(
                message: labels[i],
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    shortLabel(labels[i]),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              for (var j = 0; j < labels.length; j++)
                Tooltip(
                  message:
                      '${labels[i]} vs ${labels[j]}: r = ${matrix[i][j].toStringAsFixed(3)}',
                  child: Container(
                    margin: const EdgeInsets.all(2),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: _cellColor(context, matrix[i][j], i == j),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      matrix[i][j].toStringAsFixed(2),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: i == j ? FontWeight.w500 : FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _BlendedEquityPainter extends CustomPainter {
  static const double labelPad = 42.0;

  final List<double> blendedCurve;
  final List<List<double>> individualCurves;
  final List<Color> individualColors;
  final int? inspectedIndex;
  final Color blendedColor;
  final Color gridColor;
  final Color labelColor;

  const _BlendedEquityPainter({
    required this.blendedCurve,
    required this.individualCurves,
    required this.individualColors,
    this.inspectedIndex,
    required this.blendedColor,
    required this.gridColor,
    required this.labelColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (blendedCurve.length < 2 || size.width <= labelPad || size.height <= 0) {
      return;
    }

    final plotWidth = size.width - labelPad;
    double minV = blendedCurve.first;
    double maxV = blendedCurve.first;
    void scan(List<double> c) {
      for (final v in c) {
        if (v < minV) minV = v;
        if (v > maxV) maxV = v;
      }
    }

    scan(blendedCurve);
    for (final c in individualCurves) {
      scan(c);
    }
    final range = math.max(1e-3, maxV - minV);
    double yFor(double v) =>
        size.height - ((v - minV) / range) * (size.height - 12) - 6;

    void drawAxisLabel(double v, {bool drawLine = false}) {
      final y = yFor(v);
      if (drawLine) {
        canvas.drawLine(
          Offset(0, y),
          Offset(plotWidth, y),
          Paint()
            ..color = gridColor.withValues(alpha: 0.5)
            ..strokeWidth = 1.0,
        );
      }
      final pct = v - 100.0;
      final text = '${pct > 0.05 ? "+" : ""}${pct.toStringAsFixed(0)}%';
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
          plotWidth + 6,
          (y - tp.height / 2)
              .clamp(0.0, math.max(0.0, size.height - tp.height)),
        ),
      );
    }

    drawAxisLabel(maxV);
    if (100.0 >= minV && 100.0 <= maxV) {
      drawAxisLabel(100.0, drawLine: true);
    }
    if ((maxV - minV) > 2.0) {
      drawAxisLabel(minV);
    }

    void drawLine(List<double> c, Color color, double strokeW) {
      if (c.length < 2) return;
      final path = Path();
      for (var i = 0; i < c.length; i++) {
        final x = plotWidth * (i / (c.length - 1));
        final y = yFor(c[i]);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = strokeW
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    for (var i = 0; i < individualCurves.length; i++) {
      drawLine(
        individualCurves[i],
        individualColors[i].withValues(alpha: 0.55),
        1.4,
      );
    }
    drawLine(blendedCurve, blendedColor, 2.5);

    if (inspectedIndex != null &&
        inspectedIndex! >= 0 &&
        inspectedIndex! < blendedCurve.length) {
      final ix = plotWidth * (inspectedIndex! / (blendedCurve.length - 1));
      final iy = yFor(blendedCurve[inspectedIndex!]);
      canvas.drawLine(
        Offset(ix, 0),
        Offset(ix, size.height),
        Paint()
          ..color = labelColor.withValues(alpha: 0.5)
          ..strokeWidth = 1.0,
      );
      canvas.drawCircle(
        Offset(ix, iy),
        4.0,
        Paint()..color = blendedColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BlendedEquityPainter oldDelegate) {
    return oldDelegate.blendedCurve != blendedCurve ||
        oldDelegate.individualCurves != individualCurves ||
        oldDelegate.inspectedIndex != inspectedIndex ||
        oldDelegate.blendedColor != blendedColor ||
        oldDelegate.labelColor != labelColor;
  }
}
