import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/futures_position_store.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/futures_margin_risk_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';
import 'package:robinhood_options_mobile/widgets/chart_bar_widget.dart';
import 'package:robinhood_options_mobile/widgets/future_instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_live_activity_sheet.dart';
import 'package:robinhood_options_mobile/widgets/futures_margin_risk_card.dart';
import 'package:robinhood_options_mobile/widgets/futures_order_entry_sheet.dart';
import 'package:robinhood_options_mobile/widgets/futures_positions_page_widget.dart';
import 'package:robinhood_options_mobile/widgets/chart_pie_widget.dart' as pie;
import 'package:robinhood_options_mobile/widgets/pnl_badge.dart';
import 'package:robinhood_options_mobile/widgets/animated_price_text.dart';
import 'package:robinhood_options_mobile/widgets/synchronized_scroll_controller.dart';

enum _FuturesChartMeasure {
  notional('Notional'),
  totalCost('Total Cost'),
  marginRequirement('Margin Requirement'),
  openPnl('Open P&L'),
  dayPnl('Day P&L'),
  realizedPnl('Realized P&L');

  const _FuturesChartMeasure(this.label);

  final String label;
}

class FuturesPositionsWidget extends StatefulWidget {
  const FuturesPositionsWidget(
    this.brokerageUser,
    this.service,
    this.futuresPositions, {
    super.key,
    required this.analytics,
    required this.observer,
    required this.generativeService,
    required this.user,
    required this.userDocRef,
    this.showList = false,
    this.showGroupHeader = true,
    this.showEmptyState = false,
    this.disableNavigation = false,
    this.showFullMarginRiskCard = false,
    this.chartRowLimit,
  });

  final bool showList;
  final bool showGroupHeader;
  final bool showEmptyState;
  final bool disableNavigation;
  final bool showFullMarginRiskCard;
  final int? chartRowLimit;
  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final BrokerageUser brokerageUser;
  final IBrokerageService service;
  final GenerativeService generativeService;
  final List<dynamic> futuresPositions;
  final User? user;
  final DocumentReference<User>? userDocRef;

  @override
  State<FuturesPositionsWidget> createState() => _FuturesPositionsWidgetState();
}

class _FuturesPositionsWidgetState extends State<FuturesPositionsWidget> {
  late FuturesPositionStore store;
  final SynchronizedScrollControllerGroup _scrollGroup =
      SynchronizedScrollControllerGroup();
  final ValueNotifier<pie.PieChartData?> _selectedPieDatumNotifier =
      ValueNotifier<pie.PieChartData?>(null);
  bool _pieHasAnimated = false;
  _FuturesChartMeasure _chartMeasure = _FuturesChartMeasure.openPnl;
  bool _sortDescending = true;

  @override
  void dispose() {
    _selectedPieDatumNotifier.dispose();
    super.dispose();
  }

  bool _shouldShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
      return true;
    }
  }

  void _showAggregateTradeDisabled(BuildContext context) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
              'Trading actions are disabled in Aggregate View. Switch to a single account to trade.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _handleNavigation(BuildContext context, VoidCallback action) {
    if (widget.disableNavigation) {
      _showAggregateTradeDisabled(context);
      return;
    }
    action();
  }

  String _positionSymbol(dynamic position) {
    if (position is! Map) {
      return 'Other';
    }
    final contract = position['contract'];
    final product = position['product'];
    final symbol = contract is Map
        ? (contract['rootSymbol'] ??
                contract['symbol'] ??
                contract['displaySymbol'] ??
                position['contractId'] ??
                'Other')
            .toString()
        : product is Map
            ? (product['symbol'] ??
                    product['displaySymbol'] ??
                    position['contractId'] ??
                    'Other')
                .toString()
            : (position['rootSymbol'] ??
                    position['symbol'] ??
                    position['contractId'] ??
                    'Other')
                .toString();
    return symbol.split(':').first;
  }

  double _positionChartValue(dynamic position) {
    if (position is! Map) {
      return 0;
    }

    double readValue(String key) =>
        double.tryParse(position[key]?.toString() ?? '0') ?? 0;

    switch (_chartMeasure) {
      case _FuturesChartMeasure.notional:
        return readValue('notionalValue').abs();
      case _FuturesChartMeasure.totalCost:
        final contract = position['contract'];
        final multiplier = contract is Map
            ? double.tryParse(contract['multiplier']?.toString() ?? '0') ?? 0
            : 0;
        return readValue('avgTradePrice') *
            readValue('quantity').abs() *
            multiplier;
      case _FuturesChartMeasure.marginRequirement:
        return readValue('marginRequirement');
      case _FuturesChartMeasure.openPnl:
        return readValue('openPnlCalc');
      case _FuturesChartMeasure.dayPnl:
        return readValue('dayPnlCalc');
      case _FuturesChartMeasure.realizedPnl:
        return readValue('realizedPnl');
    }
  }

  void _showChartMeasurePicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.35,
          maxChildSize: 0.9,
          builder: (context, scrollController) => Column(
            children: [
              ListTile(
                leading: const Icon(Icons.bar_chart_rounded),
                title: const Text('Primary Measure'),
                subtitle: const Text('Choose how to display futures positions'),
              ),
              Expanded(
                child: RadioGroup<_FuturesChartMeasure>(
                  groupValue: _chartMeasure,
                  onChanged: (value) {
                    if (value == null) {
                      return;
                    }
                    setState(() => _chartMeasure = value);
                    Navigator.pop(sheetContext);
                  },
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: _FuturesChartMeasure.values.length,
                    itemBuilder: (context, index) {
                      final measure = _FuturesChartMeasure.values[index];
                      return RadioListTile<_FuturesChartMeasure>(
                        title: Text(measure.label),
                        value: measure,
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToPosition(BuildContext context, dynamic position) {
    if (position is! Map<String, dynamic>) {
      return;
    }
    _handleNavigation(context, () {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => FutureInstrumentWidget(
            brokerageUser: widget.brokerageUser,
            service: widget.service,
            position: position,
            analytics: widget.analytics,
            observer: widget.observer,
            generativeService: widget.generativeService,
            user: widget.user,
            userDocRef: widget.userDocRef,
          ),
        ),
      );
    });
  }

  @override
  void initState() {
    super.initState();
    store = FuturesPositionStore();
    store.addAll(widget.futuresPositions);
  }

  @override
  void didUpdateWidget(covariant FuturesPositionsWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.futuresPositions != widget.futuresPositions) {
      store.removeAll();
      store.addAll(widget.futuresPositions);
    }
  }

  @override
  Widget build(BuildContext context) {
    // If using store inside, we want reactive updates.
    // Since we create store locally, we should use ChangeNotifierProvider.value wrapping the content
    // OR just use the store directly and use AnimatedBuilder or similar if we expect changes?
    // The parent (Home) passes a StreamBuilder result, so `futuresPositions` updates when stream updates.
    // So `didUpdateWidget` handles data refreshes.
    // However, existing logic used `Consumer`.
    // We can wrap our build method in `ChangeNotifierProvider.value`.

    return ChangeNotifierProvider<FuturesPositionStore>.value(
        value: store,
        child: Consumer<FuturesPositionStore>(
            builder: (context, localStore, child) {
          final showBalances = _shouldShowBalances(context);
          final mask = OptionLiveActivitySession.maskedPlaceholder;
          final items = localStore.items;
          if (items.isEmpty) {
            if (!widget.showEmptyState) {
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            }
            return SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.candlestick_chart_outlined,
                        size: 48,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'No futures positions',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Open futures contracts will appear here.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          final sortedItems = List<dynamic>.from(items)
            ..sort((a, b) {
              final va = _positionChartValue(a);
              final vb = _positionChartValue(b);
              return _sortDescending ? vb.compareTo(va) : va.compareTo(vb);
            });
          final contracts = items.fold<double>(0, (total, position) {
            if (position is! Map) {
              return total;
            }
            final quantity =
                double.tryParse(position['quantity']?.toString() ?? '0') ?? 0;
            return total + quantity.abs();
          });
          final notionalEntries = localStore.notionalDistribution.entries
              .where((entry) => entry.value > 0)
              .toList();
          final chartValuesBySymbol = <String, double>{};
          for (final position in items) {
            if (position is Map) {
              final symbol = _positionSymbol(position);
              chartValuesBySymbol[symbol] = (chartValuesBySymbol[symbol] ?? 0) +
                  _positionChartValue(position);
            }
          }
          final sortedChartEntries = chartValuesBySymbol.entries.toList()
            ..sort((a, b) => _sortDescending
                ? b.value.compareTo(a.value)
                : a.value.compareTo(b.value));
          final chartEntries = widget.chartRowLimit == null
              ? sortedChartEntries
              : sortedChartEntries.take(widget.chartRowLimit!).toList();
          final chartRowsOmitted =
              sortedChartEntries.length - chartEntries.length;
          final grossNotional = notionalEntries.fold<double>(
            0,
            (total, entry) => total + entry.value,
          );
          final compactCurrency = NumberFormat.compactSimpleCurrency();
          final chartData = chartEntries
              .map((entry) => {
                    'domain': entry.key,
                    'measure': entry.value,
                    'label': showBalances
                        ? compactCurrency.format(entry.value)
                        : '••••',
                  })
              .toList();
          final chartSeries = <charts.Series<dynamic, String>>[
            charts.Series<dynamic, String>(
              id: _chartMeasure.label,
              data: chartData,
              seriesColor: charts.ColorUtil.fromDartColor(
                Theme.of(context).brightness == Brightness.light
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.primaryContainer,
              ),
              domainFn: (datum, _) => datum['domain'],
              measureFn: (datum, _) => datum['measure'],
              labelAccessorFn: (datum, _) => datum['label'],
              insideLabelStyleAccessorFn: (datum, index) =>
                  charts.TextStyleSpec(
                fontSize: 14,
                color: charts.ColorUtil.fromDartColor(
                  Theme.of(context).brightness == Brightness.light
                      ? Theme.of(context).colorScheme.surface
                      : Theme.of(context).colorScheme.inverseSurface,
                ),
              ),
              outsideLabelStyleAccessorFn: (datum, index) =>
                  charts.TextStyleSpec(
                fontSize: 14,
                color: charts.ColorUtil.fromDartColor(
                  Theme.of(context).textTheme.labelSmall!.color!,
                ),
              ),
            ),
          ];
          final axisLabelColor =
              Theme.of(context).brightness == Brightness.light
                  ? charts.MaterialPalette.gray.shade700
                  : charts.MaterialPalette.gray.shade500;
          final openPnlChart = BarChart(
            chartSeries,
            barGroupingType: null,
            renderer: charts.BarRendererConfig(
              groupingType: charts.BarGroupingType.stacked,
              barRendererDecorator: charts.BarLabelDecorator<String>(),
              cornerStrategy: const charts.ConstCornerStrategy(10),
            ),
            primaryMeasureAxis: charts.NumericAxisSpec(
              renderSpec: showBalances
                  ? charts.GridlineRendererSpec(
                      labelStyle: charts.TextStyleSpec(color: axisLabelColor),
                    )
                  : const charts.NoneRenderSpec(),
              tickFormatterSpec:
                  charts.BasicNumericTickFormatterSpec.fromNumberFormat(
                compactCurrency,
              ),
            ),
            domainAxis: charts.OrdinalAxisSpec(
              renderSpec: charts.SmallTickRendererSpec(
                labelStyle: charts.TextStyleSpec(color: axisLabelColor),
              ),
            ),
            behaviors: [charts.SeriesLegend()],
            onSelected: (dynamic selected) {
              if (selected == null) {
                return;
              }
              final position = items.cast<dynamic>().firstWhere(
                    (item) => _positionSymbol(item) == selected['domain'],
                    orElse: () => null,
                  );
              _navigateToPosition(context, position);
            },
            clearSelectionAfterSelect: true,
          );
          void openFuturesPage() {
            _handleNavigation(context, () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => FuturesPositionsPageWidget(
                    widget.brokerageUser,
                    widget.service,
                    widget.futuresPositions,
                    analytics: widget.analytics,
                    observer: widget.observer,
                    generativeService: widget.generativeService,
                    user: widget.user,
                    userDocRef: widget.userDocRef,
                  ),
                ),
              );
            });
          }

          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (widget.showGroupHeader)
                      InkWell(
                        onTap: !widget.showList ? openFuturesPage : null,
                        child: Padding(
                          padding:
                              const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 6.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(
                                  Icons.candlestick_chart,
                                  size: 18,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Futures',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              fontSize: 19,
                                              fontWeight: FontWeight.bold),
                                    ),
                                    Text(
                                      '${formatCompactNumber.format(items.length)} ${items.length == 1 ? 'position' : 'positions'}, ${formatCompactNumber.format(contracts)} ${contracts == 1 ? 'contract' : 'contracts'}${chartRowsOmitted > 0 ? ', charting top ${chartEntries.length}' : ''}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _chartMeasure =
                                        _FuturesChartMeasure.openPnl;
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      8.0, 8.0, 0.0, 8.0),
                                  child: showBalances
                                      ? AnimatedPriceText(
                                          price: localStore.totalOpenPnl,
                                          format: formatCurrency,
                                          style: TextStyle(
                                            fontSize: assetValueFontSize,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                          ),
                                          textAlign: TextAlign.right,
                                        )
                                      : Text(
                                          mask,
                                          style: TextStyle(
                                            fontSize: assetValueFontSize,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface,
                                          ),
                                          textAlign: TextAlign.right,
                                        ),
                                ),
                              ),
                              if (!widget.showList)
                                IconButton(
                                  icon: const Icon(Icons.chevron_right),
                                  tooltip: 'View futures details',
                                  onPressed: openFuturesPage,
                                ),
                            ],
                          ),
                        ),
                      ),
                    Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      elevation: 0,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.25),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context)
                              .colorScheme
                              .outlineVariant
                              .withValues(alpha: 0.4),
                        ),
                      ),
                      child: SynchronizedDetailScrollRow(
                        scrollGroup: _scrollGroup,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 12.0),
                        child: Row(
                          children: [
                            _buildSummaryMetric(
                              'Day P&L',
                              localStore.totalDayPnl,
                              measure: _FuturesChartMeasure.dayPnl,
                              showBalances: showBalances,
                            ),
                            _buildSummaryMetric(
                              'Open P&L',
                              localStore.totalOpenPnl,
                              measure: _FuturesChartMeasure.openPnl,
                              showBalances: showBalances,
                            ),
                            _buildSummaryMetric(
                              'Realized',
                              localStore.totalRealizedPnl,
                              measure: _FuturesChartMeasure.realizedPnl,
                              showBalances: showBalances,
                            ),
                            _buildSummaryMetric(
                              'Notional',
                              grossNotional,
                              measure: _FuturesChartMeasure.notional,
                              neutral: true,
                              showBalances: showBalances,
                            ),
                            _buildSummaryMetric(
                              'Margin',
                              localStore.totalMarginRequirement,
                              measure: _FuturesChartMeasure.marginRequirement,
                              neutral: true,
                              showBalances: showBalances,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (localStore.items.isNotEmpty) ...[
                      Builder(
                        builder: (context) {
                          final account =
                              context.read<AccountStore?>()?.selectedAccount;
                          final risk =
                              FuturesMarginRiskService.calculatePortfolioRisk(
                            localStore.items,
                            availableEquity:
                                account?.buyingPower ?? account?.portfolioCash,
                          );
                          if (!widget.showFullMarginRiskCard &&
                              risk.status ==
                                  FuturesMarginHealthStatus.healthy) {
                            return const SizedBox.shrink();
                          }
                          return FuturesMarginRiskCard(
                            risk: risk,
                            showBalancesOverride: showBalances,
                          );
                        },
                      ),
                    ],
                    if (chartData.isNotEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          SizedBox(
                            height: chartData.length * 26 + 80,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 0),
                              child: openPnlChart,
                            ),
                          ),
                          _buildChartControls(context),
                        ],
                      ),
                    if (localStore.notionalDistribution.isNotEmpty &&
                        widget.showList)
                      _buildDistributionCard(
                        context,
                        localStore.notionalDistribution,
                        grossNotional,
                        showBalances,
                        compactCurrency,
                        items,
                      ),
                  ],
                ),
              ),
              if (sortedItems.isNotEmpty && widget.showList)
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final pos = sortedItems[index];
                      String displaySymbol = '—';
                      String description = '';
                      String contractSymbol = '';
                      double quantity = 0.0;
                      double avg = 0.0;
                      String accountNumber = '';
                      double? openPnl;
                      double? dayPnl;
                      double? realizedPnl;
                      double? lastPrice;
                      double? multiplier;
                      double? previousClosePrice;
                      double? totalCost;
                      double? notionalValue;
                      double? marginRequirement;
                      if (pos is Map) {
                        // Get product info for display
                        var product = pos['product'];
                        if (product != null) {
                          displaySymbol =
                              product['displaySymbol']?.toString() ?? '—';
                          description =
                              product['description']?.toString() ?? '';
                        }

                        // Get contract info
                        var contract = pos['contract'];
                        if (contract != null) {
                          contractSymbol =
                              contract['displaySymbol']?.toString() ?? '';
                          var multiplierStr =
                              contract['multiplier']?.toString();
                          if (multiplierStr != null) {
                            multiplier = double.tryParse(multiplierStr);
                          }
                        }

                        // If no product info, fall back to contract ID
                        if (displaySymbol == '—') {
                          displaySymbol = pos['contractId']?.toString() ?? '—';
                        }

                        quantity = double.tryParse(
                                pos['quantity']?.toString() ?? '0') ??
                            0.0;
                        avg = double.tryParse(
                                pos['avgTradePrice']?.toString() ?? '0') ??
                            0.0;
                        accountNumber = pos['accountNumber']?.toString() ?? '';
                        if (pos['openPnlCalc'] != null) {
                          openPnl =
                              double.tryParse(pos['openPnlCalc'].toString());
                        }
                        if (pos['dayPnlCalc'] != null) {
                          dayPnl =
                              double.tryParse(pos['dayPnlCalc'].toString());
                        }
                        if (pos['realizedPnl'] != null) {
                          realizedPnl =
                              double.tryParse(pos['realizedPnl'].toString());
                        }
                        if (pos['lastTradePrice'] != null) {
                          lastPrice =
                              double.tryParse(pos['lastTradePrice'].toString());
                        }
                        if (pos['notionalValue'] != null) {
                          notionalValue =
                              double.tryParse(pos['notionalValue'].toString());
                        }
                        if (pos['previousClosePrice'] != null) {
                          previousClosePrice = double.tryParse(
                              pos['previousClosePrice'].toString());
                        }
                        if (pos['marginRequirement'] != null) {
                          marginRequirement = double.tryParse(
                              pos['marginRequirement'].toString());
                        }

                        // Calculate total cost if we have all components
                        if (quantity != 0 && multiplier != null && avg > 0) {
                          totalCost = avg * quantity.abs() * multiplier;
                        }
                      }
                      return Card(
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ListTile(
                              onTap: () {
                                if (pos is Map<String, dynamic>) {
                                  _handleNavigation(context, () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            FutureInstrumentWidget(
                                          brokerageUser: widget.brokerageUser,
                                          service: widget.service,
                                          position: pos,
                                          analytics: widget.analytics,
                                          observer: widget.observer,
                                          generativeService:
                                              widget.generativeService,
                                          user: widget.user,
                                          userDocRef: widget.userDocRef,
                                        ),
                                      ),
                                    );
                                  });
                                }
                              },
                              onLongPress: pos is Map<String, dynamic>
                                  ? () {
                                      showModalBottomSheet(
                                        context: context,
                                        builder: (sheetContext) => SafeArea(
                                          child: Wrap(
                                            children: [
                                              if (widget.brokerageUser.source ==
                                                      BrokerageSource
                                                          .robinhood &&
                                                  (pos['accountId']
                                                          ?.toString()
                                                          .isNotEmpty ??
                                                      false) &&
                                                  (pos['contractId']
                                                          ?.toString()
                                                          .isNotEmpty ??
                                                      false))
                                                ListTile(
                                                  leading: const Icon(
                                                      Icons.swap_vert),
                                                  title: const Text(
                                                      'Trade Futures'),
                                                  subtitle: const Text(
                                                      'Open or close contracts for this position'),
                                                  onTap: () {
                                                    Navigator.pop(sheetContext);
                                                    _handleNavigation(context,
                                                        () {
                                                      showModalBottomSheet<
                                                          bool>(
                                                        context: context,
                                                        isScrollControlled:
                                                            true,
                                                        useSafeArea: true,
                                                        builder: (context) =>
                                                            FuturesOrderEntrySheet(
                                                          service:
                                                              widget.service,
                                                          brokerageUser: widget
                                                              .brokerageUser,
                                                          accountId:
                                                              pos['accountId']
                                                                  .toString(),
                                                          contractId:
                                                              pos['contractId']
                                                                  .toString(),
                                                          symbol: contractSymbol
                                                                  .isNotEmpty
                                                              ? contractSymbol
                                                              : displaySymbol,
                                                          positionQuantity:
                                                              quantity,
                                                        ),
                                                      );
                                                    });
                                                  },
                                                ),
                                              ListTile(
                                                leading:
                                                    const Icon(Icons.sensors),
                                                title: const Text(
                                                    'Live Activity & Dynamic Island'),
                                                subtitle: const Text(
                                                    'Real-time lock screen tracking & trailing stop'),
                                                onTap: () {
                                                  Navigator.pop(sheetContext);
                                                  showModalBottomSheet(
                                                    context: context,
                                                    showDragHandle: true,
                                                    isScrollControlled: true,
                                                    builder: (context) =>
                                                        FuturesLiveActivitySheet(
                                                      position: pos,
                                                      onSessionChanged: () {
                                                        if (mounted) {
                                                          setState(() {});
                                                        }
                                                      },
                                                    ),
                                                  );
                                                },
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    }
                                  : null,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16.0, vertical: 4.0),
                              leading: CircleAvatar(
                                radius: 25,
                                child: Text(displaySymbol.isNotEmpty
                                    ? displaySymbol.replaceAll('/', '')
                                    : '—'),
                              ),
                              title: Text(
                                  '$contractSymbol ${quantity > 0 ? '+' : ''}${quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 2)}'),
                              subtitle: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      description.isNotEmpty
                                          ? description
                                          : (contractSymbol.isNotEmpty
                                              ? contractSymbol
                                              : accountNumber),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (pos is Map<String, dynamic>)
                                    ValueListenableBuilder<
                                        Map<String, OptionLiveActivitySession>>(
                                      valueListenable: LiveActivityService
                                          .instance.activeSessionsNotifier,
                                      builder: (context, sessions, _) {
                                        final trackingId =
                                            OptionLiveActivitySession
                                                .futuresPositionId(pos);
                                        if (!sessions.containsKey(trackingId)) {
                                          return const SizedBox.shrink();
                                        }
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(left: 6),
                                          child: Icon(
                                            Icons.sensors,
                                            size: 14,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                          ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                              trailing: lastPrice != null
                                  ? Text(
                                      formatCurrency.format(lastPrice),
                                      style: const TextStyle(
                                          fontSize: positionValueFontSize),
                                      textAlign: TextAlign.right,
                                    )
                                  : null,
                            ),
                            if (widget.brokerageUser.showPositionDetails &&
                                (avg > 0 || dayPnl != null || openPnl != null))
                              SynchronizedDetailScrollRow(
                                scrollGroup: _scrollGroup,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 5),
                                child: Row(
                                  children: [
                                    if (avg > 0)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text:
                                                    formatCurrency.format(avg),
                                                neutral: true),
                                            const SizedBox(height: 4),
                                            const Text("Cost",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (dayPnl != null)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text: showBalances
                                                    ? formatCurrency
                                                        .format(dayPnl)
                                                    : mask,
                                                value: showBalances
                                                    ? dayPnl
                                                    : null,
                                                neutral: !showBalances),
                                            const SizedBox(height: 4),
                                            const Text("Day P&L",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (realizedPnl != null && realizedPnl != 0)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text: showBalances
                                                    ? formatCurrency
                                                        .format(realizedPnl)
                                                    : mask,
                                                value: showBalances
                                                    ? realizedPnl
                                                    : null,
                                                neutral: !showBalances),
                                            const SizedBox(height: 4),
                                            const Text("Realized",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (openPnl != null)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text: showBalances
                                                    ? formatCurrency
                                                        .format(openPnl)
                                                    : mask,
                                                value: showBalances
                                                    ? openPnl
                                                    : null,
                                                neutral: !showBalances),
                                            const SizedBox(height: 4),
                                            const Text("Open P&L",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (totalCost != null)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text: showBalances
                                                    ? formatCurrency
                                                        .format(totalCost)
                                                    : mask,
                                                neutral: true),
                                            const SizedBox(height: 4),
                                            const Text("Total Cost",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (notionalValue != null)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text: showBalances
                                                    ? formatCurrency
                                                        .format(notionalValue)
                                                    : mask,
                                                neutral: true),
                                            const SizedBox(height: 4),
                                            const Text("Notional",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (marginRequirement != null)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                              text: showBalances
                                                  ? formatCurrency
                                                      .format(marginRequirement)
                                                  : mask,
                                              neutral: true,
                                            ),
                                            const SizedBox(height: 4),
                                            const Text("Margin Requirement",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (multiplier != null)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text:
                                                    '${multiplier.toStringAsFixed(0)}x',
                                                neutral: true),
                                            const SizedBox(height: 4),
                                            const Text("Multiplier",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                    if (previousClosePrice != null)
                                      Padding(
                                        padding: const EdgeInsets.all(
                                            summaryEgdeInset),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PnlBadge(
                                                text: formatCurrency
                                                    .format(previousClosePrice),
                                                neutral: true),
                                            const SizedBox(height: 4),
                                            const Text("Prev Close",
                                                style: TextStyle(
                                                    fontSize:
                                                        summaryLabelFontSize)),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                    childCount: sortedItems.length,
                  ),
                ),
            ],
          );
        }));
  }

  String _cleanFuturesLabel(String raw) {
    return raw.split(':').first.replaceAll('/', '').trim();
  }

  Color _distributionColor(BuildContext context, int index) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color tone(Color c) =>
        isDark ? (Color.lerp(c, Colors.black, 0.35) ?? c) : c;
    final palette = [
      tone(cs.primary),
      tone(cs.secondary),
      tone(cs.tertiary),
      tone(cs.inversePrimary),
      tone(cs.onSecondaryFixedVariant),
    ];
    return palette[index % palette.length];
  }

  Widget _buildDistributionCard(
    BuildContext context,
    Map<String, double> distribution,
    double totalValue,
    bool showBalances,
    NumberFormat compactCurrency,
    List<dynamic> items,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final entries = distribution.entries
        .where((e) => e.value > 0)
        .map((e) => pie.PieChartData(e.key, e.value))
        .toList();

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 0,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder<pie.PieChartData?>(
              valueListenable: _selectedPieDatumNotifier,
              builder: (context, selectedData, _) {
                final isSelected = selectedData != null;
                final selectedIndex = isSelected
                    ? entries.indexWhere((d) => d.label == selectedData.label)
                    : -1;
                final selectedColor = selectedIndex >= 0
                    ? _distributionColor(context, selectedIndex)
                    : colorScheme.primary;
                final shortSelected =
                    isSelected ? _cleanFuturesLabel(selectedData.label) : '';

                return Row(
                  children: [
                    if (isSelected) ...[
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Notional Risk',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: selectedColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selectedColor.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: selectedColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    shortSelected,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _selectedPieDatumNotifier.value = null,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.close,
                                  size: 14, color: colorScheme.outline),
                              const SizedBox(width: 2),
                              Text(
                                'Reset',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.outline,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ] else ...[
                      Expanded(
                        child: Text(
                          'Notional Risk',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${entries.length} ${entries.length == 1 ? 'item' : 'items'}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.outline,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 224,
              child: Stack(
                children: [
                  pie.PieChart(
                    [
                      charts.Series<pie.PieChartData, String>(
                        id: 'Notional',
                        domainFn: (pie.PieChartData d, _) => d.label,
                        measureFn: (pie.PieChartData d, _) => d.value,
                        data: entries,
                        labelAccessorFn: (pie.PieChartData row, _) =>
                            _cleanFuturesLabel(row.label),
                        colorFn: (_, index) => charts.ColorUtil.fromDartColor(
                          _distributionColor(context, index ?? 0),
                        ),
                      ),
                    ],
                    animate: !_pieHasAnimated,
                    renderer: charts.ArcRendererConfig(
                      arcWidth: 44,
                      arcRendererDecorators: [
                        charts.ArcLabelDecorator(
                          labelPosition: charts.ArcLabelPosition.auto,
                          showLeaderLines: false,
                          labelPadding: 2,
                          insideLabelStyleSpec: const charts.TextStyleSpec(
                            fontSize: 12,
                            fontWeight: 'bold',
                            color: charts.MaterialPalette.white,
                          ),
                          outsideLabelStyleSpec: charts.TextStyleSpec(
                            fontSize: 11,
                            fontWeight: 'bold',
                            color: charts.ColorUtil.fromDartColor(
                              colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    onSelected: (dynamic selected) {
                      _pieHasAnimated = true;
                      if (selected is pie.PieChartData) {
                        _selectedPieDatumNotifier.value = selected;
                      }
                    },
                  ),
                  ValueListenableBuilder<pie.PieChartData?>(
                    valueListenable: _selectedPieDatumNotifier,
                    builder: (context, selectedData, _) {
                      final isSelected = selectedData != null;
                      final centerTitle = isSelected
                          ? _cleanFuturesLabel(selectedData.label)
                          : 'Total';
                      final value = selectedData?.value ?? totalValue;
                      final pct =
                          totalValue > 0 ? (value / totalValue) * 100 : 0.0;
                      final tooltipMessage = showBalances
                          ? '$centerTitle: ${compactCurrency.format(value)} (${pct.toStringAsFixed(1)}%)'
                          : '$centerTitle (${pct.toStringAsFixed(1)}%)';

                      return Center(
                        child: Tooltip(
                          message: tooltipMessage,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: isSelected
                                ? () => _selectedPieDatumNotifier.value = null
                                : null,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 98),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 4.0),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      centerTitle,
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        fontSize: 11,
                                        height: 1.1,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                        color: isSelected
                                            ? colorScheme.primary
                                            : colorScheme.onSurfaceVariant,
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      showBalances
                                          ? compactCurrency.format(value)
                                          : OptionLiveActivitySession
                                              .maskedPlaceholder,
                                      style:
                                          theme.textTheme.titleMedium?.copyWith(
                                        fontSize: 15,
                                        height: 1.1,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.onSurface,
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${pct.toStringAsFixed(1)}%',
                                      style:
                                          theme.textTheme.bodySmall?.copyWith(
                                        fontSize: 11,
                                        height: 1.1,
                                        color: colorScheme.secondary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  if (isSelected)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 1.0),
                                      child: Text(
                                        'tap to reset',
                                        style: TextStyle(
                                          fontSize: 8.5,
                                          height: 1.0,
                                          color: colorScheme.outline
                                              .withValues(alpha: 0.7),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            if (entries.isNotEmpty) ...[
              const SizedBox(height: 8),
              ValueListenableBuilder<pie.PieChartData?>(
                valueListenable: _selectedPieDatumNotifier,
                builder: (context, selectedData, _) {
                  return SizedBox(
                    height: 28,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: entries.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (context, index) {
                        final item = entries[index];
                        final isSelected = selectedData?.label == item.label;
                        final sliceColor = _distributionColor(context, index);
                        final shortLabel = _cleanFuturesLabel(item.label);
                        final percent = totalValue > 0
                            ? ((item.value / totalValue) * 100)
                                .toStringAsFixed(0)
                            : '0';

                        return Tooltip(
                          message: item.label,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              _pieHasAnimated = true;
                              if (isSelected) {
                                _selectedPieDatumNotifier.value = null;
                              } else {
                                _selectedPieDatumNotifier.value = item;
                              }
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? sliceColor.withValues(alpha: 0.22)
                                    : colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSelected
                                      ? sliceColor
                                      : colorScheme.outlineVariant
                                          .withValues(alpha: 0.4),
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: sliceColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    shortLabel,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$percent%',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryMetric(
    String label,
    double value, {
    required _FuturesChartMeasure measure,
    bool neutral = false,
    bool showBalances = true,
  }) {
    final mask = OptionLiveActivitySession.maskedPlaceholder;
    return Semantics(
      button: true,
      selected: _chartMeasure == measure,
      label: 'Show ${measure.label} chart',
      child: InkWell(
        onTap: () => setState(() => _chartMeasure = measure),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PnlBadge(
                text: showBalances ? formatCurrency.format(value) : mask,
                value: (neutral || !showBalances) ? null : value,
                neutral: neutral || !showBalances,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(fontSize: summaryLabelFontSize),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChartControls(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildToolbarButton(
                context,
                label: _chartMeasure.label,
                icon: Icons.bar_chart_rounded,
                onTap: () => _showChartMeasurePicker(context),
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                indent: 8,
                endIndent: 8,
                color: colorScheme.outlineVariant.withValues(alpha: 0.5),
              ),
              _buildToolbarButton(
                context,
                label: _sortDescending ? 'High to low' : 'Low to high',
                icon:
                    _sortDescending ? Icons.arrow_downward : Icons.arrow_upward,
                iconColor: colorScheme.secondary,
                onTap: () {
                  setState(() => _sortDescending = !_sortDescending);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToolbarButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    Color? iconColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: iconColor),
            const SizedBox(width: 6),
            Text(label, style: Theme.of(context).textTheme.labelMedium),
          ],
        ),
      ),
    );
  }
}
