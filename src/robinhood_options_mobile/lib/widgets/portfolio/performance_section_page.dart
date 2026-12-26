import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/chart_selection_store.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/interest_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_analytics_controller.dart';
import 'package:robinhood_options_mobile/model/return_attribution.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/home/full_screen_performance_chart_widget.dart';
import 'package:robinhood_options_mobile/widgets/home/performance_chart_widget.dart';
import 'package:robinhood_options_mobile/widgets/income_transactions_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/analytics_csv_export.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/analytics_filter_bar.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/daily_stats_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/metric_presentation.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/monthly_returns_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/performance_overview_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/return_attribution_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_context.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_scaffold.dart';
import 'package:robinhood_options_mobile/services/csv_import_service.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart' as app_main;
import 'package:robinhood_options_mobile/services/feature_access_service.dart';

/// "How did it do?" — returns, benchmarks, and income.
///
/// Monthly returns sits directly under the chart, where it answers the obvious
/// follow-up question, rather than eleven cards further down as it did in the
/// old single scroll.
class PerformanceSectionPage extends StatefulWidget {
  final PortfolioSectionContext sectionContext;

  const PerformanceSectionPage({super.key, required this.sectionContext});

  @override
  State<PerformanceSectionPage> createState() => _PerformanceSectionPageState();
}

class _PerformanceSectionPageState extends State<PerformanceSectionPage> {
  bool _showAllBenchmarks = true;

  /// Latest attribution reported by [ReturnAttributionCard], read at export
  /// time. Deliberately not part of build state, so updates don't rebuild.
  BrinsonAttributionResult? _brinsonAttribution;
  OptionsAttributionResult? _optionsAttribution;

  @override
  void initState() {
    super.initState();
    // Whichever section the user opens first triggers the computation; the
    // other reads the cached result.
    widget.sectionContext.analyticsController.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.sectionContext;
    final controller = ctx.analyticsController;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        final metrics = controller.metrics;

        UserRole? currentUserRole;
        try {
          currentUserRole = app_main.userRole;
        } catch (_) {}

        final isPaper = ctx.brokerageUser.source == BrokerageSource.paper ||
            ctx.account?.accountNumber == 'paper_account';

        return PortfolioSectionScaffold(
          title: 'Performance',
          subtitle: 'Returns, benchmarks & monthly history',
          // Shared with Risk, which reads the same controller.
          bottom: AnalyticsPeriodBar(
            controller: controller,
            initialSpan: ctx.benchmarkChartDateSpanFilter,
            onSpanChanged: ctx.onBenchmarkFilterChanged,
          ),
          actions: [
            BenchmarkMenuButton(controller: controller),
            Builder(builder: (menuContext) {
              final canImportCsv =
                  FeatureAccessService.instance.isFeatureEnabled(
                FeatureBundle.extendedBrokerages,
                userRole: currentUserRole,
              );
              return PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                tooltip: 'More actions',
                onSelected: (value) {
                  switch (value) {
                    case 'import_csv':
                      CsvImportService.importFidelityCsv(menuContext);
                    case 'export_csv':
                      final box = menuContext.findRenderObject() as RenderBox?;
                      AnalyticsCsvExport.share(
                        menuContext,
                        metrics,
                        benchmarkSymbol: controller.selectedBenchmark,
                        brinsonAttribution: _brinsonAttribution,
                        optionsAttribution: _optionsAttribution,
                        sharePositionOrigin: box == null
                            ? null
                            : box.localToGlobal(Offset.zero) & box.size,
                      );
                    case 'quick_guide':
                      MetricPresentation.showQuickGuide(menuContext);
                    case 'definitions':
                      MetricPresentation.showAllDefinitions(menuContext);
                    case 'benchmarks':
                      MetricPresentation.showBenchmarkGuide(
                        menuContext,
                        selectedBenchmark: controller.selectedBenchmark,
                      );
                  }
                },
                itemBuilder: (context) => [
                  if (canImportCsv)
                    const PopupMenuItem(
                      value: 'import_csv',
                      child: ListTile(
                        leading: Icon(Icons.upload_file),
                        title: Text('Import from Fidelity CSV'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'export_csv',
                    child: ListTile(
                      leading: Icon(Icons.download),
                      title: Text('Export to CSV'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'quick_guide',
                    child: ListTile(
                      leading: Icon(Icons.book_outlined),
                      title: Text('Quick Guide'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'definitions',
                    child: ListTile(
                      leading: Icon(Icons.description_outlined),
                      title: Text('All Definitions'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'benchmarks',
                    child: ListTile(
                      leading: Icon(Icons.compare_arrows),
                      title: Text('Benchmark Guide'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              );
            }),
          ],
          cards: [
            _chartCard(context),
            // "No data" is only honest once a computation has actually run.
            // Before that the Portfolio page may still be resolving the account
            // its historicals depend on.
            if (metrics.isEmpty &&
                (controller.isLoading || !controller.hasComputed))
              const SizedBox(
                height: 200,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (metrics.isEmpty)
              _emptyState(context)
            else ...[
              PerformanceOverviewCard(
                data: metrics,
                benchmarkSymbol: controller.selectedBenchmark,
              ),
              _attributionCard(context, controller.selectedBenchmark),
              MonthlyReturnsCard(data: metrics),
              DailyStatsCard(data: metrics),
            ],
            if (!isPaper)
              Consumer2<DividendStore, InterestStore>(
                builder: (context, dividendStore, interestStore, child) {
                  final divCount = dividendStore.items.length;
                  final intCount = interestStore.items.length;
                  return AnalyticsStyleCard(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (routeContext) => Scaffold(
                          appBar: AppBar(
                            title: const Text('Income Payouts'),
                          ),
                          body: CustomScrollView(
                            slivers: [
                              IncomeTransactionsWidget(
                                ctx.brokerageUser,
                                ctx.service,
                                dividendStore,
                                Provider.of<InstrumentPositionStore>(
                                  routeContext,
                                  listen: false,
                                ),
                                Provider.of<InstrumentOrderStore>(
                                  routeContext,
                                  listen: false,
                                ),
                                Provider.of<ChartSelectionStore>(
                                  routeContext,
                                  listen: false,
                                ),
                                interestStore: interestStore,
                                showChips: true,
                                showList: true,
                                showFooter: true,
                                showHeader: false,
                                analytics: ctx.analytics,
                                observer: ctx.observer,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.payments_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Income Summary',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$divCount dividend · $intCount interest payout${(divCount + intCount) == 1 ? '' : 's'}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  );
                },
              ),
          ],
          slivers: const [],
        );
      },
    );
  }

  /// Watches [T] when it is provided; some hosts (and tests) omit stores that
  /// only the attribution card needs.
  T? _maybeWatch<T>(BuildContext context) {
    try {
      return Provider.of<T>(context);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Widget _attributionCard(BuildContext context, String benchmarkSymbol) {
    final ctx = widget.sectionContext;
    return ReturnAttributionCard(
      benchmarkSymbol: benchmarkSymbol,
      user: ctx.brokerageUser,
      service: ctx.service,
      instrumentPositions:
          _maybeWatch<InstrumentPositionStore>(context)?.items.toList() ??
              const [],
      optionPositions:
          _maybeWatch<OptionPositionStore>(context)?.items.toList() ?? const [],
      cashBalance: ctx.account?.portfolioCash ?? 0,
      dividends: _maybeWatch<DividendStore>(context)?.items ?? const [],
      interest: _maybeWatch<InterestStore>(context)?.items ?? const [],
      onAttributionComputed: (brinson, options) {
        _brinsonAttribution = brinson;
        _optionsAttribution = options;
      },
    );
  }

  Widget _chartCard(BuildContext context) {
    final ctx = widget.sectionContext;
    final controller = ctx.analyticsController;
    // The controller carries the live period; the context's copy was captured
    // when this route was pushed and goes stale on the first period change.
    final span = controller.span ?? ctx.benchmarkChartDateSpanFilter;
    if (span == null || ctx.onBenchmarkFilterChanged == null) {
      return const SizedBox.shrink();
    }

    final sp500Future = controller.benchmarkHistoricals['SPY'] ??
        ctx.futureMarketIndexHistoricalsSp500;
    final nasdaqFuture = controller.benchmarkHistoricals['QQQ'] ??
        ctx.futureMarketIndexHistoricalsNasdaq;
    final dowFuture = controller.benchmarkHistoricals['DIA'] ??
        ctx.futureMarketIndexHistoricalsDow;
    final russell2000Future = controller.benchmarkHistoricals['IWM'] ??
        ctx.futureMarketIndexHistoricalsRussell2000;
    final portfolioFuture =
        controller.portfolioHistoricalsFuture ?? ctx.portfolioHistoricalsFuture;

    final isCustomBenchmark = !PortfolioAnalyticsController.builtInBenchmarks
        .contains(controller.selectedBenchmark);
    final customBenchmarkFuture = isCustomBenchmark
        ? controller.getBenchmarkFuture(controller.selectedBenchmark)
        : null;
    final customBenchmarkSymbol =
        isCustomBenchmark ? controller.selectedBenchmark : null;

    return AnalyticsStyleCard(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: Icon(Icons.show_chart,
                color: Theme.of(context).colorScheme.primary),
            title:
                Text('Growth', style: Theme.of(context).textTheme.titleLarge),
            subtitle: const Text('Portfolio vs. market indices'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(_showAllBenchmarks
                      ? Icons.visibility_off
                      : Icons.visibility),
                  tooltip: _showAllBenchmarks
                      ? 'Hide Other Indices'
                      : 'Show All Indices',
                  onPressed: () =>
                      setState(() => _showAllBenchmarks = !_showAllBenchmarks),
                ),
                IconButton(
                  icon: const Icon(Icons.fullscreen),
                  tooltip: 'Full Screen',
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => FullScreenPerformanceChartWidget(
                        user: ctx.brokerageUser,
                        service: ctx.service,
                        accountNumber: ctx.accountNumber,
                        futureMarketIndexHistoricalsSp500: sp500Future,
                        futureMarketIndexHistoricalsNasdaq: nasdaqFuture,
                        futureMarketIndexHistoricalsDow: dowFuture,
                        futureMarketIndexHistoricalsRussell2000:
                            russell2000Future,
                        futurePortfolioHistoricalsYear: portfolioFuture,
                        benchmarkChartDateSpanFilter: span,
                        onFilterChanged: ctx.onBenchmarkFilterChanged!,
                        selectedBenchmark: controller.selectedBenchmark,
                        futureCustomBenchmark: customBenchmarkFuture,
                        customBenchmarkSymbol: customBenchmarkSymbol,
                        showAllBenchmarks: _showAllBenchmarks,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          PerformanceChartWidget(
            futureMarketIndexHistoricalsSp500: sp500Future,
            futureMarketIndexHistoricalsNasdaq: nasdaqFuture,
            futureMarketIndexHistoricalsDow: dowFuture,
            futureMarketIndexHistoricalsRussell2000: russell2000Future,
            futurePortfolioHistoricalsYear: portfolioFuture,
            benchmarkChartDateSpanFilter: span,
            onFilterChanged: ctx.onBenchmarkFilterChanged!,
            selectedBenchmark:
                _showAllBenchmarks ? null : controller.selectedBenchmark,
            futureCustomBenchmark: customBenchmarkFuture,
            customBenchmarkSymbol: customBenchmarkSymbol,
          ),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 200,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.query_stats, size: 48, color: theme.colorScheme.outline),
            const SizedBox(height: 16),
            Text('No Analytics Data Available',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text('Try selecting a different benchmark or time period.',
                style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
