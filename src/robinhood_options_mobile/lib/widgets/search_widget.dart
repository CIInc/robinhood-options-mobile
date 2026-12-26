import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sticky_header/flutter_sticky_header.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/midlands_movers_item.dart';

import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/paper_service.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';
import 'package:robinhood_options_mobile/widgets/animated_price_text.dart';
import 'package:robinhood_options_mobile/widgets/alpha_factor_discovery_widget.dart';
import 'package:robinhood_options_mobile/widgets/carry_trade_optimizer_widget.dart';
import 'package:robinhood_options_mobile/widgets/pairs_screener_page.dart';
import 'package:robinhood_options_mobile/widgets/event_study_widget.dart';
import 'package:robinhood_options_mobile/widgets/trade_signals_widget.dart';
import 'package:robinhood_options_mobile/widgets/ad_banner_widget.dart';
import 'package:robinhood_options_mobile/widgets/disclaimer_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/offline_status_banner.dart';
// Reserved for a future Alpha Feed with distinct news and social signals.
// import 'package:robinhood_options_mobile/widgets/market_sentiment_card_widget.dart';
import 'package:robinhood_options_mobile/widgets/macro_assessment_widget.dart';
import 'package:robinhood_options_mobile/widgets/home/options_flow_card_widget.dart';
import 'package:robinhood_options_mobile/widgets/list_widget.dart';
import 'package:robinhood_options_mobile/widgets/lists_widget.dart';
import 'package:robinhood_options_mobile/widgets/presets_widget.dart';
import 'package:robinhood_options_mobile/widgets/whale_watch_dashboard_widget.dart';
import 'package:robinhood_options_mobile/widgets/congress_trading_dashboard_widget.dart';
import 'package:robinhood_options_mobile/widgets/web_promotion_banner_widget.dart';
import 'package:robinhood_options_mobile/widgets/gamma_exposure_dashboard_widget.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/watchlist.dart';

final formatDate = DateFormat("yMMMd");
final formatCurrency = NumberFormat.simpleCurrency();
final formatPercentage = NumberFormat.decimalPercentPattern(decimalDigits: 2);

class SearchWidget extends StatefulWidget {
  final User? user;
  final BrokerageUser? brokerageUser;
  final IBrokerageService? service;
  final GenerativeService generativeService;
  final DocumentReference<User>? userDocRef;

  /// When true, the widget is hosted inside another screen that provides
  /// its own app bar and owns navigation: the internal app bar is hidden
  /// and back gestures/buttons are allowed to pop the enclosing route.
  final bool embedded;

  const SearchWidget(
    this.brokerageUser,
    this.service, {
    super.key,
    required this.analytics,
    required this.observer,
    required this.generativeService,
    this.navigatorKey,
    required this.user,
    required this.userDocRef,
    this.embedded = false,
  });

  final GlobalKey<NavigatorState>? navigatorKey;
  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;

  @override
  State<SearchWidget> createState() => _SearchWidgetState();
}

class _SearchWidgetState extends State<SearchWidget>
    with AutomaticKeepAliveClientMixin<SearchWidget> {
  final FirestoreService _firestoreService = FirestoreService();
  final YahooService _yahooService = YahooService();
  final ScrollController _scrollController = ScrollController();

  String? query;
  TextEditingController? searchCtl;
  Future<dynamic>? futureSearch;

  /// Debounces search-as-you-type so a request fires only after the user
  /// pauses, instead of once per keystroke.
  Timer? _searchDebounce;
  Future<List<MidlandMoversItem>>? futureMovers;
  Future<List<MidlandMoversItem>>? futureLosers;
  Future<List<Instrument>>? futureListMovers;
  Future<List<Instrument>>? futureListMostPopular;

  Stream<List<Watchlist>>? watchlistStream;

  InstrumentStore? instrumentStore;

  final GlobalKey<TradeSignalsWidgetState> _tradeSignalsKey = GlobalKey();

  // Trade Signal Filters

  _SearchWidgetState();

  @override
  bool get wantKeepAlive => true;

  void _onFeatureAccessChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    FeatureAccessService.instance.addListener(_onFeatureAccessChanged);

    searchCtl = TextEditingController();
    widget.analytics.logScreenView(screenName: 'Search');
  }

  @override
  void didUpdateWidget(SearchWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.brokerageUser != oldWidget.brokerageUser) {
      debugPrint("SearchWidget: User changed. Resetting futures.");
      futureMovers = null;
      futureLosers = null;
      futureListMovers = null;
      futureSearch = null;
      watchlistStream = null;

      if (searchCtl?.text.isNotEmpty == true) {
        debugPrint(
            "SearchWidget: User changed and text present. Retriggering search.");
        if (widget.service != null) {
          futureSearch =
              widget.service!.search(widget.brokerageUser!, searchCtl!.text);
        } else {
          futureSearch = _yahooService.search(searchCtl!.text);
        }
      }
    }
  }

  @override
  void dispose() {
    FeatureAccessService.instance.removeListener(_onFeatureAccessChanged);
    _searchDebounce?.cancel();
    searchCtl?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  /// Executes the (debounced) symbol search. Comma-separated input searches
  /// each term and combines the results.
  void _performSearch(String text) {
    setState(() {
      if (text.contains(',')) {
        var queries = text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (queries.isNotEmpty) {
          if (widget.service != null) {
            futureSearch = Future.wait(queries.map(
                    (q) => widget.service!.search(widget.brokerageUser!, q)))
                .then((results) {
              var combined = [];
              for (var result in results) {
                if (result is List) {
                  combined.addAll(result);
                } else if (result is Map) {
                  // Assume Robinhood structure
                  try {
                    var resList = result['results'] as List?;
                    if (resList != null) {
                      for (var res in resList) {
                        var content = res['content'];
                        if (content != null) {
                          var data = content['data'] as List?;
                          if (data != null) {
                            for (var d in data) {
                              if (d['item'] != null) {
                                combined.add(d['item']);
                              }
                            }
                          }
                        }
                      }
                    }
                  } catch (e) {
                    debugPrint('Error parsing search result: $e');
                  }
                }
              }
              return combined;
            });
          } else {
            futureSearch =
                Future.wait(queries.map((q) => _yahooService.search(q)))
                    .then((results) {
              var combined = [];
              for (var result in results) {
                combined.addAll(result);
              }
              return combined;
            });
          }
          return;
        }
      }
      if (widget.service != null) {
        futureSearch = widget.service!.search(widget.brokerageUser!, text);
      } else {
        futureSearch = _yahooService.search(text);
      }
    });
  } // WidgetsBinding.instance.addPostFrameCallback((_) {

  //   _fetchTradeSignalsWithFilters();

  void _openPresets() {
    final brokerageUser = widget.brokerageUser;
    final service = widget.service;
    if (brokerageUser == null || service == null) return;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PresetsWidget(
          brokerageUser,
          service,
          analytics: widget.analytics,
          observer: widget.observer,
          generativeService: widget.generativeService,
          user: widget.user,
          userDocRef: widget.userDocRef,
        ),
      ),
    );
  }

  //override
  @override
  Widget build(BuildContext context) {
    super.build(context);

    return PopScope(
        canPop: widget
            .embedded, //When false, blocks the current route from being popped.
        onPopInvokedWithResult: (didPop, result) {
          //do your logic here
          // setStatusBarColor(statusBarColorPrimary,statusBarIconBrightness: Brightness.light);
          // do your logic ends
          return;
        },
        child: _buildScaffold());
  }

  Widget _buildScaffold() {
    instrumentStore = Provider.of<InstrumentStore>(context, listen: false);

    if (widget.brokerageUser != null && widget.service != null) {
      futureMovers ??= widget.service!
          .getMovers(widget.brokerageUser!, direction: "up")
          .catchError((e) {
        debugPrint("SearchWidget: Error getting movers: $e");
        return <MidlandMoversItem>[];
      });
      futureLosers ??= widget.service!
          .getMovers(widget.brokerageUser!, direction: "down")
          .catchError((e) {
        debugPrint("SearchWidget: Error getting losers: $e");
        return <MidlandMoversItem>[];
      });
      futureListMovers ??= widget.service!
          .getTopMovers(widget.brokerageUser!, instrumentStore!)
          .catchError((e) {
        debugPrint("SearchWidget: Error getting top movers: $e");
        return <Instrument>[];
      });
      if (widget.brokerageUser!.source == BrokerageSource.robinhood ||
          widget.brokerageUser!.source == BrokerageSource.demo) {
        watchlistStream ??= widget.service!
            .streamLists(widget.brokerageUser!, instrumentStore!,
                Provider.of<QuoteStore>(context, listen: false))
            .asBroadcastStream();
      }
    } else {
      // Fallback for non-logged-in users
      futureMovers ??= _yahooService.getMovers(direction: "up").then(
          (results) => results
              .map((q) => MidlandMoversItem('', q['symbol'], DateTime.now(),
                  q['changePercent'], q['price'], q['description']))
              .toList());
      futureLosers ??= _yahooService.getMovers(direction: "down").then(
          (results) => results
              .map((q) => MidlandMoversItem('', q['symbol'], DateTime.now(),
                  q['changePercent'], q['price'], q['description']))
              .toList());
      futureListMovers ??= Future.value([]);
    }
    // futureListMostPopular ??=
    //     widget.service.getListMostPopular(widget.user, instrumentStore!);
    futureSearch ??= Future.value(null);

    return Scaffold(
      body: Column(
        children: [
          Expanded(child: _buildSearchContent()),
        ],
      ),
    );
  }

  Widget _buildSearchContent() {
    return FutureBuilder(
        future: Future.wait([
          futureSearch as Future,
          futureMovers as Future,
          futureLosers as Future,
          futureListMovers as Future,
          // futureListMostPopular as Future,
        ]),
        builder: (context, AsyncSnapshot<List<dynamic>> snapshot) {
          if (snapshot.hasData) {
            List<dynamic> data = snapshot.data as List<dynamic>;
            var search = data.isNotEmpty ? data[0] as dynamic : null;
            var movers =
                data.length > 1 ? data[1] as List<MidlandMoversItem> : null;
            var losers =
                data.length > 2 ? data[2] as List<MidlandMoversItem> : null;
            var listMovers =
                data.length > 3 ? data[3] as List<Instrument> : null;
            // var listMostPopular =
            //     data.length > 4 ? data[4] as List<Instrument> : null;

            if (search != null) {
              debugPrint("SearchWidget: has search results: $search");
            }

            return _buildPage(
                search: search,
                movers: movers,
                losers: losers,
                listMovers: listMovers,
                listMostPopular: null, //listMostPopular,
                done: snapshot.connectionState == ConnectionState.done);
          } else if (snapshot.hasError) {
            debugPrint("${snapshot.error}");
            return _buildPage(welcomeWidget: Text("${snapshot.error}"));
          } else {
            return _buildPage(
                done: snapshot.connectionState == ConnectionState.done);
          }
        });
  }

  Widget _buildPage(
      {Widget? welcomeWidget,
      dynamic search,
      List<MidlandMoversItem>? movers,
      List<MidlandMoversItem>? losers,
      List<Instrument>? listMovers,
      List<Instrument>? listMostPopular,
      bool done = false}) {
    return RefreshIndicator(
      onRefresh: _pullRefresh,
      child: GestureDetector(
        onTap: () {
          FocusScopeNode currentFocus = FocusScope.of(context);

          if (!currentFocus.hasPrimaryFocus) {
            currentFocus.unfocus();
          }
        },
        child: CustomScrollView(
          controller: _scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            if (!widget.embedded)
              ExpandedSliverAppBar(
                auth: auth,
                firestoreService: _firestoreService,
                automaticallyImplyLeading: true,
                title: const Text(Constants.appTitle),
                analytics: widget.analytics,
                observer: widget.observer,
                user: widget.brokerageUser,
                firestoreUser: widget.user,
                userDocRef: widget.userDocRef,
                service: widget.service,
                scrollController: _scrollController,
                actions: widget.brokerageUser != null && widget.service != null
                    ? [
                        IconButton(
                          tooltip: 'Screener tools',
                          icon: const Icon(Icons.filter_alt_outlined),
                          onPressed: _openPresets,
                        ),
                      ]
                    : null,
                onChange: () {
                  setState(() {});
                },
              ),
            const SliverToBoxAdapter(child: OfflineStatusBanner()),
            SliverStickyHeader(
              header: Material(
                elevation: 1,
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: TextField(
                    controller: searchCtl,
                    decoration: InputDecoration(
                      hintText: 'Search stocks by name or symbol',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: searchCtl!.text.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                searchCtl!.clear();
                                setState(() {
                                  futureSearch = Future.value(null);
                                });
                              },
                            )
                          : null,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.0),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.0),
                        borderSide: BorderSide(
                            color:
                                Theme.of(context).colorScheme.outlineVariant),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.0),
                        borderSide:
                            const BorderSide(color: Colors.blue, width: 2),
                      ),
                      filled: true,
                      contentPadding:
                          const EdgeInsets.symmetric(vertical: 16.0),
                    ),
                    onChanged: (text) {
                      widget.analytics.logSearch(searchTerm: text);
                      debugPrint(
                          "SearchWidget: onChanged '$text'. Service: ${widget.service}");
                      _searchDebounce?.cancel();
                      if (text.isEmpty) {
                        setState(() {
                          futureSearch = Future.value(null);
                        });
                        return;
                      }
                      _searchDebounce =
                          Timer(const Duration(milliseconds: 400), () {
                        if (mounted) _performSearch(text);
                      });
                    },
                    onSubmitted: (value) {
                      FocusScope.of(context).unfocus();
                    },
                  ),
                ),
              ),
              sliver: search == null
                  ? null
                  : SliverPadding(
                      padding: const EdgeInsets.all(
                          12), // .symmetric(horizontal: 2),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 150.0,
                          mainAxisSpacing: 8.0,
                          crossAxisSpacing: 8.0,
                          childAspectRatio: 0.925,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (BuildContext context, int index) {
                            return _buildSearchGridItem(search, index);
                          },
                          childCount: search != null
                              ? (search is List
                                  ? search.length
                                  : (search["results"] != null &&
                                          search["results"].isNotEmpty &&
                                          search["results"][0]["content"] !=
                                              null &&
                                          search["results"][0]["content"]
                                                  ["data"] !=
                                              null
                                      ? search["results"][0]["content"]["data"]
                                          .length
                                      : 0))
                              : 0,
                        ),
                      )),
            ),
            if (welcomeWidget != null) ...[
              SliverToBoxAdapter(
                  child: SizedBox(
                height: 80.0,
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child:
                      Align(alignment: Alignment.center, child: welcomeWidget),
                ),
              ))
            ],
            // if (search != null) ...[
            //   SliverStickyHeader(
            //       header: Material(
            //           //elevation: 2,
            //           child: Container(
            //               alignment: Alignment.centerLeft,
            //               child: const ListTile(
            //                 title: Text(
            //                   "Search Results",
            //                   style: TextStyle(fontSize: 19.0),
            //                 ),
            //                 //subtitle: Text(
            //                 //    "${formatCompactNumber.format(filteredPositionOrders!.length)} of ${formatCompactNumber.format(positionOrders.length)} orders $orderDateFilterDisplay ${positionOrdersBalance > 0 ? "+" : positionOrdersBalance < 0 ? "-" : ""}${formatCurrency.format(positionOrdersBalance.abs())}"),
            //               ))),
            //       sliver: SliverPadding(
            //           padding: const EdgeInsets.symmetric(horizontal: 2),
            //           sliver: SliverGrid(
            //             gridDelegate:
            //                 const SliverGridDelegateWithMaxCrossAxisExtent(
            //               maxCrossAxisExtent: 125.0,
            //               mainAxisSpacing: 8.0,
            //               crossAxisSpacing: 8.0,
            //               childAspectRatio: 1.25,
            //             ),
            //             delegate: SliverChildBuilderDelegate(
            //               (BuildContext context, int index) {
            //                 return _buildSearchGridItem(search, index);
            //               },
            //               childCount: search["results"][0]["content"]
            //                       ["data"]
            //                   .length,
            //             ),
            //           ))),
            //   const SliverToBoxAdapter(
            //       child: SizedBox(
            //     height: 25.0,
            //   )),
            // ],
            if (FeatureAccessService.instance.isFeatureEnabled(
              FeatureBundle.macroIntelligence,
              userRole: userRole,
              user: widget.user,
            ))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16.0, vertical: 8.0),
                  child: MacroAssessmentWidget(
                    user: widget.user,
                    userDocRef: widget.userDocRef,
                    brokerageUser: widget.brokerageUser,
                  ),
                ),
              ),
            // Keep this disabled until it becomes an Alpha Feed backed by
            // news, social, and community signals distinct from macro state.
            // SliverToBoxAdapter(
            //   child: MarketSentimentCardWidget(
            //     widget.brokerageUser,
            //     widget.service,
            //     analytics: widget.analytics,
            //     observer: widget.observer,
            //     generativeService: widget.generativeService,
            //     user: widget.user,
            //     userDocRef: widget.userDocRef,
            //   ),
            // ),
            if (FeatureAccessService.instance.isFeatureEnabled(
              FeatureBundle.advancedResearch,
              userRole: userRole,
            )) ...[
              SliverToBoxAdapter(
                child: OptionsFlowCardWidget(
                  brokerageUser: widget.brokerageUser,
                  service: widget.service,
                  analytics: widget.analytics,
                  observer: widget.observer,
                  generativeService: widget.generativeService,
                  user: widget.user,
                  userDocRef: widget.userDocRef,
                ),
              ),
              if (widget.brokerageUser != null && widget.service != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Card(
                      elevation: 0,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          width: 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  GammaExposureDashboardWidget(
                                brokerageUser: widget.brokerageUser,
                                service: widget.service,
                                user: widget.user,
                                userDocRef: widget.userDocRef,
                                analytics: widget.analytics,
                                observer: widget.observer,
                                generativeService: widget.generativeService,
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.green.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.adjust_outlined,
                                    size: 24, color: Colors.green),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Gamma Exposure (GEX)",
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "Analyze dealer positioning & volatility regimes",
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.brokerageUser != null && widget.service != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Card(
                      elevation: 0,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          width: 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const EventStudyWidget(),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.teal.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.event_available,
                                    size: 24, color: Colors.teal),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Event Study Analyzer',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Measure stock performance around earnings and other events',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.brokerageUser != null && widget.service != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Card(
                      elevation: 0,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          width: 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (context) => Scaffold(
                                        appBar: AppBar(
                                            title: const Text('Whale Watch')),
                                        body: WhaleWatchDashboardWidget(
                                          brokerageUser: widget.brokerageUser!,
                                          service: widget.service!,
                                          user: widget.user,
                                          userDocRef: widget.userDocRef,
                                          analytics: widget.analytics,
                                          observer: widget.observer,
                                          generativeService:
                                              widget.generativeService,
                                        ),
                                      )));
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.blue.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.visibility_outlined,
                                    size: 24, color: Colors.blue),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Whale Watch",
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "Track insider filings & institutional moves",
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16.0, vertical: 8.0),
                  child: Card(
                    elevation: 0,
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        width: 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                CongressTradingDashboardWidget(
                              brokerageUser: widget.brokerageUser,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.indigo.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.account_balance,
                                  size: 24, color: Colors.indigo),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Congress Trading",
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "STOCK Act filings & political transactions",
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (widget.brokerageUser != null && widget.service != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Card(
                      elevation: 0,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          width: 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  const AlphaFactorDiscoveryWidget(),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.purple.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.analytics_outlined,
                                    size: 24, color: Colors.purple),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Alpha Factor Discovery",
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "Backtest predictive factors & correlations",
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.brokerageUser != null && widget.service != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16.0, vertical: 8.0),
                    child: Card(
                      elevation: 0,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                          width: 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => CarryTradeOptimizerWidget(
                                brokerageUser: widget.brokerageUser,
                                service: widget.service,
                                analytics: widget.analytics,
                                observer: widget.observer,
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.amber.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.currency_exchange,
                                    size: 24, color: Colors.amber),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Carry Trade Optimizer",
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "Analyze yield spreads & optimize FX carry baskets",
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16.0, vertical: 8.0),
                  child: Card(
                    elevation: 0,
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.3),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        width: 1,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const PairsScreenerPage(),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.compare_arrows_rounded,
                                size: 24,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Pairs Screener",
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "Cointegrated sector spreads & StatArb signals",
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            // Moved to its own page
            // TradeSignalsWidget(
            //   key: _tradeSignalsKey,
            //   user: widget.user,
            //   brokerageUser: widget.brokerageUser,
            //   userDocRef: widget.userDocRef,
            //   service: widget.service,
            //   analytics: widget.analytics,
            //   observer: widget.observer,
            //   generativeService: widget.generativeService,
            // ),
            if (watchlistStream != null) ...[
              SliverToBoxAdapter(
                child: StreamBuilder<List<Watchlist>>(
                  stream: watchlistStream,
                  builder: (context, snapshot) {
                    final visible =
                        search == null || (search is List && search.isEmpty);
                    if (visible && snapshot.hasData) {
                      var lists = snapshot.data!;
                      return SizedBox(
                        height: 50,
                        child: ListView.builder(
                          padding:
                              const EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 0.0),
                          scrollDirection: Axis.horizontal,
                          itemCount: lists.length + 1,
                          itemBuilder: (context, index) {
                            if (index == 0) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: ActionChip(
                                  avatar: const Icon(Icons.list),
                                  label: const Text('All Lists'),
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) => ListsWidget(
                                          widget.brokerageUser!,
                                          widget.service!,
                                          analytics: widget.analytics,
                                          observer: widget.observer,
                                          generativeService:
                                              widget.generativeService,
                                          user: widget.user,
                                          userDocRef: widget.userDocRef,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              );
                            }
                            var list = lists[index - 1];
                            return Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: ActionChip(
                                label: Text(list.displayName),
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => ListWidget(
                                        widget.brokerageUser!,
                                        widget.service!,
                                        list.id,
                                        ownerType: "custom",
                                        analytics: widget.analytics,
                                        observer: widget.observer,
                                        generativeService:
                                            widget.generativeService,
                                        user: widget.user,
                                        userDocRef: widget.userDocRef,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            );
                          },
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
            const SliverToBoxAdapter(
                child: SizedBox(
              height: 12.0,
            )),
            if (movers != null && movers.isNotEmpty) ...[
              // const SliverToBoxAdapter(
              //     child: SizedBox(
              //   height: 25.0,
              // )),
              SliverStickyHeader(
                  header: Material(
                      elevation: 1,
                      child: Container(
                          color: Theme.of(context).colorScheme.surface,
                          alignment: Alignment.centerLeft,
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.trending_up,
                                  color: Colors.green, size: 22),
                            ),
                            title: Text(
                              "S&P Gainers",
                              style: TextStyle(
                                fontSize: 20.0,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ))),
                  sliver: SliverPadding(
                      padding: const EdgeInsets.all(
                          12), // .symmetric(horizontal: 2),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 220.0,
                          mainAxisSpacing: 8.0,
                          crossAxisSpacing: 8.0,
                          mainAxisExtent: 144.0,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (BuildContext context, int index) {
                            return _buildMoversGridItem(movers, index);
                          },
                          childCount: movers.length,
                        ),
                      ))),
            ],
            if (losers != null && losers.isNotEmpty) ...[
              const SliverToBoxAdapter(
                  child: SizedBox(
                height: 25.0,
              )),
              SliverStickyHeader(
                  header: Material(
                      elevation: 1,
                      child: Container(
                          color: Theme.of(context).colorScheme.surface,
                          alignment: Alignment.centerLeft,
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(Icons.trending_down,
                                  color: Colors.red, size: 22),
                            ),
                            title: Text(
                              "S&P Decliners",
                              style: TextStyle(
                                fontSize: 20.0,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ))),
                  sliver: SliverPadding(
                      padding: const EdgeInsets.all(
                          12), // .symmetric(horizontal: 2),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 220.0,
                          mainAxisSpacing: 8.0,
                          crossAxisSpacing: 8.0,
                          mainAxisExtent: 144.0,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (BuildContext context, int index) {
                            return _buildMoversGridItem(losers, index);
                          },
                          childCount: losers.length,
                        ),
                      ))),
              const SliverToBoxAdapter(
                  child: SizedBox(
                height: 25.0,
              )),
            ],
            if (listMovers != null && listMovers.isNotEmpty) ...[
              SliverStickyHeader(
                  header: Material(
                      elevation: 1,
                      child: Container(
                          color: Theme.of(context).colorScheme.surface,
                          alignment: Alignment.centerLeft,
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(Icons.show_chart,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 22),
                            ),
                            title: Text(
                              "Top Movers",
                              style: TextStyle(
                                fontSize: 20.0,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ))),
                  sliver: SliverPadding(
                      padding: const EdgeInsets.all(
                          12), // .symmetric(horizontal: 2),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 220.0,
                          mainAxisSpacing: 8.0,
                          crossAxisSpacing: 8.0,
                          mainAxisExtent: 144.0,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (BuildContext context, int index) {
                            return _buildListGridItem(
                                listMovers, index, widget.brokerageUser!);
                          },
                          childCount: listMovers.length,
                        ),
                      ))),
              const SliverToBoxAdapter(
                  child: SizedBox(
                height: 25.0,
              )),
            ],
            if (listMostPopular != null && listMostPopular.isNotEmpty) ...[
              SliverStickyHeader(
                  header: Material(
                      elevation: 1,
                      child: Container(
                          color: Theme.of(context).colorScheme.surface,
                          alignment: Alignment.centerLeft,
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer
                                    .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(Icons.star,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 22),
                            ),
                            title: Text(
                              "100 Most Popular",
                              style: TextStyle(
                                fontSize: 20.0,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ))),
                  sliver: SliverPadding(
                      padding: const EdgeInsets.all(
                          12), // .symmetric(horizontal: 2),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 150.0,
                          mainAxisSpacing: 6.0,
                          crossAxisSpacing: 2.0,
                          mainAxisExtent: 144.0,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (BuildContext context, int index) {
                            return _buildListGridItem(
                                listMostPopular, index, widget.brokerageUser!);
                          },
                          childCount: listMostPopular.length,
                        ),
                      ))),
              const SliverToBoxAdapter(
                  child: SizedBox(
                height: 25.0,
              )),
            ],
            if (kIsWeb) const WebPromotionBannerSliver(),
            if (!kIsWeb) ...[
              SliverToBoxAdapter(
                  child: AdBannerWidget(
                size: AdSize.mediumRectangle,
                searchBanner: true,
              )),
            ],
            const SliverToBoxAdapter(
                child: SizedBox(
              height: 25.0,
            )),
            const SliverToBoxAdapter(child: DisclaimerWidget()),
            const SliverToBoxAdapter(
                child: SizedBox(
              height: 25.0,
            )),
          ],
        ),
      ),
    );
  }

  Future<void> _pullRefresh() async {
    setState(() {
      futureMovers = null;
      futureLosers = null;
      futureListMovers = null;
      futureListMostPopular = null;
      futureSearch = Future.value(null);
    });
    // Refresh trade signals on pull-to-refresh
    await _tradeSignalsKey.currentState?.refreshAndWait();
  }

  Widget _buildMoversGridItem(List<MidlandMoversItem> movers, int index) {
    final mover = movers[index];
    final movement = mover.marketHoursPriceMovement ?? 0.0;
    final isPositive = movement > 0;
    final isNegative = movement < 0;
    return Card(
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.0),
          side: BorderSide(
            color: isPositive
                ? Colors.green.withValues(alpha: 0.3)
                : (isNegative
                    ? Colors.red.withValues(alpha: 0.3)
                    : Colors.grey.withValues(
                        alpha:
                            0.2)), // Theme.of(context).colorScheme.outlineVariant)
            width: 1.5,
          ),
        ),
        child: InkWell(
            borderRadius: BorderRadius.circular(12.0),
            child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(mover.symbol,
                          style: TextStyle(
                            fontSize: 18.0,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                          overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                                mover.marketHoursLastPrice != null
                                    ? formatCurrency
                                        .format(mover.marketHoursLastPrice)
                                    : '',
                                style: TextStyle(
                                  fontSize: 16.0,
                                  fontWeight: FontWeight.w500,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                                overflow: TextOverflow.ellipsis),
                          ),
                          Icon(
                              isPositive
                                  ? Icons.trending_up
                                  : (isNegative
                                      ? Icons.trending_down
                                      : Icons.trending_flat),
                              color: isPositive
                                  ? Colors.green
                                  : (isNegative ? Colors.red : Colors.grey),
                              size: 18),
                          const SizedBox(width: 4),
                          Text(formatPercentage.format(movement.abs() / 100),
                              style: TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.w600,
                                color: isPositive
                                    ? Colors.green
                                    : (isNegative ? Colors.red : Colors.grey),
                              )),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: Text(movers[index].description,
                            style: TextStyle(
                              fontSize: 12.0,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.6),
                            ),
                            softWrap: true,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis),
                      ),
                    ])),
            onTap: () async {
              IBrokerageService activeService =
                  widget.service ?? PaperService();
              BrokerageUser activeUser = widget.brokerageUser ??
                  BrokerageUser(BrokerageSource.paper, 'Guest', null, null);

              final instrumentStore =
                  Provider.of<InstrumentStore>(context, listen: false);
              var instrument = await activeService.getInstrumentBySymbol(
                  activeUser, instrumentStore, movers[index].symbol);

              if (!mounted) return;

              final targetInstrument = instrument ??
                  Instrument.forSymbol(
                    movers[index].symbol,
                    instrumentUrl: movers[index].instrumentUrl.isNotEmpty
                        ? movers[index].instrumentUrl
                        : null,
                  );

              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => InstrumentWidget(
                            activeUser,
                            activeService,
                            targetInstrument,
                            analytics: widget.analytics,
                            observer: widget.observer,
                            generativeService: widget.generativeService,
                            user: widget.user,
                            userDocRef: widget.userDocRef,
                          )));
            }));
  }

  Widget _buildSearchGridItem(dynamic search, int index) {
    dynamic data;
    if (search is List) {
      data = search[index];
    } else {
      data = search["results"][0]["content"]["data"][index]["item"];
    }
    return Card(
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.0),
          side: BorderSide(
            color: Colors.grey.withValues(
                alpha: 0.2), // Theme.of(context).colorScheme.outlineVariant,
            width: 1,
          ),
        ),
        child: InkWell(
            borderRadius: BorderRadius.circular(12.0),
            child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                    mainAxisSize: MainAxisSize.max,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              data["symbol"],
                              style: TextStyle(
                                fontSize: 18.0,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Expanded(
                        child: Text(
                          data["simple_name"] ??
                              data["name"] ??
                              data[
                                  "description"], // Schwab API returns this field
                          style: TextStyle(
                            fontSize: 13.0,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (data["exchange"] != null ||
                          data["assetType"] != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (data["exchange"] != null)
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .secondaryContainer
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    data["exchange"],
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSecondaryContainer,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            if (data["exchange"] != null &&
                                data["assetType"] != null &&
                                data["exchange"] != "Mutual Fund" &&
                                data["assetType"] != "INDEX" &&
                                data["assetType"] != "EQUITY")
                              const SizedBox(width: 4),
                            if (data["assetType"] != null &&
                                data["exchange"] != "Mutual Fund" &&
                                data["assetType"] != "INDEX" &&
                                data["assetType"] != "EQUITY")
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .tertiaryContainer
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    data["assetType"],
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onTertiaryContainer,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                          ],
                        )
                      ]
                    ])),
            onTap: () async {
              IBrokerageService activeService =
                  widget.service ?? PaperService();
              BrokerageUser activeUser = widget.brokerageUser ??
                  BrokerageUser(BrokerageSource.paper, 'Guest', null, null);

              final instrumentStore =
                  Provider.of<InstrumentStore>(context, listen: false);
              var instrument = await activeService.getInstrumentBySymbol(
                  activeUser, instrumentStore, data["symbol"]);

              if (!mounted) return;

              final targetInstrument = instrument ??
                  Instrument.forSymbol(
                    data["symbol"],
                    instrumentUrl: data["instrument"] ?? data["url"],
                  );

              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => InstrumentWidget(
                            activeUser,
                            activeService,
                            targetInstrument,
                            analytics: widget.analytics,
                            observer: widget.observer,
                            generativeService: widget.generativeService,
                            user: widget.user,
                            userDocRef: widget.userDocRef,
                          )));
            }));
    /*
    return ListTile(
      title: Text(data["item"]["symbol"]),
      subtitle: Text(data["item"]["simple_name"] ?? data["item"]["name"]),
      onTap: () {
        var instrument = Instrument.fromJson(data["item"]);
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (context) =>
                    InstrumentWidget(widget.user, instrument)));
      },
    );
    */
  }

  Widget _buildListGridItem(
      List<Instrument> instruments, int index, BrokerageUser user) {
    var instrumentObj = instruments[index];
    final hasQuote = instrumentObj.quoteObj != null;
    final lastTradePrice =
        hasQuote ? instrumentObj.quoteObj!.lastTradePrice : null;
    final changeToday = hasQuote ? instrumentObj.quoteObj!.changeToday : 0.0;
    final changePercentToday =
        hasQuote ? instrumentObj.quoteObj!.changePercentToday : 0.0;

    return Card(
        elevation: 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.0),
          side: BorderSide(
            color: changeToday > 0
                ? Colors.green.withValues(alpha: 0.3)
                : (changeToday < 0
                    ? Colors.red.withValues(alpha: 0.3)
                    : Colors.grey.withValues(
                        alpha:
                            0.2)), // Theme.of(context).colorScheme.outlineVariant)
            width: 1.5,
          ),
        ),
        child: InkWell(
            borderRadius: BorderRadius.circular(12.0),
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Symbol - always shown
                    Text(
                      instrumentObj.symbol,
                      style: TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    if (hasQuote && lastTradePrice != null) ...[
                      Row(
                        children: [
                          Expanded(
                            child: AnimatedPriceText(
                              price: lastTradePrice,
                              format: formatCurrency,
                              style: TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(
                            changeToday > 0
                                ? Icons.trending_up
                                : (changeToday < 0
                                    ? Icons.trending_down
                                    : Icons.trending_flat),
                            color: changeToday > 0
                                ? Colors.green
                                : (changeToday < 0 ? Colors.red : Colors.grey),
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            formatPercentage.format(changePercentToday.abs()),
                            style: TextStyle(
                              fontSize: 13.0,
                              fontWeight: FontWeight.w600,
                              color: changeToday > 0
                                  ? Colors.green
                                  : (changeToday < 0
                                      ? Colors.red
                                      : Colors.grey),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ] else ...[
                      Text(
                        'No quote data',
                        style: TextStyle(
                            fontSize: 12.0,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Expanded(
                      child:
                          Text(instrumentObj.fundamentalsObj?.description ?? '',
                              style: TextStyle(
                                fontSize: 12.0,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.6),
                              ),
                              softWrap: true,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis),
                    ),
                  ],
                )),
            onTap: () {
              /* For navigation within this tab, uncomment
              widget.navigatorKey!.currentState!.push(MaterialPageRoute(
                  builder: (context) => InstrumentWidget(ru,
                      watchLists[index].instrumentObj as Instrument)));
                      */
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => InstrumentWidget(
                            user,
                            widget.service!,
                            instrumentObj,
                            analytics: widget.analytics,
                            observer: widget.observer,
                            generativeService: widget.generativeService,
                            user: widget.user,
                            userDocRef: widget.userDocRef,
                          )));
            }));
  }
}
