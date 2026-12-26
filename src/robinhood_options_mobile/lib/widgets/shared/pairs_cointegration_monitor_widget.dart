import 'dart:math' as math;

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

  const PairsCointegrationMonitorWidget({
    super.key,
    this.initialResults,
    this.isPaperMode = true,
    this.isMarginAccount = false,
    this.legNotionalUsd,
  });

  @override
  State<PairsCointegrationMonitorWidget> createState() =>
      _PairsCointegrationMonitorWidgetState();
}

class _PairsCointegrationMonitorWidgetState
    extends State<PairsCointegrationMonitorWidget> {
  late List<PairsCointegrationResult> _results;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _results = widget.initialResults ?? PairsTradingService.evaluateDemoPairs();
  }

  @override
  void didUpdateWidget(covariant PairsCointegrationMonitorWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialResults != oldWidget.initialResults) {
      _results =
          widget.initialResults ?? PairsTradingService.evaluateDemoPairs();
      if (_selectedIndex >= _results.length) {
        _selectedIndex = 0;
      }
    }
  }

  Color _signalColor(BuildContext context, PairsSignal signal) {
    final scheme = Theme.of(context).colorScheme;
    switch (signal) {
      case PairsSignal.longSpread:
        return Colors.green.shade600;
      case PairsSignal.shortSpread:
        return Colors.orange.shade700;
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
          'Runs a rolling 60-day two-step Engle-Granger regression '
          '(A = α + β·B) and Augmented Dickey-Fuller (ADF) stationarity test '
          'on the spread residual S_t.\n\n'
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
    final preset =
        PairsTradingService.defaultPairs.cast<SectorPairPreset?>().firstWhere(
              (p) => p?.pairId == active.pairId,
              orElse: () => null,
            );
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cointegrated Pairs Monitor',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.info_outline, size: 18),
                    tooltip: 'About Pairs Cointegration',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showInfoDialog(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(_results.length, (i) {
                  final item = _results[i];
                  final selected = i == _selectedIndex;
                  final dotColor = _signalColor(context, item.signal);
                  return ChoiceChip(
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedIndex = i),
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
              ),
              const SizedBox(height: 12),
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
                active.legInstruction,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              if (active.zScoreSeries.length >= 2)
                SizedBox(
                  height: 84,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _ZScoreSpreadPainter(
                      series: active.zScoreSeries,
                      lineColor: scheme.primary,
                      entryColor: Colors.orange.shade600,
                      stopColor: scheme.error,
                      meanColor: scheme.outline,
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
                        ? Colors.green.shade700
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
                          ? (theme.brightness == Brightness.dark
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
                              ? (theme.brightness == Brightness.dark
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
  final List<double> series;
  final Color lineColor;
  final Color entryColor;
  final Color stopColor;
  final Color meanColor;

  const _ZScoreSpreadPainter({
    required this.series,
    required this.lineColor,
    required this.entryColor,
    required this.stopColor,
    required this.meanColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (series.length < 2 || size.width <= 0 || size.height <= 0) return;

    const minZ = -4.0;
    const maxZ = 4.0;
    double yForZ(double z) {
      final clamped = z.clamp(minZ, maxZ);
      return size.height * (1.0 - (clamped - minZ) / (maxZ - minZ));
    }

    void drawBand(double z, Color color, {bool dashed = true}) {
      final y = yForZ(z);
      final paint = Paint()
        ..color = color.withValues(alpha: dashed ? 0.45 : 0.35)
        ..strokeWidth = 1.0;
      if (!dashed) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        return;
      }
      const dashW = 5.0;
      const gapW = 4.0;
      double x = 0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(size.width, x + dashW), y),
          paint,
        );
        x += dashW + gapW;
      }
    }

    drawBand(3.5, stopColor);
    drawBand(-3.5, stopColor);
    drawBand(2.0, entryColor);
    drawBand(-2.0, entryColor);
    drawBand(0.0, meanColor, dashed: false);

    final path = Path();
    for (var i = 0; i < series.length; i++) {
      final x = size.width * (i / (series.length - 1));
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

    final lastX = size.width;
    final lastY = yForZ(series.last);
    canvas.drawCircle(
      Offset(lastX, lastY),
      3.5,
      Paint()..color = lineColor,
    );
  }

  @override
  bool shouldRepaint(covariant _ZScoreSpreadPainter oldDelegate) {
    return oldDelegate.series != series ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.entryColor != entryColor ||
        oldDelegate.stopColor != stopColor;
  }
}
