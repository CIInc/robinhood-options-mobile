import 'dart:async';
import 'dart:math';
import 'package:collection/collection.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
//import 'package:charts_flutter/flutter.dart' as charts;
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/services/smart_money_convergence_service.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/extensions.dart';
import 'package:robinhood_options_mobile/main.dart';
// import 'dart:math' as math;

import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/services/macro_event_blackout_service.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/dividend_payment_event.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/option_event_store.dart';
import 'package:robinhood_options_mobile/model/option_order_store.dart';
import 'package:robinhood_options_mobile/services/catalyst_calendar_service.dart';
import 'package:robinhood_options_mobile/widgets/catalyst_calendar_widget.dart';
import 'package:robinhood_options_mobile/widgets/option_defense_playbook_widget.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/forex_holding_store.dart';
import 'package:robinhood_options_mobile/model/futures_position_store.dart';
import 'package:robinhood_options_mobile/services/fidelity_service.dart';
// import 'package:robinhood_options_mobile/model/generative_provider.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/interest_store.dart';
import 'package:robinhood_options_mobile/model/option_instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/portfolio.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/forex_quote.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/model/user_info.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/plaid_service.dart';
import 'package:robinhood_options_mobile/services/robinhood_service.dart';
import 'package:robinhood_options_mobile/services/robinhood_streamer_service.dart';
import 'package:robinhood_options_mobile/model/schwab_streamer_models.dart';
import 'package:robinhood_options_mobile/services/schwab_streamer_service.dart';
import 'package:robinhood_options_mobile/services/schwab_service.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart';
// import 'package:robinhood_options_mobile/utils/ai.dart';
import 'package:robinhood_options_mobile/widgets/ad_banner_widget.dart';
import 'package:robinhood_options_mobile/widgets/disclaimer_widget.dart';
import 'package:robinhood_options_mobile/widgets/forex_positions_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_positions_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_positions_widget.dart';
import 'package:robinhood_options_mobile/widgets/forex_instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/future_instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/option_instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/option_positions_widget.dart';
import 'package:robinhood_options_mobile/widgets/more_menu_widget.dart';
import 'package:robinhood_options_mobile/widgets/home/portfolio_chart_widget.dart';
import 'package:robinhood_options_mobile/services/paper_service.dart';
import 'package:robinhood_options_mobile/widgets/welcome_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/liquid_glass_surface.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/portfolio_alert.dart';
import 'package:robinhood_options_mobile/model/portfolio_analytics_controller.dart';
import 'package:robinhood_options_mobile/services/portfolio_alert_service.dart';
import 'package:robinhood_options_mobile/services/tax_optimization_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_grid_widget.dart';
import 'package:robinhood_options_mobile/services/portfolio_benchmark_service.dart';
import 'package:robinhood_options_mobile/services/offline_cache_service.dart';
import 'package:robinhood_options_mobile/services/offline_sync_service.dart';
import 'package:robinhood_options_mobile/widgets/home/allocation_widget.dart';
import 'package:robinhood_options_mobile/widgets/offline_status_banner.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/action_center_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_hero_stats_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_movers_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_navigator.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_section_context.dart';

class _AggregateUserData {
  final BrokerageUser user;
  final List<Account> accounts;
  final List<Portfolio> portfolios;
  final List<InstrumentPosition> stockPositions;
  final List<OptionAggregatePosition> optionPositions;
  final List<ForexHolding> forexHoldings;
  final List<dynamic> dividends;
  final List<dynamic> interests;

  const _AggregateUserData({
    required this.user,
    required this.accounts,
    required this.portfolios,
    required this.stockPositions,
    required this.optionPositions,
    required this.forexHoldings,
    required this.dividends,
    required this.interests,
  });
}

class _BrokerBreakdownRow {
  final BrokerageSource source;
  final double totalValue;
  final int accountCount;
  final int positionCount;

  const _BrokerBreakdownRow({
    required this.source,
    required this.totalValue,
    required this.accountCount,
    required this.positionCount,
  });
}

/*
class DrawerItem {
  String title;
  IconData icon;
  DrawerItem(this.title, this.icon);
}
*/
class HomePage extends StatefulWidget {
  final BrokerageUser? brokerageUser;
  final UserInfo? userInfo;
  final IBrokerageService? service;
  final GenerativeService generativeService;

  final User? user;
  final DocumentReference<User>? userDoc;
  final VoidCallback? onLogin;
  //final Account account;
  /*
  final drawerItems = [
    new DrawerItem("Home", Icons.home),
    //new DrawerItem("Account", Icons.verified_user),
    new DrawerItem("Options", Icons.library_books),
    new DrawerItem("Logout", Icons.logout),
  ];
  */

  const HomePage(
    this.brokerageUser,
    this.userInfo, // this.account,
    this.service, {
    super.key,
    required this.analytics,
    required this.observer,
    required this.generativeService,
    this.title,
    this.navigatorKey,
    required this.user,
    required this.userDoc,
    this.onLogin,
    this.onTabChanged,
    //required this.onUserChanged,
    //required this.onAccountsChanged
  });

  final GlobalKey<NavigatorState>? navigatorKey;
  final ValueChanged<int>? onTabChanged;
  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  //final ValueChanged<RobinhoodUser?> onUserChanged;

  //final ValueChanged<List<Account>> onAccountsChanged;

  // This widget is the home page of your application. It is stateful, meaning
  // that it has a State object (defined below) that contains fields that affect
  // how it looks.

  // This class is the configuration for the state. It holds the values (in this
  // case the title) provided by the parent (in this case the App widget) and
  // used by the build method of the State. Fields in a Widget subclass are
  // always marked "final".

  final String? title;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver
//with AutomaticKeepAliveClientMixin<HomePage>
{
  Future<List<Account>>? futureAccounts;
  // final List<Account>? accounts = [];
  Account? account;

  Future<List<ForexHolding>>? futureNummusHoldings;
  List<ForexHolding>? nummusHoldings;

  Future<List<Portfolio>>? futurePortfolios;

  Future<PortfolioHistoricals>? futurePortfolioHistoricals;
  PortfolioHistoricals? portfolioHistoricals;

  List<charts.Series<dynamic, DateTime>>? seriesList;
  ChartDateSpan chartDateSpanFilter = ChartDateSpan.day;
  Bounds chartBoundsFilter = Bounds.t24_7;
  ChartDateSpan prevChartDateSpanFilter = ChartDateSpan.day;
  Bounds prevChartBoundsFilter = Bounds.t24_7;
  ChartDateSpan benchmarkChartDateSpanFilter = ChartDateSpan.rolling_30;
  // EquityHistorical? selection;
  bool animateChart = true;

  Future<List<dynamic>>? futureDividends;
  Future<List<dynamic>>? futureInterests;

  Future<PortfolioHistoricals>? futurePortfolioHistoricalsYear;
  Future<BenchmarkComparison?>? futureBenchmarkComparison;

  /// Shared by the Performance, Risk, Insights, and Taxes sections so the
  /// metrics are computed once per period rather than once per screen.
  PortfolioAnalyticsController? _analyticsController;
  Future<dynamic>? futureMarketIndexHistoricalsSp500;
  Future<dynamic>? futureMarketIndexHistoricalsNasdaq;
  Future<dynamic>? futureMarketIndexHistoricalsDow;
  Future<dynamic>? futureMarketIndexHistoricalsRussell2000;
  // final marketIndexHistoricalsNotifier = ValueNotifier<dynamic>(null);

  Future<InstrumentPositionStore>? futureStockPositions;
  //Stream<StockPositionStore>? positionStoreStream;
  Future<OptionPositionStore>? futureOptionPositions;
  int _accountLoadGeneration = 0;

  // Live foreground DXLink streaming (Robinhood Legend)
  RobinhoodStreamerService? _rhStreamer;
  StreamSubscription<RobinhoodStreamerState>? _rhStreamerStateSub;
  StreamSubscription<RobinhoodEquityQuoteUpdate>? _rhEquityTickSub;
  StreamSubscription<RobinhoodOptionQuoteUpdate>? _rhOptionTickSub;
  StreamSubscription<RobinhoodFuturesQuoteUpdate>? _rhFuturesTickSub;
  StreamSubscription<RobinhoodCryptoQuoteUpdate>? _rhCryptoTickSub;
  StreamSubscription<RobinhoodChartBarUpdate>? _rhCandleSub;
  StreamSubscription<SchwabStreamerState>? _schwabStateSub;
  StreamSubscription<SchwabEquityQuoteUpdate>? _schwabEquityTickSub;
  RobinhoodStreamerState _rhStreamerState = RobinhoodStreamerState.disconnected;
  int _rhLiveTickCount = 0;
  int _rhTradeTickCount = 0;
  String? _rhLastTickSymbol;
  bool _rhPulseActive = false;
  Timer? _rhPulseTimer;
  Timer? _rhChartFlushTimer;
  bool _rhChartFlushPending = false;
  final ValueNotifier<int> _rhBadgeRevision = ValueNotifier<int>(0);
  final Map<String, InstrumentPosition> _rhEquityPositionIndex = {};
  final Map<String, String> _rhOptionSymbolIndex = {};
  final Set<String> _rhOwnedEquitySymbols = {};

  // Drift-free REST-anchored live valuation state
  double? _rhBaselineEquity;
  double _rhLastLiveDelta = 0.0;
  final Map<String, double> _rhBaselinePrice = {};
  final Map<String, double> _rhLatestTradePrice = {};
  //Stream<OptionPositionStore>? optionPositionStoreStream;

  // Future<List<dynamic>>? futureFuturesAccounts;
  String? futuresAccountId;
  // StreamSubscription? _futuresSubscription;
  // Stream<List<dynamic>>? futuresStream;

  /*
  Stream<List<StockPosition>>? positionStream;
  List<StockPosition> positions = [];
  Stream<List<InstrumentOrder>>? positionOrderStream;

  Stream<List<OptionAggregatePosition>>? optionPositionStream;
  List<OptionAggregatePosition> optionPositions = [];
  Stream<List<OptionOrder>>? optionOrderStream;
  */

  List<String> positionSymbols = [];
  List<String> chainSymbols = [];
  List<String> cryptoSymbols = [];

  List<String> optionSymbolFilters = <String>[];
  List<String> stockSymbolFilters = <String>[];

  List<String> optionFilters = <String>[];
  List<String> positionFilters = <String>[];
  List<String> cryptoFilters = <String>[];
  List<bool> hasQuantityFilters = [true, false];

  static const Duration _fallbackRefreshInterval = Duration(seconds: 15);
  static const Duration _connectedRefreshInterval = Duration(seconds: 60);
  Timer? refreshTriggerTime;
  Duration _currentRefreshInterval = _fallbackRefreshInterval;
  AppLifecycleState? _notification;
  bool _lastAggregateMode = false;
  String? _lastSelectedAccountNumber;
  bool _dependencyReloadScheduled = false;
  AccountStore? _accountStore;
  List<_BrokerBreakdownRow> _brokerBreakdownRows = [];

  final ScrollController _scrollController = ScrollController();
  PaperTradingStore? _paperStore;
  bool _refreshingPaperQuotes = false;
  String? _lastPaperQuoteRefreshKey;

  _HomePageState();

  String _selectionStorageKey() {
    final user = widget.brokerageUser;
    return AccountStore.selectionStorageKey(
      source: user?.source.enumValue() ?? 'unknown',
      userName: user?.userName,
    );
  }

  bool _isAggregateMode() {
    final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    return userStore.aggregateAllAccounts && userStore.items.length > 1;
  }

  bool _supportsRobinhoodFeatures() {
    if (!_isAggregateMode()) {
      return widget.brokerageUser!.source == BrokerageSource.robinhood ||
          widget.brokerageUser!.source == BrokerageSource.demo ||
          widget.brokerageUser!.source == BrokerageSource.paper ||
          widget.brokerageUser!.source == BrokerageSource.public;
    }
    final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    return userStore.items.any((user) =>
        user.source == BrokerageSource.robinhood ||
        user.source == BrokerageSource.demo ||
        user.source == BrokerageSource.paper ||
        user.source == BrokerageSource.public);
  }

  IBrokerageService _serviceForUser(BrokerageUser user) {
    return user.source == BrokerageSource.robinhood
        ? RobinhoodService()
        : user.source == BrokerageSource.schwab
            ? SchwabService()
            : user.source == BrokerageSource.fidelity
                ? FidelityService()
                : user.source == BrokerageSource.plaid
                    ? PlaidService()
                    : user.source == BrokerageSource.paper
                        ? PaperService()
                        : DemoService();
  }

  Quote _buildSyntheticQuote({
    required String symbol,
    required double price,
    String instrumentId = '',
  }) {
    return Quote(
      askPrice: price,
      askSize: 0,
      bidPrice: price,
      bidSize: 0,
      lastTradePrice: price,
      lastExtendedHoursTradePrice: price,
      previousClose: price,
      adjustedPreviousClose: price,
      previousCloseDate: DateTime.now(),
      symbol: symbol,
      tradingHalted: false,
      hasTraded: true,
      lastTradePriceSource: 'synthetic',
      updatedAt: DateTime.now(),
      instrument: '',
      instrumentId: instrumentId,
    );
  }

  OptionMarketData _buildSyntheticOptionMarketData({
    required String symbol,
    required String instrumentId,
    required double markPrice,
  }) {
    return OptionMarketData(
      markPrice,
      markPrice,
      0,
      markPrice,
      0,
      null,
      null,
      '',
      instrumentId,
      markPrice,
      0,
      null,
      markPrice,
      0,
      DateTime.now(),
      markPrice,
      0,
      symbol,
      '',
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      DateTime.now(),
    );
  }

  ForexQuote _buildSyntheticForexQuote({
    required String symbol,
    required String id,
    required double markPrice,
  }) {
    return ForexQuote(
      markPrice,
      markPrice,
      markPrice,
      markPrice,
      markPrice,
      markPrice,
      symbol,
      id,
      null,
      DateTime.now(),
    );
  }

  Future<_AggregateUserData> _fetchAggregateUserData(
      BrokerageUser user, DocumentReference<User>? userDoc) async {
    final service = _serviceForUser(user);
    final instrumentStore =
        Provider.of<InstrumentStore>(context, listen: false);
    final quoteStore = Provider.of<QuoteStore>(context, listen: false);

    final tempAccountStore = AccountStore();
    final tempPortfolioStore = PortfolioStore();
    final tempOptionStore = OptionPositionStore();
    final tempInstrumentStore = InstrumentPositionStore();
    final tempForexStore = ForexHoldingStore();
    final tempDividendStore = DividendStore();
    final tempInterestStore = InterestStore();

    try {
      await service.getAccounts(
        user,
        tempAccountStore,
        tempPortfolioStore,
        tempOptionStore,
        instrumentPositionStore: tempInstrumentStore,
        userDoc: userDoc,
      );
    } catch (e) {
      debugPrint('Aggregate: getAccounts failed for ${user.userName}: $e');
    }

    try {
      await service.getPortfolios(user, tempPortfolioStore);
    } catch (e) {
      debugPrint('Aggregate: getPortfolios failed for ${user.userName}: $e');
    }

    try {
      await service.getNummusHoldings(
        user,
        tempForexStore,
        nonzero: !hasQuantityFilters[1],
        userDoc: userDoc,
      );
    } catch (e) {
      debugPrint(
          'Aggregate: getNummusHoldings failed for ${user.userName}: $e');
    }

    try {
      await service.getOptionPositionStore(
        user,
        tempOptionStore,
        instrumentStore,
        nonzero: !hasQuantityFilters[1],
        userDoc: userDoc,
      );
    } catch (e) {
      debugPrint(
          'Aggregate: getOptionPositionStore failed for ${user.userName}: $e');
    }

    try {
      await service.getStockPositionStore(
        user,
        tempInstrumentStore,
        instrumentStore,
        quoteStore,
        nonzero: !hasQuantityFilters[1],
        userDoc: userDoc,
      );
    } catch (e) {
      debugPrint(
          'Aggregate: getStockPositionStore failed for ${user.userName}: $e');
    }

    try {
      await service.getDividends(user, tempDividendStore, instrumentStore);
    } catch (e) {
      debugPrint('Aggregate: getDividends failed for ${user.userName}: $e');
    }

    try {
      await service.getInterests(user, tempInterestStore);
    } catch (e) {
      debugPrint('Aggregate: getInterests failed for ${user.userName}: $e');
    }

    return _AggregateUserData(
      user: user,
      accounts: tempAccountStore.items.toList(),
      portfolios: tempPortfolioStore.items.toList(),
      stockPositions: tempInstrumentStore.items.toList(),
      optionPositions: tempOptionStore.items.toList(),
      forexHoldings: tempForexStore.items.toList(),
      dividends: tempDividendStore.items.toList(),
      interests: tempInterestStore.items.toList(),
    );
  }

  Account _buildAggregatedAccount(List<Account> accounts) {
    double sumOrZero(Iterable<double?> values) =>
        values.fold(0.0, (acc, value) => acc + (value ?? 0.0));

    return Account(
      'aggregate',
      sumOrZero(accounts.map((e) => e.portfolioCash)),
      'ALL',
      'aggregate',
      sumOrZero(accounts.map((e) => e.buyingPower)),
      '',
      sumOrZero(accounts.map((e) => e.cashHeldForOptionsCollateral)),
      sumOrZero(accounts.map((e) => e.unsettledDebit)),
      sumOrZero(accounts.map((e) => e.settledAmountBorrowed)),
      totalValue: sumOrZero(accounts.map((e) => e.totalValue)),
    );
  }

  Portfolio? _buildAggregatedPortfolio(List<Portfolio> portfolios) {
    if (portfolios.isEmpty) {
      return null;
    }

    double sumOrZero(Iterable<double?> values) =>
        values.fold(0.0, (total, value) => total + (value ?? 0.0));

    return Portfolio(
      'aggregate',
      'ALL',
      null,
      sumOrZero(portfolios.map((e) => e.marketValue)),
      sumOrZero(portfolios.map((e) => e.equity)),
      sumOrZero(portfolios.map((e) => e.extendedHoursMarketValue)),
      sumOrZero(portfolios.map((e) => e.extendedHoursEquity)),
      sumOrZero(portfolios.map((e) => e.extendedHoursPortfolioEquity)),
      sumOrZero(portfolios.map((e) => e.lastCoreMarketValue)),
      sumOrZero(portfolios.map((e) => e.lastCoreEquity)),
      sumOrZero(portfolios.map((e) => e.lastCorePortfolioEquity)),
      sumOrZero(portfolios.map((e) => e.excessMargin)),
      sumOrZero(portfolios.map((e) => e.excessMaintenance)),
      sumOrZero(portfolios.map((e) => e.excessMarginWithUnclearedDeposits)),
      sumOrZero(
          portfolios.map((e) => e.excessMaintenanceWithUnclearedDeposits)),
      sumOrZero(portfolios.map((e) => e.equityPreviousClose)),
      sumOrZero(portfolios.map((e) => e.portfolioEquityPreviousClose)),
      sumOrZero(portfolios.map((e) => e.adjustedEquityPreviousClose)),
      sumOrZero(portfolios.map((e) => e.adjustedPortfolioEquityPreviousClose)),
      sumOrZero(portfolios.map((e) => e.withdrawableAmount)),
      sumOrZero(portfolios.map((e) => e.unwithdrawableDeposits)),
      sumOrZero(portfolios.map((e) => e.unwithdrawableGrants)),
      DateTime.now(),
    );
  }

  List<InstrumentPosition> _aggregateInstrumentPositions(
      List<InstrumentPosition> positions) {
    final grouped = <String, List<InstrumentPosition>>{};
    for (final position in positions) {
      final symbol = position.instrumentObj?.symbol;
      final instrumentId = position.instrumentId;
      final instrument = position.instrument;
      final key = symbol != null && symbol.isNotEmpty
          ? 'sym:$symbol'
          : instrumentId.isNotEmpty
              ? 'id:$instrumentId'
              : instrument.isNotEmpty
                  ? 'inst:$instrument'
                  : 'unknown';
      grouped.putIfAbsent(key, () => []).add(position);
    }

    double sumField(Iterable<double?> values) =>
        values.fold(0.0, (acc, value) => acc + (value ?? 0.0));

    return grouped.entries
        .map((entry) {
          final items = entry.value;
          final template = items.first;
          final totalQuantity = sumField(items.map((e) => e.quantity));
          if (totalQuantity == 0) {
            return null;
          }
          final totalCost = items.fold(
              0.0,
              (acc, e) =>
                  acc + ((e.averageBuyPrice ?? 0.0) * (e.quantity ?? 0.0)));
          final intradayQuantity =
              sumField(items.map((e) => e.intradayQuantity));
          final intradayTotalCost = items.fold(
              0.0,
              (acc, e) =>
                  acc +
                  ((e.intradayAverageBuyPrice ?? 0.0) *
                      (e.intradayQuantity ?? 0.0)));

          final avgBuyPrice =
              totalQuantity != 0 ? totalCost / totalQuantity : 0.0;
          final avgIntradayPrice = intradayQuantity != 0
              ? intradayTotalCost / intradayQuantity
              : avgBuyPrice;

          final aggregated = InstrumentPosition(
            'aggregate/${template.instrumentId}',
            template.instrument,
            'ALL',
            'ALL',
            avgBuyPrice,
            avgBuyPrice,
            totalQuantity,
            avgIntradayPrice,
            intradayQuantity,
            sumField(items.map((e) => e.sharesAvailableForExercise)),
            sumField(items.map((e) => e.sharesHeldForBuys)),
            sumField(items.map((e) => e.sharesHeldForSells)),
            sumField(items.map((e) => e.sharesHeldForStockGrants)),
            sumField(items.map((e) => e.sharesHeldForOptionsCollateral)),
            sumField(items.map((e) => e.sharesHeldForOptionsEvents)),
            sumField(items.map((e) => e.sharesPendingFromOptionsEvents)),
            sumField(
                items.map((e) => e.sharesAvailableForClosingShortPosition)),
            items.any((e) => e.averageCostAffected),
            DateTime.now(),
            template.createdAt,
          );
          aggregated.instrumentObj = template.instrumentObj;
          Quote? latestQuote;
          for (final item in items) {
            final quote = item.instrumentObj?.quoteObj;
            if (quote == null) continue;
            if (latestQuote == null) {
              latestQuote = quote;
              continue;
            }
            final quoteUpdated = quote.updatedAt ?? DateTime(1970);
            final latestUpdated = latestQuote.updatedAt ?? DateTime(1970);
            if (quoteUpdated.isAfter(latestUpdated)) {
              latestQuote = quote;
            }
          }
          if (latestQuote == null &&
              aggregated.instrumentObj != null &&
              avgBuyPrice > 0) {
            latestQuote = _buildSyntheticQuote(
              symbol: aggregated.instrumentObj!.symbol,
              price: avgBuyPrice,
              instrumentId: template.instrumentId,
            );
          }
          if (latestQuote != null && aggregated.instrumentObj != null) {
            aggregated.instrumentObj!.quoteObj = latestQuote;
          }
          return aggregated;
        })
        .whereType<InstrumentPosition>()
        .toList();
  }

  List<OptionAggregatePosition> _aggregateOptionPositions(
      List<OptionAggregatePosition> positions) {
    final grouped = <String, List<OptionAggregatePosition>>{};
    for (final position in positions) {
      final key = [
        position.id,
        position.direction,
        position.strategy,
        position.strategyCode
      ].join('|');
      grouped.putIfAbsent(key, () => []).add(position);
    }

    double sumField(Iterable<double?> values) =>
        values.fold(0.0, (acc, value) => acc + (value ?? 0.0));

    return grouped.entries
        .map((entry) {
          final items = entry.value;
          final template = items.first;
          final totalQuantity = sumField(items.map((e) => e.quantity));
          if (totalQuantity == 0) {
            return null;
          }
          final totalCost = items.fold(
              0.0,
              (acc, e) =>
                  acc + ((e.averageOpenPrice ?? 0.0) * (e.quantity ?? 0.0)));
          final avgOpenPrice =
              totalQuantity != 0 ? totalCost / totalQuantity : 0.0;

          final aggregated = OptionAggregatePosition(
            template.id,
            template.chain,
            'ALL',
            template.symbol,
            template.strategy,
            avgOpenPrice,
            template.legs,
            totalQuantity,
            template.intradayAverageOpenPrice,
            template.intradayQuantity,
            template.direction,
            template.intradayDirection,
            template.tradeValueMultiplier,
            template.createdAt,
            template.updatedAt,
            template.strategyCode,
          );
          OptionMarketData? latestMarketData;
          for (final item in items) {
            final md = item.optionInstrument?.optionMarketData;
            if (md == null) continue;
            if (latestMarketData == null) {
              latestMarketData = md;
              continue;
            }
            final mdUpdated = md.updatedAt ?? DateTime(1970);
            final latestUpdated = latestMarketData.updatedAt ?? DateTime(1970);
            if (mdUpdated.isAfter(latestUpdated)) {
              latestMarketData = md;
            }
          }
          if (latestMarketData == null &&
              template.optionInstrument != null &&
              avgOpenPrice > 0) {
            final markPrice = avgOpenPrice / 100;
            if (markPrice > 0) {
              latestMarketData = _buildSyntheticOptionMarketData(
                symbol: template.symbol,
                instrumentId: template.optionInstrument!.id,
                markPrice: markPrice,
              );
            }
          }
          if (latestMarketData != null && template.optionInstrument != null) {
            template.optionInstrument!.optionMarketData = latestMarketData;
          }
          aggregated.optionInstrument = template.optionInstrument;
          aggregated.instrumentObj = template.instrumentObj;
          aggregated.logoUrl = template.logoUrl;
          return aggregated;
        })
        .whereType<OptionAggregatePosition>()
        .toList();
  }

  List<ForexHolding> _aggregateForexHoldings(List<ForexHolding> holdings) {
    final grouped = <String, List<ForexHolding>>{};
    for (final holding in holdings) {
      grouped.putIfAbsent(holding.currencyCode, () => []).add(holding);
    }

    double sumField(Iterable<double?> values) =>
        values.fold(0.0, (acc, value) => acc + (value ?? 0.0));

    return grouped.entries
        .map((entry) {
          final items = entry.value;
          final template = items.first;
          final totalQuantity = sumField(items.map((e) => e.quantity));
          if (totalQuantity == 0) {
            return null;
          }
          final totalCost = sumField(items.map((e) => e.directCostBasis));
          final aggregated = ForexHolding(
            'aggregate-${template.currencyCode}',
            template.currencyId,
            template.currencyCode,
            template.currencyName,
            totalQuantity,
            totalCost,
            template.createdAt,
            template.updatedAt,
          );
          ForexQuote? latestQuote;
          for (final item in items) {
            final quote = item.quoteObj;
            if (quote == null) continue;
            if (latestQuote == null) {
              latestQuote = quote;
              continue;
            }
            final quoteUpdated = quote.updatedAt ?? DateTime(1970);
            final latestUpdated = latestQuote.updatedAt ?? DateTime(1970);
            if (quoteUpdated.isAfter(latestUpdated)) {
              latestQuote = quote;
            }
          }
          if (latestQuote == null && totalQuantity > 0 && totalCost > 0) {
            final avgPrice = totalCost / totalQuantity;
            latestQuote = _buildSyntheticForexQuote(
              symbol: template.currencyCode,
              id: template.id,
              markPrice: avgPrice,
            );
          }
          aggregated.quoteObj = latestQuote;
          aggregated.historicalsObj = template.historicalsObj;
          return aggregated;
        })
        .whereType<ForexHolding>()
        .toList();
  }

  PortfolioHistoricals? _mergePortfolioHistoricals(
      List<PortfolioHistoricals> historials) {
    if (historials.isEmpty) {
      return null;
    }

    final base = historials.first;
    final merged = <DateTime, Map<String, double>>{};
    final hasValue = <DateTime, Map<String, bool>>{};

    void addValue(DateTime key, String field, double? value) {
      if (value == null) return;
      merged.putIfAbsent(key, () => {});
      hasValue.putIfAbsent(key, () => {});
      merged[key]![field] = (merged[key]![field] ?? 0.0) + value;
      hasValue[key]![field] = true;
    }

    for (final hist in historials) {
      for (final point in hist.equityHistoricals) {
        final beginsAt = point.beginsAt;
        if (beginsAt == null) continue;
        addValue(beginsAt, 'adjustedOpenEquity', point.adjustedOpenEquity);
        addValue(beginsAt, 'adjustedCloseEquity', point.adjustedCloseEquity);
        addValue(beginsAt, 'openEquity', point.openEquity);
        addValue(beginsAt, 'closeEquity', point.closeEquity);
        addValue(beginsAt, 'openMarketValue', point.openMarketValue);
        addValue(beginsAt, 'closeMarketValue', point.closeMarketValue);
      }
    }

    final sortedKeys = merged.keys.toList()..sort();
    final equityHistoricals = sortedKeys.map((key) {
      final values = merged[key] ?? {};
      final flags = hasValue[key] ?? {};
      double? pick(String field) => flags[field] == true ? values[field] : null;
      return EquityHistorical(
        pick('adjustedOpenEquity'),
        pick('adjustedCloseEquity'),
        pick('openEquity'),
        pick('closeEquity'),
        pick('openMarketValue'),
        pick('closeMarketValue'),
        key,
        null,
        base.equityHistoricals.isNotEmpty
            ? base.equityHistoricals.first.session
            : '',
      );
    }).toList();

    if (equityHistoricals.isEmpty) {
      return PortfolioHistoricals(
        base.adjustedOpenEquity,
        base.adjustedPreviousCloseEquity,
        base.openEquity,
        base.previousCloseEquity,
        base.openTime,
        base.interval,
        base.span,
        base.bounds,
        base.totalReturn,
        [],
        base.useNewHp,
      );
    }

    final first = equityHistoricals.first;
    final last = equityHistoricals.last;
    double? totalReturn;
    if (first.adjustedOpenEquity != null &&
        first.adjustedOpenEquity != 0 &&
        last.adjustedCloseEquity != null) {
      totalReturn = (last.adjustedCloseEquity! - first.adjustedOpenEquity!) /
          first.adjustedOpenEquity!;
    }

    return PortfolioHistoricals(
      first.adjustedOpenEquity,
      base.adjustedPreviousCloseEquity,
      first.openEquity,
      base.previousCloseEquity,
      base.openTime,
      base.interval,
      base.span,
      base.bounds,
      totalReturn,
      equityHistoricals,
      base.useNewHp,
    );
  }

  Future<List<Account>> _loadAggregatedData(int generation) async {
    if (!_isCurrentAggregateLoad(generation)) return [];

    final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    final users = userStore.items;
    if (users.isEmpty) return [];

    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final portfolioStore = Provider.of<PortfolioStore>(context, listen: false);
    final optionStore =
        Provider.of<OptionPositionStore>(context, listen: false);
    final instrumentStore =
        Provider.of<InstrumentPositionStore>(context, listen: false);
    final forexStore = Provider.of<ForexHoldingStore>(context, listen: false);
    final dividendStore = Provider.of<DividendStore>(context, listen: false);
    final interestStore = Provider.of<InterestStore>(context, listen: false);
    final futuresStore =
        Provider.of<FuturesPositionStore>(context, listen: false);

    instrumentStore.setLoading(true);
    optionStore.setLoading(true);
    forexStore.setLoading(true);

    final results = await Future.wait(
        users.map((user) => _fetchAggregateUserData(user, widget.userDoc)));

    if (!_isCurrentAggregateLoad(generation)) return [];

    for (final result in results) {
      result.user.accounts = result.accounts;
    }

    // Added to fix missing accounts in SharedPreferences after refresh. TODO: Confirm if this is necessary.
    // Save accounts to SharedPreferences
    await userStore.save();

    if (!_isCurrentAggregateLoad(generation)) return [];

    final breakdownRows = _buildBrokerBreakdown(results);
    if (mounted) {
      setState(() {
        _brokerBreakdownRows = breakdownRows;
      });
    }

    final allAccounts = results.expand((e) => e.accounts).toList();
    final allPortfolios = results.expand((e) => e.portfolios).toList();
    final allStockPositions = results.expand((e) => e.stockPositions).toList();
    final allOptionPositions =
        results.expand((e) => e.optionPositions).toList();
    final allForexHoldings = results.expand((e) => e.forexHoldings).toList();
    final allDividends = results.expand((e) => e.dividends).toList();
    final allInterests = results.expand((e) => e.interests).toList();

    final aggregatedAccount = _buildAggregatedAccount(allAccounts);
    final aggregatedPortfolio = _buildAggregatedPortfolio(allPortfolios);
    final aggregatedStocks = _aggregateInstrumentPositions(allStockPositions);
    final aggregatedOptions = _aggregateOptionPositions(allOptionPositions);
    final aggregatedForex = _aggregateForexHoldings(allForexHoldings);

    accountStore.removeAll();
    portfolioStore.removeAll();
    optionStore.removeAll();
    instrumentStore.removeAll();
    forexStore.removeAll();
    dividendStore.removeAll();
    interestStore.removeAll();
    futuresStore.removeAll();
    futuresAccountId = null;

    accountStore.add(aggregatedAccount);
    if (aggregatedPortfolio != null) {
      portfolioStore.add(aggregatedPortfolio);
    }
    for (final position in aggregatedStocks) {
      instrumentStore.add(position);
    }
    for (final position in aggregatedOptions) {
      optionStore.add(position);
    }
    for (final holding in aggregatedForex) {
      forexStore.add(holding);
    }
    for (final dividend in allDividends) {
      dividendStore.add(dividend);
    }
    for (final interest in allInterests) {
      interestStore.add(interest);
    }

    instrumentStore.setLoading(false);
    optionStore.setLoading(false);
    forexStore.setLoading(false);

    return [aggregatedAccount];
  }

  List<_BrokerBreakdownRow> _buildBrokerBreakdown(
      List<_AggregateUserData> results) {
    final Map<BrokerageSource, _BrokerBreakdownRow> breakdown = {};
    for (final result in results) {
      final source = result.user.source;
      final totalValue = _resolveAggregateUserValue(result);
      final accountCount = result.accounts.length;
      final positionCount = result.stockPositions.length +
          result.optionPositions.length +
          result.forexHoldings.length;
      final existing = breakdown[source];
      if (existing == null) {
        breakdown[source] = _BrokerBreakdownRow(
          source: source,
          totalValue: totalValue,
          accountCount: accountCount,
          positionCount: positionCount,
        );
      } else {
        breakdown[source] = _BrokerBreakdownRow(
          source: source,
          totalValue: existing.totalValue + totalValue,
          accountCount: existing.accountCount + accountCount,
          positionCount: existing.positionCount + positionCount,
        );
      }
    }

    final rows = breakdown.values.toList();
    rows.sort((a, b) => b.totalValue.compareTo(a.totalValue));
    return rows;
  }

  double _resolveAggregateUserValue(_AggregateUserData data) {
    double? portfolioValue;
    if (data.portfolios.isNotEmpty) {
      portfolioValue = data.portfolios
          .map((p) => (p.equity ?? p.marketValue ?? 0.0))
          .fold<double>(0.0, (total, value) => total + value);
    }

    if ((portfolioValue == null || portfolioValue == 0) &&
        data.accounts.isNotEmpty) {
      final accountTotal = data.accounts
          .map((a) => (a.totalValue ?? 0.0))
          .fold<double>(0.0, (total, value) => total + value);
      if (accountTotal > 0) {
        portfolioValue = accountTotal;
      }
    }

    final stockValue = data.stockPositions
        .fold<double>(0.0, (total, position) => total + position.marketValue);
    final optionValue = data.optionPositions
        .fold<double>(0.0, (total, position) => total + position.marketValue);
    final forexValue = data.forexHoldings.fold<double>(
        0.0,
        (total, holding) =>
            total + (holding.quoteObj != null ? holding.marketValue : 0.0));
    final positionsTotal = stockValue + optionValue + forexValue;

    if (portfolioValue == null || portfolioValue == 0) {
      return positionsTotal;
    }
    return portfolioValue;
  }

  String _brokerLabel(BrokerageSource source) {
    switch (source) {
      case BrokerageSource.robinhood:
        return 'Robinhood';
      case BrokerageSource.schwab:
        return 'Schwab';
      case BrokerageSource.fidelity:
        return 'Fidelity';
      case BrokerageSource.plaid:
        return 'Plaid';
      case BrokerageSource.demo:
        return 'Demo';
      case BrokerageSource.paper:
        return 'Paper';
      case BrokerageSource.public:
        return 'Public.com';
    }
  }

  Future<PortfolioHistoricals> _loadAggregatedPortfolioHistoricals(
      ChartDateSpan span, Bounds bounds,
      {int? generation}) async {
    final requestGeneration = generation ?? _accountLoadGeneration;
    final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    final users = userStore.items;
    if (users.isEmpty) {
      var rtn = convertChartSpanFilterWithInterval(span);
      String rhSpan = rtn[0];
      String rhInterval = rtn[1];
      String rhBounds = convertChartBoundsFilter(bounds);
      return PortfolioHistoricals(
          0, 0, 0, 0, null, rhInterval, rhSpan, rhBounds, 0, [], false);
    }

    final historials = <PortfolioHistoricals>[];
    for (final user in users) {
      final service = _serviceForUser(user);
      if (user.accounts.isEmpty) continue;
      for (final acct in user.accounts) {
        try {
          final tempStore = PortfolioHistoricalsStore();
          final hist = await service.getPortfolioPerformance(
            user,
            tempStore,
            acct.accountNumber,
            chartBoundsFilter: bounds,
            chartDateSpanFilter: span,
          );
          historials.add(hist);
        } catch (e) {
          debugPrint(
              'Aggregate: getPortfolioPerformance failed for ${user.userName}: $e');
        }
      }
    }

    final aggregated = _mergePortfolioHistoricals(historials);
    if (aggregated != null) {
      if (!_isCurrentAggregateLoad(requestGeneration) || !mounted) {
        return aggregated;
      }
      Provider.of<PortfolioHistoricalsStore>(context, listen: false)
          .set(aggregated);
      return aggregated;
    }

    var rtn = convertChartSpanFilterWithInterval(span);
    String rhSpan = rtn[0];
    String rhInterval = rtn[1];
    String rhBounds = convertChartBoundsFilter(bounds);
    return PortfolioHistoricals(
        0, 0, 0, 0, null, rhInterval, rhSpan, rhBounds, 0, [], false);
  }

  bool _isCurrentAggregateLoad(int generation) =>
      mounted && generation == _accountLoadGeneration && _isAggregateMode();

  bool _isCurrentSingleAccountLoad(
      BrokerageUser requestedUser, int generation) {
    if (!mounted ||
        generation != _accountLoadGeneration ||
        !identical(widget.brokerageUser, requestedUser)) {
      return false;
    }

    final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    final currentUser = userStore.currentUser;
    final isGuestAccount = currentUser == null &&
        (requestedUser.source == BrokerageSource.demo ||
            requestedUser.source == BrokerageSource.paper);
    return !userStore.aggregateAllAccounts &&
        (_sameBrokerageUser(currentUser, requestedUser) || isGuestAccount);
  }

  bool _isCurrentSingleAccountRequest(
      BrokerageUser requestedUser, int generation, String accountNumber) {
    return _isCurrentSingleAccountLoad(requestedUser, generation) &&
        account?.accountNumber == accountNumber;
  }

  bool _sameBrokerageUser(BrokerageUser? first, BrokerageUser second) =>
      first != null &&
      first.source == second.source &&
      first.userName == second.userName;

  Future<List<Portfolio>> _loadScopedPortfolios(
      BrokerageUser user, int generation) async {
    final targetStore = Provider.of<PortfolioStore>(context, listen: false);
    targetStore.setLoading(true);
    try {
      final requestStore = PortfolioStore(persistToHomeWidget: false);
      final portfolios =
          await widget.service!.getPortfolios(user, requestStore);
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.removeAll();
        for (final portfolio in portfolios) {
          targetStore.add(portfolio);
        }
      }
      return portfolios;
    } finally {
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.setLoading(false);
      }
    }
  }

  Future<List<ForexHolding>> _loadScopedForexHoldings(
      BrokerageUser user, int generation) async {
    final targetStore = Provider.of<ForexHoldingStore>(context, listen: false);
    targetStore.setLoading(true);
    try {
      final requestStore = ForexHoldingStore();
      final holdings = await widget.service!.getNummusHoldings(
        user,
        requestStore,
        nonzero: !hasQuantityFilters[1],
        userDoc: widget.userDoc,
      );
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.removeAll();
        for (final holding in holdings) {
          targetStore.add(holding);
        }
      }
      return holdings;
    } finally {
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.setLoading(false);
      }
    }
  }

  Future<InstrumentPositionStore> _loadScopedStockPositions(
      BrokerageUser user, int generation) async {
    final targetStore =
        Provider.of<InstrumentPositionStore>(context, listen: false);
    final targetInstruments =
        Provider.of<InstrumentStore>(context, listen: false);
    final targetQuotes = Provider.of<QuoteStore>(context, listen: false);
    final requestStore = InstrumentPositionStore();
    final requestInstruments = InstrumentStore();
    final requestQuotes = QuoteStore();
    for (final instrument in targetInstruments.items) {
      requestInstruments.add(instrument);
    }
    for (final quote in targetQuotes.items) {
      requestQuotes.add(quote);
    }

    targetStore.setLoading(true);
    try {
      final loaded = await widget.service!.getStockPositionStore(
        user,
        requestStore,
        requestInstruments,
        requestQuotes,
        nonzero: !hasQuantityFilters[1],
        userDoc: widget.userDoc,
      );
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.removeAll();
        for (final position in loaded.items) {
          targetStore.add(position);
        }
        for (final instrument in requestInstruments.items) {
          targetInstruments.addOrUpdate(instrument);
        }
        for (final quote in requestQuotes.items) {
          targetQuotes.addOrUpdate(quote);
        }
      }
      return targetStore;
    } finally {
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.setLoading(false);
      }
    }
  }

  Future<OptionPositionStore> _loadScopedOptionPositions(
      BrokerageUser user, int generation) async {
    final targetStore =
        Provider.of<OptionPositionStore>(context, listen: false);
    final targetInstruments =
        Provider.of<InstrumentStore>(context, listen: false);
    final requestStore = OptionPositionStore();
    final requestInstruments = InstrumentStore();
    for (final instrument in targetInstruments.items) {
      requestInstruments.add(instrument);
    }

    targetStore.setLoading(true);
    try {
      final loaded = await widget.service!.getOptionPositionStore(
        user,
        requestStore,
        requestInstruments,
        nonzero: !hasQuantityFilters[1],
        userDoc: widget.userDoc,
      );
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.removeAll();
        for (final position in loaded.items) {
          targetStore.add(position);
        }
        for (final instrument in requestInstruments.items) {
          targetInstruments.addOrUpdate(instrument);
        }
      }

      return targetStore;
    } finally {
      if (_isCurrentSingleAccountLoad(user, generation)) {
        targetStore.setLoading(false);
      }
    }
  }

  Future<PortfolioHistoricals> _loadScopedPortfolioPerformance(
      BrokerageUser user,
      int generation,
      String accountNumber,
      ChartDateSpan span,
      Bounds bounds) async {
    final requestStore = PortfolioHistoricalsStore();
    final targetStore =
        Provider.of<PortfolioHistoricalsStore>(context, listen: false);
    final historicals = await widget.service!.getPortfolioPerformance(
      user,
      requestStore,
      accountNumber,
      chartBoundsFilter: bounds,
      chartDateSpanFilter: span,
    );
    if (_isCurrentSingleAccountRequest(user, generation, accountNumber)) {
      targetStore.set(historicals);
      if (span == chartDateSpanFilter) {
        _resetRobinhoodLiveBaseline();
      }
    }
    return historicals;
  }

  Future<List<dynamic>> _loadScopedDividends(
      BrokerageUser user, int generation, String accountNumber) async {
    final requestStore = DividendStore();
    final targetStore = Provider.of<DividendStore>(context, listen: false);
    final instrumentStore =
        Provider.of<InstrumentStore>(context, listen: false);
    final dividends = await widget.service!.getDividends(
      user,
      requestStore,
      instrumentStore,
    );
    if (_isCurrentSingleAccountRequest(user, generation, accountNumber)) {
      targetStore.removeAll();
      for (final dividend in dividends) {
        targetStore.add(dividend);
      }
    }
    return dividends;
  }

  Future<List<dynamic>> _loadScopedInterests(
      BrokerageUser user, int generation, String accountNumber) async {
    final requestStore = InterestStore();
    final targetStore = Provider.of<InterestStore>(context, listen: false);
    final interests = await widget.service!.getInterests(user, requestStore);
    if (_isCurrentSingleAccountRequest(user, generation, accountNumber)) {
      targetStore.removeAll();
      for (final interest in interests) {
        targetStore.add(interest);
      }
    }
    return interests;
  }

  void _loadData() {
    final generation = ++_accountLoadGeneration;
    if (widget.brokerageUser == null || widget.service == null) return;

    final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    if (!_isAggregateMode() &&
        userStore.currentUser != null &&
        widget.brokerageUser != userStore.currentUser) {
      return;
    }

    final requestedUser = widget.brokerageUser!;

    if (_isAggregateMode()) {
      final accountsFuture = _loadAggregatedData(generation);
      futureAccounts = accountsFuture;
      futurePortfolios = null;
      futureNummusHoldings = null;
      futureOptionPositions = null;
      futureStockPositions = null;
      accountsFuture.then((accounts) {
        if (!mounted ||
            !identical(futureAccounts, accountsFuture) ||
            !_isCurrentAggregateLoad(generation) ||
            widget.brokerageUser != requestedUser ||
            accounts.isEmpty) {
          return;
        }
        final accountStore = Provider.of<AccountStore>(context, listen: false);
        setState(() {
          final selectedNo = accountStore.selectedAccountNumber;
          account = (selectedNo != null)
              ? accounts.firstWhere((a) => a.accountNumber == selectedNo,
                  orElse: () => accounts[0])
              : accounts[0];
          _loadPortfolioHistoricals();
        });
        _persistCurrentPortfolioSnapshot();
      }).catchError((error) async {
        debugPrint('Error loading aggregated accounts: $error');
        if (mounted &&
            identical(futureAccounts, accountsFuture) &&
            _isCurrentAggregateLoad(generation) &&
            widget.brokerageUser == requestedUser) {
          try {
            Provider.of<OfflineSyncService>(context, listen: false)
                .setOffline(true, reason: error.toString());
          } catch (_) {}
          await _restoreFromOfflineCache();
        }
      });
      return;
    }

    if (_brokerBreakdownRows.isNotEmpty) {
      setState(() {
        _brokerBreakdownRows = [];
      });
    }

    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final accountsFuture = widget.service!
        .getAccounts(
      requestedUser,
      AccountStore(),
      PortfolioStore(persistToHomeWidget: false),
      OptionPositionStore(),
      instrumentPositionStore: InstrumentPositionStore(),
      userDoc: widget.userDoc,
    )
        .then((accounts) {
      if (_isCurrentSingleAccountLoad(requestedUser, generation)) {
        accountStore.removeAll();
        for (final account in accounts) {
          accountStore.add(account);
        }
      }
      return accounts;
    });
    futureAccounts = accountsFuture;

    accountsFuture.then((accounts) async {
      if (!mounted ||
          !identical(futureAccounts, accountsFuture) ||
          !_isCurrentSingleAccountLoad(requestedUser, generation) ||
          widget.brokerageUser != requestedUser ||
          accounts.isEmpty) {
        return;
      }
      // Added to fix missing accounts in SharedPreferences after refresh. TODO: Confirm if this is necessary.
      requestedUser.accounts = accounts;

      if (accountStore.selectedAccountNumber == null) {
        await accountStore.loadSelectedAccountNumber(_selectionStorageKey());
      }
      await userStore.save();
      if (!mounted ||
          !identical(futureAccounts, accountsFuture) ||
          !_isCurrentSingleAccountLoad(requestedUser, generation) ||
          widget.brokerageUser != requestedUser) {
        return;
      }

      setState(() {
        final selectedNo = accountStore.selectedAccountNumber;
        account = (selectedNo != null)
            ? accounts.firstWhere((a) => a.accountNumber == selectedNo,
                orElse: () => accounts[0])
            : accounts[0];
        _loadPortfolioHistoricals();
      });

      if (accountStore.selectedAccountNumber != account!.accountNumber) {
        accountStore.setSelectedAccountNumber(account!.accountNumber);
      }
      await accountStore.saveSelectedAccountNumber(_selectionStorageKey());
      _persistCurrentPortfolioSnapshot();
    }).catchError((error) async {
      debugPrint('Error loading accounts: $error');
      if (mounted &&
          identical(futureAccounts, accountsFuture) &&
          _isCurrentSingleAccountLoad(requestedUser, generation) &&
          widget.brokerageUser == requestedUser) {
        try {
          Provider.of<OfflineSyncService>(context, listen: false)
              .setOffline(true, reason: error.toString());
        } catch (_) {}
        await _restoreFromOfflineCache();
      }
    });

    if (widget.brokerageUser!.source == BrokerageSource.robinhood ||
        widget.brokerageUser!.source == BrokerageSource.demo ||
        widget.brokerageUser!.source == BrokerageSource.paper) {
      futurePortfolios = _loadScopedPortfolios(requestedUser, generation);
      futureNummusHoldings =
          _loadScopedForexHoldings(requestedUser, generation);
      futureOptionPositions =
          _loadScopedOptionPositions(requestedUser, generation);
      futureStockPositions =
          _loadScopedStockPositions(requestedUser, generation);
    } else if (widget.brokerageUser!.source == BrokerageSource.schwab ||
        widget.brokerageUser!.source == BrokerageSource.public) {
      final instrumentPositionStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optionPositionStore =
          Provider.of<OptionPositionStore>(context, listen: false);
      final forexHoldingStore =
          Provider.of<ForexHoldingStore>(context, listen: false);

      futureStockPositions = (futureAccounts ?? Future.value(<Account>[]))
          .catchError((_) => <Account>[])
          .then<InstrumentPositionStore>((accounts) async {
        if (accounts.isEmpty ||
            !_isCurrentSingleAccountLoad(requestedUser, generation)) {
          return instrumentPositionStore;
        }
        return _loadScopedStockPositions(requestedUser, generation);
      }).catchError((error) {
        debugPrint('Error loading stock positions: $error');
        return instrumentPositionStore;
      });

      futureOptionPositions = (futureAccounts ?? Future.value(<Account>[]))
          .catchError((_) => <Account>[])
          .then<OptionPositionStore>((accounts) async {
        if (accounts.isEmpty ||
            !_isCurrentSingleAccountLoad(requestedUser, generation)) {
          return optionPositionStore;
        }
        return _loadScopedOptionPositions(requestedUser, generation);
      }).catchError((error) {
        debugPrint('Error loading option positions: $error');
        return optionPositionStore;
      });

      if (widget.brokerageUser!.source == BrokerageSource.public) {
        futureNummusHoldings = (futureAccounts ?? Future.value(<Account>[]))
            .catchError((_) => <Account>[])
            .then<List<ForexHolding>>((accounts) async {
          if (accounts.isEmpty ||
              !_isCurrentSingleAccountLoad(requestedUser, generation)) {
            return forexHoldingStore.items.toList();
          }
          return _loadScopedForexHoldings(requestedUser, generation);
        }).catchError((error) {
          debugPrint('Error loading crypto holdings: $error');
          return forexHoldingStore.items.toList();
        });
      }
    } else if (widget.brokerageUser!.source == BrokerageSource.fidelity) {
      futureStockPositions =
          _loadScopedStockPositions(requestedUser, generation);
      futureOptionPositions =
          _loadScopedOptionPositions(requestedUser, generation);
    }

    futureOptionPositions?.then((_) {
      if (_isCurrentSingleAccountLoad(requestedUser, generation)) {
        _persistCurrentPortfolioSnapshot();
        _syncRobinhoodStreamSubscriptions();
      }
    });
    futureStockPositions?.then((_) {
      if (_isCurrentSingleAccountLoad(requestedUser, generation)) {
        _persistCurrentPortfolioSnapshot();
        _syncRobinhoodStreamSubscriptions();
      }
    });
    futureNummusHoldings?.then((_) {
      if (_isCurrentSingleAccountLoad(requestedUser, generation)) {
        _syncRobinhoodStreamSubscriptions();
      }
    });
  }

  void _loadPortfolioHistoricals() {
    if (account == null) return;
    final generation = _accountLoadGeneration;
    if (_isAggregateMode()) {
      futurePortfolioHistoricals = _loadAggregatedPortfolioHistoricals(
          chartDateSpanFilter, chartBoundsFilter,
          generation: generation);
      futurePortfolioHistoricalsYear = _loadAggregatedPortfolioHistoricals(
          benchmarkChartDateSpanFilter, chartBoundsFilter,
          generation: generation);
      futureDividends = Future.value(
          Provider.of<DividendStore>(context, listen: false).items.toList());
      futureInterests = Future.value(
          Provider.of<InterestStore>(context, listen: false).items.toList());
      return;
    }
    final requestedUser = widget.brokerageUser!;
    final accountNumber = account!.accountNumber;
    if (widget.brokerageUser!.source == BrokerageSource.robinhood ||
        widget.brokerageUser!.source == BrokerageSource.demo ||
        widget.brokerageUser!.source == BrokerageSource.paper ||
        widget.brokerageUser!.source == BrokerageSource.public) {
      futurePortfolioHistoricals = _loadScopedPortfolioPerformance(
          requestedUser,
          generation,
          accountNumber,
          chartDateSpanFilter,
          chartBoundsFilter);
      futurePortfolioHistoricalsYear = _loadScopedPortfolioPerformance(
          requestedUser,
          generation,
          accountNumber,
          benchmarkChartDateSpanFilter,
          chartBoundsFilter);
      futureDividends =
          _loadScopedDividends(requestedUser, generation, accountNumber);
      futureInterests =
          _loadScopedInterests(requestedUser, generation, accountNumber);

      if (widget.brokerageUser!.source == BrokerageSource.robinhood &&
          widget.service is RobinhoodService) {
        (widget.service! as RobinhoodService)
            .getFuturesAccounts(widget.brokerageUser!, account!)
            .then((accounts) => _updateFuturesPositions(
                  accounts: accounts,
                  generation: generation,
                  requestedUser: requestedUser,
                  accountNumber: accountNumber,
                ));
      }
    } else {
      futurePortfolioHistoricals = null;
      futurePortfolioHistoricalsYear = null;
      futureDividends = null;
      futureInterests = null;
    }

    // Historicals load only once an account is selected, which happens after
    // the first frame. Without this the analytics controller keeps the null
    // future it was built with and the sections stay stuck on "no data".
    _refreshAnalyticsController();
  }

  void _loadMarketIndices() {
    final yahooService = YahooService();
    String range = "ytd";
    switch (benchmarkChartDateSpanFilter) {
      case ChartDateSpan.hour:
      case ChartDateSpan.day:
        range = "1d";
        break;
      case ChartDateSpan.week:
        range = "5d";
        break;
      case ChartDateSpan.month:
      case ChartDateSpan.rolling_30:
        range = "1mo";
        break;
      case ChartDateSpan.rolling_60:
      case ChartDateSpan.rolling_90:
      case ChartDateSpan.month_3:
        range = "3mo";
        break;
      case ChartDateSpan.ytd:
        range = "ytd";
        break;
      case ChartDateSpan.year:
        range = "1y";
        break;
      case ChartDateSpan.year_2:
        range = "2y";
        break;
      case ChartDateSpan.year_3:
      case ChartDateSpan.year_5:
        range = "5y"; // Yahoo doesn't support 3y
        break;
      case ChartDateSpan.all:
        range = "max";
        break;
    }
    futureMarketIndexHistoricalsSp500 = yahooService.getMarketIndexHistoricals(
        symbol: '^GSPC', range: range); // ^IXIC
    futureMarketIndexHistoricalsNasdaq =
        yahooService.getMarketIndexHistoricals(symbol: '^IXIC', range: range);
    futureMarketIndexHistoricalsDow =
        yahooService.getMarketIndexHistoricals(symbol: '^DJI', range: range);
    futureMarketIndexHistoricalsRussell2000 =
        yahooService.getMarketIndexHistoricals(symbol: 'IWM', range: range);

    // The overview hero shows "vs SPY" before the full analytics suite has been
    // computed, so derive just that comparison here.
    futureBenchmarkComparison = PortfolioBenchmarkService.compare(
      portfolioHistoricalsFuture: futurePortfolioHistoricalsYear,
      benchmarkHistoricalsFuture: futureMarketIndexHistoricalsSp500,
    );

    _refreshAnalyticsController();
  }

  /// Points the analytics controller at the newly-loaded historicals.
  ///
  /// The instance is kept for the life of the page and only its inputs change.
  /// The section pages are pushed routes holding the context they were opened
  /// with, so replacing the controller here would strand a visible Performance
  /// or Risk page on a disposed notifier — which is exactly what changing the
  /// period from those pages would trigger.
  void _refreshAnalyticsController() {
    (_analyticsController ??= PortfolioAnalyticsController()).updateInputs(
      portfolioHistoricalsFuture: futurePortfolioHistoricalsYear,
      benchmarkHistoricals: {
        'SPY': futureMarketIndexHistoricalsSp500,
        'QQQ': futureMarketIndexHistoricalsNasdaq,
        'DIA': futureMarketIndexHistoricalsDow,
        'IWM': futureMarketIndexHistoricalsRussell2000,
      },
      fallbackHistoricals:
          Provider.of<PortfolioHistoricalsStore>(context, listen: false).items,
      span: benchmarkChartDateSpanFilter,
    );
  }

  @override
  void didUpdateWidget(HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final userChanged = widget.brokerageUser != oldWidget.brokerageUser;
    final serviceTypeChanged =
        widget.service?.runtimeType != oldWidget.service?.runtimeType;
    if (userChanged || serviceTypeChanged) {
      _stopRobinhoodStreamer();
      if (userChanged) {
        account = null;
        futuresAccountId = null;
        _lastSelectedAccountNumber = null;
      }
      _updatePaperStoreBinding();
      _loadData();
    }
    _syncRobinhoodStreamerForRefreshSetting();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updatePaperStoreBinding();
    final aggregateMode =
        Provider.of<BrokerageUserStore>(context).aggregateAllAccounts;
    final accountStore = Provider.of<AccountStore>(context, listen: false);
    if (!identical(_accountStore, accountStore)) {
      _accountStore?.removeListener(_handleAccountStoreChanged);
      _accountStore = accountStore;
      _accountStore?.addListener(_handleAccountStoreChanged);
    }
    final selectedNo = accountStore.selectedAccountNumber;

    bool needsReload = false;

    if (_lastAggregateMode != aggregateMode) {
      _lastAggregateMode = aggregateMode;
      needsReload = true;
    }

    if (_lastSelectedAccountNumber != selectedNo) {
      _lastSelectedAccountNumber = selectedNo;
      needsReload = true;
    }

    if (needsReload) _scheduleDependencyReload();
  }

  void _handleAccountStoreChanged() {
    final selectedNo = _accountStore?.selectedAccountNumber;
    if (_lastSelectedAccountNumber == selectedNo) return;
    _lastSelectedAccountNumber = selectedNo;
    setState(() {
      account = _isAggregateMode() ? null : _accountStore?.selectedAccount;
    });
    _scheduleDependencyReload();
  }

  void _scheduleDependencyReload() {
    if (_dependencyReloadScheduled) return;
    _dependencyReloadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dependencyReloadScheduled = false;
      if (!mounted) return;

      final currentAccountStore =
          Provider.of<AccountStore>(context, listen: false);
      setState(() {
        account =
            _isAggregateMode() ? null : currentAccountStore.selectedAccount;

        Provider.of<PortfolioHistoricalsStore>(context, listen: false)
            .removeAll();
        Provider.of<PortfolioStore>(context, listen: false).removeAll();
        Provider.of<DividendStore>(context, listen: false).removeAll();
        Provider.of<InterestStore>(context, listen: false).removeAll();
        futuresAccountId = null;
        Provider.of<OptionPositionStore>(context, listen: false).removeAll();
        Provider.of<InstrumentPositionStore>(context, listen: false)
            .removeAll();
        Provider.of<ForexHoldingStore>(context, listen: false).removeAll();
        try {
          Provider.of<OptionOrderStore>(context, listen: false).removeAll();
        } catch (_) {}
        try {
          Provider.of<InstrumentOrderStore>(context, listen: false).removeAll();
        } catch (_) {}
        try {
          Provider.of<OptionEventStore>(context, listen: false).removeAll();
        } catch (_) {}

        _loadData();
      });
    });
  }

  void _updatePaperStoreBinding() {
    final nextStore = widget.brokerageUser?.source == BrokerageSource.paper
        ? Provider.of<PaperTradingStore>(context, listen: false)
        : null;
    if (identical(nextStore, _paperStore)) return;

    _paperStore?.removeListener(_syncPaperPositions);
    _paperStore = nextStore;
    _paperStore?.addListener(_syncPaperPositions);
    if (_paperStore != null) {
      Future.microtask(_syncPaperPositions);
    }
  }

  void _syncPaperPositions() {
    if (!mounted ||
        widget.brokerageUser?.source != BrokerageSource.paper ||
        _paperStore == null) {
      return;
    }

    final stockStore =
        Provider.of<InstrumentPositionStore>(context, listen: false);
    stockStore.removeAll();
    for (final position in _paperStore!.positions) {
      stockStore.add(position);
    }

    final optionStore =
        Provider.of<OptionPositionStore>(context, listen: false);
    optionStore.removeAll();
    for (final position in _paperStore!.optionPositions) {
      optionStore.add(position);
    }

    _refreshMissingPaperQuotes();
  }

  void _refreshMissingPaperQuotes() {
    final store = _paperStore;
    final service = widget.service;
    final user = widget.brokerageUser;
    if (store == null || service == null || user == null) return;

    final missing = store.positions
        .where(
            (p) => p.instrumentObj != null && p.instrumentObj!.quoteObj == null)
        .map((p) => p.instrumentObj!.symbol)
        .toList()
      ..sort();
    if (missing.isEmpty) return;

    // Skip repeats so a symbol with no available quote can't loop refresh -> notify -> sync.
    final key = missing.join(',');
    if (_refreshingPaperQuotes || key == _lastPaperQuoteRefreshKey) return;
    _refreshingPaperQuotes = true;
    _lastPaperQuoteRefreshKey = key;
    store
        .refreshQuotes(service, Provider.of<QuoteStore>(context, listen: false),
            Provider.of<OptionInstrumentStore>(context, listen: false), user)
        .whenComplete(() => _refreshingPaperQuotes = false);
  }

  /*
  @override
  bool get wantKeepAlive => true;
  */

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() {
      _notification = state;
      debugPrint('AppLifecycleState: $state');
      // if (state == AppLifecycleState.resumed) {
      //   _refresh();
      // }
    });
  }

  Future<void> _persistCurrentPortfolioSnapshot() async {
    if (!mounted) return;
    try {
      final accountStore = Provider.of<AccountStore>(context, listen: false);
      final portfolioStore =
          Provider.of<PortfolioStore>(context, listen: false);
      final stockStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optionStore =
          Provider.of<OptionPositionStore>(context, listen: false);
      final forexStore = Provider.of<ForexHoldingStore>(context, listen: false);
      final futuresStore =
          Provider.of<FuturesPositionStore>(context, listen: false);

      if (accountStore.items.isNotEmpty ||
          stockStore.items.isNotEmpty ||
          optionStore.items.isNotEmpty) {
        await OfflineCacheService.savePortfolioSnapshot(
          accounts: accountStore.items.toList(),
          portfolios: portfolioStore.items.toList(),
          stockPositions: stockStore.items.toList(),
          optionPositions: optionStore.items.toList(),
          forexHoldings: forexStore.items.toList(),
          futuresPositions: futuresStore.items.toList(),
        );
        if (mounted) {
          try {
            Provider.of<OfflineSyncService>(context, listen: false)
                .recordSuccessfulSync();
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('Error persisting offline snapshot: $e');
    }
  }

  Future<bool> _restoreFromOfflineCache() async {
    if (!mounted) return false;
    try {
      final snapshot = await OfflineCacheService.loadPortfolioSnapshot();
      if (!mounted || snapshot == null) return false;

      final isPaperUser = widget.brokerageUser?.source == BrokerageSource.paper;
      final matchingAccounts = snapshot.accounts
          .where((a) => isPaperUser
              ? a.accountNumber == 'paper_account'
              : a.accountNumber != 'paper_account')
          .toList();
      if (matchingAccounts.isEmpty && snapshot.accounts.isNotEmpty) {
        return false;
      }

      final accountStore = Provider.of<AccountStore>(context, listen: false);
      final portfolioStore =
          Provider.of<PortfolioStore>(context, listen: false);
      final stockStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optionStore =
          Provider.of<OptionPositionStore>(context, listen: false);
      final forexStore = Provider.of<ForexHoldingStore>(context, listen: false);
      final futuresStore =
          Provider.of<FuturesPositionStore>(context, listen: false);

      if (accountStore.items.isEmpty && matchingAccounts.isNotEmpty) {
        accountStore.removeAll();
        for (final a in matchingAccounts) {
          accountStore.add(a);
        }
      }
      if (portfolioStore.items.isEmpty && snapshot.portfolios.isNotEmpty) {
        portfolioStore.removeAll();
        for (final p in snapshot.portfolios) {
          portfolioStore.add(p);
        }
      }
      if (stockStore.items.isEmpty && snapshot.stockPositions.isNotEmpty) {
        stockStore.removeAll();
        for (final s in snapshot.stockPositions) {
          stockStore.add(s);
        }
      }
      if (optionStore.items.isEmpty && snapshot.optionPositions.isNotEmpty) {
        optionStore.removeAll();
        for (final o in snapshot.optionPositions) {
          optionStore.add(o);
        }
      }
      if (forexStore.items.isEmpty && snapshot.forexHoldings.isNotEmpty) {
        forexStore.removeAll();
        for (final f in snapshot.forexHoldings) {
          forexStore.add(f);
        }
      }
      if (futuresStore.items.isEmpty && snapshot.futuresPositions.isNotEmpty) {
        futuresStore.removeAll();
        for (final fut in snapshot.futuresPositions) {
          futuresStore.add(fut);
        }
      }

      if (mounted) {
        try {
          final offlineSync =
              Provider.of<OfflineSyncService>(context, listen: false);
          offlineSync.setShowingCachedData(true);
        } catch (_) {}

        if (account == null && accountStore.items.isNotEmpty) {
          setState(() {
            account = accountStore.selectedAccount ?? accountStore.items.first;
          });
        }
      }
      return true;
    } catch (e) {
      debugPrint('Error restoring from offline cache: $e');
      return false;
    }
  }

  Future<void> _handleReconnectSync() async {
    if (mounted) {
      _pullRefresh();
    }
  }

  @override
  void initState() {
    super.initState();

    _loadData();
    _loadMarketIndices();
    _startRefreshTimer();
    _startRobinhoodStreamerIfApplicable();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(0.0);
        }
        try {
          final offlineSync =
              Provider.of<OfflineSyncService>(context, listen: false);
          offlineSync.registerReconnectCallback(_handleReconnectSync);
        } catch (_) {}
      }
    });

    widget.analytics.logScreenView(
      screenName: 'Home',
    );
  }

  @override
  void dispose() {
    try {
      final offlineSync =
          Provider.of<OfflineSyncService>(context, listen: false);
      offlineSync.unregisterReconnectCallback(_handleReconnectSync);
    } catch (_) {}
    _accountStore?.removeListener(_handleAccountStoreChanged);
    _paperStore?.removeListener(_syncPaperPositions);
    _stopRobinhoodStreamer();
    _rhBadgeRevision.dispose();
    _analyticsController?.dispose();
    _scrollController.dispose();
    WidgetsBinding.instance.removeObserver(this);
    /*
    if (_futuresSubscription != null) {
      _futuresSubscription?.cancel();
    }
    */
    _stopRefreshTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    //super.build(context);

    return PopScope(
        canPop: false, //When false, blocks the current route from being popped.
        onPopInvokedWithResult: (didPop, result) {
          //do your logic here
          // setStatusBarColor(statusBarColorPrimary,statusBarIconBrightness: Brightness.light);
          // do your logic ends
          return;
        },
        child: _buildScaffold());
  }

  MacroBlackoutResult? _safeMacroBlackout(BuildContext context) {
    try {
      return Provider.of<AgenticTradingProvider>(context, listen: false)
          .evaluateMacroBlackout();
    } catch (_) {
      return null;
    }
  }

  Widget _buildScaffold() {
    final accountStore = Provider.of<AccountStore>(context);
    bool isSessionExpired = false;
    if (widget.brokerageUser?.source == BrokerageSource.robinhood) {
      isSessionExpired =
          widget.brokerageUser?.oauth2Client?.credentials.isExpired ?? true;
    }

    if (widget.brokerageUser == null ||
        widget.service == null ||
        isSessionExpired) {
      return Scaffold(
          body: RefreshIndicator(
        onRefresh: () async {
          if (widget.onLogin != null) {
            widget.onLogin!();
          }
        },
        child: CustomScrollView(
          primary: true,
          slivers: [
            ExpandedSliverAppBar(
              title: Text(widget.title ?? 'Home'),
              auth: auth,
              firestoreService: FirestoreService(),
              automaticallyImplyLeading: true,
              onChange: () {
                setState(() {
                  _loadData();
                });
              },
              analytics: widget.analytics,
              observer: widget.observer,
              user: widget.brokerageUser,
              firestoreUser: widget.user,
              userDocRef: widget.userDoc,
              service: widget.service,
              scrollController: _scrollController,
            ),
            SliverFillRemaining(
              child: WelcomeWidget(
                onLogin: widget.onLogin,
                onExploreDemo: () async {
                  final user = BrokerageUser(
                      BrokerageSource.demo, "Demo Account", null, null);
                  final userStore =
                      Provider.of<BrokerageUserStore>(context, listen: false);
                  userStore.addOrUpdate(user);
                  userStore.setCurrentUserIndex(userStore.items.indexOf(user));
                  await userStore.save();
                },
                message: (widget.brokerageUser?.oauth2Client?.credentials
                            .isExpired ??
                        false)
                    ? "Session expired. Please log in again."
                    : null,
              ),
            ),
          ],
        ),
      ));
    }
    return Scaffold(
      primary: false,
      body: FutureBuilder<List<Account>>(
        future: futureAccounts,
        builder: (context1, dataSnapshot) {
          if (dataSnapshot.hasData &&
              dataSnapshot.connectionState == ConnectionState.done) {
            final accts = dataSnapshot.data!;
            if (accts.isNotEmpty) {
              final selectedNo = accountStore.selectedAccountNumber;
              account = (selectedNo != null)
                  ? accts.firstWhere((a) => a.accountNumber == selectedNo,
                      orElse: () => accts[0])
                  : accts[0];
            } else {
              account = null;
            }
            return PrimaryScrollController(
              controller: _scrollController,
              child: _buildPage(context,
                  userInfo: widget.userInfo,
                  account: account,
                  done: dataSnapshot.connectionState == ConnectionState.done),
            );
          } else if (dataSnapshot.hasError) {
            debugPrint("${dataSnapshot.error}");
            return PrimaryScrollController(
              controller: _scrollController,
              child: _buildPage(context,
                  userInfo: widget.userInfo,
                  account: account ??
                      (_isAggregateMode()
                          ? null
                          : accountStore.selectedAccount),
                  welcomeWidget: Text("${dataSnapshot.error}"),
                  done: dataSnapshot.connectionState == ConnectionState.done),
            );
          } else {
            return PrimaryScrollController(
                controller: _scrollController,
                child: _buildPage(context,
                    userInfo: widget.userInfo,
                    account: account ??
                        (_isAggregateMode()
                            ? null
                            : accountStore.selectedAccount),
                    done: false));
          }
        },
      ),
    );
  }

  Widget _buildPage(BuildContext context,
      {
      //List<Portfolio>? portfolios,
      UserInfo? userInfo,
      Account? account,
      //List<ForexHolding>? nummusHoldings,
      Widget? welcomeWidget,
      //PortfolioHistoricals? portfolioHistoricals,
      //List<OptionAggregatePosition>? optionPositions,
      //List<StockPosition>? positions,
      bool done = false}) {
    final isAggregateMode = _isAggregateMode();
    // var indices = RobinhoodService().getMarketIndices(user: widget.user);
    //debugPrint('_buildPage');
    return RefreshIndicator(
      onRefresh: _pullRefresh,
      child: CustomScrollView(
        primary: true,
        // physics: ClampingScrollPhysics(),
        slivers: [
          ExpandedSliverAppBar(
            title: Text(widget.title ?? ""),
            auth: auth,
            firestoreService: FirestoreService(),
            automaticallyImplyLeading: true,
            onChange: () {
              setState(() {
                _loadData();
              });
            },
            analytics: widget.analytics,
            observer: widget.observer,
            user: widget.brokerageUser,
            firestoreUser: widget.user,
            userDocRef: widget.userDoc,
            service: widget.service,
            scrollController: _scrollController,
          ),
          const SliverToBoxAdapter(child: OfflineStatusBanner()),
          if (isAggregateMode)
            SliverToBoxAdapter(child: _buildAggregateBanner(context)),
          if (widget.brokerageUser?.source == BrokerageSource.fidelity) ...[
            SliverToBoxAdapter(
                child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Wrap(
                spacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      if (widget.service is FidelityService) {
                        (widget.service as FidelityService)
                            .importFidelityCsv(context);
                      }
                    },
                    icon: const Icon(Icons.file_upload),
                    label: const Text("Import CSV"),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      if (widget.service is FidelityService) {
                        (widget.service as FidelityService)
                            .clearImportedData(context);
                      }
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: const Text("Reset Data"),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                    ),
                  ),
                ],
              ),
            )),
          ],

          if (welcomeWidget != null) ...[
            const SliverToBoxAdapter(
                child: SizedBox(
              height: 16.0,
            )),
            SliverToBoxAdapter(
                child: SizedBox(
              height: 150.0,
              child: Align(alignment: Alignment.center, child: welcomeWidget),
            ))
          ],
          if (_supportsRobinhoodFeatures() && !isAggregateMode) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: PortfolioChartWidget(
                  key: ValueKey(
                      'portfolio-chart-${_isAggregateMode() ? 'all' : "${widget.brokerageUser?.userName ?? ""}-${Provider.of<AccountStore>(context, listen: false).selectedAccountNumber ?? ""}"}'),
                  brokerageUser: widget.brokerageUser!,
                  service: widget.service,
                  chartDateSpanFilter: chartDateSpanFilter,
                  chartBoundsFilter: chartBoundsFilter,
                  onFilterChanged: (span, bounds) {
                    resetChart(span, bounds);
                  },
                  analytics: widget.analytics,
                  observer: widget.observer,
                  generativeService: widget.generativeService,
                  user: widget.user,
                  userDocRef: widget.userDoc,
                  liveStatusIndicator: (widget.brokerageUser?.source ==
                              BrokerageSource.robinhood ||
                          widget.brokerageUser?.source ==
                              BrokerageSource.schwab)
                      ? _buildRobinhoodStreamBadge(context)
                      : null,
                ),
              ),
            ),
          ] else if (!isAggregateMode) ...[
            SliverToBoxAdapter(
              child: _buildAccountBanner(context, account),
            ),
          ],
          // "What happened?" — benchmark delta, dry powder, and cash weight
          // sit directly under the value and chart so the first screen answers
          // the question on its own.
          SliverToBoxAdapter(
            child: Consumer<PortfolioHistoricalsStore>(
              builder: (context, _, __) => FutureBuilder<BenchmarkComparison?>(
                future: futureBenchmarkComparison,
                builder: (context, snapshot) => PortfolioHeroStatsWidget(
                  account: account,
                  totalEquity: _totalEquity(context, account: account),
                  benchmark: snapshot.data,
                  onBenchmarkTap: () => PortfolioNavigator.openSection(
                    context,
                    PortfolioSection.performance,
                    _sectionContext(account),
                  ),
                ),
              ),
            ),
          ),
          if (isAggregateMode)
            SliverToBoxAdapter(child: _buildBrokerBreakdownCard(context)),

          // "What should I do?" — ranked alerts, above everything explanatory.
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Consumer2<InstrumentPositionStore, OptionPositionStore>(
                builder: (context, stockStore, optionStore, child) {
                  return FutureBuilder<BenchmarkComparison?>(
                    future: futureBenchmarkComparison,
                    builder: (context, snapshot) {
                      final comparison = snapshot.data;
                      final filteredStocks = stockStore.items
                          .where((p) => _matchesAccount(p.account, account))
                          .toList();
                      final filteredOptions = optionStore.items
                          .where((p) => _matchesAccount(p.account, account))
                          .toList();
                      final dayPnLData = _calcDayPnL(account);
                      final isPaper = widget.brokerageUser?.source ==
                              BrokerageSource.paper ||
                          account?.accountNumber == 'paper_account';
                      UserRole? currentUserRole;
                      try {
                        currentUserRole = userRole;
                      } catch (_) {}

                      final rawAlerts = PortfolioAlertService.buildAlerts(
                        instrumentPositions: filteredStocks,
                        optionPositions: filteredOptions,
                        dividendItems:
                            Provider.of<DividendStore>(context, listen: false)
                                .items
                                .toList(),
                        account: account,
                        totalEquity: _totalEquity(context, account: account),
                        dayPnL: dayPnLData.$1,
                        dayPnLPercent: dayPnLData.$2,
                        riskCircuitBreakerConfig:
                            widget.user?.riskCircuitBreakerConfig,
                        automatedDripConfig: widget.user?.automatedDripConfig,
                        macroBlackoutResult: _safeMacroBlackout(context),
                        futuresPositions: Provider.of<FuturesPositionStore>(
                          context,
                          listen: false,
                        ).items.toList(),
                        smartMoneyDivergences: SmartMoneyConvergenceService
                            .fromWhaleWatchAggregate(
                          null,
                          heldSymbols: filteredStocks
                              .map((p) => p.instrumentObj?.symbol)
                              .whereType<String>()
                              .map((s) => s.toUpperCase())
                              .toSet(),
                        ),
                        // The full metrics suite only runs once the user opens
                        // Performance, so feed the alert rules the one figure
                        // the overview computes for itself.
                        analytics: comparison == null
                            ? null
                            : {'excessReturn': comparison.excessReturn},
                        benchmarkSymbol: comparison?.symbol ?? 'SPY',
                        showBalances:
                            Provider.of<AccountStore>(context, listen: false)
                                .showBalances,
                      );
                      final alerts =
                          PortfolioAlertService.filterAlertsByFeatureAccess(
                        rawAlerts,
                        userRole: currentUserRole,
                        isPaper: isPaper,
                      );
                      return ActionCenterWidget(
                        alerts: alerts,
                        onCalendarTap: () => _openCatalystCalendar(
                          account,
                          filteredStocks,
                          filteredOptions,
                          isAggregateMode,
                        ),
                        onAlertTap: (alert) => PortfolioNavigator.openAlert(
                            context, alert, _sectionContext(account)),
                        onSymbolTap: (symbol) => PortfolioNavigator.openSymbol(
                            context, symbol, _sectionContext(account)),
                      );
                    },
                  );
                },
              ),
            ),
          ),

          // "Why did it happen?" — the shortest useful answer, with the full
          // breakdown one tap away in the Positions section.
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Consumer4<InstrumentPositionStore, OptionPositionStore,
                  FuturesPositionStore, ForexHoldingStore>(
                builder: (context, stockStore, optionStore, futuresStore,
                    forexStore, child) {
                  final selectedAccount =
                      Provider.of<AccountStore>(context).selectedAccount;
                  final activeAccount =
                      isAggregateMode ? null : selectedAccount;
                  return PortfolioMoversWidget(
                    positions: stockStore.items
                        .where((position) =>
                            _matchesAccount(position.account, activeAccount))
                        .toList(),
                    optionPositions: optionStore.items
                        .where((position) =>
                            _matchesAccount(position.account, activeAccount))
                        .toList(),
                    futuresPositions: futuresStore.items.toList(),
                    forexHoldings: forexStore.items.toList(),
                    onMoverTap: (mover) {
                      if (widget.brokerageUser == null ||
                          widget.service == null) {
                        return;
                      }
                      if (mover.assetType == PortfolioMoverAssetType.stock &&
                          mover.position?.instrumentObj != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => InstrumentWidget(
                              widget.brokerageUser!,
                              widget.service!,
                              mover.position!.instrumentObj!,
                              analytics: widget.analytics,
                              observer: widget.observer,
                              generativeService: widget.generativeService,
                              user: widget.user,
                              userDocRef: widget.userDoc,
                              heroTag:
                                  'logo_${mover.position!.instrumentObj!.symbol}${mover.position!.instrumentObj!.id}',
                            ),
                          ),
                        );
                      } else if (mover.assetType ==
                              PortfolioMoverAssetType.option &&
                          mover.optionPosition?.optionInstrument != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => OptionInstrumentWidget(
                              widget.brokerageUser!,
                              widget.service!,
                              mover.optionPosition!.optionInstrument!,
                              optionPosition: mover.optionPosition,
                              analytics: widget.analytics,
                              observer: widget.observer,
                              generativeService: widget.generativeService,
                              user: widget.user,
                              userDocRef: widget.userDoc,
                            ),
                          ),
                        );
                      } else if (mover.assetType ==
                              PortfolioMoverAssetType.future &&
                          mover.futurePosition != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => FutureInstrumentWidget(
                              brokerageUser: widget.brokerageUser!,
                              service: widget.service!,
                              position: mover.futurePosition!,
                              analytics: widget.analytics,
                              observer: widget.observer,
                              generativeService: widget.generativeService,
                              user: widget.user,
                              userDocRef: widget.userDoc,
                            ),
                          ),
                        );
                      } else if ((mover.assetType ==
                                  PortfolioMoverAssetType.crypto ||
                              mover.assetType ==
                                  PortfolioMoverAssetType.forex) &&
                          mover.forexHolding != null) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => ForexInstrumentWidget(
                              widget.brokerageUser!,
                              widget.service!,
                              mover.forexHolding!,
                              analytics: widget.analytics,
                              observer: widget.observer,
                              generativeService: widget.generativeService,
                              user: widget.user,
                              userDocRef: widget.userDoc,
                            ),
                          ),
                        );
                      }
                    },
                  );
                },
              ),
            ),
          ),

          // "What do I own?" — one summary per asset class: totals, a capped
          // bar chart, and a chevron to that class's full ledger.
          //
          // Summaries rather than ledgers, so the overview's length is bounded
          // by the number of asset classes instead of the number of positions.
          if (widget.brokerageUser != null && widget.service != null) ...[
            if (widget.brokerageUser!.source == BrokerageSource.robinhood)
              Consumer<FuturesPositionStore>(
                builder: (context, store, child) => FuturesPositionsWidget(
                  widget.brokerageUser!,
                  widget.service!,
                  store.items,
                  analytics: widget.analytics,
                  observer: widget.observer,
                  generativeService: widget.generativeService,
                  user: widget.user,
                  userDocRef: widget.userDoc,
                  showList: false,
                  chartRowLimit: _overviewChartRowLimit,
                  disableNavigation: isAggregateMode,
                ),
              ),
            if (widget.brokerageUser!.source == BrokerageSource.paper)
              Consumer<PaperTradingStore>(
                builder: (context, paperStore, child) {
                  final mapped = paperStore.futuresPositions
                      .map((fp) => <String, dynamic>{
                            'contractId': fp.contractId,
                            'symbol': fp.symbol,
                            'rootSymbol': fp.symbol,
                            'contract': <String, dynamic>{
                              'symbol': fp.symbol,
                              'rootSymbol': fp.symbol,
                              'displaySymbol': fp.symbol,
                              'multiplier': fp.multiplier,
                            },
                            'quantity': fp.quantity,
                            'avgTradePrice': fp.avgPrice,
                            'lastTradePrice': fp.lastPrice,
                            'multiplier': fp.multiplier,
                            'openPnlCalc': fp.openPnl,
                            'dayPnlCalc': 0.0,
                            'notionalValue': fp.lastPrice *
                                fp.quantity.abs() *
                                fp.multiplier,
                          })
                      .toList();
                  return FuturesPositionsWidget(
                    widget.brokerageUser!,
                    widget.service!,
                    mapped,
                    analytics: widget.analytics,
                    observer: widget.observer,
                    generativeService: widget.generativeService,
                    user: widget.user,
                    userDocRef: widget.userDoc,
                    showList: false,
                    chartRowLimit: _overviewChartRowLimit,
                    disableNavigation: isAggregateMode,
                  );
                },
              ),
            Consumer<OptionPositionStore>(
              builder: (context, store, child) {
                final selectedAccount =
                    Provider.of<AccountStore>(context).selectedAccount;
                return OptionPositionsWidget(
                  widget.brokerageUser!,
                  widget.service!,
                  store.items
                      .where((position) => _matchesAccount(position.account,
                          isAggregateMode ? null : selectedAccount))
                      .toList(),
                  showList: false,
                  chartRowLimit: _overviewChartRowLimit,
                  analytics: widget.analytics,
                  observer: widget.observer,
                  generativeService: widget.generativeService,
                  user: widget.user,
                  userDocRef: widget.userDoc,
                  disableNavigation: isAggregateMode,
                );
              },
            ),
            Consumer<InstrumentPositionStore>(
              builder: (context, store, child) {
                final selectedAccount =
                    Provider.of<AccountStore>(context).selectedAccount;
                return InstrumentPositionsWidget(
                  widget.brokerageUser!,
                  widget.service!,
                  store.items
                      .where((position) =>
                          position.instrumentObj != null &&
                          _matchesAccount(position.account,
                              isAggregateMode ? null : selectedAccount))
                      .toList(),
                  showList: false,
                  chartRowLimit: _overviewChartRowLimit,
                  analytics: widget.analytics,
                  observer: widget.observer,
                  generativeService: widget.generativeService,
                  user: widget.user,
                  userDocRef: widget.userDoc,
                  disableNavigation: isAggregateMode,
                );
              },
            ),
            Consumer<ForexHoldingStore>(
              builder: (context, store, child) => ForexPositionsWidget(
                widget.brokerageUser!,
                widget.service!,
                store.items,
                showList: false,
                analytics: widget.analytics,
                observer: widget.observer,
                generativeService: widget.generativeService,
                user: widget.user,
                userDocRef: widget.userDoc,
              ),
            ),
          ],

          // Portfolio Allocation: asset breakdown, sectors, and rebalancing
          SliverToBoxAdapter(
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: AllocationWidget(
                account: account,
                user: widget.user,
                userDocRef: widget.userDoc,
              ),
            ),
          ),

          // Everything else now lives behind a section rather than below the
          // fold of a single scroll.
          SliverToBoxAdapter(
            child: Consumer2<InstrumentPositionStore, OptionPositionStore>(
              builder: (context, stockStore, optionStore, child) {
                final isPaper =
                    widget.brokerageUser?.source == BrokerageSource.paper ||
                        account?.accountNumber == 'paper_account';
                return PortfolioSectionGridWidget(
                  sections: _visibleSections(account),
                  summaries: _sectionSummaries(
                      context, stockStore, optionStore, account),
                  flagged: _flaggedSections(
                      context, stockStore, optionStore, account),
                  disabled: {
                    if (isPaper) PortfolioSection.taxes,
                  },
                  disabledReasons: {
                    if (isPaper)
                      PortfolioSection.taxes: 'Not applicable to paper trading',
                  },
                  onSectionTap: (section) => PortfolioNavigator.openSection(
                      context, section, _sectionContext(account)),
                );
              },
            ),
          ),

          if (!kIsWeb) ...[
            const SliverToBoxAdapter(
                child: SizedBox(
              height: 16.0,
            )),
            SliverToBoxAdapter(
                child: AdBannerWidget(
              size: AdSize.mediumRectangle,
              // searchBanner: true,
            )),
          ],
          const SliverToBoxAdapter(
              child: SizedBox(
            height: 16.0,
          )),
          const SliverToBoxAdapter(child: DisclaimerWidget()),
          const SliverToBoxAdapter(
            child: SizedBox(height: LiquidGlassSurface.floatingNavBarClearance),
          ),
        ],
      ),
    );
  }

  /// Bars each asset-class summary draws before deferring to its full page.
  ///
  /// Chosen so the tallest summary stays inside one screen: the charts size
  /// themselves at 26px a row, so eight rows plus chrome is roughly 290px.
  static const int _overviewChartRowLimit = 8;

  /// In aggregate mode every linked account contributes; otherwise only the
  /// selected one does.
  void _openCatalystCalendar(
    Account? account,
    List<InstrumentPosition> filteredStocks,
    List<OptionAggregatePosition> filteredOptions,
    bool isAggregateMode,
  ) {
    final rawEarningsBySymbol = <String, List<dynamic>>{};
    for (final pos in filteredOptions) {
      final earnings = pos.instrumentObj?.earningsObj;
      if (earnings != null && earnings.isNotEmpty) {
        rawEarningsBySymbol[pos.symbol.toUpperCase()] = earnings;
      }
    }
    for (final pos in filteredStocks) {
      final sym = pos.instrumentObj?.symbol.toUpperCase();
      final earnings = pos.instrumentObj?.earningsObj;
      if (sym != null &&
          sym.isNotEmpty &&
          earnings != null &&
          earnings.isNotEmpty) {
        rawEarningsBySymbol.putIfAbsent(sym, () => earnings);
      }
    }
    final dividendEvents = <DividendPaymentEvent>[];
    final dividendStore = Provider.of<DividendStore?>(context, listen: false);
    if (dividendStore != null) {
      for (final raw in dividendStore.items) {
        if (raw is Map<String, dynamic>) {
          dividendEvents.add(DividendPaymentEvent.fromDividendMap(raw));
        }
      }
    }
    final futuresStore =
        Provider.of<FuturesPositionStore?>(context, listen: false);
    final futuresPositions = futuresStore?.items.toList() ?? const [];

    final events = CatalystCalendarService.buildTimeline(
      dividendEvents: dividendEvents,
      optionPositions: filteredOptions,
      futuresPositions: futuresPositions,
      rawEarningsBySymbol: rawEarningsBySymbol,
      includeMacroCatalysts: true,
    );
    final allExpirationEvents = CatalystCalendarService.buildTimeline(
      dividendEvents: dividendEvents,
      optionPositions: filteredOptions,
      futuresPositions: futuresPositions,
      rawEarningsBySymbol: rawEarningsBySymbol,
      horizonDays: 365,
      shortOptionMaxDte: 365,
      includeLongOptions: true,
      includeMacroCatalysts: true,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CatalystCalendarWidget(
          events: events,
          allExpirationEvents: allExpirationEvents,
          disableNavigation: isAggregateMode,
          onEventTap: (event) {
            if (event.kind == CatalystEventKind.futuresExpiration) {
              if (isAggregateMode) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Switch to a single brokerage account to view or trade futures positions.',
                    ),
                  ),
                );
                return;
              }
              final futPos = event.futuresPosition;
              if (futPos != null &&
                  widget.brokerageUser != null &&
                  widget.service != null) {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => FutureInstrumentWidget(
                      brokerageUser: widget.brokerageUser!,
                      service: widget.service!,
                      position: futPos,
                      analytics: widget.analytics,
                      observer: widget.observer,
                      generativeService: widget.generativeService,
                      user: widget.user,
                      userDocRef: widget.userDoc,
                    ),
                  ),
                );
              }
              return;
            }
            final inst = event.optionPosition?.instrumentObj;
            if (inst != null &&
                widget.brokerageUser != null &&
                widget.service != null) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => InstrumentWidget(
                    widget.brokerageUser!,
                    widget.service!,
                    inst,
                    analytics: widget.analytics,
                    observer: widget.observer,
                    generativeService: widget.generativeService,
                    user: widget.user,
                    userDocRef: widget.userDoc,
                  ),
                ),
              );
              return;
            }
            if (event.symbol.isNotEmpty) {
              PortfolioNavigator.openSymbol(
                context,
                event.symbol,
                _sectionContext(account),
              );
            }
          },
          onEventAction: (event) {
            final optPos = event.optionPosition;
            final optInst = optPos?.optionInstrument;
            final inst = optPos?.instrumentObj;
            if (widget.brokerageUser != null &&
                widget.service != null &&
                optPos != null &&
                optInst != null &&
                inst != null) {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OptionDefensePlaybookWidget(
                    user: widget.brokerageUser!,
                    service: widget.service!,
                    instrument: inst,
                    optionPosition: optPos,
                    optionInstrument: optInst,
                    analytics: widget.analytics,
                    observer: widget.observer,
                    generativeService: widget.generativeService,
                    appUser: widget.user,
                    userDocRef: widget.userDoc,
                    exDividendDate: event.exDividendDate,
                    upcomingDividendAmount: event.upcomingDividendAmount,
                    disableNavigation: isAggregateMode,
                  ),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  bool _matchesAccount(String? positionAccountUrl, Account? account) {
    if (_isAggregateMode() || account == null) return true;
    if (positionAccountUrl == null || positionAccountUrl.isEmpty) return true;
    if (positionAccountUrl == account.accountNumber ||
        positionAccountUrl == account.url) {
      return true;
    }
    final accNum = account.accountNumber.trim();
    if (accNum.isEmpty) return false;
    final normalizedPos = positionAccountUrl.replaceAll(RegExp(r'/+$'), '');
    final posSegment = normalizedPos.split('/').last;
    return posSegment == accNum;
  }

  /// Calculates which Browse sections are available based on active feature flags and account type.
  List<PortfolioSection> _visibleSections(Account? account) {
    UserRole? currentUserRole;
    try {
      currentUserRole = userRole;
    } catch (_) {}

    final sections = <PortfolioSection>[
      PortfolioSection.performance,
      PortfolioSection.risk,
    ];

    // Insights: Remove if AI Copilot & Research is disabled
    if (FeatureAccessService.instance.isFeatureEnabled(
      FeatureBundle.aiResearch,
      userRole: currentUserRole,
    )) {
      sections.add(PortfolioSection.insights);
    }

    // Taxes: Remove if Account Tools & Tax Optimization is disabled
    final isAccountToolsEnabled =
        FeatureAccessService.instance.isFeatureEnabled(
      FeatureBundle.accountTools,
      userRole: currentUserRole,
    );
    if (isAccountToolsEnabled) {
      sections.add(PortfolioSection.taxes);
    }

    // Strategies: Remove if all Strategies features (Automated Trading and Advanced Research) are disabled
    return sections;
  }

  /// Bundles everything the drill-down sections need into one object.
  ///
  /// Rebuilt per frame rather than cached because the selected account and the
  /// historicals futures both change as the user switches brokerages.
  PortfolioSectionContext _sectionContext(Account? account) {
    final isAggregateMode = _isAggregateMode();
    // Created lazily so a context built before the first historicals load still
    // hands the sections a usable controller.
    _analyticsController ??= PortfolioAnalyticsController(
      portfolioHistoricalsFuture: futurePortfolioHistoricalsYear,
      span: benchmarkChartDateSpanFilter,
    );
    return PortfolioSectionContext(
      analyticsController: _analyticsController!,
      brokerageUser: widget.brokerageUser!,
      service: widget.service!,
      analytics: widget.analytics,
      observer: widget.observer,
      generativeService: widget.generativeService,
      appUser: widget.user,
      userDocRef: widget.userDoc,
      account: account,
      accountNumber: isAggregateMode ? null : account?.accountNumber,
      isAggregateMode: isAggregateMode,
      portfolioHistoricalsFuture: futurePortfolioHistoricalsYear,
      futureMarketIndexHistoricalsSp500: futureMarketIndexHistoricalsSp500,
      futureMarketIndexHistoricalsNasdaq: futureMarketIndexHistoricalsNasdaq,
      futureMarketIndexHistoricalsDow: futureMarketIndexHistoricalsDow,
      futureMarketIndexHistoricalsRussell2000:
          futureMarketIndexHistoricalsRussell2000,
      benchmarkChartDateSpanFilter: benchmarkChartDateSpanFilter,
      onBenchmarkFilterChanged: (span) {
        setState(() {
          benchmarkChartDateSpanFilter = span;
          _loadPortfolioHistoricals();
          _loadMarketIndices();
        });
      },
      onTabChanged: widget.onTabChanged,
    );
  }

  /// Total account equity, used to express cash and position weights.
  double? _totalEquity(BuildContext context, {Account? account}) {
    final portfolioStore = Provider.of<PortfolioStore>(context, listen: false);

    // In single-account mode, scope strictly to the selected account.
    if (!_isAggregateMode()) {
      final accountStore = Provider.of<AccountStore>(context, listen: false);
      final target = account ?? accountStore.selectedAccount;
      if (target != null) {
        if (portfolioStore.items.isNotEmpty) {
          final match = portfolioStore.items.firstWhereOrNull(
            (p) =>
                p.account == target.accountNumber ||
                p.account == target.url ||
                (target.accountNumber.isNotEmpty &&
                    p.account.contains(target.accountNumber)),
          );
          if (match != null && (match.equity ?? 0) > 0) return match.equity;
        }
        if ((target.totalValue ?? 0) > 0) return target.totalValue;
      }
      return null;
    }

    if (portfolioStore.items.isEmpty) return null;
    final equity = portfolioStore.items
        .fold<double>(0, (total, portfolio) => total + (portfolio.equity ?? 0));
    return equity > 0 ? equity : null;
  }

  /// Live summary text for each Browse tile, so the grid still carries state.
  Map<PortfolioSection, String> _sectionSummaries(
    BuildContext context,
    InstrumentPositionStore stockStore,
    OptionPositionStore optionStore,
    Account? account,
  ) {
    final summaries = <PortfolioSection, String>{};

    final stocks = stockStore.items
        .where((p) => _matchesAccount(p.account, account))
        .toList();
    final options = optionStore.items
        .where((p) => _matchesAccount(p.account, account))
        .toList();

    final isPaper = widget.brokerageUser?.source == BrokerageSource.paper ||
        account?.accountNumber == 'paper_account';

    if (!isPaper) {
      final suggestions =
          TaxOptimizationService.calculateTaxHarvestingOpportunities(
        instrumentPositions: stocks,
        optionPositions: options,
      );
      if (suggestions.isNotEmpty) {
        final total = suggestions.fold<double>(
            0, (totalLoss, suggestion) => totalLoss + suggestion.estimatedLoss);
        summaries[PortfolioSection.taxes] =
            '${NumberFormat.simpleCurrency(decimalDigits: 0).format(total.abs())} '
            'harvestable';
      }
    } else {
      summaries[PortfolioSection.taxes] = 'Not applicable to paper trading';
    }

    return summaries;
  }

  /// Sections carrying an unresolved alert, marked with a dot on their tile.
  Set<PortfolioSection> _flaggedSections(
    BuildContext context,
    InstrumentPositionStore stockStore,
    OptionPositionStore optionStore,
    Account? account,
  ) {
    final filteredStocks = stockStore.items
        .where((p) => _matchesAccount(p.account, account))
        .toList();
    final filteredOptions = optionStore.items
        .where((p) => _matchesAccount(p.account, account))
        .toList();
    final isPaper = widget.brokerageUser?.source == BrokerageSource.paper ||
        account?.accountNumber == 'paper_account';

    UserRole? currentUserRole;
    try {
      currentUserRole = userRole;
    } catch (_) {}

    final rawAlerts = PortfolioAlertService.buildAlerts(
      instrumentPositions: filteredStocks,
      optionPositions: filteredOptions,
      dividendItems:
          Provider.of<DividendStore>(context, listen: false).items.toList(),
      account: account,
      totalEquity: _totalEquity(context, account: account),
      macroBlackoutResult: _safeMacroBlackout(context),
      smartMoneyDivergences:
          SmartMoneyConvergenceService.fromWhaleWatchAggregate(
        null,
        heldSymbols: filteredStocks
            .map((p) => p.instrumentObj?.symbol)
            .whereType<String>()
            .map((s) => s.toUpperCase())
            .toSet(),
      ),
      showBalances:
          Provider.of<AccountStore>(context, listen: false).showBalances,
    );
    final alerts = PortfolioAlertService.filterAlertsByFeatureAccess(
      rawAlerts,
      userRole: currentUserRole,
      isPaper: isPaper,
    );

    final flagged = <PortfolioSection>{};
    for (final alert in alerts) {
      if (alert.severity == PortfolioAlertSeverity.positive) continue;
      switch (alert.target) {
        case PortfolioAlertTarget.instrument:
        case PortfolioAlertTarget.positions:
        case PortfolioAlertTarget.optionPositions:
          break;
        case PortfolioAlertTarget.dividends:
        case PortfolioAlertTarget.performance:
          flagged.add(PortfolioSection.performance);
        case PortfolioAlertTarget.pdtMonitor:
        case PortfolioAlertTarget.risk:
        case PortfolioAlertTarget.riskCopilot:
        case PortfolioAlertTarget.zeroDteRadar:
        case PortfolioAlertTarget.earningsIvCrush:
        case PortfolioAlertTarget.volatilityCone:
        case PortfolioAlertTarget.ivSurface:
        case PortfolioAlertTarget.deltaNeutral:
          flagged.add(PortfolioSection.risk);
        case PortfolioAlertTarget.newsIntelligence:
        case PortfolioAlertTarget.insights:
        case PortfolioAlertTarget.congressionalTrading:
          flagged.add(PortfolioSection.insights);
        case PortfolioAlertTarget.taxes:
          if (!isPaper) {
            flagged.add(PortfolioSection.taxes);
          }
        case PortfolioAlertTarget.optionDefense:
        case PortfolioAlertTarget.dripSettings:
        case PortfolioAlertTarget.strategies:
        case PortfolioAlertTarget.rebalance:
          flagged.add(PortfolioSection.risk);
        case PortfolioAlertTarget.search:
        case PortfolioAlertTarget.none:
          break;
      }
    }
    final visible = _visibleSections(account);
    flagged.removeWhere((s) => !visible.contains(s));
    return flagged;
  }

  (double?, double?) _calcDayPnL(Account? targetAccount) {
    final portfolioStore = Provider.of<PortfolioStore>(context, listen: false);
    final portfolio = portfolioStore.items.firstWhereOrNull(
      (p) =>
          targetAccount != null &&
          (p.account == targetAccount.accountNumber ||
              p.account == targetAccount.url ||
              (targetAccount.accountNumber.isNotEmpty &&
                  p.account.contains(targetAccount.accountNumber))),
    );

    final totalValue = portfolio?.equity ??
        targetAccount?.totalValue ??
        _totalEquity(context, account: targetAccount) ??
        targetAccount?.portfolioCash ??
        0.0;

    double? changeToday;
    double? changePercentToday;

    if (portfolio != null &&
        portfolio.equityPreviousClose != null &&
        portfolio.equityPreviousClose! > 0 &&
        portfolio.equity != null) {
      final prevClose = portfolio.equityPreviousClose!;
      final diff = portfolio.equity! - prevClose;
      changeToday = diff;
      changePercentToday = diff / prevClose;
    } else {
      final stockStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optionStore =
          Provider.of<OptionPositionStore>(context, listen: false);
      final stocks = stockStore.items
          .where((p) => _matchesAccount(p.account, targetAccount));
      final options = optionStore.items
          .where((p) => _matchesAccount(p.account, targetAccount));
      double sumToday = 0.0;
      bool hasToday = false;
      for (final s in stocks) {
        sumToday += s.gainLossToday;
        hasToday = true;
      }
      for (final o in options) {
        if (o.changeToday != 0) {
          sumToday += o.changeToday;
          hasToday = true;
        }
      }
      if (hasToday && totalValue > 0) {
        changeToday = sumToday;
        final base = totalValue - sumToday;
        if (base > 0) {
          changePercentToday = sumToday / base;
        }
      }
    }
    return (changeToday, changePercentToday);
  }

  Future<void> _updateFuturesPositions({
    List<dynamic>? accounts,
    int? generation,
    BrokerageUser? requestedUser,
    String? accountNumber,
  }) async {
    final requestGeneration = generation ?? _accountLoadGeneration;
    final user = requestedUser ?? widget.brokerageUser;
    final requestedAccountNumber = accountNumber ?? account?.accountNumber;
    var requestedFuturesAccountId = futuresAccountId;
    if (accounts != null && accounts.isNotEmpty) {
      requestedFuturesAccountId = null;
      var futuresAccount = accounts.firstWhere(
          (f) => f != null && f['accountType'] == 'FUTURES',
          orElse: () => null);
      if (futuresAccount != null) {
        requestedFuturesAccountId = futuresAccount['id'];
      }
    }
    if (requestedFuturesAccountId != null) {
      if (!mounted) return;
      final robinhoodService = widget.service;
      if (robinhoodService is! RobinhoodService ||
          user == null ||
          user.source != BrokerageSource.robinhood ||
          requestedAccountNumber == null) {
        return;
      }
      if (!_isCurrentSingleAccountRequest(
          user, requestGeneration, requestedAccountNumber)) {
        return;
      }
      futuresAccountId = requestedFuturesAccountId;
      final requestStore = FuturesPositionStore();
      final loaded = await robinhoodService.getFuturesPositions(
          user, requestStore, requestedFuturesAccountId);
      if (!_isCurrentSingleAccountRequest(
              user, requestGeneration, requestedAccountNumber) ||
          futuresAccountId != requestedFuturesAccountId ||
          !mounted) {
        return;
      }
      Provider.of<FuturesPositionStore>(context, listen: false)
          .set(loaded.isNotEmpty ? loaded : requestStore.items.toList());
      _syncRobinhoodStreamSubscriptions();
    } else if (mounted &&
        user != null &&
        requestedAccountNumber != null &&
        _isCurrentSingleAccountRequest(
            user, requestGeneration, requestedAccountNumber)) {
      futuresAccountId = null;
      Provider.of<FuturesPositionStore>(context, listen: false).removeAll();
    }
  }

  Duration _desiredRefreshInterval() {
    if (widget.brokerageUser?.source == BrokerageSource.robinhood &&
        _rhStreamerState == RobinhoodStreamerState.connected) {
      return _connectedRefreshInterval;
    }
    return _fallbackRefreshInterval;
  }

  void _startRefreshTimer() {
    _stopRefreshTimer();
    _currentRefreshInterval = _desiredRefreshInterval();
    refreshTriggerTime = Timer.periodic(
      _currentRefreshInterval,
      (timer) async {
        await _refresh();
      },
    );
  }

  void _updateRefreshTimerInterval() {
    final desired = _desiredRefreshInterval();
    if (desired != _currentRefreshInterval && mounted) {
      _startRefreshTimer();
    }
  }

  void _stopRefreshTimer() {
    refreshTriggerTime?.cancel();
    refreshTriggerTime = null;
  }

  Widget _buildAggregateBanner(BuildContext context) {
    if (_brokerBreakdownRows.isEmpty) {
      return const SizedBox.shrink();
    }

    final totalValue = _brokerBreakdownRows.fold<double>(
        0.0, (total, row) => total + row.totalValue);
    final accountStore = Provider.of<AccountStore>(context);
    final showBalances = accountStore.showBalances;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
              Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.5),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.2),
            width: 1.5,
          ),
        ),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TOTAL AGGREGATE VALUE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      showBalances
                          ? formatCurrency.format(totalValue)
                          : '\$••••••',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: Theme.of(context).colorScheme.onSurface,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: Icon(
                    showBalances
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
                  onPressed: () => accountStore.toggleShowBalances(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 14,
                  color: Colors.amber,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Combined view. Trading disabled.',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountBanner(BuildContext context, Account? account) {
    final accountStore = Provider.of<AccountStore>(context);
    final portfolioStore = Provider.of<PortfolioStore>(context);
    final showBalances = accountStore.showBalances;

    final targetAccount =
        account ?? (_isAggregateMode() ? null : accountStore.selectedAccount);

    final portfolio = portfolioStore.items.firstWhereOrNull(
      (p) =>
          targetAccount != null &&
          (p.account == targetAccount.accountNumber ||
              p.account == targetAccount.url ||
              (targetAccount.accountNumber.isNotEmpty &&
                  p.account.contains(targetAccount.accountNumber))),
    );

    final totalValue = portfolio?.equity ??
        targetAccount?.totalValue ??
        _totalEquity(context, account: targetAccount) ??
        targetAccount?.portfolioCash ??
        0.0;

    double? changeToday;
    double? changePercentToday;

    if (portfolio != null &&
        portfolio.equityPreviousClose != null &&
        portfolio.equityPreviousClose! > 0 &&
        portfolio.equity != null) {
      final prevClose = portfolio.equityPreviousClose!;
      final diff = portfolio.equity! - prevClose;
      changeToday = diff;
      changePercentToday = diff / prevClose;
    } else {
      // Fall back to sum of positions' today returns if available
      final stockStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optionStore =
          Provider.of<OptionPositionStore>(context, listen: false);
      final stocks = stockStore.items
          .where((p) => _matchesAccount(p.account, targetAccount));
      final options = optionStore.items
          .where((p) => _matchesAccount(p.account, targetAccount));
      double sumToday = 0.0;
      bool hasToday = false;
      for (final s in stocks) {
        sumToday += s.gainLossToday;
        hasToday = true;
      }
      for (final o in options) {
        if (o.changeToday != 0) {
          sumToday += o.changeToday;
          hasToday = true;
        }
      }
      if (hasToday && totalValue > 0) {
        changeToday = sumToday;
        final base = totalValue - sumToday;
        if (base > 0) {
          changePercentToday = sumToday / base;
        }
      }
    }

    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;

    final isPositive = (changeToday ?? 0) >= 0;
    final changeColor = changeToday == null
        ? onSurfaceVariant
        : (isPositive ? Colors.green : Colors.red);

    final sourceName = widget.brokerageUser?.source != null
        ? _brokerLabel(widget.brokerageUser!.source)
        : 'Brokerage';
    final accountType = targetAccount?.displayType ?? 'Individual';
    final accountNum = targetAccount?.accountNumber.isNotEmpty == true
        ? ' • Acct ${targetAccount!.accountNumber}'
        : '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              primary.withValues(alpha: 0.15),
              theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: primary.withValues(alpha: 0.2),
            width: 1.5,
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
                    Text(
                      'PORTFOLIO VALUE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                        color: onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      showBalances
                          ? formatCurrency.format(totalValue)
                          : '\$••••••',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: onSurface,
                        letterSpacing: -0.5,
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
                  onPressed: () => accountStore.toggleShowBalances(),
                ),
              ],
            ),
            if (changeToday != null && showBalances) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    isPositive ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                    color: changeColor,
                    size: 20,
                  ),
                  Text(
                    '${isPositive ? '+' : ''}${formatCurrency.format(changeToday)}${changePercentToday != null ? ' (${isPositive ? '+' : ''}${formatPercentage.format(changePercentToday)})' : ''} Today',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: changeColor,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    sourceName,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$accountType$accountNum',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBrokerBreakdownCard(BuildContext context) {
    if (_brokerBreakdownRows.isEmpty) {
      return const SizedBox.shrink();
    }

    final totalValue = _brokerBreakdownRows.fold<double>(
        0.0, (total, row) => total + row.totalValue);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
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
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .secondaryContainer
                          .withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.account_balance_outlined,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Totals by Broker',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final row in _brokerBreakdownRows) ...[
                _buildBrokerRow(context, row, totalValue),
                if (row != _brokerBreakdownRows.last)
                  const SizedBox(height: 12),
              ]
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBrokerRow(
      BuildContext context, _BrokerBreakdownRow row, double totalValue) {
    final accountStore = Provider.of<AccountStore>(context);
    final showBalances = accountStore.showBalances;
    final details = <String>[];
    if (row.accountCount > 0) {
      details.add(
          '${row.accountCount} account${row.accountCount == 1 ? '' : 's'}');
    }
    if (row.positionCount > 0) {
      details.add(
          '${row.positionCount} position${row.positionCount == 1 ? '' : 's'}');
    }
    final detailText = details.isNotEmpty ? details.join(' • ') : 'No data';

    double? progress;
    if (totalValue > 0 && row.totalValue >= 0) {
      progress = (row.totalValue / totalValue).clamp(0.0, 1.0);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _brokerLabel(row.source),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    detailText,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
            Text(
              showBalances ? formatCurrency.format(row.totalValue) : '\$••••••',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
        if (progress != null) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(999),
          ),
        ],
      ],
    );
  }

  Future<void> _refresh() async {
    _syncRobinhoodStreamerForRefreshSetting();
    var random = Random();
    final isStreamingConnected =
        widget.brokerageUser?.source == BrokerageSource.robinhood &&
            _rhStreamerState == RobinhoodStreamerState.connected;
    final maxDelay = isStreamingConnected ? 5000 : 15000;
    if (widget.brokerageUser != null &&
        widget.brokerageUser!.refreshEnabled &&
        (_notification == null || _notification == AppLifecycleState.resumed)) {
      if (_isAggregateMode()) {
        return;
      }
      if (widget.brokerageUser!.source == BrokerageSource.robinhood &&
          widget.service is RobinhoodService) {
        if (account != null) {
          // // Added to attempt to fix a bug where cash balance does not refresh. TODO: Confirm
          // await service.getAccounts(
          //     widget.user,
          //     Provider.of<AccountStore>(context, listen: false),
          //     Provider.of<PortfolioStore>(context, listen: false),
          //     Provider.of<OptionPositionStore>(context, listen: false));
          final requestedUser = widget.brokerageUser!;
          final requestedAccountNumber = account!.accountNumber;
          final requestGeneration = _accountLoadGeneration;
          var newRandom = (random.nextDouble() * maxDelay).toInt();
          debugPrint('getPortfolioHistoricals scheduled in $newRandom');
          Future.delayed(Duration(milliseconds: newRandom), () async {
            if (!mounted ||
                widget.brokerageUser?.refreshEnabled != true ||
                !_isCurrentSingleAccountRequest(
                  requestedUser,
                  requestGeneration,
                  requestedAccountNumber,
                )) {
              return;
            }
            // Always fetch hour data for real-time updates
            final freshHour = await widget.service!.getPortfolioPerformance(
                requestedUser,
                Provider.of<PortfolioHistoricalsStore>(context, listen: false),
                requestedAccountNumber,
                chartBoundsFilter: chartBoundsFilter,
                chartDateSpanFilter: ChartDateSpan.hour);
            if (mounted &&
                _isCurrentSingleAccountRequest(
                  requestedUser,
                  requestGeneration,
                  requestedAccountNumber,
                )) {
              final freshLast = freshHour.equityHistoricals.isNotEmpty
                  ? freshHour.equityHistoricals.last
                  : null;
              _resetRobinhoodLiveBaseline(
                anchorEquity:
                    freshLast?.adjustedCloseEquity ?? freshLast?.closeEquity,
              );
            }
          });

          newRandom = (random.nextDouble() * maxDelay).toInt();
          debugPrint('refreshFutures scheduled in $newRandom');
          Future.delayed(Duration(milliseconds: newRandom), () async {
            if (!mounted || widget.brokerageUser?.refreshEnabled != true) {
              return;
            }
            // setState(() {
            if (futuresAccountId == null && account != null) {
              var accounts = await (widget.service! as RobinhoodService)
                  .getFuturesAccounts(widget.brokerageUser!, account!);
              _updateFuturesPositions(accounts: accounts);
            } else {
              _updateFuturesPositions();
            }
            // });
          });
        }
        var newRandom = (random.nextDouble() * maxDelay).toInt();
        debugPrint('refreshOptionMarketData scheduled in $newRandom');
        Future.delayed(Duration(milliseconds: newRandom), () async {
          if (!mounted || widget.brokerageUser?.refreshEnabled != true) return;
          await widget.service!.refreshOptionMarketData(
              widget.brokerageUser!,
              Provider.of<OptionPositionStore>(context, listen: false),
              Provider.of<OptionInstrumentStore>(context, listen: false));
        });

        newRandom = (random.nextDouble() * maxDelay).toInt();
        debugPrint('refreshPositionQuote scheduled in $newRandom');
        Future.delayed(Duration(milliseconds: newRandom), () async {
          if (!mounted || widget.brokerageUser?.refreshEnabled != true) return;
          await widget.service!.refreshPositionQuote(
              widget.brokerageUser!,
              Provider.of<InstrumentPositionStore>(context, listen: false),
              Provider.of<QuoteStore>(context, listen: false));
        });

        newRandom = (random.nextDouble() * maxDelay).toInt();
        debugPrint('getPortfolios scheduled in $newRandom');
        Future.delayed(Duration(milliseconds: newRandom), () async {
          if (!mounted || widget.brokerageUser?.refreshEnabled != true) return;
          await widget.service!.getPortfolios(widget.brokerageUser!,
              Provider.of<PortfolioStore>(context, listen: false));
        });

        newRandom = (random.nextDouble() * maxDelay).toInt();
        debugPrint('refreshNummusHoldings scheduled in $newRandom');
        Future.delayed(Duration(milliseconds: newRandom), () async {
          if (!mounted || widget.brokerageUser?.refreshEnabled != true) return;
          await widget.service!.refreshNummusHoldings(
            widget.brokerageUser!,
            Provider.of<ForexHoldingStore>(context, listen: false),
          );
        });
      }
      if (widget.brokerageUser!.source == BrokerageSource.schwab ||
          widget.brokerageUser!.source == BrokerageSource.fidelity) {
        final accountStore = Provider.of<AccountStore>(context, listen: false);
        final portfolioStore =
            Provider.of<PortfolioStore>(context, listen: false);
        final optionPositionStore =
            Provider.of<OptionPositionStore>(context, listen: false);
        final instrumentPositionStore =
            Provider.of<InstrumentPositionStore>(context, listen: false);
        final userStore =
            Provider.of<BrokerageUserStore>(context, listen: false);
        final quoteStore = Provider.of<QuoteStore>(context, listen: false);
        final optionInstrumentStore =
            Provider.of<OptionInstrumentStore>(context, listen: false);

        futureAccounts = widget.service!.getAccounts(widget.brokerageUser!,
            accountStore, portfolioStore, optionPositionStore,
            instrumentPositionStore: instrumentPositionStore,
            userDoc: widget.userDoc);
        // Added to fix missing accounts in SharedPreferences after refresh. TODO: Confirm if this is necessary.
        futureAccounts!.then((accounts) async {
          if (mounted && accounts.isNotEmpty) {
            widget.brokerageUser!.accounts = accounts;
            await userStore.save();
            await widget.service!.refreshPositionQuote(
                widget.brokerageUser!, instrumentPositionStore, quoteStore);
            await widget.service!.refreshOptionMarketData(widget.brokerageUser!,
                optionPositionStore, optionInstrumentStore);
          }
        });
      }
    }
  }

  // void _animateToNextItem() {
  //   _carouselController.animateTo(
  //     _carouselController.offset + 320,
  //     duration: const Duration(milliseconds: 500),
  //     curve: Curves.linear,
  //   );
  // }

  void resetChart(ChartDateSpan span, Bounds bounds) async {
    if (widget.brokerageUser == null || widget.service == null) return;
    // setState(() {
    prevChartDateSpanFilter = chartDateSpanFilter;
    chartDateSpanFilter = span;
    prevChartBoundsFilter = chartBoundsFilter;
    chartBoundsFilter = bounds;
    // futurePortfolioHistoricals = null;
    if (_isAggregateMode()) {
      await _loadAggregatedPortfolioHistoricals(
          chartDateSpanFilter, chartBoundsFilter,
          generation: _accountLoadGeneration);
    } else {
      await _loadScopedPortfolioPerformance(
          widget.brokerageUser!,
          _accountLoadGeneration,
          account!.accountNumber,
          chartDateSpanFilter,
          chartBoundsFilter);
    }
  }

  Future<void> _pullRefresh() async {
    HapticFeedback.mediumImpact();
    Provider.of<PortfolioHistoricalsStore>(context, listen: false).removeAll();
    Provider.of<ForexHoldingStore>(context, listen: false).removeAll();
    Provider.of<OptionPositionStore>(context, listen: false).removeAll();
    Provider.of<InstrumentPositionStore>(context, listen: false).removeAll();
    Provider.of<FuturesPositionStore>(context, listen: false).removeAll();
    Provider.of<DividendStore>(context, listen: false).removeAll();
    Provider.of<InterestStore>(context, listen: false).removeAll();
    try {
      Provider.of<OptionOrderStore>(context, listen: false).removeAll();
    } catch (_) {}
    try {
      Provider.of<InstrumentOrderStore>(context, listen: false).removeAll();
    } catch (_) {}
    try {
      Provider.of<OptionEventStore>(context, listen: false).removeAll();
    } catch (_) {}
    /*
    if (_futuresSubscription != null) {
      _futuresSubscription?.cancel();
      _futuresSubscription = null;
    }
    */
    setState(() {
      futureAccounts = null;
      // futureFuturesAccounts = null;
      futurePortfolios = null;
      futureNummusHoldings = null;
      futureOptionPositions = null;
      futureStockPositions = null;
      _loadData();
    });

    final refreshFutures = <Future<void>>[
      if (futureAccounts != null) futureAccounts!.then<void>((_) {}),
      if (futurePortfolios != null) futurePortfolios!.then<void>((_) {}),
      if (futureNummusHoldings != null)
        futureNummusHoldings!.then<void>((_) {}),
      if (futureOptionPositions != null)
        futureOptionPositions!.then<void>((_) {}),
      if (futureStockPositions != null)
        futureStockPositions!.then<void>((_) {}),
    ];

    try {
      await Future.wait(refreshFutures);
    } catch (error) {
      debugPrint('Error refreshing portfolio data: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Some portfolio data could not be refreshed.'),
          ),
        );
      }
    }
  }

  void showSettings() {
    showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        //isScrollControlled: true,
        //useRootNavigator: true,
        //constraints: const BoxConstraints(maxHeight: 200),
        builder: (_) => MoreMenuBottomSheet(widget.brokerageUser!,
            analytics: widget.analytics,
            observer: widget.observer,
            chainSymbols: chainSymbols,
            positionSymbols: positionSymbols,
            cryptoSymbols: cryptoSymbols,
            optionSymbolFilters: optionSymbolFilters,
            stockSymbolFilters: stockSymbolFilters,
            cryptoFilters: cryptoFilters,
            onSettingsChanged: _onSettingsChanged));
  }

  void _onSettingsChanged(dynamic settings) {
    setState(() {
      hasQuantityFilters = settings['hasQuantityFilters'];

      stockSymbolFilters = settings['stockSymbolFilters'];
      optionSymbolFilters = settings['optionSymbolFilters'];
      cryptoFilters = settings['cryptoFilters'];

      optionFilters = settings['optionFilters'];
      positionFilters = settings['positionFilters'];
    });
  }

  void _syncRobinhoodStreamerForRefreshSetting() {
    final user = widget.brokerageUser;
    if (user == null || _isAggregateMode() || !user.refreshEnabled) {
      if (_rhStreamer != null || _schwabEquityTickSub != null) {
        _stopRobinhoodStreamer();
        if (mounted) {
          _rhStreamerState = RobinhoodStreamerState.paused;
          _rhBadgeRevision.value++;
        }
        _updateRefreshTimerInterval();
      }
      return;
    }
    if (user.source == BrokerageSource.schwab) {
      _attachSchwabStreamerIfAvailable();
      return;
    }
    if (user.source != BrokerageSource.robinhood) {
      if (_rhStreamer != null) {
        _stopRobinhoodStreamer();
      }
      return;
    }
    if (_rhStreamer == null) {
      _startRobinhoodStreamerIfApplicable();
    }
  }

  void _attachSchwabStreamerIfAvailable() {
    if (_schwabEquityTickSub != null) return;
    final instances = SchwabStreamerService.activeInstances;
    if (instances.isEmpty) {
      _rhStreamerState = RobinhoodStreamerState.disconnected;
      return;
    }
    final schwab = instances.first;
    _schwabStateSub = schwab.stateChanges.listen((s) {
      if (!mounted) return;
      _rhStreamerState = switch (s) {
        SchwabStreamerState.connected => RobinhoodStreamerState.connected,
        SchwabStreamerState.connecting ||
        SchwabStreamerState.authenticating =>
          RobinhoodStreamerState.connecting,
        SchwabStreamerState.error => RobinhoodStreamerState.error,
        SchwabStreamerState.disconnected => RobinhoodStreamerState.disconnected,
      };
      _rhBadgeRevision.value++;
      _updateRefreshTimerInterval();
    });
    _schwabEquityTickSub = schwab.throttledEquityQuotes.listen((tick) {
      if (!mounted) return;
      final price = tick.lastPrice;
      final sym = tick.symbol.toUpperCase();
      if (price != null && price > 0 && sym.isNotEmpty) {
        _rhTradeTickCount++;
        _triggerRhBadgePulse();
        _recordLiveTradePrice('EQ:$sym', price);
      }
      _rhLastTickSymbol = sym;
      _rhLiveTickCount++;
      _rhBadgeRevision.value++;
    });
  }

  // Hard-disabled: Robinhood Legend/Blackwidow DXLink streaming uses an
  // unofficial endpoint that can trigger account trading restrictions.
  static const bool _robinhoodStreamingEnabled = false;

  void _startRobinhoodStreamerIfApplicable() {
    if (!_robinhoodStreamingEnabled) {
      _rhStreamerState = RobinhoodStreamerState.disconnected;
      return;
    }
    final user = widget.brokerageUser;
    if (user == null ||
        user.source != BrokerageSource.robinhood ||
        _isAggregateMode()) {
      return;
    }
    if (!user.refreshEnabled) {
      _rhStreamerState = RobinhoodStreamerState.paused;
      return;
    }
    if (_rhStreamer != null) return;
    final streamer = RobinhoodStreamerService();
    _rhStreamer = streamer;
    _rhStreamerStateSub = streamer.stateChanges.listen((state) {
      if (!mounted) return;
      _rhStreamerState = state;
      _rhBadgeRevision.value++;
      _updateRefreshTimerInterval();
    });
    _rhEquityTickSub = streamer.throttledEquityQuotes.listen((tick) {
      if (!mounted) return;
      try {
        final tradePrice = tick.lastPrice;
        final sym = tick.symbol.toUpperCase();
        if (tradePrice != null && tradePrice > 0) {
          final quoteStore = Provider.of<QuoteStore>(context, listen: false);
          final existing = quoteStore.items.firstWhereOrNull(
            (q) => q.symbol.toUpperCase() == sym,
          );
          final isExtendedHoursSession =
              !MarketHours.isMarketOpen(includeExtendedHours: false);
          // During extended/overnight hours DXLink emits live TradeETH prints
          // alongside stale regular-session Trade prints. Never overwrite
          // live extended-hours prices or drive live portfolio deltas from
          // stale RTH Trade prints when the regular market is closed.
          if (isExtendedHoursSession && !tick.isExtendedHours) {
            return;
          }
          if (!isExtendedHoursSession && tick.isExtendedHours) {
            return;
          }
          final nextLastTradePrice =
              tick.isExtendedHours ? existing?.lastTradePrice : tradePrice;
          final nextExtPrice = tick.isExtendedHours
              ? tradePrice
              : existing?.lastExtendedHoursTradePrice;
          final priceChanged = existing != null &&
              (existing.lastTradePrice != nextLastTradePrice ||
                  existing.lastExtendedHoursTradePrice != nextExtPrice);
          if (priceChanged) {
            final updated = Quote(
              askPrice: tick.askPrice ?? existing.askPrice,
              askSize: tick.askSize ?? existing.askSize,
              bidPrice: tick.bidPrice ?? existing.bidPrice,
              bidSize: tick.bidSize ?? existing.bidSize,
              lastTradePrice: nextLastTradePrice,
              lastExtendedHoursTradePrice: nextExtPrice,
              previousClose: existing.previousClose,
              adjustedPreviousClose: existing.adjustedPreviousClose,
              previousCloseDate: existing.previousCloseDate,
              symbol: existing.symbol,
              tradingHalted: existing.tradingHalted,
              hasTraded: existing.hasTraded,
              lastTradePriceSource: existing.lastTradePriceSource,
              updatedAt: tick.timestamp,
              instrument: existing.instrument,
              instrumentId: existing.instrumentId,
            );
            quoteStore.addOrUpdate(updated);
            // O(1) lookup via cached symbol index
            final indexedPos = _rhEquityPositionIndex[sym];
            if (indexedPos != null && indexedPos.instrumentObj != null) {
              indexedPos.instrumentObj!.quoteObj = updated;
              final eqStore =
                  Provider.of<InstrumentPositionStore>(context, listen: false);
              eqStore.update(indexedPos);
            }
          }
          _rhTradeTickCount++;
          _triggerRhBadgePulse();
          _recordLiveTradePrice('EQ:$sym', tradePrice);
        }
        _rhLastTickSymbol = sym;
      } catch (_) {}
      _rhLiveTickCount++;
      _rhBadgeRevision.value++;
    });
    _rhOptionTickSub = streamer.throttledOptionQuotes.listen((tick) {
      if (!mounted) return;
      try {
        final sym = tick.symbol.toUpperCase();
        // Track Trade-only last prints (never mix bid/ask markPrice midpoints)
        final tradePrice = tick.lastPrice;
        if (tradePrice != null && tradePrice > 0) {
          _rhTradeTickCount++;
          _triggerRhBadgePulse();
          _recordLiveTradePrice('OPT:$sym', tradePrice);
        }
        // Propagate live trade price & Greeks into OptionPositionStore so
        // OptionPositionsWidget and PortfolioAllocationWidget update live.
        final instId = _rhOptionSymbolIndex[sym];
        if (instId != null) {
          final optStore =
              Provider.of<OptionPositionStore>(context, listen: false);
          final agg = optStore.items.firstWhereOrNull(
            (p) => p.optionInstrument?.id == instId,
          );
          final existing = agg?.optionInstrument?.optionMarketData;
          if (agg != null && existing != null) {
            final nextLast = tradePrice ?? existing.lastTradePrice;
            final nextDelta = tick.delta ?? existing.delta;
            final nextIv = tick.impliedVolatility ?? existing.impliedVolatility;
            final changed = (nextLast != existing.lastTradePrice) ||
                (nextDelta != existing.delta) ||
                (nextIv != existing.impliedVolatility);
            if (changed) {
              agg.optionInstrument!.optionMarketData = OptionMarketData(
                existing.adjustedMarkPrice,
                tick.askPrice ?? existing.askPrice,
                existing.askSize,
                tick.bidPrice ?? existing.bidPrice,
                existing.bidSize,
                existing.breakEvenPrice,
                existing.highPrice,
                existing.instrument,
                existing.instrumentId,
                nextLast,
                existing.lastTradeSize,
                existing.lowPrice,
                tick.markPrice ?? existing.markPrice,
                existing.openInterest,
                existing.previousCloseDate,
                existing.previousClosePrice,
                existing.volume,
                existing.symbol,
                existing.occSymbol,
                existing.chanceOfProfitLong,
                existing.chanceOfProfitShort,
                nextDelta,
                tick.gamma ?? existing.gamma,
                nextIv,
                tick.rho ?? existing.rho,
                tick.theta ?? existing.theta,
                tick.vega ?? existing.vega,
                existing.highFillRateBuyPrice,
                existing.highFillRateSellPrice,
                existing.lowFillRateBuyPrice,
                existing.lowFillRateSellPrice,
                tick.timestamp,
              );
              optStore.update(agg);
            }
          }
        }
        _rhLastTickSymbol = sym;
      } catch (_) {}
      _rhLiveTickCount++;
      _rhBadgeRevision.value++;
    });
    _rhCandleSub = streamer.chartBars.listen((bar) {
      if (!mounted) return;
      final close = bar.close;
      if (close != null && close > 0) {
        _rhLastTickSymbol = bar.symbol;
      }
      _rhLiveTickCount++;
      _rhBadgeRevision.value++;
    });
    _rhFuturesTickSub = streamer.throttledFuturesQuotes.listen((tick) {
      if (!mounted) return;
      try {
        final tradePrice = tick.lastPrice;
        final sym = _normalizeFuturesBaseSymbol(tick.symbol);
        if (tradePrice != null && tradePrice > 0 && sym.isNotEmpty) {
          _rhTradeTickCount++;
          _recordLiveTradePrice('FUT:$sym', tradePrice);
          // Update FuturesPositionStore only when the trade price actually changed
          final futStore =
              Provider.of<FuturesPositionStore>(context, listen: false);
          bool changed = false;
          final updatedItems = futStore.items.map((item) {
            if (item is Map && item['contract'] is Map) {
              final contract = item['contract'] as Map;
              final itemSym = _normalizeFuturesBaseSymbol(
                contract['symbol']?.toString() ?? '',
              );
              if (itemSym == sym && item['lastTradePrice'] != tradePrice) {
                changed = true;
                final copy = Map<String, dynamic>.from(item);
                copy['lastTradePrice'] = tradePrice;
                final qty =
                    double.tryParse(copy['quantity']?.toString() ?? '') ?? 0.0;
                final mult =
                    double.tryParse(contract['multiplier']?.toString() ?? '') ??
                        1.0;
                final avg =
                    double.tryParse(copy['avgTradePrice']?.toString() ?? '');
                if (avg != null) {
                  copy['openPnlCalc'] = (tradePrice - avg) * qty * mult;
                  copy['notionalValue'] = tradePrice * qty.abs() * mult;
                }
                final prevClose = copy['previousClosePrice'];
                final realized =
                    double.tryParse(copy['realizedPnl']?.toString() ?? '') ??
                        0.0;
                if (prevClose is double) {
                  copy['dayPnlCalc'] =
                      (tradePrice - prevClose) * qty * mult + realized;
                }
                return copy;
              }
            }
            return item;
          }).toList();
          if (changed) {
            futStore.set(updatedItems);
          }
        }
        _rhLastTickSymbol = tick.symbol.toUpperCase();
      } catch (_) {}
      _rhLiveTickCount++;
      _rhBadgeRevision.value++;
    });
    _rhCryptoTickSub = streamer.throttledCryptoQuotes.listen((tick) {
      if (!mounted) return;
      try {
        final tradePrice = tick.lastPrice;
        final sym = tick.symbol.toUpperCase();
        final code = sym.split('/').first.split('-').first.split(':').first;
        if (tradePrice != null && tradePrice > 0) {
          // Update ForexHoldingStore only when the trade price moves meaningfully
          final forexStore =
              Provider.of<ForexHoldingStore>(context, listen: false);
          final holding = forexStore.items.firstWhereOrNull(
            (h) => h.currencyCode.trim().toUpperCase() == code,
          );
          if (holding != null && holding.quoteObj != null) {
            final existing = holding.quoteObj!;
            final prevMark = existing.markPrice;
            final movedMeaningfully = prevMark == null ||
                (prevMark < 1.0
                    ? (prevMark > 0 &&
                        (tradePrice - prevMark).abs() / prevMark >= 0.0005)
                    : (tradePrice - prevMark).abs() >= 0.01);
            if (movedMeaningfully) {
              holding.quoteObj = ForexQuote(
                tick.askPrice ?? existing.askPrice,
                tick.bidPrice ?? existing.bidPrice,
                tradePrice,
                existing.highPrice,
                existing.lowPrice,
                existing.openPrice,
                existing.symbol,
                existing.id,
                tick.volume ?? existing.volume,
                tick.timestamp,
              );
              forexStore.update(holding);
            }
          }
          _rhTradeTickCount++;
          _recordLiveTradePrice('CRYPTO:$code', tradePrice);
        }
        _rhLastTickSymbol = sym;
      } catch (_) {}
      _rhLiveTickCount++;
      _rhBadgeRevision.value++;
    });
    streamer.connect(user);
    _syncRobinhoodStreamSubscriptions();
  }

  void _syncRobinhoodStreamSubscriptions() {
    final streamer = _rhStreamer;
    if (streamer == null || !mounted) return;
    try {
      final eqStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      _rhEquityPositionIndex.clear();
      final symbols = <String>[];
      for (final p in eqStore.items) {
        final s = p.instrumentObj?.symbol.trim().toUpperCase() ?? '';
        if (s.isNotEmpty) {
          _rhEquityPositionIndex[s] = p;
          if (symbols.length < 15) symbols.add(s);
        }
      }
      final desiredSet = symbols.toSet();
      final stale =
          _rhOwnedEquitySymbols.where((s) => !desiredSet.contains(s)).toList();
      if (stale.isNotEmpty) {
        streamer.unsubscribeEquities(stale);
        _rhOwnedEquitySymbols.removeAll(stale);
      }
      if (symbols.isNotEmpty) {
        _rhOwnedEquitySymbols.addAll(desiredSet);
        streamer.subscribeEquities(symbols);
        streamer.subscribeCandles(['${symbols.first}{=5m}']);
      }
    } catch (_) {}
    try {
      final optStore = Provider.of<OptionPositionStore>(context, listen: false);
      _rhOptionSymbolIndex.clear();
      final optSymbols = <String>[];
      for (final agg in optStore.items) {
        final inst = agg.optionInstrument;
        if (inst == null) continue;
        final dxSym = _formatDxLinkOptionSymbol(inst);
        if (dxSym != null && _rhOptionSymbolIndex.length < 10) {
          _rhOptionSymbolIndex[dxSym] = inst.id;
          optSymbols.add(dxSym);
        }
      }
      if (optSymbols.isNotEmpty) {
        streamer.subscribeOptions(optSymbols);
      }
    } catch (_) {}
    try {
      final futStore =
          Provider.of<FuturesPositionStore>(context, listen: false);
      final futSymbols = <String>[];
      for (final item in futStore.items) {
        if (item is Map && item['contract'] is Map) {
          final sym = item['contract']['symbol']?.toString().trim() ?? '';
          if (sym.isNotEmpty) futSymbols.add(sym);
        }
      }
      if (futSymbols.isNotEmpty) {
        streamer.subscribeFutures(futSymbols.take(10));
      }
    } catch (_) {}
    try {
      final forexStore = Provider.of<ForexHoldingStore>(context, listen: false);
      final cryptoSymbols = forexStore.items
          .where((h) => (h.quantity ?? 0).abs() > 1e-9)
          .map((h) => h.currencyCode.trim().toUpperCase())
          .where((c) => c.isNotEmpty)
          .map((c) {
            if (c.contains(':')) return c;
            final base = c.contains('/') || c.contains('-') ? c : '$c/USD';
            return '$base:CXBITS';
          })
          .take(10)
          .toList();
      if (cryptoSymbols.isNotEmpty) {
        streamer.subscribeCrypto(cryptoSymbols);
      }
    } catch (_) {}
  }

  void _recordLiveTradePrice(
    String key,
    double price, {
    double maxDeviation = 0.05,
  }) {
    if (price.isNaN || price.isInfinite || price <= 0) return;

    // Anchor baseline equity to the active chart span's REST snapshot
    final histStore =
        Provider.of<PortfolioHistoricalsStore>(context, listen: false);
    if (_rhBaselineEquity == null && histStore.items.isNotEmpty) {
      final activeSpan = convertChartSpanFilter(chartDateSpanFilter);
      final activeSeries = histStore.items.firstWhereOrNull(
            (s) => s.span == activeSpan,
          ) ??
          histStore.items.first;
      final last = activeSeries.equityHistoricals.isNotEmpty
          ? activeSeries.equityHistoricals.last
          : null;
      _rhBaselineEquity = last?.adjustedCloseEquity ?? last?.closeEquity;
    }

    final baseline = _rhBaselinePrice[key];
    if (baseline == null) {
      _rhBaselinePrice[key] = price;
      _rhLatestTradePrice[key] = price;
      return;
    }

    // Guard against bad/stale outlier prints (> maxDeviation from session baseline)
    if ((price - baseline).abs() / baseline > maxDeviation) {
      return;
    }

    _rhLatestTradePrice[key] = price;
    // Coalesce chart repaints to at most 1 Hz during bursts
    _scheduleChartFlush();
  }

  void _scheduleChartFlush() {
    _rhChartFlushPending = true;
    if (_rhChartFlushTimer != null) return;
    _rhChartFlushTimer = Timer(const Duration(seconds: 1), () {
      _rhChartFlushTimer = null;
      if (!mounted || !_rhChartFlushPending) return;
      _rhChartFlushPending = false;
      try {
        final histStore =
            Provider.of<PortfolioHistoricalsStore>(context, listen: false);
        _recomputeLivePortfolioEquity(histStore);
      } catch (_) {}
    });
  }

  void _triggerRhBadgePulse() {
    _rhPulseActive = true;
    _rhPulseTimer?.cancel();
    _rhPulseTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted) return;
      _rhPulseActive = false;
      _rhBadgeRevision.value++;
    });
  }

  String? _formatDxLinkOptionSymbol(OptionInstrument inst) {
    return RobinhoodStreamerService.formatOptionSymbol(
      chainSymbol: inst.chainSymbol,
      expirationDate: inst.expirationDate,
      strikePrice: inst.strikePrice,
      type: inst.type,
    );
  }

  void _recomputeLivePortfolioEquity(PortfolioHistoricalsStore histStore) {
    final baseEquity = _rhBaselineEquity;
    if (baseEquity == null || baseEquity <= 0) return;

    double totalDelta = 0.0;

    // Equities (scoped to the selected account)
    final selectedAccountNumber = account?.accountNumber;
    try {
      final eqStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      for (final pos in eqStore.items) {
        if (selectedAccountNumber != null &&
            pos.accountNumber != selectedAccountNumber) {
          continue;
        }
        final sym = (pos.instrumentObj?.symbol ?? '').trim().toUpperCase();
        if (sym.isEmpty) continue;
        final key = 'EQ:$sym';
        final base = _rhBaselinePrice[key];
        final latest = _rhLatestTradePrice[key];
        if (base == null || latest == null) continue;
        totalDelta += (latest - base) * (pos.quantity ?? 0.0);
      }
    } catch (_) {}

    // Futures (using explicit contract multiplier)
    try {
      final futStore =
          Provider.of<FuturesPositionStore>(context, listen: false);
      for (final raw in futStore.items) {
        if (raw is! Map) continue;
        final contract = raw['contract'];
        if (contract is! Map) continue;
        final sym = _normalizeFuturesBaseSymbol(
          contract['symbol']?.toString() ?? '',
        );
        if (sym.isEmpty) continue;
        final key = 'FUT:$sym';
        final base = _rhBaselinePrice[key];
        final latest = _rhLatestTradePrice[key];
        if (base == null || latest == null) continue;
        final qty = double.tryParse(raw['quantity']?.toString() ?? '0') ?? 0.0;
        final mult =
            double.tryParse(contract['multiplier']?.toString() ?? '1') ?? 1.0;
        totalDelta += (latest - base) * qty * (mult > 0 ? mult : 1.0);
      }
    } catch (_) {}

    // Crypto (24/7 holdings)
    try {
      final forexStore = Provider.of<ForexHoldingStore>(context, listen: false);
      for (final holding in forexStore.items) {
        final qty = holding.quantity ?? 0.0;
        if (qty.abs() < 1e-9) continue;
        final code = holding.currencyCode.trim().toUpperCase();
        if (code.isEmpty) continue;
        final key = 'CRYPTO:$code';
        final base = _rhBaselinePrice[key];
        final latest = _rhLatestTradePrice[key];
        if (base == null || latest == null) continue;
        totalDelta += (latest - base) * qty;
      }
    } catch (_) {}

    // Options (contract multiplier, typically 100x; scoped to selected account)
    try {
      final optStore = Provider.of<OptionPositionStore>(context, listen: false);
      for (final agg in optStore.items) {
        if (selectedAccountNumber != null &&
            agg.account.isNotEmpty &&
            !agg.account.contains(selectedAccountNumber)) {
          continue;
        }
        // Only apply live deltas for single-leg option positions (multi-leg
        // spreads populate optionInstrument from legs.first only).
        if (agg.legs.length != 1) continue;
        final inst = agg.optionInstrument;
        if (inst == null) continue;
        final dxSym = _formatDxLinkOptionSymbol(inst);
        if (dxSym == null) continue;
        final key = 'OPT:$dxSym';
        final base = _rhBaselinePrice[key];
        final latest = _rhLatestTradePrice[key];
        if (base == null || latest == null) continue;
        final mult = agg.tradeValueMultiplier ?? 100.0;
        final sign = agg.direction == 'credit' ? -1.0 : 1.0;
        final qty = (agg.quantity ?? 0.0) * sign;
        totalDelta += (latest - base) * qty * mult;
      }
    } catch (_) {}

    _rhLastLiveDelta = totalDelta;
    histStore.setLiveEquityValue(baseEquity + totalDelta);
    _rhBadgeRevision.value++;
  }

  String _normalizeFuturesBaseSymbol(String symbol) {
    final upper = symbol.trim().toUpperCase();
    final colonIndex = upper.indexOf(':');
    return colonIndex == -1 ? upper : upper.substring(0, colonIndex);
  }

  void _resetRobinhoodLiveBaseline({double? anchorEquity}) {
    _rhBaselineEquity =
        (anchorEquity != null && anchorEquity > 0) ? anchorEquity : null;
    _rhLastLiveDelta = 0.0;
    _rhBaselinePrice.clear();
    _rhLatestTradePrice.clear();
  }

  void _stopRobinhoodStreamer() {
    _rhStreamerStateSub?.cancel();
    _rhStreamerStateSub = null;
    _rhEquityTickSub?.cancel();
    _rhEquityTickSub = null;
    _rhOptionTickSub?.cancel();
    _rhOptionTickSub = null;
    _rhFuturesTickSub?.cancel();
    _rhFuturesTickSub = null;
    _rhCryptoTickSub?.cancel();
    _rhCryptoTickSub = null;
    _rhCandleSub?.cancel();
    _rhCandleSub = null;
    _schwabStateSub?.cancel();
    _schwabStateSub = null;
    _schwabEquityTickSub?.cancel();
    _schwabEquityTickSub = null;
    _rhPulseTimer?.cancel();
    _rhPulseTimer = null;
    _rhChartFlushTimer?.cancel();
    _rhChartFlushTimer = null;
    _rhChartFlushPending = false;
    _rhStreamer?.dispose();
    _rhStreamer = null;
    _rhOwnedEquitySymbols.clear();
    _resetRobinhoodLiveBaseline();
  }

  Widget _buildRobinhoodStreamBadge(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: _rhBadgeRevision,
      builder: (context, _, __) {
        final showBalances = Provider.of<AccountStore>(context).showBalances;
        final deltaText = showBalances && _rhLastLiveDelta.abs() >= 0.005
            ? ', Δ ${_rhLastLiveDelta >= 0 ? '+' : '-'}\$${_rhLastLiveDelta.abs().toStringAsFixed(2)}'
            : '';
        final (Color color, String label) = switch (_rhStreamerState) {
          RobinhoodStreamerState.connected => (
              Colors.green,
              _rhLiveTickCount > 0
                  ? 'Live (${_connectedRefreshInterval.inSeconds}s sync) • $_rhLiveTickCount ticks ($_rhTradeTickCount trades${_rhLastTickSymbol != null ? ', last $_rhLastTickSymbol' : ''}$deltaText)'
                  : 'Live (${_connectedRefreshInterval.inSeconds}s sync)',
            ),
          RobinhoodStreamerState.connecting ||
          RobinhoodStreamerState.authenticating ||
          RobinhoodStreamerState.reconnecting =>
            (Colors.amber, 'Connecting…'),
          RobinhoodStreamerState.paused => (
              Colors.grey,
              widget.brokerageUser?.refreshEnabled == false
                  ? 'Off (Refresh Market Data disabled)'
                  : 'Paused',
            ),
          RobinhoodStreamerState.error ||
          RobinhoodStreamerState.disconnected =>
            (
              Colors.grey,
              'REST (${_fallbackRefreshInterval.inSeconds}s fallback)'
            ),
        };
        return Semantics(
          label: 'Market data feed status: $label',
          button: true,
          child: Tooltip(
            message: label,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                HapticFeedback.selectionClick();
                _showStreamStatusSheet(context);
              },
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: AnimatedScale(
                  scale: _rhPulseActive ? 1.35 : 1.0,
                  duration: const Duration(milliseconds: 120),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: color.withValues(
                              alpha: _rhPulseActive ? 0.75 : 0.45),
                          blurRadius: _rhPulseActive ? 7 : 4,
                          spreadRadius: _rhPulseActive ? 2 : 1,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _formatRelativeAge(DateTime? timestamp) {
    if (timestamp == null) return '—';
    final seconds = DateTime.now().difference(timestamp).inSeconds;
    if (seconds < 0) return 'now';
    if (seconds < 60) return '${seconds}s ago';
    final minutes = seconds ~/ 60;
    if (minutes < 60) return '${minutes}m ago';
    return '${minutes ~/ 60}h ago';
  }

  void _showStreamStatusSheet(BuildContext context) {
    final streamer = _rhStreamer ?? RobinhoodStreamerService.activeInstance;
    final showBalances =
        Provider.of<AccountStore>(context, listen: false).showBalances;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => _StreamStatusSheet(
        streamer: streamer,
        getState: () => _rhStreamerState,
        getLiveDelta: () => _rhLastLiveDelta,
        refreshEnabled: widget.brokerageUser?.refreshEnabled ?? false,
        connectedRefreshSeconds: _connectedRefreshInterval.inSeconds,
        fallbackRefreshSeconds: _fallbackRefreshInterval.inSeconds,
        showBalances: showBalances,
        formatRelativeAge: _formatRelativeAge,
      ),
    );
  }

  /*
  void _generateCsvFile() async {
    File file = await OptionAggregatePosition.generateCsv(optionPositions);

    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text("Downloaded ${file.path.split('/').last}"),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              OpenFile.open(file.path, type: 'text/csv');
            },
          )));
  }
  */
}

class _StreamStatusSheet extends StatefulWidget {
  final RobinhoodStreamerService? streamer;
  final RobinhoodStreamerState Function() getState;
  final double Function() getLiveDelta;
  final bool refreshEnabled;
  final int connectedRefreshSeconds;
  final int fallbackRefreshSeconds;
  final bool showBalances;
  final String Function(DateTime?) formatRelativeAge;

  const _StreamStatusSheet({
    required this.streamer,
    required this.getState,
    required this.getLiveDelta,
    required this.refreshEnabled,
    required this.connectedRefreshSeconds,
    required this.fallbackRefreshSeconds,
    required this.showBalances,
    required this.formatRelativeAge,
  });

  @override
  State<_StreamStatusSheet> createState() => _StreamStatusSheetState();
}

class _StreamStatusSheetState extends State<_StreamStatusSheet> {
  Timer? _tickTimer;

  @override
  void initState() {
    super.initState();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final streamer = widget.streamer ?? RobinhoodStreamerService.activeInstance;
    final state = widget.getState();
    final liveDelta = widget.getLiveDelta();
    final isExtendedHours =
        !MarketHours.isMarketOpen(includeExtendedHours: false);
    final stats = streamer?.feedStats ?? const {};
    final lastError = streamer?.lastServerError;
    final stateColor = switch (state) {
      RobinhoodStreamerState.connected => Colors.green,
      RobinhoodStreamerState.connecting ||
      RobinhoodStreamerState.authenticating ||
      RobinhoodStreamerState.reconnecting =>
        Colors.amber,
      _ => Colors.grey,
    };
    final stateLabel = switch (state) {
      RobinhoodStreamerState.connected =>
        'Live · ${widget.connectedRefreshSeconds}s REST sync',
      RobinhoodStreamerState.connecting ||
      RobinhoodStreamerState.authenticating ||
      RobinhoodStreamerState.reconnecting =>
        'Connecting…',
      RobinhoodStreamerState.paused => !widget.refreshEnabled
          ? 'Off (Refresh Market Data disabled)'
          : 'Paused',
      _ => 'REST fallback (${widget.fallbackRefreshSeconds}s)',
    };

    Widget buildRow(String title, String bucketKey, {String? note}) {
      final s = stats[bucketKey] ?? const RobinhoodStreamFeedStats();
      final ageSec = s.lastTickAt == null
          ? null
          : DateTime.now().difference(s.lastTickAt!).inSeconds;
      final dotColor = s.ticks == 0
          ? Colors.grey.shade400
          : (ageSec != null && ageSec <= 15 ? Colors.green : Colors.amber);
      final subtitle = s.ticks == 0
          ? 'No events received'
          : '${s.trades} trades · ${s.ticks} ticks${s.lastSymbol != null ? ' · ${s.lastSymbol}' : ''}';
      return ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: dotColor,
            shape: BoxShape.circle,
          ),
        ),
        title: Row(
          children: [
            Text(title, style: theme.textTheme.bodyMedium),
            if (note != null) ...[
              const SizedBox(width: 6),
              Text(
                note,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Text(
          widget.formatRelativeAge(s.lastTickAt),
          style: theme.textTheme.labelSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: stateColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Market Data Feed',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (widget.showBalances && liveDelta.abs() >= 0.005)
                  Text(
                    'Δ ${liveDelta >= 0 ? '+' : '-'}\$${liveDelta.abs().toStringAsFixed(2)}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: liveDelta >= 0 ? Colors.green : Colors.red,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '$stateLabel  •  ${isExtendedHours ? 'Extended / Overnight (TradeETH)' : 'Regular Hours (Trade)'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const Divider(height: 20),
            buildRow(
              'Stocks & ETFs',
              isExtendedHours ? 'equityEth' : 'equity',
              note: isExtendedHours ? 'TradeETH' : 'Trade',
            ),
            buildRow('Options', 'option'),
            buildRow('Futures', 'futures'),
            buildRow('Crypto', 'crypto', note: '24/7'),
            if (lastError != null && lastError.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Last server warning: $lastError',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
