import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/forex_holding_store.dart';
import 'package:robinhood_options_mobile/model/futures_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/services/portfolio_look_through_service.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_look_through_card.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio_gex_dashboard_widget.dart';
import 'package:robinhood_options_mobile/widgets/correlation_matrix_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/analytics_filter_bar.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/metric_presentation.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/monte_carlo_risk_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/portfolio_health_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/risk_analytics_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/rolling_statistics_dashboard.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_risk_summary_widget.dart';
import 'package:robinhood_options_mobile/services/futures_term_structure_service.dart';
import 'package:robinhood_options_mobile/services/gamma_scalping_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_tail_risk_hedger_service.dart';
import 'package:robinhood_options_mobile/services/smart_order_router_service.dart';
import 'package:robinhood_options_mobile/utils/analytics_utils.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/futures_term_structure_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/gamma_scalp_ledger_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_greeks_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/smart_order_router_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/tail_risk_armor_status_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/macro_shock_replay_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/pairs_cointegration_monitor_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_stress_test_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/tail_risk_card.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_context.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_scaffold.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/agentic_risk_copilot_card.dart';
import 'package:robinhood_options_mobile/widgets/risk_heatmap_widget.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart' as app_main;
import 'package:robinhood_options_mobile/services/feature_access_service.dart';

/// "How much risk am I taking?" — the single home for every risk metric.
///
/// Leads with two scores (overall risk, concentration) and reveals the eighteen
/// quantitative metrics only on request, so the page reads as an answer rather
/// than a spreadsheet.
class RiskSectionPage extends StatefulWidget {
  final PortfolioSectionContext sectionContext;

  const RiskSectionPage({super.key, required this.sectionContext});

  @override
  State<RiskSectionPage> createState() => _RiskSectionPageState();
}

class _RiskSectionPageState extends State<RiskSectionPage> {
  List<GammaScalpLedgerEntry> _gammaLedger = const [];
  final Map<String, double> _lookThroughSpotOverrides = {};
  bool _isFetchingLookThroughSpots = false;

  @override
  void initState() {
    super.initState();
    widget.sectionContext.analyticsController.ensureLoaded();
    _loadGammaLedger();
  }

  Future<void> _loadGammaLedger() async {
    final loaded = await GammaScalpingService.loadLedger();
    if (!mounted || loaded.isEmpty) return;
    setState(() => _gammaLedger = loaded);
  }

  @override
  Widget build(BuildContext context) {
    final ctx = widget.sectionContext;
    final controller = ctx.analyticsController;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) {
        return Consumer2<InstrumentPositionStore, OptionPositionStore>(
          builder: (context, store, optionStore, child) {
            final metrics = controller.metrics;
            final symbols = store.items
                .where((position) => position.instrumentObj != null)
                .map((position) => position.instrumentObj!.symbol)
                .toList();
            final healthScore = metrics['healthScore'] as double?;

            final futuresStore =
                Provider.of<FuturesPositionStore?>(context, listen: false);
            final forexStore =
                Provider.of<ForexHoldingStore?>(context, listen: false);
            final agenticProvider =
                Provider.of<AgenticTradingProvider?>(context, listen: false);
            final macroStatus =
                agenticProvider?.macroAssessment?.status.toUpperCase() ?? '';
            final tailRiskRegime = (macroStatus.contains('DEFENSIVE') ||
                    macroStatus.contains('BEAR') ||
                    macroStatus.contains('RISK_OFF') ||
                    macroStatus.contains('HIGH_VOL'))
                ? TailRiskRegime.bearHighVol
                : ((macroStatus.contains('RISK_ON') ||
                        macroStatus.contains('BULL') ||
                        macroStatus.contains('EXPANSION'))
                    ? TailRiskRegime.bullLowVol
                    : TailRiskRegime.neutral);

            UserRole? currentUserRole;
            try {
              currentUserRole = app_main.userRole;
            } catch (_) {}

            final featureService = FeatureAccessService.instance;
            final isRiskGuardrailsEnabled = featureService.isFeatureEnabled(
              FeatureBundle.riskGuardrails,
              userRole: currentUserRole,
            );
            final isAiResearchEnabled = featureService.isFeatureEnabled(
              FeatureBundle.aiResearch,
              userRole: currentUserRole,
            );
            final isAdvancedResearchEnabled = featureService.isFeatureEnabled(
              FeatureBundle.advancedResearch,
              userRole: currentUserRole,
            );
            final isAdvancedTradingEnabled = featureService.isFeatureEnabled(
              FeatureBundle.advancedTrading,
              userRole: currentUserRole,
            );

            return PortfolioSectionScaffold(
              title: 'Risk',
              subtitle: 'Score, drawdown, concentration & correlation',
              // Every score below is computed over this period against this
              // benchmark, so both belong on this page and not only on
              // Performance — they drive the same controller either way.
              bottom: AnalyticsPeriodBar(
                controller: controller,
                initialSpan: ctx.benchmarkChartDateSpanFilter,
                onSpanChanged: ctx.onBenchmarkFilterChanged,
              ),
              actions: [
                BenchmarkMenuButton(controller: controller),
                IconButton(
                  icon: const Icon(Icons.help_outline),
                  tooltip: 'All Definitions',
                  onPressed: () =>
                      MetricPresentation.showAllDefinitions(context),
                ),
              ],
              cards: [
                if (metrics.isEmpty &&
                    (controller.isLoading || !controller.hasComputed))
                  const SizedBox(
                    height: 160,
                    child: Center(child: CircularProgressIndicator()),
                  ),

                // ── Tier 1: Executive Health & Posture (Always visible) ──
                if (healthScore != null)
                  _healthCard(context, healthScore, metrics),
                PortfolioRiskSummaryWidget(positions: store.items),

                // ── Tier 2: Active Protection & Copilot (riskGuardrails + aiResearch) ──
                if (isRiskGuardrailsEnabled && isAiResearchEnabled)
                  AgenticRiskCopilotCard(
                    positions: store.items,
                    optionPositions: optionStore.items,
                    user: ctx.appUser,
                    brokerageUser: ctx.brokerageUser,
                    service: ctx.service,
                  ),

                // ── Tier 3: Diversification & Position Heatmap ──
                const AnalyticsStyleCard(
                  padding: EdgeInsets.zero,
                  child: RiskHeatmapWidget(),
                ),
                Builder(
                  builder: (context) {
                    final accountStore =
                        Provider.of<AccountStore?>(context, listen: true);
                    final showBalances = accountStore?.showBalances ?? false;
                    final sourceName = ctx.brokerageUser.source.name;
                    final brokerLabel = sourceName.isNotEmpty
                        ? '${sourceName[0].toUpperCase()}'
                            '${sourceName.substring(1)}'
                        : 'Account';
                    final accountLabels = <String, String>{};
                    if (accountStore != null) {
                      for (final acct in accountStore.items) {
                        final num = acct.accountNumber.trim();
                        final tail = num.length > 4
                            ? '••${num.substring(num.length - 4)}'
                            : num;
                        accountLabels[acct.url.trim()] = tail.isNotEmpty
                            ? '$brokerLabel $tail'
                            : brokerLabel;
                      }
                    }
                    final lookThroughReport =
                        PortfolioLookThroughService.analyze(
                      positions: store.items,
                      optionPositions: optionStore.items,
                      accountLabels: accountLabels,
                      spotPriceOverrides: _lookThroughSpotOverrides,
                    );
                    final exOptionsReport = PortfolioLookThroughService.analyze(
                      positions: store.items,
                      optionPositions: optionStore.items,
                      accountLabels: accountLabels,
                      spotPriceOverrides: _lookThroughSpotOverrides,
                      includeOptionExposure: false,
                    );
                    final etfOptionsLookThroughReport =
                        PortfolioLookThroughService.analyze(
                      positions: store.items,
                      optionPositions: optionStore.items,
                      accountLabels: accountLabels,
                      spotPriceOverrides: _lookThroughSpotOverrides,
                      lookThroughEtfOptions: true,
                    );
                    return PortfolioLookThroughCard(
                      report: lookThroughReport,
                      exOptionsReport: exOptionsReport,
                      etfOptionsLookThroughReport: etfOptionsLookThroughReport,
                      showBalances: showBalances,
                      onOpenSymbol: (symbol) =>
                          _openLookThroughSymbol(context, ctx, store, symbol),
                      onFetchMissingSpots: (symbols) =>
                          _fetchMissingLookThroughSpots(context, ctx, symbols),
                    );
                  },
                ),
                if (isAdvancedResearchEnabled && symbols.isNotEmpty)
                  AnalyticsStyleCard(
                    padding: EdgeInsets.zero,
                    child: CorrelationMatrixWidget(
                      user: ctx.brokerageUser,
                      service: ctx.service,
                      symbols: symbols,
                      isEmbedded: true,
                    ),
                  ),

                // ── Tier 4: Quantitative Metrics (Always visible) ──
                RiskAnalyticsCard(data: metrics),
                RollingStatisticsDashboard(controller: controller),

                // ── Tier 5: Advanced Options Greeks & Stress Testing (Gated) ──
                if ((isAdvancedTradingEnabled || isAdvancedResearchEnabled) &&
                    optionStore.items.isNotEmpty)
                  PortfolioGreeksCard(
                    positions: optionStore.items,
                    equityPositions: store.items,
                    futuresPositions: futuresStore?.items,
                    forexHoldings: forexStore?.items,
                    benchmarkSymbol: controller.selectedBenchmark,
                    onBenchmarkChanged: (newBenchmark) {
                      controller.selectBenchmark(newBenchmark);
                    },
                  ),
                if (isAdvancedTradingEnabled || isAdvancedResearchEnabled) ...[
                  Builder(
                    builder: (context) {
                      final betaGreeks =
                          AnalyticsUtils.calculateBetaWeightedGreeks(
                        equityPositions: store.items,
                        optionPositions: optionStore.items,
                        futuresPositions: futuresStore?.items,
                        forexHoldings: forexStore?.items,
                        benchmarkSymbol: controller.selectedBenchmark,
                      );
                      final dealerGex =
                          (metrics['dealerGex'] as num?)?.toDouble() ??
                              (metrics['netGex'] as num?)?.toDouble() ??
                              0.0;
                      final scalpEval = GammaScalpingService.evaluate(
                        config: const GammaScalpConfig(),
                        symbol: controller.selectedBenchmark,
                        currentNetDelta: betaGreeks.netDeltaShares,
                        spotPrice: betaGreeks.benchmarkPrice,
                        ledger: _gammaLedger,
                        roundTripsToday:
                            GammaScalpingService.countRoundTripsToday(
                          _gammaLedger,
                        ),
                      );
                      return Column(
                        children: [
                          AnalyticsStyleCard(
                            child: TailRiskArmorStatusCard(
                              proposal: PortfolioTailRiskHedgerService.evaluate(
                                config: const TailRiskArmorConfig(),
                                portfolioEquity: store.items.fold<double>(
                                  0.0,
                                  (s, p) => s + p.marketValue.abs(),
                                ),
                                netDeltaSpy: betaGreeks.netDeltaShares,
                                regime: tailRiskRegime,
                                dealerGex: dealerGex,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          GammaScalpLedgerCard(
                            evaluation: scalpEval,
                            onUndoLast: () async {
                              final updated = await GammaScalpingService
                                  .removeLastLedgerEntry();
                              if (!context.mounted) return;
                              setState(() => _gammaLedger = updated);
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  const SnackBar(
                                    duration: Duration(seconds: 3),
                                    content: Text(
                                      'Removed last entry from Gamma Scalp Ledger.',
                                    ),
                                  ),
                                );
                            },
                            onRecordScalp: () async {
                              final entry = GammaScalpLedgerEntry(
                                timestamp: DateTime.now().toUtc(),
                                symbol: scalpEval.symbol,
                                side: scalpEval.action,
                                shares: scalpEval.sharesToTrade,
                                fillPrice: betaGreeks.benchmarkPrice,
                                realizedScalpPnl: 0.0,
                                thetaDecayOffset: 0.0,
                              );
                              final updated =
                                  await GammaScalpingService.appendLedgerEntry(
                                entry,
                              );
                              if (!context.mounted) return;
                              setState(() => _gammaLedger = updated);
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    duration: const Duration(seconds: 4),
                                    persist: false,
                                    content: Text(
                                      'Logged ${entry.side.label} ${entry.shares} ${entry.symbol} locally (no order placed).',
                                    ),
                                    action: SnackBarAction(
                                      label: 'Undo',
                                      onPressed: () async {
                                        final reverted =
                                            await GammaScalpingService
                                                .removeLastLedgerEntry();
                                        if (!context.mounted) return;
                                        setState(() => _gammaLedger = reverted);
                                      },
                                    ),
                                  ),
                                );
                            },
                          ),
                          const SizedBox(height: 16),
                          SmartOrderRouterCard(
                            decision: SmartOrderRouterService.route(
                              request: SorOrderRequest(
                                symbol: controller.selectedBenchmark,
                                side: SorOrderSide.buy,
                                notionalValue: 10000.0,
                                holdingDays: 30,
                                requiresMargin: true,
                              ),
                              brokers: const [
                                BrokerRoutingProfile(
                                  brokerId: 'robinhood',
                                  brokerLabel: 'Robinhood',
                                  availableCash: 5000.0,
                                  marginBuyingPower: 25000.0,
                                  marginAprPercent: 5.75,
                                  cashYieldAprPercent: 4.00,
                                  borrowFeeAprPercent: 1.50,
                                ),
                                BrokerRoutingProfile(
                                  brokerId: 'schwab',
                                  brokerLabel: 'Schwab',
                                  availableCash: 5000.0,
                                  marginBuyingPower: 25000.0,
                                  marginAprPercent: 10.50,
                                  cashYieldAprPercent: 0.45,
                                  borrowFeeAprPercent: 0.75,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          FuturesTermStructureCard(
                            plan: FuturesTermStructureService.analyzeCurve(
                              root: '1OZ',
                              contracts: [
                                FuturesContractPoint(
                                  symbol: '1OZG27',
                                  root: '1OZ',
                                  expirationDate: DateTime.utc(2027, 2, 24),
                                  firstNoticeDate: DateTime.utc(2027, 1, 29),
                                  price: 2700.0,
                                ),
                                FuturesContractPoint(
                                  symbol: '1OZJ27',
                                  root: '1OZ',
                                  expirationDate: DateTime.utc(2027, 4, 28),
                                  price: 2740.0,
                                ),
                                FuturesContractPoint(
                                  symbol: '1OZM27',
                                  root: '1OZ',
                                  expirationDate: DateTime.utc(2027, 6, 28),
                                  price: 2782.0,
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
                if (isAdvancedResearchEnabled) ...[
                  AnalyticsStyleCard(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => PortfolioGexDashboardWidget(
                          brokerageUser: ctx.brokerageUser,
                          service: ctx.service,
                          user: ctx.appUser,
                          userDocRef: ctx.userDocRef,
                          analytics: ctx.analytics,
                          observer: ctx.observer,
                          generativeService: ctx.generativeService,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.analytics_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Portfolio GEX Dashboard',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Monitor aggregate dealer gamma across your holdings',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                  PortfolioStressTestCard(positions: store.items),
                  MacroShockReplayCard(
                    positions: store.items,
                    optionPositions: optionStore.items,
                    futuresPositions: futuresStore?.items ?? const [],
                  ),
                  PairsCointegrationMonitorWidget(
                    isPaperMode:
                        agenticProvider?.config.paperTradingMode ?? true,
                    heldSymbols: symbols.toSet(),
                  ),
                  MonteCarloRiskCard(
                    positions: store.items,
                    optionPositions: optionStore.items,
                    metrics: metrics,
                  ),
                  TailRiskCard(
                    positions: store.items,
                    optionPositions: optionStore.items,
                  ),
                ],
              ],
            );
          },
        );
      },
    );
  }

  Widget _healthCard(
      BuildContext context, double score, Map<String, dynamic> metrics) {
    final theme = Theme.of(context);
    final color = score >= 80
        ? Colors.green
        : (score >= 50 ? Colors.orange : theme.colorScheme.error);

    return AnalyticsStyleCard(
      onTap: () => PortfolioHealthCard.showDetails(context, metrics),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Text(
              PortfolioHealthCard.grade(score),
              style: theme.textTheme.titleLarge
                  ?.copyWith(color: color, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Portfolio Health',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  '${PortfolioHealthCard.label(score)} · '
                  '${score.toStringAsFixed(0)}/100',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
    );
  }

  Future<void> _fetchMissingLookThroughSpots(
    BuildContext context,
    PortfolioSectionContext ctx,
    List<String> symbols,
  ) async {
    if (_isFetchingLookThroughSpots || symbols.isEmpty) return;
    final quoteStore = Provider.of<QuoteStore?>(context, listen: false);
    if (quoteStore == null) return;
    _isFetchingLookThroughSpots = true;
    final fetched = <String, double>{};
    try {
      for (final raw in symbols) {
        final sym = raw.trim().toUpperCase();
        if (sym.isEmpty || _lookThroughSpotOverrides.containsKey(sym)) {
          continue;
        }
        try {
          final quote =
              await ctx.service.getQuote(ctx.brokerageUser, quoteStore, sym);
          final price =
              quote.lastExtendedHoursTradePrice ?? quote.lastTradePrice;
          if (price != null && price.isFinite && price > 0) {
            fetched[sym] = price;
          }
        } catch (_) {
          // Skip unavailable symbols cleanly without fabricating spot prices.
        }
      }
      if (!mounted || fetched.isEmpty) return;
      setState(() => _lookThroughSpotOverrides.addAll(fetched));
    } finally {
      _isFetchingLookThroughSpots = false;
    }
  }

  Future<void> _openLookThroughSymbol(
    BuildContext context,
    PortfolioSectionContext ctx,
    InstrumentPositionStore positionStore,
    String symbol,
  ) async {
    final normalized = symbol.trim().toUpperCase();
    if (normalized.isEmpty) return;
    Instrument? instrument;
    for (final pos in positionStore.items) {
      if (pos.instrumentObj?.symbol.toUpperCase() == normalized) {
        instrument = pos.instrumentObj;
        break;
      }
    }
    if (instrument == null) {
      final instrumentStore =
          Provider.of<InstrumentStore?>(context, listen: false);
      if (instrumentStore != null) {
        try {
          instrument = await ctx.service.getInstrumentBySymbol(
            ctx.brokerageUser,
            instrumentStore,
            normalized,
          );
        } catch (_) {}
      }
    }
    if (!context.mounted || instrument == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => InstrumentWidget(
          ctx.brokerageUser,
          ctx.service,
          instrument!,
          analytics: ctx.analytics,
          observer: ctx.observer,
          generativeService: ctx.generativeService,
          user: ctx.appUser,
          userDocRef: ctx.userDocRef,
        ),
      ),
    );
  }
}
