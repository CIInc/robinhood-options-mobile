import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/congress_trade.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_flow_item.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/options_flow_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/congress_trading_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/smart_money_convergence_service.dart';
import 'package:robinhood_options_mobile/model/whale_watch.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/smart_money_divergence_heatmap_widget.dart';

class WhaleWatchDashboardWidget extends StatefulWidget {
  final BrokerageUser brokerageUser;
  final IBrokerageService service;
  final User? user;
  final DocumentReference<User>? userDocRef;
  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final GenerativeService generativeService;

  const WhaleWatchDashboardWidget({
    super.key,
    required this.brokerageUser,
    required this.service,
    required this.user,
    required this.userDocRef,
    required this.analytics,
    required this.observer,
    required this.generativeService,
  });

  @override
  State<WhaleWatchDashboardWidget> createState() =>
      _WhaleWatchDashboardWidgetState();
}

class _WhaleWatchDashboardWidgetState extends State<WhaleWatchDashboardWidget> {
  final FirestoreService _firestoreService = FirestoreService();
  final NumberFormat _currencyFormat =
      NumberFormat.compactCurrency(symbol: '\$');
  final DateFormat _dateFormat = DateFormat('MMM d, yyyy');
  late Future<CongressTradingSnapshot> _congressFuture;

  @override
  void initState() {
    super.initState();
    _congressFuture = CongressTradingService().getTrades();
  }

  Set<String> _safeHeldSymbols(BuildContext context) {
    final held = <String>{};
    try {
      held.addAll(
        Provider.of<InstrumentPositionStore>(context, listen: false)
            .items
            .map((p) => p.instrumentObj?.symbol)
            .whereType<String>()
            .map((s) => s.toUpperCase()),
      );
    } catch (_) {}
    try {
      held.addAll(
        Provider.of<OptionPositionStore>(context, listen: false)
            .items
            .map((o) => o.symbol.toUpperCase()),
      );
    } catch (_) {}
    return held;
  }

  List<OptionFlowItem> _safeOptionsFlow(BuildContext context) {
    try {
      return Provider.of<OptionsFlowStore>(context, listen: false).allItems;
    } catch (_) {
      return const [];
    }
  }

  Set<String> _safeWatchlistSymbols(BuildContext context) {
    try {
      return Provider.of<InstrumentStore>(context, listen: false)
          .items
          .map((i) => i.symbol.toUpperCase())
          .toSet();
    } catch (_) {
      return const {};
    }
  }

  Map<String, double> _safeObservedRetailFlows(
    BuildContext context,
    List<OptionFlowItem> flowItems,
  ) {
    List<InstrumentOrder> orders = const [];
    List<Quote> quotes = const [];
    try {
      orders = Provider.of<InstrumentOrderStore>(context, listen: false).items;
    } catch (_) {}
    try {
      quotes = Provider.of<QuoteStore>(context, listen: false).items;
    } catch (_) {}
    return SmartMoneyConvergenceService.deriveObservedRetailFlows(
      recentOrders: orders,
      optionsFlowItems: flowItems,
      quotes: quotes,
    );
  }

  Future<void> _openSymbol(BuildContext context, String symbol) async {
    final instrument = await _firestoreService.getInstrument(symbol: symbol);
    if (instrument != null && context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => InstrumentWidget(
            widget.brokerageUser,
            widget.service,
            instrument,
            analytics: widget.analytics,
            observer: widget.observer,
            generativeService: widget.generativeService,
            user: widget.user,
            userDocRef: widget.userDocRef,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<WhaleWatchAggregate>(
      stream: _firestoreService.streamWhaleWatchAggregate(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        final heldSymbols = _safeHeldSymbols(context);
        final watchlistSymbols = _safeWatchlistSymbols(context);
        final flowItems = _safeOptionsFlow(context);
        final observedRetailFlows =
            _safeObservedRetailFlows(context, flowItems);
        return FutureBuilder<CongressTradingSnapshot>(
          future: _congressFuture,
          builder: (context, congressSnap) {
            final congressTrades = congressSnap.data?.trades ?? const [];
            if (!snapshot.hasData ||
                snapshot.data!.recentLargeTransactions.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SmartMoneyDivergenceHeatmapWidget(
                    results:
                        SmartMoneyConvergenceService.fromWhaleWatchAggregate(
                      snapshot.data,
                      heldSymbols: heldSymbols,
                      watchlistSymbols: watchlistSymbols,
                      optionsFlowItems: flowItems,
                      congressTrades:
                          snapshot.data != null ? congressTrades : const [],
                      observedRetailFlows: observedRetailFlows,
                    ),
                    heldSymbols: heldSymbols,
                    onNavigateSymbol: (sym) => _openSymbol(context, sym),
                  ),
                  const SizedBox(height: 16),
                  const Center(
                    child: Text('No Whale Watch transactions available.'),
                  ),
                ],
              );
            }

            final aggregate = snapshot.data!;
            final divergenceResults =
                SmartMoneyConvergenceService.fromWhaleWatchAggregate(
              aggregate,
              heldSymbols: heldSymbols,
              watchlistSymbols: watchlistSymbols,
              optionsFlowItems: flowItems,
              congressTrades: congressTrades,
              observedRetailFlows: observedRetailFlows,
            );
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: _buildSentimentOverview(aggregate),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: SmartMoneyDivergenceHeatmapWidget(
                      results: divergenceResults,
                      heldSymbols: heldSymbols,
                      onNavigateSymbol: (sym) => _openSymbol(context, sym),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(
                  child: Divider(),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      aggregate.institutionalRankingMode == 'holdings'
                          ? 'Top Institutional Holdings'
                          : 'Top Institutional Accumulation',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _buildTopAccumulated(aggregate),
                ),
                const SliverToBoxAdapter(
                  child: Divider(),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Text(
                      'Recent Whale Transactions',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final tx = aggregate.recentLargeTransactions[index];
                      return _buildTransactionTile(tx);
                    },
                    childCount: aggregate.recentLargeTransactions.length,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildSentimentOverview(WhaleWatchAggregate aggregate) {
    final total = aggregate.buyTotal + aggregate.sellTotal;
    final buyPercent = total > 0 ? (aggregate.buyTotal / total) : 0.5;

    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Insider Sentiment Index',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: buyPercent,
            backgroundColor: Colors.red.withValues(alpha: 0.3),
            color: Colors.green,
            minHeight: 12,
            borderRadius: BorderRadius.circular(6),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Buys: ${_currencyFormat.format(aggregate.buyTotal)}',
                style: const TextStyle(
                    color: Colors.green, fontWeight: FontWeight.bold),
              ),
              Text(
                'Sells: ${_currencyFormat.format(aggregate.sellTotal)}',
                style: const TextStyle(
                    color: Colors.red, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Based on ${aggregate.buyCount + aggregate.sellCount} filings in the last 24h',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildTopAccumulated(WhaleWatchAggregate aggregate) {
    if (aggregate.topAccumulatedSymbols.isEmpty) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Text('Institutional ownership data is currently unavailable.'),
      );
    }

    final isHoldings = aggregate.institutionalRankingMode == 'holdings';
    return SizedBox(
      height: 100,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: aggregate.topAccumulatedSymbols.length,
        itemBuilder: (context, index) {
          final item = aggregate.topAccumulatedSymbols[index];
          return Card(
            child: InkWell(
              onTap: () async {
                final instrument =
                    await _firestoreService.getInstrument(symbol: item.symbol);
                if (instrument != null && context.mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => InstrumentWidget(
                        widget.brokerageUser,
                        widget.service,
                        instrument,
                        analytics: widget.analytics,
                        observer: widget.observer,
                        generativeService: widget.generativeService,
                        user: widget.user,
                        userDocRef: widget.userDocRef,
                      ),
                    ),
                  );
                }
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.symbol,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    Text(
                      isHoldings ? 'Institutional holding' : 'Accumulating',
                      style: TextStyle(
                        fontSize: 10,
                        color: isHoldings ? Colors.blue : Colors.green,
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
  }

  Widget _buildTransactionTile(WhaleWatchTransaction tx) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: tx.isBuy
            ? Colors.green.withValues(alpha: 0.1)
            : Colors.red.withValues(alpha: 0.1),
        child: Icon(
          tx.isBuy ? Icons.arrow_upward : Icons.arrow_downward,
          color: tx.isBuy ? Colors.green : Colors.red,
        ),
      ),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(tx.symbol, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text(_currencyFormat.format(tx.value)),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${tx.filerName} (${tx.filerRelation})'),
          Text('${_dateFormat.format(tx.date)} • ${tx.transactionText}',
              style: const TextStyle(fontSize: 12)),
        ],
      ),
      onTap: () async {
        final instrument =
            await _firestoreService.getInstrument(symbol: tx.symbol);
        if (instrument != null && mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => InstrumentWidget(
                widget.brokerageUser,
                widget.service,
                instrument,
                analytics: widget.analytics,
                observer: widget.observer,
                generativeService: widget.generativeService,
                user: widget.user,
                userDocRef: widget.userDocRef,
              ),
            ),
          );
        }
      },
    );
  }
}
