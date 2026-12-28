import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/strategy_portfolio_blender_service.dart';

/// Interactive multi-strategy backtest combiner with weight sliders, overlaid
/// blended vs. individual equity curves, risk-adjusted metrics, and pairwise
/// return correlation matrix.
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
    final provided = widget.strategies;
    if (!_forceDemo && provided != null && provided.length >= 2) {
      _available = provided;
      _usingDemo = widget.isDemoData;
    } else {
      _available = StrategyPortfolioBlenderService.demoStrategies();
      _usingDemo = true;
    }
    _selectedIds = _available.take(3).map((s) => s.id).toSet();
    _weights = {for (final s in _available) s.id: 1.0};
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
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _toggleDemoPreview,
                        icon: const Icon(Icons.auto_graph_rounded, size: 16),
                        label: const Text('Preview Demo Curves'),
                      ),
                    ],
                  ),
                )
              else ...[
                // Weight sliders
                for (var i = 0; i < selected.length; i++) ...[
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
                ],
                // Blended vs Individual Chart
                const SizedBox(height: 4),
                SizedBox(
                  height: 112,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _BlendedEquityPainter(
                      blendedCurve: blended.blendedCurve,
                      individualCurves: selected
                          .map(
                              (s) => blended.individualCurves[s.id] ?? const [])
                          .toList(),
                      individualColors: List.generate(
                        selected.length,
                        (i) {
                          final origIdx = _available
                              .indexWhere((a) => a.id == selected[i].id);
                          return _palette[
                              (origIdx >= 0 ? origIdx : i) % _palette.length];
                        },
                      ),
                      blendedColor: scheme.primary,
                      gridColor: scheme.outlineVariant,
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

  String _shortLabel(String s) {
    final trimmed = s.trim();
    final parts = trimmed.split(RegExp(r'\s+'));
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
      defaultColumnWidth: const FixedColumnWidth(68),
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox(height: 24),
            for (final label in labels)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Text(
                  _shortLabel(label),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
        for (var i = 0; i < labels.length; i++)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  _shortLabel(labels[i]),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (var j = 0; j < labels.length; j++)
                Container(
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
            ],
          ),
      ],
    );
  }
}

class _BlendedEquityPainter extends CustomPainter {
  final List<double> blendedCurve;
  final List<List<double>> individualCurves;
  final List<Color> individualColors;
  final Color blendedColor;
  final Color gridColor;

  const _BlendedEquityPainter({
    required this.blendedCurve,
    required this.individualCurves,
    required this.individualColors,
    required this.blendedColor,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (blendedCurve.length < 2 || size.width <= 0 || size.height <= 0) return;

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
        size.height - ((v - minV) / range) * (size.height - 8) - 4;

    // Baseline grid at 100
    if (100.0 >= minV && 100.0 <= maxV) {
      final y100 = yFor(100.0);
      canvas.drawLine(
        Offset(0, y100),
        Offset(size.width, y100),
        Paint()
          ..color = gridColor.withValues(alpha: 0.5)
          ..strokeWidth = 1.0,
      );
    }

    void drawLine(List<double> c, Color color, double strokeW) {
      if (c.length < 2) return;
      final path = Path();
      for (var i = 0; i < c.length; i++) {
        final x = size.width * (i / (c.length - 1));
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
  }

  @override
  bool shouldRepaint(covariant _BlendedEquityPainter oldDelegate) {
    return oldDelegate.blendedCurve != blendedCurve ||
        oldDelegate.individualCurves != individualCurves ||
        oldDelegate.blendedColor != blendedColor;
  }
}
