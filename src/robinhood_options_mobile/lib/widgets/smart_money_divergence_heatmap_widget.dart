import 'dart:ui' as ui;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/smart_money_convergence_service.dart';

class SmartMoneyDivergenceHeatmapWidget extends StatefulWidget {
  final List<SmartMoneyConvergenceResult>? results;
  final Set<String> heldSymbols;
  final ValueChanged<SmartMoneyConvergenceResult>? onSelectSymbol;
  final ValueChanged<String>? onNavigateSymbol;

  const SmartMoneyDivergenceHeatmapWidget({
    super.key,
    this.results,
    this.heldSymbols = const {},
    this.onSelectSymbol,
    this.onNavigateSymbol,
  });

  @override
  State<SmartMoneyDivergenceHeatmapWidget> createState() =>
      _SmartMoneyDivergenceHeatmapWidgetState();
}

enum _SmartMoneySortMode { convergence, divergence }

class _SmartMoneyDivergenceHeatmapWidgetState
    extends State<SmartMoneyDivergenceHeatmapWidget> {
  PositioningQuadrant? _selectedQuadrant;
  bool _heldOnly = false;
  bool _showAll = false;
  _SmartMoneySortMode _sortMode = _SmartMoneySortMode.convergence;

  late List<SmartMoneyConvergenceResult> _effectiveResults;

  @override
  void initState() {
    super.initState();
    _effectiveResults =
        widget.results ?? SmartMoneyConvergenceService.demoDataset();
  }

  @override
  void didUpdateWidget(covariant SmartMoneyDivergenceHeatmapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.results != oldWidget.results) {
      _effectiveResults =
          widget.results ?? SmartMoneyConvergenceService.demoDataset();
    }
  }

  Color _quadrantColor(PositioningQuadrant q) {
    switch (q) {
      case PositioningQuadrant.smartMoneyAccumulation:
        return Colors.green;
      case PositioningQuadrant.consensusBullish:
        return Colors.teal;
      case PositioningQuadrant.retailExitDivergence:
        return Colors.deepOrange;
      case PositioningQuadrant.consensusDistribution:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final heldUpper = widget.heldSymbols.map((s) => s.toUpperCase()).toSet();
    final filtered = _effectiveResults.where((r) {
      if (_selectedQuadrant != null && r.quadrant != _selectedQuadrant) {
        return false;
      }
      if (_heldOnly && !heldUpper.contains(r.symbol.toUpperCase())) {
        return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (_sortMode == _SmartMoneySortMode.divergence) {
        return b.divergenceMagnitude.compareTo(a.divergenceMagnitude);
      }
      final cmp = b.convergenceScore.compareTo(a.convergenceScore);
      return cmp != 0
          ? cmp
          : b.divergenceMagnitude.compareTo(a.divergenceMagnitude);
    });

    final visibleItems = (!_showAll && filtered.length > 5)
        ? filtered.take(5).toList()
        : filtered;

    final counts = <PositioningQuadrant, int>{
      for (final q in PositioningQuadrant.values)
        q: _effectiveResults.where((r) => r.quadrant == q).length,
    };

    return Semantics(
      container: true,
      label: 'Institutional Smart Money versus Retail Positioning Divergence '
          'Heatmap showing ${_effectiveResults.length} symbols.',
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
                  Icons.hub_outlined,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Smart Money Divergence',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '30d Convergence',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Informational positioning divergence only · Statutory filing lags apply (T+0 to T+45).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 12),
            _buildQuadrantScatterPlot(context, filtered),
            const SizedBox(height: 10),
            _buildQuadrantSummaryGrid(context, counts),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (heldUpper.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: const Text('My Holdings'),
                        selected: _heldOnly,
                        onSelected: (v) {
                          setState(() {
                            _heldOnly = v;
                            if (v &&
                                _selectedQuadrant != null &&
                                !_effectiveResults.any((r) =>
                                    r.quadrant == _selectedQuadrant &&
                                    heldUpper
                                        .contains(r.symbol.toUpperCase()))) {
                              _selectedQuadrant = null;
                            }
                          });
                        },
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ActionChip(
                      avatar: const Icon(Icons.sort, size: 14),
                      label: Text(
                        _sortMode == _SmartMoneySortMode.convergence
                            ? 'Sort: Conv'
                            : 'Sort: Div',
                      ),
                      onPressed: () => setState(() {
                        _sortMode = _sortMode == _SmartMoneySortMode.convergence
                            ? _SmartMoneySortMode.divergence
                            : _SmartMoneySortMode.convergence;
                      }),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('All (${_effectiveResults.length})'),
                      selected: _selectedQuadrant == null,
                      onSelected: (_) =>
                          setState(() => _selectedQuadrant = null),
                    ),
                  ),
                  ...PositioningQuadrant.values.map((q) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('${q.label} (${counts[q]})'),
                        selected: _selectedQuadrant == q,
                        onSelected: (_) =>
                            setState(() => _selectedQuadrant = q),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _heldOnly
                            ? 'No held symbols match current institutional signals.'
                            : 'No symbols in this quadrant.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _heldOnly = false;
                        _selectedQuadrant = null;
                      }),
                      child: const Text('Reset filters'),
                    ),
                  ],
                ),
              )
            else ...[
              ...visibleItems.map((item) => _buildSymbolCard(context, item)),
              if (filtered.length > 5)
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: () => setState(() => _showAll = !_showAll),
                    child: Text(
                      _showAll ? 'Show top 5' : 'Show all (${filtered.length})',
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuadrantSummaryGrid(
    BuildContext context,
    Map<PositioningQuadrant, int> counts,
  ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildQuadrantTile(
                context,
                PositioningQuadrant.smartMoneyAccumulation,
                counts[PositioningQuadrant.smartMoneyAccumulation] ?? 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildQuadrantTile(
                context,
                PositioningQuadrant.consensusBullish,
                counts[PositioningQuadrant.consensusBullish] ?? 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildQuadrantTile(
                context,
                PositioningQuadrant.retailExitDivergence,
                counts[PositioningQuadrant.retailExitDivergence] ?? 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildQuadrantTile(
                context,
                PositioningQuadrant.consensusDistribution,
                counts[PositioningQuadrant.consensusDistribution] ?? 0,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuadrantTile(
    BuildContext context,
    PositioningQuadrant q,
    int count,
  ) {
    final theme = Theme.of(context);
    final color = _quadrantColor(q);
    final isSelected = _selectedQuadrant == q;

    return Semantics(
      button: true,
      label: '${q.label}: $count symbols',
      child: InkWell(
        onTap: () {
          setState(() {
            _selectedQuadrant = isSelected ? null : q;
          });
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isSelected ? 0.16 : 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: color.withValues(alpha: isSelected ? 0.7 : 0.25),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                q.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                '$count symbol${count == 1 ? '' : 's'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSymbolCard(
    BuildContext context,
    SmartMoneyConvergenceResult item,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final qColor = _quadrantColor(item.quadrant);

    return Semantics(
      container: true,
      button: true,
      label: '${item.symbol} ${item.quadrant.label}. '
          'Smart Money score ${item.smartMoneyScore.toStringAsFixed(2)}, '
          'Retail score ${item.retailScore.toStringAsFixed(2)}. '
          '${item.hasMultiSignalConvergence ? 'Convergence ${item.convergenceScore} out of 100.' : ''}',
      child: InkWell(
        onTap: () {
          widget.onSelectSymbol?.call(item);
          _showSignalBreakdown(context, item);
        },
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.15),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    item.symbol,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (widget.heldSymbols.any(
                      (s) => s.toUpperCase() == item.symbol.toUpperCase())) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'HELD',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.quadrant.shortLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: qColor,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (item.hasMultiSignalConvergence) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: qColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Conv ${item.convergenceScore}/100',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: qColor,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              _buildFlowRow(
                context,
                'Smart Money',
                item.smartMoneyScore,
                item.smartMoneyScore.abs() < 0.005
                    ? colorScheme.outline
                    : (item.smartMoneyScore > 0 ? Colors.green : Colors.red),
              ),
              const SizedBox(height: 4),
              _buildFlowRow(
                context,
                'Retail Flow',
                item.retailScore,
                item.retailScore.abs() < 0.005
                    ? colorScheme.outline
                    : (item.retailScore > 0 ? Colors.blue : Colors.orange),
              ),
              if (item.activeSignals.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: item.activeSignals.map((sig) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${sig.source.lagBadge} ${sig.source.label}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFlowRow(
    BuildContext context,
    String label,
    double score,
    Color color,
  ) {
    final theme = Theme.of(context);
    final pct = ((score + 1.0) / 2.0).clamp(0.0, 1.0);
    final isNeutral = score.abs() < 0.005;
    final formattedScore = isNeutral
        ? '0.00'
        : '${score > 0 ? '+' : ''}${score.toStringAsFixed(2)}';
    final displayColor = isNeutral ? theme.colorScheme.outline : color;
    return Row(
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: theme.textTheme.labelSmall,
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 6,
              color: displayColor,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 42,
          child: Text(
            formattedScore,
            textAlign: TextAlign.right,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: displayColor,
            ),
          ),
        ),
      ],
    );
  }

  void _showSignalBreakdown(
    BuildContext context,
    SmartMoneyConvergenceResult item,
  ) {
    final dateFmt = DateFormat('MMM d, yyyy');
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${item.symbol} · ${item.quadrant.label}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  item.quadrant.description,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                ...item.activeSignals.map((sig) {
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Chip(
                      label: Text(
                        sig.source.lagBadge,
                        style: const TextStyle(fontSize: 10),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    title: Text(
                      '${sig.source.label} (${sig.normalizedScore >= 0 ? '+' : ''}${sig.normalizedScore.toStringAsFixed(2)})',
                    ),
                    subtitle: Text(
                      '${sig.summary ?? 'Institutional filing'} · '
                      'Tx ${dateFmt.format(sig.transactionDate)} · '
                      'Filed ${dateFmt.format(sig.filingDate)}',
                    ),
                  );
                }),
                if (widget.onNavigateSymbol != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        widget.onNavigateSymbol!(item.symbol);
                      },
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text('View ${item.symbol}'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildQuadrantScatterPlot(
    BuildContext context,
    List<SmartMoneyConvergenceResult> items,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Semantics(
      label: '2D positioning scatter plot of Smart Money versus Retail Flow '
          'for ${items.length} symbols.',
      child: Container(
        height: 168,
        width: double.infinity,
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: colorScheme.outline.withValues(alpha: 0.16),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final w = constraints.maxWidth;
                  const h = 168.0;
                  const pad = 18.0;
                  final plotW = w - pad * 2;
                  final plotH = h - pad * 2;
                  final tap = details.localPosition;
                  SmartMoneyConvergenceResult? best;
                  double bestDist = 28.0;
                  for (final item in _effectiveResults) {
                    final x = pad +
                        ((item.retailScore.clamp(-1.0, 1.0) + 1.0) / 2.0) *
                            plotW;
                    final y = pad +
                        ((1.0 - item.smartMoneyScore.clamp(-1.0, 1.0)) / 2.0) *
                            plotH;
                    final dist = (Offset(x, y) - tap).distance;
                    if (dist < bestDist) {
                      bestDist = dist;
                      best = item;
                    }
                  }
                  if (best != null) {
                    widget.onSelectSymbol?.call(best);
                    _showSignalBreakdown(context, best);
                  }
                },
                child: CustomPaint(
                  size: Size(constraints.maxWidth, 168),
                  painter: _QuadrantScatterPainter(
                    items: _effectiveResults,
                    highlightedSymbols: items.map((e) => e.symbol).toSet(),
                    axisColor: colorScheme.outline.withValues(alpha: 0.35),
                    labelColor: colorScheme.onSurface,
                    mutedColor: colorScheme.onSurfaceVariant,
                    quadrantColorFn: _quadrantColor,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _QuadrantScatterPainter extends CustomPainter {
  final List<SmartMoneyConvergenceResult> items;
  final Set<String> highlightedSymbols;
  final Color axisColor;
  final Color labelColor;
  final Color mutedColor;
  final Color Function(PositioningQuadrant) quadrantColorFn;

  _QuadrantScatterPainter({
    required this.items,
    required this.highlightedSymbols,
    required this.axisColor,
    required this.labelColor,
    required this.mutedColor,
    required this.quadrantColorFn,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Subtle quadrant tints: Top-Left Accum, Top-Right Bullish, Bottom-Right Exit, Bottom-Left Dist
    final qRects = <(Rect, PositioningQuadrant)>[
      (Rect.fromLTWH(0, 0, cx, cy), PositioningQuadrant.smartMoneyAccumulation),
      (Rect.fromLTWH(cx, 0, cx, cy), PositioningQuadrant.consensusBullish),
      (Rect.fromLTWH(cx, cy, cx, cy), PositioningQuadrant.retailExitDivergence),
      (Rect.fromLTWH(0, cy, cx, cy), PositioningQuadrant.consensusDistribution),
    ];
    for (final (rect, q) in qRects) {
      canvas.drawRect(
        rect,
        Paint()..color = quadrantColorFn(q).withValues(alpha: 0.06),
      );
    }

    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, cy), Offset(size.width, cy), axisPaint);
    canvas.drawLine(Offset(cx, 0), Offset(cx, size.height), axisPaint);

    _drawCornerLabel(canvas, 'Smart Money +', const Offset(6, 4), mutedColor);
    _drawCornerLabel(
      canvas,
      'Retail +',
      Offset(size.width - 44, cy + 3),
      mutedColor,
    );

    const pad = 18.0;
    final plotW = size.width - pad * 2;
    final plotH = size.height - pad * 2;

    // 1. Draw all points first so labels never paint underneath circles.
    final plotted = <({
      SmartMoneyConvergenceResult item,
      double x,
      double y,
      double r,
      bool isHighlighted
    })>[];
    for (final item in items) {
      final isHighlighted = highlightedSymbols.contains(item.symbol);
      final x = pad + ((item.retailScore.clamp(-1.0, 1.0) + 1.0) / 2.0) * plotW;
      final y =
          pad + ((1.0 - item.smartMoneyScore.clamp(-1.0, 1.0)) / 2.0) * plotH;
      final color = quadrantColorFn(item.quadrant)
          .withValues(alpha: isHighlighted ? 0.92 : 0.25);
      final radius = item.hasMultiSignalConvergence
          ? (5.5 + (item.convergenceScore / 100.0) * 4.5)
          : 4.5;

      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);
      plotted.add(
        (item: item, x: x, y: y, r: radius, isHighlighted: isHighlighted),
      );
    }

    // 2. Place labels greedily (highlighted & highest conviction first) to
    // prevent overlapping text blobs when points cluster along an axis.
    plotted.sort((a, b) {
      if (a.isHighlighted != b.isHighlighted) {
        return a.isHighlighted ? -1 : 1;
      }
      return b.item.convergenceScore.compareTo(a.item.convergenceScore);
    });

    final placedRects = <Rect>[
      const Rect.fromLTWH(4, 2, 82, 16), // "Smart Money +" corner label
      Rect.fromLTWH(size.width - 48, cy + 1, 46, 16), // "Retail +" corner label
    ];
    final dotRects = <Rect>[
      for (final point in plotted)
        Rect.fromCircle(
          center: Offset(point.x, point.y),
          radius: point.r + 1.5,
        ),
    ];

    for (final point in plotted) {
      final tp = TextPainter(
        text: TextSpan(
          text: point.item.symbol,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color:
                labelColor.withValues(alpha: point.isHighlighted ? 0.95 : 0.45),
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();

      final candidates = <Offset>[
        Offset(point.x + point.r + 3, point.y - tp.height / 2),
        Offset(point.x - tp.width / 2, point.y - point.r - tp.height - 3),
        Offset(point.x - tp.width / 2, point.y + point.r + 3),
        Offset(point.x - point.r - tp.width - 3, point.y - tp.height / 2),
        Offset(point.x + point.r + 2, point.y - point.r - tp.height - 2),
        Offset(point.x + point.r + 2, point.y + point.r + 2),
        Offset(point.x - point.r - tp.width - 2,
            point.y - point.r - tp.height - 2),
        Offset(point.x - point.r - tp.width - 2, point.y + point.r + 2),
      ];

      Offset? chosen;
      for (final offset in candidates) {
        final lx = offset.dx.clamp(4.0, size.width - tp.width - 4.0);
        final ly = offset.dy.clamp(2.0, size.height - tp.height - 2.0);
        final rect = Rect.fromLTWH(lx - 2, ly - 1, tp.width + 4, tp.height + 2);
        if (placedRects.every((placed) => !placed.overlaps(rect)) &&
            dotRects.every((dot) => !dot.overlaps(rect))) {
          chosen = Offset(lx, ly);
          placedRects.add(rect);
          break;
        }
      }

      if (chosen != null) {
        tp.paint(canvas, chosen);
      }
      tp.dispose();
    }
  }

  void _drawCornerLabel(
    Canvas canvas,
    String text,
    Offset offset,
    Color color,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style:
            TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: color),
      ),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
    tp.dispose();
  }

  @override
  bool shouldRepaint(covariant _QuadrantScatterPainter oldDelegate) {
    return oldDelegate.items != items ||
        oldDelegate.highlightedSymbols != highlightedSymbols;
  }
}
