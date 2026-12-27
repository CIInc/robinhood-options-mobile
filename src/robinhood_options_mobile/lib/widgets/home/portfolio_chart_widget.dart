import 'dart:math' as math;
import 'package:intl/intl.dart';
import 'package:candlesticks/candlesticks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:collection/collection.dart';
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_selection_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_store.dart';
import 'package:robinhood_options_mobile/widgets/animated_price_text.dart';
import 'package:robinhood_options_mobile/widgets/chart_time_series_widget.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_window_attribution_service.dart';
import 'package:robinhood_options_mobile/widgets/home/full_screen_portfolio_chart_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/portfolio_window_attribution_sheet.dart';
import 'package:robinhood_options_mobile/widgets/shared/accessible_legend_entry_layout.dart';

class PortfolioChartWidget extends StatefulWidget {
  final BrokerageUser brokerageUser;
  final IBrokerageService? service;
  final ChartDateSpan chartDateSpanFilter;
  final Bounds chartBoundsFilter;
  final Function(ChartDateSpan, Bounds) onFilterChanged;
  final bool isFullScreen;
  final FirebaseAnalytics? analytics;
  final FirebaseAnalyticsObserver? observer;
  final GenerativeService? generativeService;
  final User? user;
  final DocumentReference<User>? userDocRef;
  final Widget? liveStatusIndicator;

  const PortfolioChartWidget({
    super.key,
    required this.brokerageUser,
    this.service,
    required this.chartDateSpanFilter,
    required this.chartBoundsFilter,
    required this.onFilterChanged,
    this.isFullScreen = false,
    this.analytics,
    this.observer,
    this.generativeService,
    this.user,
    this.userDocRef,
    this.liveStatusIndicator,
  });

  @override
  State<PortfolioChartWidget> createState() => _PortfolioChartWidgetState();
}

class _PortfolioChartWidgetState extends State<PortfolioChartWidget> {
  PortfolioHistoricals? _previousPortfolioHistoricals;
  late ChartDateSpan _chartDateSpanFilter;
  late Bounds _chartBoundsFilter;
  bool _showCandles = false;
  DateTime? Function(double dx)? _domainResolver;

  @override
  void initState() {
    super.initState();
    _chartDateSpanFilter = widget.chartDateSpanFilter;
    _chartBoundsFilter = widget.chartBoundsFilter;
  }

  @override
  void didUpdateWidget(PortfolioChartWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.chartDateSpanFilter != oldWidget.chartDateSpanFilter) {
      _chartDateSpanFilter = widget.chartDateSpanFilter;
    }
    if (widget.chartBoundsFilter != oldWidget.chartBoundsFilter) {
      _chartBoundsFilter = widget.chartBoundsFilter;
    }
    if (widget.brokerageUser.userName != oldWidget.brokerageUser.userName) {
      _previousPortfolioHistoricals = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Selector<PortfolioHistoricalsStore, PortfolioHistoricals?>(
      selector: (context, store) {
        final baseData = store.items.firstWhereOrNull((element) =>
            element.span == convertChartSpanFilter(_chartDateSpanFilter));

        // Append hour data if available for fresher updates on all date filters
        if (baseData != null) {
          final hourData = store.items.firstWhereOrNull((element) =>
              element.span == convertChartSpanFilter(ChartDateSpan.hour));

          if (hourData != null && hourData.equityHistoricals.isNotEmpty) {
            // Find the latest timestamp in base data
            final baseMaxDate = baseData.equityHistoricals.isNotEmpty
                ? baseData.equityHistoricals
                    .map((e) => e.beginsAt!)
                    .reduce((a, b) => a.isAfter(b) ? a : b)
                : DateTime(2000);

            // Append hour data points that are newer than base data
            final newerHourData = hourData.equityHistoricals
                .where((element) => element.beginsAt!.isAfter(baseMaxDate))
                .toList();

            if (newerHourData.isNotEmpty) {
              // Create a new merged PortfolioHistoricals
              final mergedData = PortfolioHistoricals(
                baseData.adjustedOpenEquity,
                baseData.adjustedPreviousCloseEquity,
                baseData.openEquity,
                baseData.previousCloseEquity,
                baseData.openTime,
                baseData.interval,
                baseData.span,
                baseData.bounds,
                baseData.totalReturn,
                [...baseData.equityHistoricals, ...newerHourData],
                baseData.useNewHp,
              );
              return mergedData;
            }
          }
        }
        return baseData;
      },
      builder: (context, portfolioHistoricals, child) {
        final accountStore = Provider.of<AccountStore>(context);
        final showBalances = accountStore.showBalances;
        var dataToShow = portfolioHistoricals ?? _previousPortfolioHistoricals;

        if (dataToShow == null || dataToShow.equityHistoricals.isEmpty) {
          return SizedBox(
            height: 300,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Loading performance data...',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6),
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.2,
                        ),
                  ),
                ],
              ),
            ),
          );
        }

        // Determine animation state
        bool shouldAnimate = true;
        if (portfolioHistoricals != null &&
            _previousPortfolioHistoricals != null) {
          if (portfolioHistoricals.span !=
              _previousPortfolioHistoricals!.span) {
            shouldAnimate = true;
          } else if (portfolioHistoricals.equityHistoricals.length >
              _previousPortfolioHistoricals!.equityHistoricals.length) {
            shouldAnimate = false;
          } else if (portfolioHistoricals.equityHistoricals.length ==
              _previousPortfolioHistoricals!.equityHistoricals.length) {
            // Same length - check if last timestamp changed
            final currentLast =
                portfolioHistoricals.equityHistoricals.isNotEmpty
                    ? portfolioHistoricals.equityHistoricals.last.beginsAt
                    : null;
            final previousLast = _previousPortfolioHistoricals!
                    .equityHistoricals.isNotEmpty
                ? _previousPortfolioHistoricals!.equityHistoricals.last.beginsAt
                : null;
            final currentFirst =
                portfolioHistoricals.equityHistoricals.isNotEmpty
                    ? portfolioHistoricals.equityHistoricals.first.beginsAt
                    : null;
            final previousFirst =
                _previousPortfolioHistoricals!.equityHistoricals.isNotEmpty
                    ? _previousPortfolioHistoricals!
                        .equityHistoricals.first.beginsAt
                    : null;

            if (currentLast != null &&
                previousLast != null &&
                currentLast.isAfter(previousLast) &&
                currentFirst == previousFirst) {
              shouldAnimate = false;
            } else {
              shouldAnimate = false;
            }
          } else {
            // Data got shorter - full refresh
            shouldAnimate = true;
          }
        } else if (portfolioHistoricals == null) {
          // Showing old data while loading new data - don't re-animate static chart
          shouldAnimate = false;
        } else {
          // First load
          shouldAnimate = true;
        }

        if (portfolioHistoricals != null) {
          _previousPortfolioHistoricals = portfolioHistoricals;
        }

        EquityHistorical? firstHistorical;
        EquityHistorical? lastHistorical;
        double open = 0;
        double close = 0;
        double changeInPeriod = 0;
        double changePercentInPeriod = 0;

        firstHistorical = dataToShow.equityHistoricals.first;
        lastHistorical = dataToShow.equityHistoricals.last;
        var allHistoricals = dataToShow.equityHistoricals;

        open = firstHistorical.adjustedOpenEquity ??
            dataToShow.adjustedOpenEquity ??
            0.0;
        close = lastHistorical.adjustedCloseEquity ??
            lastHistorical.adjustedOpenEquity ??
            0.0;

        changeInPeriod = close - open;
        if (changeInPeriod.abs() < 0.005) {
          changeInPeriod = 0.0;
        }
        changePercentInPeriod = open > 0 ? (close / open) - 1 : 0.0;
        if (changePercentInPeriod.isNaN ||
            changePercentInPeriod.isInfinite ||
            changePercentInPeriod.abs() < 0.00005) {
          changePercentInPeriod = 0.0;
        }

        final provider = Provider.of<PortfolioHistoricalsSelectionStore>(
          context,
          listen: false,
        );
        final rangeState = context.select<PortfolioHistoricalsSelectionStore,
            ({bool mode, DateTime? start, DateTime? end})>(
          (store) => (
            mode: store.rangeSelectionMode,
            start: store.isRangeActive
                ? store.normalizedRangeStart?.beginsAt
                : null,
            end:
                store.isRangeActive ? store.normalizedRangeEnd?.beginsAt : null,
          ),
        );
        final activeRangeStart = rangeState.start;
        final activeRangeEnd = rangeState.end;
        final isRangeActive =
            activeRangeStart != null && activeRangeEnd != null;

        final hasDistinctEquitySeries = allHistoricals.any((element) {
          final eq = element.openEquity;
          final adj = element.adjustedOpenEquity;
          return eq != null &&
              eq > 0 &&
              (adj == null || (eq - adj).abs() >= 0.01);
        });
        final hasMarketValueSeries = allHistoricals.any((element) =>
            element.openMarketValue != null && element.openMarketValue! > 0);

        final lastIndex = allHistoricals.length - 1;
        double? plottedEquityFor(EquityHistorical history, int? index) {
          if (index == lastIndex) {
            return history.adjustedCloseEquity ?? history.adjustedOpenEquity;
          }
          return history.adjustedOpenEquity;
        }

        TimeSeriesChart historicalChart = TimeSeriesChart(
          [
            charts.Series<EquityHistorical, DateTime>(
              id: 'Adjusted Equity',
              colorFn: (_, __) => charts.ColorUtil.fromDartColor(
                  Theme.of(context).colorScheme.primary),
              domainFn: (EquityHistorical history, _) => history.beginsAt!,
              measureFn: (EquityHistorical history, index) =>
                  plottedEquityFor(history, index),
              labelAccessorFn: (EquityHistorical history, index) => showBalances
                  ? formatCompactNumber.format(plottedEquityFor(history, index))
                  : '••••••',
              data: allHistoricals,
            ),
            if (hasDistinctEquitySeries) ...[
              charts.Series<EquityHistorical, DateTime>(
                  id: 'Equity',
                  colorFn: (_, __) => charts.MaterialPalette.green.shadeDefault,
                  domainFn: (EquityHistorical history, _) => history.beginsAt!,
                  measureFn: (EquityHistorical history, index) =>
                      history.openEquity,
                  data: allHistoricals),
            ],
            if (hasMarketValueSeries) ...[
              charts.Series<EquityHistorical, DateTime>(
                  id: 'Market Value',
                  colorFn: (_, __) => charts.MaterialPalette.red.shadeDefault,
                  domainFn: (EquityHistorical history, _) => history.beginsAt!,
                  measureFn: (EquityHistorical history, index) =>
                      history.openMarketValue,
                  data: allHistoricals),
            ]
          ],
          key: ValueKey('portfolio-history-$showBalances'),
          animate: shouldAnimate && !rangeState.mode && !isRangeActive,
          zeroBound: false,
          open: open,
          close: close,
          showRangeAnnotationValues: showBalances,
          hidePrimaryMeasureAxisValues: !showBalances,
          domainRangeStart: isRangeActive ? activeRangeStart : null,
          domainRangeEnd: isRangeActive ? activeRangeEnd : null,
          onDomainResolverReady: (resolver) {
            _domainResolver = resolver;
          },
          seriesLegend: (hasDistinctEquitySeries || hasMarketValueSeries)
              ? charts.SeriesLegend.customLayout(
                  charts.TabularLegendContentBuilder(
                    legendLayout: charts.TabularLegendLayout.horizontalFirst(
                      cellPadding: charts.SeriesLegend.defaultCellPadding,
                    ),
                    legendEntryLayout: const AccessibleLegendEntryLayout(),
                  ),
                  position: charts.BehaviorPosition.top,
                  defaultHiddenSeries: const ['Equity', 'Market Value'],
                  entryTextStyle: charts.TextStyleSpec(
                    color: charts.ColorUtil.fromDartColor(
                      Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  showMeasures: false,
                  measureFormatter: (measure) =>
                      measure != null ? formatPercentage.format(measure) : '',
                )
              : null,
          onSelected: (charts.SelectionModel<dynamic>? model) {
            if (model?.hasAnySelection ?? false) {
              HapticFeedback.selectionClick();
            }
            final datum = (model?.selectedDatum.isNotEmpty ?? false)
                ? model!.selectedDatum.first.datum as EquityHistorical?
                : null;
            if (provider.rangeSelectionMode && datum != null) {
              provider.selectRangePoint(datum);
            } else {
              provider.selectionChanged(datum);
            }
          },
          symbolRenderer: TextSymbolRenderer(() {
            firstHistorical = dataToShow.equityHistoricals[0];
            open = firstHistorical!.adjustedOpenEquity!;
            if (provider.selection != null) {
              changeInPeriod = provider.selection!.adjustedCloseEquity! - open;
              changePercentInPeriod = open > 0
                  ? provider.selection!.adjustedCloseEquity! / open - 1
                  : 0.0;
            } else {
              changeInPeriod = close - open;
              changePercentInPeriod = open > 0 ? (close / open) - 1 : 0.0;
            }
            if (changeInPeriod.abs() < 0.005) {
              changeInPeriod = 0.0;
            }
            if (changePercentInPeriod.isNaN ||
                changePercentInPeriod.isInfinite ||
                changePercentInPeriod.abs() < 0.00005) {
              changePercentInPeriod = 0.0;
            }
            final date = formatCompactDateTimeWithHour.format(
                provider.selection != null
                    ? provider.selection!.beginsAt!.toLocal()
                    : lastHistorical!.beginsAt!.toLocal());
            final value = showBalances
                ? formatCurrency.format(provider.selection != null
                    ? provider.selection!.adjustedCloseEquity
                    : close)
                : '••••••';
            return '$value\n$date';
          },
              marginBottom: 16,
              backgroundColor: Theme.of(context).colorScheme.inverseSurface,
              textColor: Theme.of(context).colorScheme.onInverseSurface),
        );

        return Column(children: [
          Consumer<PortfolioHistoricalsSelectionStore>(
              builder: (context, value, child) {
            var selection = value.selection;
            final rStart = value.normalizedRangeStart;
            final rEnd = value.normalizedRangeEnd;
            if (value.isRangeActive && rStart != null && rEnd != null) {
              final rOpen = rStart.adjustedOpenEquity ?? open;
              final rClose = rEnd.adjustedCloseEquity ?? close;
              changeInPeriod = rClose - rOpen;
              changePercentInPeriod = rOpen > 0 ? (rClose / rOpen) - 1 : 0.0;
            } else if (selection != null) {
              changeInPeriod = selection.adjustedCloseEquity! - open;
              changePercentInPeriod =
                  open > 0 ? selection.adjustedCloseEquity! / open - 1 : 0.0;
            } else {
              changeInPeriod = close - open;
              changePercentInPeriod = open > 0 ? close / open - 1 : 0.0;
            }
            if (changeInPeriod.abs() < 0.005) {
              changeInPeriod = 0.0;
            }
            if (changePercentInPeriod.isNaN ||
                changePercentInPeriod.isInfinite ||
                changePercentInPeriod.abs() < 0.00005) {
              changePercentInPeriod = 0.0;
            }
            String? returnText = widget.brokerageUser.getDisplayText(
                changeInPeriod,
                displayValue: DisplayValue.totalReturn);
            String? returnPercentText = widget.brokerageUser.getDisplayText(
                changePercentInPeriod,
                displayValue: DisplayValue.totalReturnPercent);

            if (widget.isFullScreen) {
              // Compact single-line header for full screen with some styling
              final primary = Theme.of(context).colorScheme.primary;
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final positive =
                  isDark ? Colors.green.shade400 : Colors.green.shade800;
              final negative =
                  isDark ? Colors.red.shade400 : Colors.red.shade700;
              final neutralColor =
                  Theme.of(context).colorScheme.onSurfaceVariant;

              final changeColor = changeInPeriod > 0
                  ? positive
                  : (changeInPeriod < 0 ? negative : neutralColor);
              final changePercentColor = changePercentInPeriod > 0
                  ? positive
                  : (changePercentInPeriod < 0 ? negative : neutralColor);

              return SizedBox(
                height: 72,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Portfolio Value Badge
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                primary.withValues(alpha: 0.12),
                                Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: primary.withValues(alpha: 0.3)),
                            boxShadow: [
                              BoxShadow(
                                color: primary.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'PORTFOLIO',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Expanded(
                                child: FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: showBalances
                                      ? AnimatedPriceText(
                                          price: selection != null
                                              ? selection.adjustedCloseEquity!
                                              : close,
                                          format: formatCurrency,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                          ),
                                        )
                                      : Text(
                                          '\$••••••',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                          ),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Change Badge
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                changeColor.withValues(alpha: 0.12),
                                Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: changeColor.withValues(alpha: 0.3)),
                            boxShadow: [
                              BoxShadow(
                                color: changeColor.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${_chartDateSpanFilter.label} CHANGE',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(
                                      changeInPeriod >= 0
                                          ? Icons.trending_up_rounded
                                          : Icons.trending_down_rounded,
                                      size: 16,
                                      color: changeColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: FittedBox(
                                        alignment: Alignment.centerLeft,
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          showBalances ? returnText : '••••••',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: changeColor,
                                          ),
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
                      const SizedBox(width: 8),
                      // Change % Badge
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                changePercentColor.withValues(alpha: 0.12),
                                Theme.of(context)
                                    .colorScheme
                                    .surfaceContainerHighest,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color:
                                    changePercentColor.withValues(alpha: 0.3)),
                            boxShadow: [
                              BoxShadow(
                                color:
                                    changePercentColor.withValues(alpha: 0.08),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${_chartDateSpanFilter.label} CHANGE %',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(
                                      changePercentInPeriod >= 0
                                          ? Icons.percent_rounded
                                          : Icons.percent_outlined,
                                      size: 16,
                                      color: changePercentColor,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: FittedBox(
                                        alignment: Alignment.centerLeft,
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          returnPercentText,
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: changePercentColor,
                                          ),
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
                    ],
                  ),
                ),
              );
            }

            return SizedBox(
                child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: LayoutBuilder(builder: (context, constraints) {
                    final primary = Theme.of(context).colorScheme.primary;
                    final isDark =
                        Theme.of(context).brightness == Brightness.dark;
                    final positive =
                        isDark ? Colors.green.shade400 : Colors.green.shade800;
                    final negative =
                        isDark ? Colors.red.shade400 : Colors.red.shade700;
                    final neutralColor =
                        Theme.of(context).colorScheme.onSurfaceVariant;

                    final changeColor = changeInPeriod > 0
                        ? positive
                        : (changeInPeriod < 0 ? negative : neutralColor);

                    return Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 20),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            primary.withValues(alpha: 0.12),
                            Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.4),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.2),
                          width: 1,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'PORTFOLIO VALUE',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.1,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                      if (widget.liveStatusIndicator !=
                                          null) ...[
                                        const SizedBox(width: 6),
                                        widget.liveStatusIndicator!,
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    width: constraints.maxWidth - 100,
                                    child: FittedBox(
                                      alignment: Alignment.centerLeft,
                                      fit: BoxFit.scaleDown,
                                      child: showBalances
                                          ? AnimatedPriceText(
                                              price: selection != null
                                                  ? selection
                                                      .adjustedCloseEquity!
                                                  : close,
                                              format: formatCurrency,
                                              style: TextStyle(
                                                fontSize: 32,
                                                fontWeight: FontWeight.w900,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface,
                                                letterSpacing: -1.0,
                                              ),
                                            )
                                          : Text(
                                              '\$••••••',
                                              style: TextStyle(
                                                fontSize: 32,
                                                fontWeight: FontWeight.w900,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface,
                                                letterSpacing: -1.0,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                              IconButton(
                                icon: Icon(
                                  showBalances
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  color: primary,
                                  size: 22,
                                ),
                                onPressed: () {
                                  HapticFeedback.mediumImpact();
                                  accountStore.toggleShowBalances();
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: changeColor.withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          changeColor.withValues(alpha: 0.15),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        changeInPeriod >= 0
                                            ? Icons.trending_up_rounded
                                            : Icons.trending_down_rounded,
                                        size: 20,
                                        color: changeColor,
                                      ),
                                      const SizedBox(width: 10),
                                      Flexible(
                                        child: FittedBox(
                                          alignment: Alignment.centerLeft,
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            showBalances
                                                ? '$returnText ($returnPercentText)'
                                                : '•••••• ($returnPercentText)',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: changeColor,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${_chartDateSpanFilter.label} · ${formatCompactDate.format(
                                      selection != null
                                          ? selection.beginsAt!.toLocal()
                                          : lastHistorical!.beginsAt!.toLocal(),
                                    )}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface,
                                    ),
                                  ),
                                  Text(
                                    DateFormat.jm().format(
                                      selection != null
                                          ? selection.beginsAt!.toLocal()
                                          : lastHistorical!.beginsAt!.toLocal(),
                                    ),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
                )
              ],
            ));
          }),
          widget.isFullScreen
              ? Expanded(
                  child: Padding(
                  padding: const EdgeInsets.fromLTRB(10.0, 0.0, 10.0, 10.0),
                  child: Stack(
                    children: [
                      _showCandles && showBalances
                          ? Candlesticks(
                              candles: _generateCandles(allHistoricals),
                            )
                          : _wrapWithDragRangeSelector(
                              child: historicalChart,
                              historicals: allHistoricals,
                              provider: provider,
                            ),
                      if (showBalances)
                        Positioned(
                          top: 0,
                          right: 0,
                          child: IconButton(
                            icon: Icon(_showCandles
                                ? Icons.show_chart
                                : Icons.candlestick_chart),
                            onPressed: () {
                              setState(() {
                                _showCandles = !_showCandles;
                              });
                            },
                          ),
                        ),
                    ],
                  ),
                ))
              : Stack(
                  children: [
                    SizedBox(
                        height: 300,
                        child: Padding(
                          padding:
                              const EdgeInsets.fromLTRB(10.0, 0.0, 10.0, 10.0),
                          child: _wrapWithDragRangeSelector(
                            child: historicalChart,
                            historicals: allHistoricals,
                            provider: provider,
                          ),
                        )),
                    Positioned(
                      top: (hasDistinctEquitySeries || hasMarketValueSeries)
                          ? 34
                          : 0,
                      right: 0,
                      child: IconButton(
                        icon: const Icon(Icons.fullscreen),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  FullScreenPortfolioChartWidget(
                                brokerageUser: widget.brokerageUser,
                                service: widget.service,
                                chartDateSpanFilter: widget.chartDateSpanFilter,
                                chartBoundsFilter: widget.chartBoundsFilter,
                                onFilterChanged: widget.onFilterChanged,
                                analytics: widget.analytics,
                                observer: widget.observer,
                                generativeService: widget.generativeService,
                                user: widget.user,
                                userDocRef: widget.userDocRef,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
          Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 10.0, vertical: 2.0),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  avatar: const Icon(Icons.date_range_rounded, size: 16),
                  label: Text(
                    provider.rangeSelectionMode
                        ? (isRangeActive ? 'Range selected' : 'Drag to select')
                        : 'Select range',
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: provider.rangeSelectionMode,
                  visualDensity: VisualDensity.compact,
                  onSelected: (selected) {
                    HapticFeedback.selectionClick();
                    provider.setRangeSelectionMode(selected);
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.insights_rounded, size: 16),
                  label: const Text(
                    'Why it moved?',
                    style: TextStyle(fontSize: 12),
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    final startPt = (isRangeActive
                            ? provider.normalizedRangeStart
                            : null) ??
                        firstHistorical!;
                    final endPt =
                        (isRangeActive ? provider.normalizedRangeEnd : null) ??
                            (provider.selection ?? lastHistorical!);
                    if (startPt.beginsAt == null || endPt.beginsAt == null) {
                      return;
                    }
                    final rawStart = startPt.beginsAt!;
                    final rawEnd = endPt.beginsAt!;
                    final utcStart = (dataToShow.useNewHp == true)
                        ? PortfolioWindowAttributionService
                            .easternWallClockToUtc(rawStart)
                        : rawStart.toUtc();
                    final utcEnd = (dataToShow.useNewHp == true)
                        ? PortfolioWindowAttributionService
                            .easternWallClockToUtc(rawEnd)
                        : rawEnd.toUtc();
                    PortfolioWindowAttributionSheet.show(
                      context,
                      brokerageUser: widget.brokerageUser,
                      service: widget.service,
                      startTime: utcStart,
                      endTime: utcEnd,
                      startEquity: startPt.adjustedOpenEquity ?? open,
                      endEquity: endPt.adjustedCloseEquity ?? close,
                      chartDateSpan: _chartDateSpanFilter,
                      bounds: _chartBoundsFilter,
                      analytics: widget.analytics,
                      observer: widget.observer,
                      generativeService: widget.generativeService,
                      user: widget.user,
                      userDocRef: widget.userDocRef,
                    );
                  },
                ),
                if (isRangeActive)
                  ActionChip(
                    avatar: const Icon(Icons.close_rounded, size: 14),
                    label: const Text(
                      'Clear',
                      style: TextStyle(fontSize: 12),
                    ),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      provider.clearRange(exitMode: true);
                    },
                  ),
              ],
            ),
          ),
          SizedBox(
              height: 56,
              child: ListView.builder(
                padding: const EdgeInsets.all(5.0),
                scrollDirection: Axis.horizontal,
                itemBuilder: (context, index) {
                  return Row(children: [
                    _buildChip(ChartDateSpan.hour),
                    _buildChip(ChartDateSpan.day),
                    _buildChip(ChartDateSpan.week),
                    _buildChip(ChartDateSpan.month),
                    _buildChip(ChartDateSpan.month_3),
                    _buildChip(ChartDateSpan.ytd),
                    _buildChip(ChartDateSpan.year),
                    _buildChip(ChartDateSpan.all),
                    Container(width: 10),
                    _buildBoundsChip('Regular Hours', Bounds.regular),
                    _buildBoundsChip('24/7 Hours', Bounds.t24_7),
                  ]);
                },
                itemCount: 1,
              )),
          if (widget.isFullScreen) const SizedBox(height: 25),
        ]);
      },
    );
  }

  Widget _wrapWithDragRangeSelector({
    required Widget child,
    required List<EquityHistorical> historicals,
    required PortfolioHistoricalsSelectionStore provider,
  }) {
    if (!provider.rangeSelectionMode || historicals.isEmpty) {
      return child;
    }

    EquityHistorical pointForDx(double dx, double width) {
      final resolver = _domainResolver;
      if (resolver != null) {
        final domainTime = resolver(dx);
        if (domainTime != null) {
          EquityHistorical nearest = historicals.first;
          int bestDiff = -1;
          for (final bar in historicals) {
            final ts = bar.beginsAt;
            if (ts == null) continue;
            final diff = (ts.difference(domainTime).inMilliseconds).abs();
            if (bestDiff < 0 || diff < bestDiff) {
              bestDiff = diff;
              nearest = bar;
            }
          }
          return nearest;
        }
      }
      final safeWidth = width <= 0 ? 1.0 : width;
      final ratio = (dx / safeWidth).clamp(0.0, 1.0);
      final idx = (ratio * (historicals.length - 1)).round();
      return historicals[idx];
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (event) {
            HapticFeedback.selectionClick();
            provider.beginDragRange(
              pointForDx(event.localPosition.dx, width),
            );
          },
          onPointerMove: (event) {
            provider.updateDragRange(
              pointForDx(event.localPosition.dx, width),
            );
          },
          onPointerUp: (_) {
            HapticFeedback.selectionClick();
          },
          // Claim horizontal drag in the gesture arena so parent scroll views
          // do not hijack the gesture mid-selection.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {},
            onHorizontalDragUpdate: (_) {},
            onHorizontalDragEnd: (_) {},
            child: AbsorbPointer(child: child),
          ),
        );
      },
    );
  }

  Widget _buildChip(ChartDateSpan span) {
    return Padding(
      padding: const EdgeInsets.all(4.0),
      child: ChoiceChip(
        label: Text(span.label),
        selected: _chartDateSpanFilter == span,
        onSelected: (bool value) {
          if (value) {
            HapticFeedback.lightImpact();
            Provider.of<PortfolioHistoricalsSelectionStore>(context,
                    listen: false)
                .clearRange();
            setState(() {
              _chartDateSpanFilter = span;
            });
            widget.onFilterChanged(span, _chartBoundsFilter);
          }
        },
      ),
    );
  }

  Widget _buildBoundsChip(String label, Bounds bounds) {
    return Padding(
      padding: const EdgeInsets.all(4.0),
      child: ChoiceChip(
        label: Text(label),
        selected: _chartBoundsFilter == bounds,
        onSelected: (bool value) {
          if (value) {
            HapticFeedback.lightImpact();
            Provider.of<PortfolioHistoricalsSelectionStore>(context,
                    listen: false)
                .clearRange();
            setState(() {
              _chartBoundsFilter = bounds;
            });
            widget.onFilterChanged(_chartDateSpanFilter, bounds);
          }
        },
      ),
    );
  }

  List<Candle> _generateCandles(List<EquityHistorical> historicals) {
    if (historicals.isEmpty) return [];

    // Determine bucket size based on total points to get roughly 60 candles
    int bucketSize = (historicals.length / 60).ceil();
    if (bucketSize < 2) {
      bucketSize = 2; // Ensure at least 2 points to have some High/Low diff
    }

    List<Candle> candles = [];
    for (int i = 0; i < historicals.length; i += bucketSize) {
      int end = (i + bucketSize < historicals.length)
          ? i + bucketSize
          : historicals.length;
      var chunk = historicals.sublist(i, end);

      double open = chunk.first.adjustedOpenEquity ?? 0;
      double close = chunk.last.adjustedCloseEquity ?? 0;

      // Calculate High/Low from the chunk
      double high = chunk
          .map((e) =>
              math.max(e.adjustedOpenEquity ?? 0, e.adjustedCloseEquity ?? 0))
          .reduce(math.max);
      double low = chunk
          .map((e) =>
              math.min(e.adjustedOpenEquity ?? 0, e.adjustedCloseEquity ?? 0))
          .reduce(math.min);

      // Ensure values are positive to avoid log10(0) errors in candlesticks package
      const double minPrice = 0.01;
      if (high < minPrice) high = minPrice;
      if (low < minPrice) low = minPrice;
      if (open < minPrice) open = minPrice;
      if (close < minPrice) close = minPrice;

      // Ensure high > low to prevent log10(0) error when range is zero
      if (high <= low) {
        high = low + 0.0001;
      }

      // Volume is not available in EquityHistorical, set to 1 to avoid log10(0) error
      double volume = 1;

      candles.add(Candle(
        date: chunk.first.beginsAt!,
        high: high,
        low: low,
        open: open,
        close: close,
        volume: volume,
      ));
    }
    // Candlesticks package expects newest first
    return candles.reversed.toList();
  }
}
