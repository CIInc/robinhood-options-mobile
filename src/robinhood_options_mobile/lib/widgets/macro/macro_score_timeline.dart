import 'dart:math' as math;
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';

enum _ScoreTimelineRange {
  sevenDays,
  thirtyDays,
  ninetyDays,
  ytd,
  oneYear,
}

class MacroScoreTimeline extends StatefulWidget {
  const MacroScoreTimeline({super.key, required this.history});

  final List<MacroAssessment> history;

  @override
  State<MacroScoreTimeline> createState() => _MacroScoreTimelineState();
}

class _MacroScoreTimelineState extends State<MacroScoreTimeline> {
  static const _eventChipWidth = 118.0;
  static const _eventChipSpacing = 6.0;

  final ScrollController _eventScrollController = ScrollController();
  _ScoreTimelineRange _range = _ScoreTimelineRange.thirtyDays;
  MacroAssessment? _selectedAssessment;
  _MacroTimelineEvent? _selectedEvent;

  @override
  void initState() {
    super.initState();
    final events = _buildEvents(_historyForRange(_range));
    if (events.isNotEmpty) {
      _selectedEvent = events.last;
      _selectedAssessment = events.last.assessment;
      _scrollToEvent(events.last, events);
    }
  }

  @override
  void dispose() {
    _eventScrollController.dispose();
    super.dispose();
  }

  List<MacroAssessment> get _sortedHistory {
    final sorted = List<MacroAssessment>.from(widget.history);
    sorted.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return sorted;
  }

  List<MacroAssessment> _historyForRange(_ScoreTimelineRange range) {
    final sorted = _sortedHistory;
    if (sorted.isEmpty) return sorted;

    final latest = sorted.last.timestamp;
    final cutoff = switch (range) {
      _ScoreTimelineRange.sevenDays => latest.subtract(const Duration(days: 7)),
      _ScoreTimelineRange.thirtyDays =>
        latest.subtract(const Duration(days: 30)),
      _ScoreTimelineRange.ninetyDays =>
        latest.subtract(const Duration(days: 90)),
      _ScoreTimelineRange.ytd => DateTime(latest.year, 1, 1),
      _ScoreTimelineRange.oneYear => latest.subtract(const Duration(days: 365)),
    };
    return sorted
        .where((assessment) => !assessment.timestamp.isBefore(cutoff))
        .toList();
  }

  void _selectRange(_ScoreTimelineRange range) {
    final filtered = _historyForRange(range);
    final events = _buildEvents(filtered);
    setState(() {
      _range = range;
      _selectedAssessment = filtered.isEmpty ? null : filtered.last;
      _selectedEvent = events.isEmpty ? null : events.last;
    });
    if (events.isNotEmpty) {
      _scrollToEvent(events.last, events);
    }

    final now = DateTime.now();
    final ytdDays = math.max(1, now.difference(DateTime(now.year, 1, 1)).inDays);
    final (targetLimit, targetDays) = switch (range) {
      _ScoreTimelineRange.sevenDays => (30, 7),
      _ScoreTimelineRange.thirtyDays => (45, 30),
      _ScoreTimelineRange.ninetyDays => (120, 90),
      _ScoreTimelineRange.ytd => (400, ytdDays),
      _ScoreTimelineRange.oneYear => (400, 365),
    };
    if (range == _ScoreTimelineRange.ninetyDays ||
        range == _ScoreTimelineRange.ytd ||
        range == _ScoreTimelineRange.oneYear) {
      try {
        final provider =
            Provider.of<AgenticTradingProvider>(context, listen: false);
        if (provider.macroHistoryLoadedLimit < targetLimit) {
          provider.fetchMacroHistory(
            limit: targetLimit,
            days: targetDays,
          );
        }
      } on ProviderNotFoundException {
        // Ignore when rendered in isolated widget tests without provider.
      }
    }
  }

  void _onSelectionChanged(charts.SelectionModel<DateTime> model) {
    if (!model.hasDatumSelection) return;
    final assessmentSelection = model.selectedDatum
        .map((selection) => selection.datum)
        .whereType<MacroAssessment>()
        .firstOrNull;
    if (assessmentSelection != null) {
      final history = _historyForRange(_range);
      final eventSelection = _eventNearAssessment(
        assessmentSelection,
        history,
        _buildEvents(history),
      );
      final resolvedAssessment =
          eventSelection?.assessment ?? assessmentSelection;
      if (resolvedAssessment == _selectedAssessment &&
          eventSelection?.assessment.timestamp ==
              _selectedEvent?.assessment.timestamp) {
        return;
      }
      setState(() {
        _selectedAssessment = resolvedAssessment;
        _selectedEvent = eventSelection;
      });
      if (eventSelection != null) {
        _scrollToEvent(eventSelection, _buildEvents(history));
      }
    }
  }

  void _scrollToEvent(
    _MacroTimelineEvent event,
    List<_MacroTimelineEvent> events,
  ) {
    final eventIndex = events.indexWhere(
      (item) => item.assessment.timestamp == event.assessment.timestamp,
    );
    if (eventIndex == -1) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_eventScrollController.hasClients) return;
      final position = _eventScrollController.position;
      final itemOffset = eventIndex * (_eventChipWidth + _eventChipSpacing);
      final centeredOffset =
          itemOffset - (position.viewportDimension - _eventChipWidth) / 2;
      final targetOffset = centeredOffset
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble();
      _eventScrollController.animateTo(
        targetOffset,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  _MacroTimelineEvent? _eventNearAssessment(
    MacroAssessment assessment,
    List<MacroAssessment> history,
    List<_MacroTimelineEvent> events,
  ) {
    final selectedIndex = history.indexWhere(
      (item) => item.timestamp == assessment.timestamp,
    );
    if (selectedIndex == -1) return null;

    _MacroTimelineEvent? nearestEvent;
    var nearestDistance = 2;
    for (final event in events) {
      final eventIndex = history.indexWhere(
        (item) => item.timestamp == event.assessment.timestamp,
      );
      if (eventIndex == -1) continue;
      final distance = (eventIndex - selectedIndex).abs();
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestEvent = event;
      }
    }
    return nearestEvent;
  }

  void _selectEvent(_MacroTimelineEvent event) {
    setState(() {
      _selectedAssessment = event.assessment;
      _selectedEvent = event;
    });
  }

  List<_MacroTimelineEvent> _buildEvents(List<MacroAssessment> history) {
    final events = <_MacroTimelineEvent>[];
    for (var index = 1; index < history.length; index++) {
      final previous = history[index - 1];
      final current = history[index];
      final scoreChange = current.score - previous.score;
      final statusChanged = current.status != previous.status;
      final previousIndicators = _indicatorMap(previous.indicators);
      final currentIndicators = _indicatorMap(current.indicators);
      final indicatorChanges = <String>[];

      for (final entry in currentIndicators.entries) {
        final previousIndicator = previousIndicators[entry.key];
        final currentIndicator = entry.value;
        if (previousIndicator == null || currentIndicator == null) continue;
        if (previousIndicator.signal == currentIndicator.signal) continue;

        final previousValue = previousIndicator.value;
        final currentValue = currentIndicator.value;
        final valueChange = previousValue != null && currentValue != null
            ? ' (${_formatIndicatorValue(previousValue)} to ${_formatIndicatorValue(currentValue)})'
            : '';
        indicatorChanges.add(
          '${entry.key}: ${previousIndicator.signal.replaceAll('_', ' ')} to ${currentIndicator.signal.replaceAll('_', ' ')}$valueChange',
        );
      }

      if (!statusChanged &&
          scoreChange.abs() < 10 &&
          indicatorChanges.isEmpty) {
        continue;
      }

      events.add(_MacroTimelineEvent(
        previousAssessment: previous,
        assessment: current,
        title: statusChanged
            ? '${previous.status.replaceAll('_', ' ')} to ${current.status.replaceAll('_', ' ')}'
            : indicatorChanges.length == 1
                ? '${indicatorChanges.first.split(':').first} signal changed'
                : indicatorChanges.isNotEmpty
                    ? '${indicatorChanges.length} indicator signals changed'
                    : scoreChange > 0
                        ? 'Score increased sharply'
                        : 'Score decreased sharply',
        summary:
            'Score ${previous.score} to ${current.score} (${scoreChange >= 0 ? '+' : ''}$scoreChange)',
        indicatorChanges: indicatorChanges,
      ));
    }
    return events;
  }

  Map<String, MacroIndicator?> _indicatorMap(MacroIndicators indicators) => {
        'VIX': indicators.vix,
        'TNX': indicators.tnx,
        'SPY': indicators.marketTrend,
        'QQQ': indicators.technologyLeadership,
        'CURV': indicators.yieldCurve,
        'PCR': indicators.putCallRatio,
        'BTC': indicators.btc,
        'HYG': indicators.hyg,
        'DXY': indicators.dxy,
        'GOLD': indicators.gold,
        'OIL': indicators.oil,
        'NYA': indicators.advDecline,
        'IWM': indicators.riskAppetite,
        'LQD': indicators.creditSpreads,
        'EEM': indicators.globalRisk,
        'COP': indicators.copper,
        'MOVE': indicators.interestRateVol,
        'KRE': indicators.bankingHealth,
        'RSP': indicators.breadthQuality,
        'FXI': indicators.globalLeadership,
      };

  String _formatIndicatorValue(double value) {
    final magnitude = value.abs();
    if (magnitude >= 1000) return value.toStringAsFixed(0);
    if (magnitude >= 10) return value.toStringAsFixed(1);
    return value.toStringAsFixed(2);
  }

  void _showEventDetails(BuildContext context, _MacroTimelineEvent event) {
    final colorScheme = Theme.of(context).colorScheme;
    final assessment = event.assessment;
    final divergence = assessment.signalDivergence;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.event_note, color: colorScheme.primary),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat.yMMMd()
                              .add_jm()
                              .format(assessment.timestamp),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(event.summary,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildEventMetric(
                    context,
                    'Regime',
                    assessment.status.replaceAll('_', ' '),
                  ),
                  _buildEventMetric(
                      context, 'Score', '${assessment.score}/100'),
                  _buildEventMetric(
                      context, 'Confidence', '${assessment.confidence}%'),
                  _buildEventMetric(
                    context,
                    'Breadth',
                    '${divergence.bullishCount}B / ${divergence.neutralCount}N / ${divergence.bearishCount}S',
                  ),
                ],
              ),
              if (event.previousAssessment.status != assessment.status) ...[
                const SizedBox(height: 20),
                Text('Regime Transition',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Text(
                  '${event.previousAssessment.status.replaceAll('_', ' ')}  →  ${assessment.status.replaceAll('_', ' ')}',
                  style: TextStyle(
                    color: _statusColor(context, assessment.status),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
              if (event.indicatorChanges.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('Indicator Changes (${event.indicatorChanges.length})',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                ...event.indicatorChanges.map(
                  (change) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.change_circle_outlined,
                            size: 18, color: colorScheme.primary),
                        const SizedBox(width: 8),
                        Expanded(child: Text(change)),
                      ],
                    ),
                  ),
                ),
              ],
              if (assessment.reason.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text('Assessment Reason',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                MarkdownBody(data: assessment.reason),
              ],
              if (assessment.aiAnalysis?.isNotEmpty == true) ...[
                const SizedBox(height: 20),
                Text('AI Analysis',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                MarkdownBody(data: assessment.aiAnalysis!),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEventMetric(BuildContext context, String label, String value) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Color _statusColor(BuildContext context, String status) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    switch (status.toUpperCase()) {
      case 'RISK_ON':
      case 'BULLISH':
        return isLight ? Colors.green.shade700 : Colors.green;
      case 'RISK_OFF':
      case 'BEARISH':
        return isLight ? Colors.red.shade700 : Colors.red;
      default:
        return isLight ? Colors.orange.shade800 : Colors.amber;
    }
  }

  DateFormat _axisDateFormat(List<MacroAssessment> history) {
    if (history.length < 2) return DateFormat.MMMd();
    final span = history.last.timestamp.difference(history.first.timestamp);
    if (span.inDays > 365) return DateFormat('MMM yy');
    if (span.inDays <= 2) return DateFormat('MMM d, ha');
    return DateFormat.MMMd();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final history = _historyForRange(_range);
    if (history.isEmpty) return const SizedBox.shrink();
    final events = _buildEvents(history);

    final selected = history.contains(_selectedAssessment)
        ? _selectedAssessment!
        : history.last;
    final selectedIndex = history.indexOf(selected);
    final previous = selectedIndex > 0 ? history[selectedIndex - 1] : null;
    final scoreChange =
        previous == null ? null : selected.score - previous.score;
    final selectedColor = _statusColor(context, selected.status);
    final axisColor = charts.ColorUtil.fromDartColor(
        colorScheme.onSurface.withValues(alpha: 0.55));
    final gridColor = charts.ColorUtil.fromDartColor(
        colorScheme.outline.withValues(alpha: 0.12));

    // On wider ranges (3M / YTD / 1Y), plot dots only on actual regime changes
    // so the bottom axis strip does not merge into a solid overlapping bar.
    final dotEvents = history.length > 45
        ? events
            .where((e) =>
                e.assessment.status != e.previousAssessment.status)
            .toList()
        : events;

    final series = <charts.Series<MacroAssessment, DateTime>>[
      charts.Series<MacroAssessment, DateTime>(
        id: 'Macro Score',
        data: history,
        domainFn: (assessment, _) => assessment.timestamp,
        measureFn: (assessment, _) => assessment.score,
        colorFn: (assessment, _) => charts.ColorUtil.fromDartColor(
          _statusColor(context, assessment.status),
        ),
      ),
      charts.Series<MacroAssessment, DateTime>(
        id: 'Events',
        data: dotEvents.map((event) => event.assessment).toList(),
        domainFn: (assessment, _) => assessment.timestamp,
        measureFn: (_, __) => 3,
        colorFn: (assessment, _) => charts.ColorUtil.fromDartColor(
          _statusColor(context, assessment.status),
        ),
      )..setAttribute(charts.rendererIdKey, 'eventPoints'),
      if (_selectedEvent != null)
        charts.Series<MacroAssessment, DateTime>(
          id: 'Selected Event',
          data: [_selectedEvent!.assessment],
          domainFn: (assessment, _) => assessment.timestamp,
          measureFn: (_, __) => 3,
          colorFn: (assessment, _) => charts.ColorUtil.fromDartColor(
            _statusColor(context, assessment.status),
          ),
          overlaySeries: true,
        )..setAttribute(charts.rendererIdKey, 'selectedEventPoint'),
    ];

    bool isLoadingHistory = false;
    try {
      isLoadingHistory =
          Provider.of<AgenticTradingProvider>(context).isMacroHistoryLoading;
    } on ProviderNotFoundException {
      isLoadingHistory = false;
    }
    final rangeDelta =
        history.length >= 2 ? history.last.score - history.first.score : null;
    final actualSpanDays = history.length >= 2
        ? history.last.timestamp.difference(history.first.timestamp).inDays
        : 0;
    final requestedDays = switch (_range) {
      _ScoreTimelineRange.sevenDays => 7,
      _ScoreTimelineRange.thirtyDays => 30,
      _ScoreTimelineRange.ninetyDays => 90,
      _ScoreTimelineRange.ytd => history.isNotEmpty
          ? history.last.timestamp
              .difference(DateTime(history.last.timestamp.year, 1, 1))
              .inDays
          : 0,
      _ScoreTimelineRange.oneYear => 365,
    };
    final dateFmt =
        actualSpanDays > 180 ? DateFormat('MMM d, yy') : DateFormat.MMMd();
    final spanLabel = history.length >= 2
        ? '${dateFmt.format(history.first.timestamp)} – ${dateFmt.format(history.last.timestamp)} · ${history.length} pts'
        : '${history.length} pt';
    final isPartialWindow = requestedDays > 0 &&
        history.length >= 2 &&
        actualSpanDays + 2 < requestedDays;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<_ScoreTimelineRange>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                    value: _ScoreTimelineRange.sevenDays, label: Text('1W')),
                ButtonSegment(
                    value: _ScoreTimelineRange.thirtyDays, label: Text('1M')),
                ButtonSegment(
                    value: _ScoreTimelineRange.ninetyDays, label: Text('3M')),
                ButtonSegment(
                    value: _ScoreTimelineRange.ytd, label: Text('YTD')),
                ButtonSegment(
                    value: _ScoreTimelineRange.oneYear, label: Text('1Y')),
              ],
              selected: {_range},
              onSelectionChanged: (selection) => _selectRange(selection.first),
              style: const ButtonStyle(
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          if (isLoadingHistory) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(minHeight: 2),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildLegendDot(Colors.green, 'Risk On'),
              _buildLegendDot(Colors.amber, 'Neutral'),
              _buildLegendDot(Colors.red, 'Risk Off'),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                spanLabel,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
              if (rangeDelta != null)
                Text(
                  '${rangeDelta >= 0 ? '+' : ''}${rangeDelta.toStringAsFixed(0)} pts',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: rangeDelta > 0
                            ? Colors.green
                            : (rangeDelta < 0
                                ? colorScheme.error
                                : colorScheme.onSurfaceVariant),
                      ),
                ),
              if (isPartialWindow)
                Text(
                  '(showing ${actualSpanDays}d available)',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant
                            .withValues(alpha: 0.75),
                      ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 220,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Column(
                    children: [
                      Expanded(
                          flex: 40,
                          child: ColoredBox(
                              color: Colors.green.withValues(alpha: 0.04))),
                      Expanded(
                          flex: 20,
                          child: ColoredBox(
                              color: Colors.amber.withValues(alpha: 0.04))),
                      Expanded(
                          flex: 40,
                          child: ColoredBox(
                              color: Colors.red.withValues(alpha: 0.04))),
                    ],
                  ),
                ),
                charts.TimeSeriesChart(
                  series,
                  animate: false,
                  defaultRenderer: charts.LineRendererConfig(
                    includePoints: false,
                    strokeWidthPx: 2,
                  ),
                  customSeriesRenderers: [
                    charts.PointRendererConfig<DateTime>(
                      customRendererId: 'eventPoints',
                      radiusPx: 4,
                    ),
                    charts.PointRendererConfig<DateTime>(
                      customRendererId: 'selectedEventPoint',
                      radiusPx: 6,
                      strokeWidthPx: 2,
                    ),
                  ],
                  primaryMeasureAxis: charts.NumericAxisSpec(
                    viewport: const charts.NumericExtents(0, 100),
                    tickProviderSpec: const charts.BasicNumericTickProviderSpec(
                        desiredTickCount: 5),
                    renderSpec: charts.GridlineRendererSpec(
                      labelStyle: charts.TextStyleSpec(color: axisColor),
                      lineStyle: charts.LineStyleSpec(color: gridColor),
                    ),
                  ),
                  domainAxis: charts.DateTimeAxisSpec(
                    tickFormatterSpec:
                        charts.BasicDateTimeTickFormatterSpec.fromDateFormat(
                            _axisDateFormat(history)),
                    renderSpec: charts.SmallTickRendererSpec(
                      labelStyle: charts.TextStyleSpec(color: axisColor),
                      lineStyle: charts.LineStyleSpec(color: gridColor),
                    ),
                  ),
                  selectionModels: [
                    charts.SelectionModelConfig<DateTime>(
                      type: charts.SelectionModelType.info,
                      changedListener: _onSelectionChanged,
                    ),
                    charts.SelectionModelConfig<DateTime>(
                      type: charts.SelectionModelType.action,
                      changedListener: _onSelectionChanged,
                    ),
                  ],
                  behaviors: [
                    charts.SelectNearest(
                      selectionModelType: charts.SelectionModelType.action,
                      eventTrigger: charts.SelectionTrigger.tap,
                    ),
                    charts.SelectNearest(
                      eventTrigger: charts.SelectionTrigger.tapAndDrag,
                    ),
                    charts.LinePointHighlighter(
                      selectionModelType: charts.SelectionModelType.action,
                      showHorizontalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                      showVerticalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                    ),
                    charts.LinePointHighlighter(
                      showHorizontalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                      showVerticalFollowLine:
                          charts.LinePointHighlighterFollowLineType.none,
                    ),
                    for (final selectionModelType in [
                      charts.SelectionModelType.info,
                      charts.SelectionModelType.action,
                    ])
                      charts.InitialSelection<DateTime>(
                        selectionModelType: selectionModelType,
                        selectedDataConfig: [
                          charts.SeriesDatumConfig<DateTime>(
                            'Macro Score',
                            selected.timestamp,
                          ),
                          if (_selectedEvent?.assessment.timestamp ==
                              selected.timestamp)
                            charts.SeriesDatumConfig<DateTime>(
                              'Events',
                              selected.timestamp,
                            ),
                        ],
                        shouldPreserveSelectionOnDraw: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (events.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.event, size: 16, color: colorScheme.primary),
                const SizedBox(width: 6),
                Text(
                  'Events',
                  style: Theme.of(context)
                      .textTheme
                      .labelLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 42,
              child: ListView.separated(
                controller: _eventScrollController,
                scrollDirection: Axis.horizontal,
                itemCount: events.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(width: _eventChipSpacing),
                itemBuilder: (context, index) {
                  final event = events[index];
                  return SizedBox(
                    width: _eventChipWidth,
                    child: Tooltip(
                      message: event.title,
                      child: ChoiceChip(
                        selected: event.assessment.timestamp ==
                            _selectedEvent?.assessment.timestamp,
                        avatar: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: _statusColor(
                              context,
                              event.assessment.status,
                            ),
                            shape: BoxShape.circle,
                          ),
                        ),
                        label: Text(
                          DateFormat.MMMd().format(event.assessment.timestamp),
                          // maxLines: 1,
                          // overflow: TextOverflow.ellipsis,
                        ),
                        onSelected: (_) => _selectEvent(event),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: selectedColor.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: selectedColor.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selectedColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${selected.score}',
                    style: TextStyle(
                      color: selectedColor,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selected.status.replaceAll('_', ' '),
                        style: TextStyle(
                          color: selectedColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        DateFormat.yMMMd().add_jm().format(selected.timestamp),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (scoreChange != null)
                  Text(
                    '${scoreChange >= 0 ? '+' : ''}$scoreChange',
                    style: TextStyle(
                      color: scoreChange > 0
                          ? Colors.green
                          : scoreChange < 0
                              ? Colors.red
                              : colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
          if (_selectedEvent != null) ...[
            const SizedBox(height: 8),
            Material(
              color: colorScheme.primaryContainer.withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.25)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _showEventDetails(context, _selectedEvent!),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.event, size: 20, color: colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _selectedEvent!.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(_selectedEvent!.summary),
                            if (_selectedEvent!
                                .indicatorChanges.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              ..._selectedEvent!.indicatorChanges
                                  .take(3)
                                  .map((change) => Text(
                                        change,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      )),
                              if (_selectedEvent!.indicatorChanges.length > 3)
                                Text(
                                  '+${_selectedEvent!.indicatorChanges.length - 3} more changes',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              'Tap for full event details',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: colorScheme.primary),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Tap or drag across the timeline to inspect a score.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _MacroTimelineEvent {
  const _MacroTimelineEvent({
    required this.previousAssessment,
    required this.assessment,
    required this.title,
    required this.summary,
    required this.indicatorChanges,
  });

  final MacroAssessment previousAssessment;
  final MacroAssessment assessment;
  final String title;
  final String summary;
  final List<String> indicatorChanges;
}

