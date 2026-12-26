import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';

/// A single timestamped point for an indicator sparkline.
class IndicatorHistoryPoint {
  final DateTime timestamp;
  final double value;

  const IndicatorHistoryPoint({required this.timestamp, required this.value});
}

/// Maps a macro indicator symbol to a tradable ETF proxy ticker, or null
/// if the indicator is a non-tradable index/ratio.
String? tradableProxySymbol(String symbol) {
  switch (symbol.toUpperCase()) {
    case 'SPY':
    case 'QQQ':
    case 'HYG':
    case 'LQD':
    case 'TIP':
    case 'KRE':
    case 'EEM':
    case 'FXI':
    case 'IWM':
    case 'BTC':
      return symbol.toUpperCase();
    case 'GOLD':
      return 'GLD';
    case 'OIL':
      return 'USO';
    case 'COP':
    case 'HG=F':
      return 'CPER';
    default:
      return null;
  }
}

/// Extracts historical timestamped values for a given macro indicator symbol
/// from already-loaded [history] (chronological order, capped to [maxPoints]).
List<IndicatorHistoryPoint> extractIndicatorHistoryPoints(
  List<MacroAssessment> history,
  String symbol, {
  int maxPoints = 30,
}) {
  if (history.isEmpty) return const [];
  final sorted = List<MacroAssessment>.from(history)
    ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  final tail = sorted.length > maxPoints
      ? sorted.sublist(sorted.length - maxPoints)
      : sorted;

  double? pick(MacroIndicators ind) {
    switch (symbol.toUpperCase()) {
      case 'VIX':
        return ind.vix.value;
      case 'TNX':
        return ind.tnx.value;
      case 'SPY':
        return ind.marketTrend.value;
      case 'QQQ':
        return ind.technologyLeadership?.value;
      case 'CURV':
        return ind.yieldCurve?.value;
      case 'TIP':
        return ind.inflationExpectations?.value;
      case 'PCCR':
        return ind.putCallRatio?.value;
      case 'BTC':
        return ind.btc?.value;
      case 'HYG':
        return ind.hyg?.value;
      case 'DXY':
        return ind.dxy?.value;
      case 'GOLD':
        return ind.gold?.value;
      case 'OIL':
        return ind.oil?.value;
      case 'NYA':
        return ind.advDecline?.value;
      case 'IWM':
        return ind.riskAppetite?.value;
      case 'LQD':
        return ind.creditSpreads?.value;
      case 'EEM':
        return ind.globalRisk?.value;
      case 'COP':
      case 'HG=F':
        return ind.copper?.value;
      case '^MOVE':
        return ind.interestRateVol?.value;
      case 'KRE':
        return ind.bankingHealth?.value;
      case 'RSP/SPY':
        return ind.breadthQuality?.value;
      case 'FXI':
        return ind.globalLeadership?.value;
      default:
        return null;
    }
  }

  final points = <IndicatorHistoryPoint>[];
  for (final a in tail) {
    final v = pick(a.indicators);
    if (v != null) {
      points.add(IndicatorHistoryPoint(timestamp: a.timestamp, value: v));
    }
  }
  return points;
}

/// Interactive 30D sparkline painted from cached macro assessment history.
/// Tap or drag horizontally to inspect exact date & value.
class IndicatorSparkline extends StatefulWidget {
  final List<IndicatorHistoryPoint> points;
  final Color color;
  final String? unit;

  const IndicatorSparkline({
    super.key,
    required this.points,
    required this.color,
    this.unit,
  });

  @override
  State<IndicatorSparkline> createState() => _IndicatorSparklineState();
}

class _IndicatorSparklineState extends State<IndicatorSparkline> {
  int? _selectedIndex;

  String _fmt(double v) => widget.unit == '\$'
      ? '\$${v.toStringAsFixed(2)}'
      : '${v.toStringAsFixed(2)}${widget.unit ?? ''}';

  void _updateSelection(Offset localPos, double width) {
    if (widget.points.length < 2 || width <= 0) return;
    final norm = (localPos.dx / width).clamp(0.0, 1.0);
    final idx = (norm * (widget.points.length - 1)).round();
    if (_selectedIndex != idx) {
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.length < 2) return const SizedBox.shrink();
    final colorScheme = Theme.of(context).colorScheme;
    final values = widget.points.map((p) => p.value).toList();
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final selected =
        _selectedIndex != null ? widget.points[_selectedIndex!] : null;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                selected != null
                    ? DateFormat.MMMd().format(selected.timestamp)
                    : 'Recent Trend (${widget.points.length} pts)',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected != null
                          ? widget.color
                          : colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
              ),
              Text(
                selected != null
                    ? _fmt(selected.value)
                    : '${_fmt(minVal)} – ${_fmt(maxVal)}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected != null
                          ? colorScheme.onSurface
                          : colorScheme.onSurfaceVariant,
                      fontWeight:
                          selected != null ? FontWeight.w700 : FontWeight.w500,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) =>
                  _updateSelection(d.localPosition, constraints.maxWidth),
              onHorizontalDragStart: (d) =>
                  _updateSelection(d.localPosition, constraints.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _updateSelection(d.localPosition, constraints.maxWidth),
              onHorizontalDragEnd: (_) => setState(() => _selectedIndex = null),
              onTapUp: (_) => setState(() => _selectedIndex = null),
              child: SizedBox(
                height: 46,
                width: double.infinity,
                child: CustomPaint(
                  painter: _SparklinePainter(
                    values: values,
                    color: widget.color,
                    selectedIndex: _selectedIndex,
                    surfaceColor: colorScheme.surface,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> values;
  final Color color;
  final int? selectedIndex;
  final Color surfaceColor;

  const _SparklinePainter({
    required this.values,
    required this.color,
    required this.selectedIndex,
    required this.surfaceColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final minVal = values.reduce(math.min);
    final maxVal = values.reduce(math.max);
    final span = (maxVal - minVal).abs() < 1e-9 ? 1.0 : (maxVal - minVal);

    final path = Path();
    final fillPath = Path();
    final pts = <Offset>[];
    for (var i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final norm = (values[i] - minVal) / span;
      final y = size.height - 5 - norm * (size.height - 10);
      final pt = Offset(x, y);
      pts.add(pt);
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
        fillPath.moveTo(pt.dx, size.height);
        fillPath.lineTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
        fillPath.lineTo(pt.dx, pt.dy);
      }
    }
    fillPath.lineTo(pts.last.dx, size.height);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.22),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, stroke);

    final activeIdx = selectedIndex ?? (pts.length - 1);
    final activePt = pts[activeIdx.clamp(0, pts.length - 1)];

    if (selectedIndex != null) {
      final guide = Paint()
        ..color = color.withValues(alpha: 0.35)
        ..strokeWidth = 1.0;
      canvas.drawLine(
        Offset(activePt.dx, 0),
        Offset(activePt.dx, size.height),
        guide,
      );
    }

    canvas.drawCircle(activePt, 4.5, Paint()..color = surfaceColor);
    canvas.drawCircle(activePt, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.color != color ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.surfaceColor != surfaceColor;
}

class _ThresholdSpec {
  final double min;
  final double max;
  final double lowEnd;
  final double midEnd;
  final String lowLabel;
  final String midLabel;
  final String highLabel;
  final bool inverted; // true when higher value = more stress

  const _ThresholdSpec({
    required this.min,
    required this.max,
    required this.lowEnd,
    required this.midEnd,
    required this.lowLabel,
    required this.midLabel,
    required this.highLabel,
    this.inverted = true,
  });
}

_ThresholdSpec? _thresholdSpecFor(String symbol) {
  switch (symbol.toUpperCase()) {
    case 'VIX':
      return const _ThresholdSpec(
        min: 10,
        max: 40,
        lowEnd: 20,
        midEnd: 30,
        lowLabel: '< 20 Calm',
        midLabel: '20–30 Elevated',
        highLabel: '> 30 Stress',
      );
    case '^MOVE':
      return const _ThresholdSpec(
        min: 50,
        max: 160,
        lowEnd: 90,
        midEnd: 120,
        lowLabel: '< 90 Calm',
        midLabel: '90–120 Elevated',
        highLabel: '> 120 Stress',
      );
    case 'TNX':
      return const _ThresholdSpec(
        min: 2.0,
        max: 6.0,
        lowEnd: 3.5,
        midEnd: 4.5,
        lowLabel: '< 3.5% Low',
        midLabel: '3.5–4.5% Mod',
        highLabel: '> 4.5% High',
      );
    case 'CURV':
      return const _ThresholdSpec(
        min: -1.5,
        max: 1.5,
        lowEnd: 0.0,
        midEnd: 0.5,
        lowLabel: '< 0% Inverted',
        midLabel: '0–0.5% Flat',
        highLabel: '> 0.5% Normal',
        inverted: false,
      );
    case 'PCCR':
      return const _ThresholdSpec(
        min: 0.3,
        max: 1.3,
        lowEnd: 0.6,
        midEnd: 0.9,
        lowLabel: '< 0.6 Greed',
        midLabel: '0.6–0.9 Balanced',
        highLabel: '> 0.9 Fear',
        inverted: false,
      );
    default:
      return null;
  }
}

/// Visual 3-zone threshold bar showing where [value] sits relative to key levels.
class IndicatorThresholdBar extends StatelessWidget {
  final String symbol;
  final double? value;

  const IndicatorThresholdBar({
    super.key,
    required this.symbol,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final spec = _thresholdSpecFor(symbol);
    final v = value;
    if (spec == null || v == null) return const SizedBox.shrink();

    final colorScheme = Theme.of(context).colorScheme;
    final norm = ((v - spec.min) / (spec.max - spec.min)).clamp(0.0, 1.0);
    final flex1 = (((spec.lowEnd - spec.min) / (spec.max - spec.min)) * 100)
        .round()
        .clamp(1, 98);
    final flex2 = (((spec.midEnd - spec.lowEnd) / (spec.max - spec.min)) * 100)
        .round()
        .clamp(1, 98);
    final flex3 = (((spec.max - spec.midEnd) / (spec.max - spec.min)) * 100)
        .round()
        .clamp(1, 98);

    final c1 = spec.inverted ? Colors.green : Colors.red;
    const c2 = Colors.amber;
    final c3 = spec.inverted ? Colors.red : Colors.green;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final markerX = (norm * constraints.maxWidth - 6)
                .clamp(0.0, constraints.maxWidth - 12);
            return Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.centerLeft,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: 8,
                    child: Row(
                      children: [
                        Expanded(flex: flex1, child: Container(color: c1)),
                        Expanded(flex: flex2, child: Container(color: c2)),
                        Expanded(flex: flex3, child: Container(color: c3)),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: markerX,
                  child: Container(
                    width: 12,
                    height: 16,
                    decoration: BoxDecoration(
                      color: colorScheme.onSurface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: colorScheme.surface, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.28),
                          blurRadius: 3,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              spec.lowLabel,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            Text(
              spec.midLabel,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            Text(
              spec.highLabel,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ],
    );
  }
}
