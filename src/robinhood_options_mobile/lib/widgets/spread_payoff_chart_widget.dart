import 'dart:math' as math;

import 'package:intl/intl.dart' hide TextDirection;
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/spread_payoff_models.dart';

enum _CurveHorizon { now, mid, exp }

/// Interactive multi-leg expiration payoff vs. T+0 / T+N Black-Scholes theta
/// curve chart with shaded `[Short Strike, Long Strike]` pin-cliff zones,
/// breakeven markers, current/simulated spot indicators, and balance masking.
class SpreadPayoffChartWidget extends StatefulWidget {
  final SpreadPayoffCurve curve;
  final double? simulatedSpot;
  final bool showBalances;
  final double height;
  final bool showLegend;

  const SpreadPayoffChartWidget({
    super.key,
    required this.curve,
    this.simulatedSpot,
    this.showBalances = true,
    this.height = 180,
    this.showLegend = true,
  });

  @override
  State<SpreadPayoffChartWidget> createState() =>
      _SpreadPayoffChartWidgetState();
}

class _SpreadPayoffChartWidgetState extends State<SpreadPayoffChartWidget> {
  final NumberFormat _strikeFormat = NumberFormat('\$#,##0.##');
  final NumberFormat _pnlFormat = NumberFormat('+\$#,##0;-\$#,##0;\$0');

  _CurveHorizon _selectedHorizon = _CurveHorizon.now;
  double? _scrubSpot;

  String _formatPnl(double value) =>
      widget.showBalances ? _pnlFormat.format(value) : '••••';

  String _semanticsLabel() {
    final c = widget.curve;
    final maxProfitText =
        c.maxProfit == null ? 'unlimited' : _formatPnl(c.maxProfit!);
    final maxLossText =
        c.maxLoss == null ? 'unlimited' : _formatPnl(-c.maxLoss!);
    final beText = c.breakevens.isEmpty
        ? 'none'
        : c.breakevens.map(_strikeFormat.format).join(' and ');
    final zoneText = c.pinCliffZones.isEmpty
        ? ''
        : ' Pin-cliff zone '
            '${_strikeFormat.format(c.pinCliffZones.first.shortStrike)} to '
            '${_strikeFormat.format(c.pinCliffZones.first.longStrike)}.';
    return 'Multi-leg payoff chart. Spot ${_strikeFormat.format(c.spotPrice)}. '
        'Max profit $maxProfitText, max loss $maxLossText, '
        'breakevens $beText.$zoneText';
  }

  void _updateScrub(Offset localPosition, double width) {
    const leftPad = 12.0;
    const rightPad = 12.0;
    final plotWidth = math.max(1.0, width - leftPad - rightPad);
    final ratio = ((localPosition.dx - leftPad) / plotWidth).clamp(0.0, 1.0);
    final c = widget.curve;
    final spot = c.minSpot + ratio * (c.maxSpot - c.minSpot);
    setState(() => _scrubSpot = spot);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.curve;

    if (c.points.length < 2) {
      return const SizedBox.shrink();
    }

    final activePoint =
        _scrubSpot != null ? c.interpolateAt(_scrubSpot!) : null;
    final hasThetaCurve = c.nearestDte > 0;

    return Semantics(
      container: true,
      label: _semanticsLabel(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasThetaCurve || activePoint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(
                    child: activePoint != null
                        ? Wrap(
                            spacing: 8,
                            runSpacing: 2,
                            children: [
                              Text(
                                'Spot ${_strikeFormat.format(activePoint.spot)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                'Exp ${_formatPnl(activePoint.expirationPnl)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: activePoint.expirationPnl >= 0
                                      ? Colors.green
                                      : Colors.redAccent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (hasThetaCurve)
                                Text(
                                  '${_selectedHorizon == _CurveHorizon.mid ? 'Mid' : 'T+0'} '
                                  '${_formatPnl(_selectedHorizon == _CurveHorizon.mid ? activePoint.midPnl : activePoint.nowPnl)}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                            ],
                          )
                        : Text(
                            'Payoff Diagram · Drag to inspect',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                  ),
                  if (hasThetaCurve) ...[
                    const SizedBox(width: 6),
                    _HorizonToggle(
                      selected: _selectedHorizon,
                      onChanged: (h) => setState(() => _selectedHorizon = h),
                      showMid: c.nearestDte > 1,
                      midLabel: 'T+${c.midDaysRemaining}d',
                    ),
                  ],
                ],
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (d) =>
                    _updateScrub(d.localPosition, width),
                onHorizontalDragUpdate: (d) =>
                    _updateScrub(d.localPosition, width),
                onHorizontalDragEnd: (_) => setState(() => _scrubSpot = null),
                onTapDown: (d) => _updateScrub(d.localPosition, width),
                onTapUp: (_) => setState(() => _scrubSpot = null),
                onTapCancel: () => setState(() => _scrubSpot = null),
                child: SizedBox(
                  height: widget.height,
                  width: width,
                  child: CustomPaint(
                    painter: _SpreadPayoffPainter(
                      curve: c,
                      showNowCurve: hasThetaCurve &&
                          _selectedHorizon == _CurveHorizon.now,
                      showMidCurve: hasThetaCurve &&
                          _selectedHorizon == _CurveHorizon.mid,
                      simulatedSpot: widget.simulatedSpot,
                      scrubSpot: _scrubSpot,
                      showBalances: widget.showBalances,
                      colorScheme: theme.colorScheme,
                      textStyle: theme.textTheme.labelSmall ??
                          const TextStyle(fontSize: 10),
                    ),
                  ),
                ),
              );
            },
          ),
          if (widget.showLegend)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  const _LegendItem(
                    color: Colors.green,
                    label: 'Expiration',
                  ),
                  if (hasThetaCurve)
                    _LegendItem(
                      color: theme.colorScheme.primary,
                      label: _selectedHorizon == _CurveHorizon.mid
                          ? 'Mid (${c.midDaysRemaining}d)'
                          : 'T+0 (${c.nearestDte}d)',
                      isDashed: true,
                    ),
                  if (c.pinCliffZones.isNotEmpty)
                    const _LegendItem(
                      color: Colors.deepOrange,
                      label: 'Pin-Cliff',
                      isBand: true,
                    ),
                  if (c.breakevens.isNotEmpty)
                    _LegendItem(
                      color: theme.colorScheme.tertiary,
                      label:
                          'BE ${c.breakevens.map(_strikeFormat.format).join(', ')}',
                      isDiamond: true,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HorizonToggle extends StatelessWidget {
  final _CurveHorizon selected;
  final ValueChanged<_CurveHorizon> onChanged;
  final bool showMid;
  final String midLabel;

  const _HorizonToggle({
    required this.selected,
    required this.onChanged,
    required this.showMid,
    required this.midLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget chip(_CurveHorizon value, String label) {
      final isSelected = selected == value;
      return InkWell(
        onTap: () => onChanged(value),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          constraints: const BoxConstraints(minHeight: 32, minWidth: 36),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? theme.colorScheme.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected
                  ? theme.colorScheme.onPrimaryContainer
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          chip(_CurveHorizon.now, 'Now'),
          if (showMid) chip(_CurveHorizon.mid, midLabel),
          chip(_CurveHorizon.exp, 'Exp'),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final bool isDashed;
  final bool isBand;
  final bool isDiamond;

  const _LegendItem({
    required this.color,
    required this.label,
    this.isDashed = false,
    this.isBand = false,
    this.isDiamond = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget swatch;
    if (isBand) {
      swatch = Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.28),
          border: Border.all(color: color, width: 1),
          borderRadius: BorderRadius.circular(2),
        ),
      );
    } else if (isDiamond) {
      swatch = Transform.rotate(
        angle: math.pi / 4,
        child: Container(width: 7, height: 7, color: color),
      );
    } else {
      swatch = Container(
        width: 12,
        height: 2.5,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: 4),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SpreadPayoffPainter extends CustomPainter {
  final SpreadPayoffCurve curve;
  final bool showNowCurve;
  final bool showMidCurve;
  final double? simulatedSpot;
  final double? scrubSpot;
  final bool showBalances;
  final ColorScheme colorScheme;
  final TextStyle textStyle;

  static const double _leftPad = 12;
  static const double _rightPad = 12;
  static const double _topPad = 12;
  static const double _bottomPad = 22;

  _SpreadPayoffPainter({
    required this.curve,
    required this.showNowCurve,
    required this.showMidCurve,
    required this.simulatedSpot,
    required this.scrubSpot,
    required this.showBalances,
    required this.colorScheme,
    required this.textStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final plotLeft = _leftPad;
    final plotRight = size.width - _rightPad;
    final plotTop = _topPad;
    final plotBottom = size.height - _bottomPad;
    final plotWidth = math.max(1.0, plotRight - plotLeft);
    final plotHeight = math.max(1.0, plotBottom - plotTop);

    final spotRange = math.max(0.01, curve.maxSpot - curve.minSpot);
    final rawPnlRange = math.max(1.0, curve.maxPnl - curve.minPnl);
    final pnlPad = rawPnlRange * 0.12;
    final yMin = curve.minPnl - pnlPad;
    final yMax = curve.maxPnl + pnlPad;
    final yRange = math.max(1.0, yMax - yMin);

    double xOf(double spot) =>
        plotLeft + ((spot - curve.minSpot) / spotRange) * plotWidth;
    double yOf(double pnl) => plotBottom - ((pnl - yMin) / yRange) * plotHeight;

    final zeroY = yOf(0).clamp(plotTop, plotBottom);

    // 1. Shaded Pin-Cliff zones
    final zonePaint = Paint()
      ..color = Colors.deepOrange.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;
    final zoneBorderPaint = Paint()
      ..color = Colors.deepOrange.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (final z in curve.pinCliffZones) {
      final zx1 = xOf(z.lowerBound).clamp(plotLeft, plotRight);
      final zx2 = xOf(z.upperBound).clamp(plotLeft, plotRight);
      if (zx2 > zx1) {
        final rect = Rect.fromLTRB(zx1, plotTop, zx2, plotBottom);
        canvas.drawRect(rect, zonePaint);
        canvas.drawLine(
            Offset(zx1, plotTop), Offset(zx1, plotBottom), zoneBorderPaint);
        canvas.drawLine(
            Offset(zx2, plotTop), Offset(zx2, plotBottom), zoneBorderPaint);
      }
    }

    // 2. Zero P&L horizontal baseline
    final axisPaint = Paint()
      ..color = colorScheme.outlineVariant.withValues(alpha: 0.85)
      ..strokeWidth = 1;
    canvas.drawLine(
        Offset(plotLeft, zeroY), Offset(plotRight, zeroY), axisPaint);

    // 3. Expiration profit/loss shaded fill
    final profitFill = Paint()
      ..color = Colors.green.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;
    final lossFill = Paint()
      ..color = Colors.redAccent.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plotLeft, plotTop, plotRight, zeroY));
    final profitPath = _buildExpPath(xOf, yOf, zeroY, closeToZero: true);
    canvas.drawPath(profitPath, profitFill);
    canvas.restore();

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plotLeft, zeroY, plotRight, plotBottom));
    final lossPath = _buildExpPath(xOf, yOf, zeroY, closeToZero: true);
    canvas.drawPath(lossPath, lossFill);
    canvas.restore();

    // 4. Expiration curve stroke (green above 0, red below 0)
    final greenStroke = Paint()
      ..color = Colors.green.shade600
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final redStroke = Paint()
      ..color = Colors.redAccent
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;

    final expStrokePath = _buildExpPath(xOf, yOf, zeroY, closeToZero: false);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plotLeft, plotTop, plotRight, zeroY));
    canvas.drawPath(expStrokePath, greenStroke);
    canvas.restore();

    canvas.save();
    canvas.clipRect(Rect.fromLTRB(plotLeft, zeroY, plotRight, plotBottom));
    canvas.drawPath(expStrokePath, redStroke);
    canvas.restore();

    // 5. Optional T+0 / T+Mid Black-Scholes curve (dashed)
    if (showNowCurve || showMidCurve) {
      final bsPaint = Paint()
        ..color = colorScheme.primary
        ..strokeWidth = 1.8
        ..style = PaintingStyle.stroke;
      final bsPath = Path();
      for (int i = 0; i < curve.points.length; i++) {
        final p = curve.points[i];
        final x = xOf(p.spot);
        final y = yOf(showMidCurve ? p.midPnl : p.nowPnl);
        if (i == 0) {
          bsPath.moveTo(x, y);
        } else {
          bsPath.lineTo(x, y);
        }
      }
      _drawDashedPath(canvas, bsPath, bsPaint, dash: 5, gap: 3);
    }

    // 6. Current spot vertical line
    final spotX = xOf(curve.spotPrice).clamp(plotLeft, plotRight);
    final spotLinePaint = Paint()
      ..color = colorScheme.onSurfaceVariant.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    _drawDashedLine(
      canvas,
      Offset(spotX, plotTop),
      Offset(spotX, plotBottom),
      spotLinePaint,
      dash: 3,
      gap: 3,
    );

    // 7. Optional simulated spot marker
    if (simulatedSpot != null) {
      final simX = xOf(simulatedSpot!).clamp(plotLeft, plotRight);
      final simPaint = Paint()
        ..color = Colors.deepOrange
        ..strokeWidth = 1.6;
      canvas.drawLine(
          Offset(simX, plotTop), Offset(simX, plotBottom), simPaint);
      canvas.drawCircle(
          Offset(simX, zeroY), 4, Paint()..color = Colors.deepOrange);
    }

    // 8. Breakeven diamonds
    final bePaint = Paint()
      ..color = colorScheme.tertiary
      ..style = PaintingStyle.fill;
    for (final be in curve.breakevens) {
      final bx = xOf(be);
      if (bx < plotLeft || bx > plotRight) continue;
      final d = Path()
        ..moveTo(bx, zeroY - 4.5)
        ..lineTo(bx + 4.5, zeroY)
        ..lineTo(bx, zeroY + 4.5)
        ..lineTo(bx - 4.5, zeroY)
        ..close();
      canvas.drawPath(d, bePaint);
    }

    // 9. Interactive scrub crosshair
    if (scrubSpot != null) {
      final sx = xOf(scrubSpot!).clamp(plotLeft, plotRight);
      final pt = curve.interpolateAt(scrubSpot!);
      final crosshairPaint = Paint()
        ..color = colorScheme.onSurface.withValues(alpha: 0.5)
        ..strokeWidth = 1;
      canvas.drawLine(
          Offset(sx, plotTop), Offset(sx, plotBottom), crosshairPaint);
      final expY = yOf(pt.expirationPnl).clamp(plotTop, plotBottom);
      canvas.drawCircle(
        Offset(sx, expY),
        4,
        Paint()
          ..color = pt.expirationPnl >= 0 ? Colors.green : Colors.redAccent,
      );
      if (showNowCurve || showMidCurve) {
        final bsY = yOf(showMidCurve ? pt.midPnl : pt.nowPnl)
            .clamp(plotTop, plotBottom);
        canvas.drawCircle(
          Offset(sx, bsY),
          3.5,
          Paint()..color = colorScheme.primary,
        );
      }
    }

    // 10. Minimal X-axis labels (min, spot, max)
    final labelStyle = textStyle.copyWith(
      fontSize: 9.5,
      color: colorScheme.onSurfaceVariant,
    );
    _drawLabel(
      canvas,
      '\$${curve.minSpot.toStringAsFixed(0)}',
      Offset(plotLeft, plotBottom + 5),
      labelStyle,
      align: TextAlign.left,
    );
    _drawLabel(
      canvas,
      'Spot \$${curve.spotPrice.toStringAsFixed(curve.spotPrice >= 100 ? 0 : 1)}',
      Offset(spotX, plotBottom + 5),
      labelStyle.copyWith(fontWeight: FontWeight.w600),
      align: TextAlign.center,
    );
    _drawLabel(
      canvas,
      '\$${curve.maxSpot.toStringAsFixed(0)}',
      Offset(plotRight, plotBottom + 5),
      labelStyle,
      align: TextAlign.right,
    );

    // 11. Subtle top/bottom P&L callouts (masked when showBalances == false)
    final pnlLabel =
        showBalances ? '+\$${curve.maxPnl.toStringAsFixed(0)}' : '••••';
    final lossLabel =
        showBalances ? '-\$${curve.minPnl.abs().toStringAsFixed(0)}' : '••••';
    if (curve.maxPnl > 0) {
      _drawLabel(
        canvas,
        pnlLabel,
        Offset(plotLeft + 2, plotTop - 2),
        labelStyle.copyWith(color: Colors.green.shade600, fontSize: 9),
        align: TextAlign.left,
      );
    }
    if (curve.minPnl < 0) {
      _drawLabel(
        canvas,
        lossLabel,
        Offset(plotLeft + 2, plotBottom - 10),
        labelStyle.copyWith(color: Colors.redAccent, fontSize: 9),
        align: TextAlign.left,
      );
    }
  }

  Path _buildExpPath(
    double Function(double) xOf,
    double Function(double) yOf,
    double zeroY, {
    required bool closeToZero,
  }) {
    final path = Path();
    if (curve.points.isEmpty) return path;
    if (closeToZero) {
      path.moveTo(xOf(curve.points.first.spot), zeroY);
      for (final p in curve.points) {
        path.lineTo(xOf(p.spot), yOf(p.expirationPnl));
      }
      path.lineTo(xOf(curve.points.last.spot), zeroY);
      path.close();
    } else {
      for (int i = 0; i < curve.points.length; i++) {
        final p = curve.points[i];
        if (i == 0) {
          path.moveTo(xOf(p.spot), yOf(p.expirationPnl));
        } else {
          path.lineTo(xOf(p.spot), yOf(p.expirationPnl));
        }
      }
    }
    return path;
  }

  void _drawDashedPath(
    Canvas canvas,
    Path path,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    for (final metric in path.computeMetrics()) {
      double dist = 0;
      while (dist < metric.length) {
        final end = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, end), paint);
        dist += dash + gap;
      }
    }
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    final total = (end - start).distance;
    if (total <= 0) return;
    final dir = (end - start) / total;
    double dist = 0;
    while (dist < total) {
      final segEnd = math.min(dist + dash, total);
      canvas.drawLine(start + dir * dist, start + dir * segEnd, paint);
      dist += dash + gap;
    }
  }

  void _drawLabel(
    Canvas canvas,
    String text,
    Offset anchor,
    TextStyle style, {
    required TextAlign align,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    double dx = anchor.dx;
    if (align == TextAlign.center) {
      dx -= tp.width / 2;
    } else if (align == TextAlign.right) {
      dx -= tp.width;
    }
    tp.paint(canvas, Offset(dx, anchor.dy));
  }

  @override
  bool shouldRepaint(covariant _SpreadPayoffPainter oldDelegate) {
    return oldDelegate.curve != curve ||
        oldDelegate.showNowCurve != showNowCurve ||
        oldDelegate.showMidCurve != showMidCurve ||
        oldDelegate.simulatedSpot != simulatedSpot ||
        oldDelegate.scrubSpot != scrubSpot ||
        oldDelegate.showBalances != showBalances ||
        oldDelegate.colorScheme != colorScheme;
  }
}
