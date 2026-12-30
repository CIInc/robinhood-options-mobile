import 'dart:async';
import 'dart:math' as math;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:collection/collection.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/extensions.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/model/chart_selection_store.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/generative_provider.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_event.dart';
import 'package:robinhood_options_mobile/model/option_order_store.dart';
import 'package:robinhood_options_mobile/model/combo_order.dart';
import 'package:robinhood_options_mobile/model/combo_order_store.dart';
import 'package:robinhood_options_mobile/widgets/combo_orders_widget.dart';
import 'package:robinhood_options_mobile/widgets/combo_order_widget.dart';
import 'package:robinhood_options_mobile/widgets/pairs_screener_page.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/split.dart' as model;
import 'package:robinhood_options_mobile/widgets/asset_detail_sliver_app_bar.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/pairs_trading_service.dart';
import 'package:robinhood_options_mobile/services/robinhood_streamer_service.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';
import 'package:robinhood_options_mobile/widgets/ad_banner_widget.dart';
import 'package:robinhood_options_mobile/widgets/chat_widget.dart';
import 'package:robinhood_options_mobile/widgets/disclaimer_widget.dart';
import 'package:robinhood_options_mobile/widgets/income_transactions_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_chart_widget.dart';
/* import 'package:robinhood_options_mobile/model/institutional_ownership.dart';
import 'package:robinhood_options_mobile/widgets/institutional_ownership_widget.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart'; */
import 'package:robinhood_options_mobile/widgets/option_chain_widget.dart';
import 'package:robinhood_options_mobile/widgets/list_widget.dart';
import 'package:robinhood_options_mobile/widgets/option_order_widget.dart';
import 'package:robinhood_options_mobile/widgets/option_positions_widget.dart';
import 'package:robinhood_options_mobile/widgets/corporate_actions_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_note_widget.dart';
import 'package:robinhood_options_mobile/widgets/options_flow_widget.dart';
import 'package:robinhood_options_mobile/widgets/gamma_exposure_widget.dart';
import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';
import 'package:robinhood_options_mobile/services/earnings_move_analyzer.dart';
import 'package:robinhood_options_mobile/widgets/earnings_implied_move_card.dart';
import 'package:robinhood_options_mobile/widgets/earnings_iv_crush_widget.dart';
import 'package:robinhood_options_mobile/widgets/volatility_cone_widget.dart';
import 'package:robinhood_options_mobile/widgets/iv_surface_3d_widget.dart';
import 'package:robinhood_options_mobile/widgets/delta_neutral_builder_widget.dart';
import 'package:robinhood_options_mobile/widgets/pnl_badge.dart';
import 'package:robinhood_options_mobile/widgets/position_order_widget.dart';
import 'package:robinhood_options_mobile/widgets/price_targets_widget.dart';
import 'package:robinhood_options_mobile/widgets/devils_advocate_widget.dart';
import 'package:robinhood_options_mobile/widgets/unified_conviction_widget.dart';
import 'package:robinhood_options_mobile/widgets/short_interest_widget.dart';
import 'package:robinhood_options_mobile/widgets/retail_order_flow_widget.dart';
import 'package:robinhood_options_mobile/widgets/insider_activity_widget.dart';
import 'package:robinhood_options_mobile/widgets/hedge_fund_activity_widget.dart';
import 'package:robinhood_options_mobile/widgets/sec_disclosures_widget.dart';
import 'package:robinhood_options_mobile/widgets/congress_trading_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/research_section_slivers.dart';
import 'package:robinhood_options_mobile/widgets/trade_signal_notification_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/strategy_builder_widget.dart';
import 'package:robinhood_options_mobile/widgets/trade_instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/news_intelligence_widget.dart';
import 'package:robinhood_options_mobile/model/instrument_buying_power.dart';
import 'package:robinhood_options_mobile/widgets/instrument_buying_power_widget.dart';
import 'package:robinhood_options_mobile/model/instrument_historical_position.dart';
import 'package:robinhood_options_mobile/widgets/instrument_historical_positions_widget.dart';
import 'package:url_launcher/url_launcher.dart';
//import 'package:charts_flutter/flutter.dart' as charts;

import 'package:robinhood_options_mobile/model/fundamentals.dart';
import 'package:robinhood_options_mobile/widgets/indicator_documentation_widget.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/watchlist.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/services/robinhood_service.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/trade_signals_provider.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/widgets/agentic_trading_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/auto_trade_status_badge_widget.dart';
import 'package:robinhood_options_mobile/widgets/instrument_alerts_widget.dart';
import 'package:robinhood_options_mobile/widgets/backtesting_widget.dart';
import 'package:robinhood_options_mobile/widgets/event_study_widget.dart';
import 'package:share_plus/share_plus.dart';

import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
/* import 'package:robinhood_options_mobile/model/esg_score.dart';
import 'package:robinhood_options_mobile/services/esg_service.dart'; */

class InstrumentWidget extends StatefulWidget {
  const InstrumentWidget(
      this.brokerageUser,
      this.service,
      //this.account,
      this.instrument,
      {super.key,
      required this.analytics,
      required this.observer,
      required this.generativeService,
      required this.user,
      required this.userDocRef,
      this.heroTag,
      this.scrollToTradeSignal = false,
      this.initialIsPaperTrade = false,
      this.initialCategory = 'Overview'});

  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final BrokerageUser brokerageUser;
  final IBrokerageService service;
  final GenerativeService generativeService;
  final User? user;
  final DocumentReference<User>? userDocRef;
  //final Account account;
  final Instrument instrument;
  final String? heroTag;
  final bool scrollToTradeSignal;
  final bool initialIsPaperTrade;
  final String initialCategory;

  @override
  State<InstrumentWidget> createState() => _InstrumentWidgetState();
}

class InstrumentCategory {
  final String key;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String? badge;
  final Color? badgeColor;
  final Color? badgeTextColor;

  const InstrumentCategory({
    required this.key,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badge,
    this.badgeColor,
    this.badgeTextColor,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InstrumentCategory &&
          runtimeType == other.runtimeType &&
          key == other.key &&
          label == other.label &&
          badge == other.badge &&
          badgeColor == other.badgeColor &&
          badgeTextColor == other.badgeTextColor;

  @override
  int get hashCode =>
      key.hashCode ^
      label.hashCode ^
      badge.hashCode ^
      badgeColor.hashCode ^
      badgeTextColor.hashCode;
}

class InstrumentCategoryHeaderDelegate extends SliverPersistentHeaderDelegate {
  final String selectedCategory;
  final ValueChanged<String> onCategorySelected;
  final List<InstrumentCategory> categories;
  final ScrollController? categoryScrollController;

  InstrumentCategoryHeaderDelegate({
    required this.selectedCategory,
    required this.onCategorySelected,
    required this.categories,
    this.categoryScrollController,
  });

  @override
  double get minExtent => 48.0;

  @override
  double get maxExtent => 48.0;

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: theme.colorScheme.surface,
      elevation: overlapsContent ? 2.0 : 0.0,
      shadowColor: theme.colorScheme.shadow.withValues(alpha: 0.15),
      child: Container(
        height: 48.0,
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            bottom: BorderSide(
              color: overlapsContent
                  ? theme.colorScheme.outlineVariant.withValues(alpha: 0.6)
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.25),
              width: 1.0,
            ),
          ),
        ),
        child: ListView.separated(
          controller: categoryScrollController,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 6.0),
          itemCount: categories.length,
          separatorBuilder: (context, index) => const SizedBox(width: 8.0),
          itemBuilder: (context, index) {
            final cat = categories[index];
            final isSelected = cat.key == selectedCategory;
            return FilterChip(
              showCheckmark: false,
              avatar: Icon(
                isSelected ? cat.selectedIcon : cat.icon,
                size: 15,
                color: isSelected
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurfaceVariant,
              ),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    cat.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                      color: isSelected
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (cat.badge != null) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 5.0, vertical: 1.0),
                      decoration: BoxDecoration(
                        color: cat.badgeColor ??
                            (isSelected
                                ? theme.colorScheme.primary
                                    .withValues(alpha: 0.2)
                                : theme.colorScheme.surfaceContainerHighest),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        cat.badge!,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: cat.badgeTextColor ??
                              (isSelected
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              selected: isSelected,
              selectedColor: theme.colorScheme.primaryContainer,
              backgroundColor: isDark
                  ? theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.45)
                  : theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.55),
              side: BorderSide(
                color: isSelected
                    ? theme.colorScheme.primary.withValues(alpha: 0.3)
                    : theme.colorScheme.outlineVariant.withValues(alpha: 0.2),
                width: 1,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onSelected: (_) => onCategorySelected(cat.key),
            );
          },
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant InstrumentCategoryHeaderDelegate oldDelegate) {
    return oldDelegate.selectedCategory != selectedCategory ||
        oldDelegate.categoryScrollController != categoryScrollController ||
        !listEquals(oldDelegate.categories, categories);
  }
}

class _InstrumentWidgetState extends State<InstrumentWidget> {
  /* Future<ESGScore?>? _esgFuture;
  final ESGService _esgService = ESGService(); */
  /* Future<InstitutionalOwnership?>? _institutionalOwnershipFuture;
  final YahooService _yahooService = YahooService(); */

  // ... existing state variables ...
  final FirestoreService _firestoreService = FirestoreService();
  EarningsMoveAnalysis? _earningsMoveAnalysis;
  String? _earningsMoveSymbol;

  void _maybeLoadEarningsMoveAnalysis(Instrument instrument) {
    if (_earningsMoveSymbol == instrument.symbol) return;
    _earningsMoveSymbol = instrument.symbol;
    final spot = instrument.quoteObj?.lastTradePrice ?? 0.0;
    if (spot <= 0) return;

    EarningsMoveAnalyzer.fetchAndAnalyze(
      symbol: instrument.symbol,
      spotPrice: spot,
      service: widget.service,
      brokerageUser: widget.brokerageUser,
      instrument: instrument,
      rawEarnings: instrument.earningsObj,
      historicalBars: instrument.instrumentHistoricalsObj?.historicals,
      optionsChains: instrument.optionChainObj != null
          ? [instrument.optionChainObj!.toJson()]
          : null,
    ).then((analysis) {
      if (!mounted) return;
      setState(() {
        _earningsMoveAnalysis = analysis;
      });
    });
  }

  static const _workingStates = {
    'confirmed',
    'queued',
    'unconfirmed',
    'working',
    'pending',
    'received',
    'partially_filled',
  };

  bool _isOrderWorking(String? state, dynamic cancel) {
    if (state == null) return cancel != null;
    final s = state.toLowerCase();
    if (s == 'filled' ||
        s == 'cancelled' ||
        s == 'canceled' ||
        s == 'rejected' ||
        s == 'failed') {
      return false;
    }
    return _workingStates.contains(s) || cancel != null;
  }

  Future<Quote?>? futureQuote;
  Future<Fundamentals?>? futureFundamentals;
  Future<InstrumentHistoricals>? futureHistoricals;
  Future<InstrumentHistoricals>? futureRsiHistoricals;
  Future<List<dynamic>>? futureNews;
  Future<List<dynamic>>? futureLists;
  Future<List<dynamic>>? futureDividends;
  Future<dynamic>? futureRatings;
  Future<dynamic>? futureRatingsOverview;
  Future<dynamic>? futureEarnings;
  Future<List<dynamic>>? futureSimilar;
  Future<List<dynamic>>? futureSplits;
  Future<List<InstrumentOrder>>? futureInstrumentOrders;
  Future<List<OptionOrder>>? futureOptionOrders;
  Future<List<OptionEvent>>? futureOptionEvents;
  Future<dynamic>? futureEtp;

  ChartDateSpan chartDateSpanFilter = ChartDateSpan.day;
  Bounds chartBoundsFilter = Bounds.t24_7;

  List<String> optionFilters = <String>[];
  List<String> positionFilters = <String>[];
  List<bool> hasQuantityFilters = [true, false];

  final List<String> orderFilters = <String>["confirmed", "filled", "queued"];

  double optionOrdersPremiumBalance = 0;
  double positionOrdersBalance = 0;
  // Controls whether all similar instruments are shown or only the first 5.
  final ValueNotifier<bool> _showAllSimilarNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _showAllPositionOrdersNotifier =
      ValueNotifier(false);
  final ValueNotifier<bool> _showAllOptionOrdersNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _showAllNewsNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _showAllEarningsNotifier = ValueNotifier(false);
  // Controls visibility of AI reasoning details in trade signals
  final ValueNotifier<bool> _showAIReasoningNotifier =
      ValueNotifier<bool>(false);
  // Controls visibility of technical indicators details
  final ValueNotifier<bool> _showTechnicalDetailsNotifier =
      ValueNotifier(false);
  // Controls visibility of expanded metadata
  final ValueNotifier<Set<String>> _expandedIndicatorsNotifier =
      ValueNotifier({});
  final ValueNotifier<bool> _showAllListsNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _isGeneratingSignalNotifier = ValueNotifier(false);
  final ValueNotifier<bool> _isAssessingRiskNotifier = ValueNotifier(false);
  InstrumentBuyingPower? _instrumentBuyingPower;
  InstrumentTradeWarnings? _instrumentWarnings;

  Timer? refreshTriggerTime;
  StreamSubscription<RobinhoodEquityQuoteUpdate>? _rhEquityTickSub;
  final GlobalKey tradeSignalKey = GlobalKey();
  final GlobalKey _shareButtonKey = GlobalKey();
  final GlobalKey _categoryHeaderKey = GlobalKey();

  final ScrollController _scrollController = ScrollController();
  final ScrollController _categoryChipsScrollController = ScrollController();

  late String _selectedCategory;
  ResearchSubTab _selectedResearchTab = ResearchSubTab.aiSummary;
  final Set<String> _expandedResearchKeys = <String>{};

  List<InstrumentCategory> _buildCategories(
    BuildContext context,
    Instrument instrument,
    TradeSignalsProvider? tradeSignalsProvider,
  ) {
    // 1. Signal badge (e.g. BUY, SELL, HOLD)
    String? signalBadge;
    Color? signalBadgeColor;
    Color? signalBadgeTextColor;
    final signalType =
        tradeSignalsProvider?.tradeSignal?['signal']?.toString().toUpperCase();
    if (signalType != null && signalType.isNotEmpty) {
      signalBadge = signalType;
      if (signalType.contains('BUY')) {
        signalBadgeColor = Colors.green.withValues(alpha: 0.18);
        signalBadgeTextColor = Colors.green.shade700;
      } else if (signalType.contains('SELL')) {
        signalBadgeColor = Colors.red.withValues(alpha: 0.18);
        signalBadgeTextColor = Colors.red.shade700;
      } else {
        signalBadgeColor = Colors.amber.withValues(alpha: 0.18);
        signalBadgeTextColor = Colors.amber.shade900;
      }
    }

    // 2. Overview and Activity badges (holding and order counts)
    String? overviewBadge;
    String? activityBadge;
    Color? overviewBadgeColor;
    Color? overviewBadgeTextColor;
    final isPaper = widget.brokerageUser.source == BrokerageSource.paper;
    var holdingsCount = 0;
    int orderCount = 0;
    int workingCount = 0;

    if (isPaper) {
      final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
      holdingsCount = paperStore.positions
              .where((e) => e.instrument == instrument.url)
              .length +
          paperStore.optionPositions
              .where((e) => e.symbol == instrument.symbol)
              .length;
      final stockOrders = paperStore.getStockOrders(symbol: instrument.symbol);
      final optOrders = paperStore.getOptionOrders(symbol: instrument.symbol);
      orderCount = stockOrders.length + optOrders.length;
      workingCount = stockOrders
              .where((o) => _isOrderWorking(o.state, o.cancel))
              .length +
          optOrders.where((o) => _isOrderWorking(o.state, o.cancelUrl)).length;
    } else {
      final stockStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optStore = Provider.of<OptionPositionStore>(context, listen: false);
      final comboStore = Provider.of<ComboOrderStore>(context, listen: false);
      holdingsCount =
          stockStore.items.where((e) => e.instrument == instrument.url).length +
              optStore.items.where((e) => e.symbol == instrument.symbol).length;
      final comboCount = comboStore.items
          .where((order) =>
              order.primarySymbol.toUpperCase() ==
                  instrument.symbol.toUpperCase() ||
              order.legs.any((l) =>
                  l.symbol != null &&
                  l.symbol!.toUpperCase() == instrument.symbol.toUpperCase()))
          .length;
      orderCount = (instrument.positionOrders?.length ?? 0) +
          (instrument.optionOrders?.length ?? 0) +
          comboCount;
      final workingStock = (instrument.positionOrders ?? [])
          .where((o) => _isOrderWorking(o.state, o.cancel))
          .length;
      final workingOpt = (instrument.optionOrders ?? [])
          .where((o) => _isOrderWorking(o.state, o.cancelUrl))
          .length;
      final workingCombo = comboStore.items
          .where((order) =>
              (order.primarySymbol.toUpperCase() ==
                      instrument.symbol.toUpperCase() ||
                  order.legs.any((l) =>
                      l.symbol != null &&
                      l.symbol!.toUpperCase() ==
                          instrument.symbol.toUpperCase())) &&
              order.isOpen)
          .length;
      workingCount = workingStock + workingOpt + workingCombo;
    }

    if (holdingsCount > 0) {
      overviewBadge = '$holdingsCount';
      overviewBadgeColor =
          Theme.of(context).colorScheme.primary.withValues(alpha: 0.18);
      overviewBadgeTextColor = Theme.of(context).colorScheme.primary;
    } else if (workingCount > 0) {
      overviewBadge = '$workingCount';
      overviewBadgeColor =
          Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.18);
      overviewBadgeTextColor = Theme.of(context).colorScheme.tertiary;
    }
    if (orderCount > 0) {
      activityBadge = '$orderCount';
    }

    // 3. News badge
    String? newsBadge;
    if (instrument.newsObj != null && instrument.newsObj!.isNotEmpty) {
      newsBadge = '${instrument.newsObj!.length}';
    }

    return [
      InstrumentCategory(
        key: 'Overview',
        label: 'Overview',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        badge: overviewBadge,
        badgeColor: overviewBadgeColor,
        badgeTextColor: overviewBadgeTextColor,
      ),
      InstrumentCategory(
        key: 'Signals',
        label: 'Signals',
        icon: Icons.bolt_outlined,
        selectedIcon: Icons.bolt,
        badge: signalBadge,
        badgeColor: signalBadgeColor,
        badgeTextColor: signalBadgeTextColor,
      ),
      const InstrumentCategory(
        key: 'Financials',
        label: 'Financials',
        icon: Icons.account_balance_outlined,
        selectedIcon: Icons.account_balance,
      ),
      const InstrumentCategory(
        key: 'Research',
        label: 'Research',
        icon: Icons.psychology_outlined,
        selectedIcon: Icons.psychology,
      ),
      InstrumentCategory(
        key: 'Activity',
        label: 'Activity',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long,
        badge: activityBadge,
      ),
      InstrumentCategory(
        key: 'News',
        label: 'News & Notes',
        icon: Icons.newspaper_outlined,
        selectedIcon: Icons.newspaper,
        badge: newsBadge,
      ),
      const InstrumentCategory(
        key: 'All',
        label: 'All',
        icon: Icons.view_agenda_outlined,
        selectedIcon: Icons.view_agenda,
      ),
    ];
  }

  _InstrumentWidgetState();

  void _updateBalances() {
    var instrument = widget.instrument;
    final isPaper = widget.brokerageUser.source == BrokerageSource.paper;

    var positionOrders = instrument.positionOrders ?? [];
    if (isPaper) {
      final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
      positionOrders = paperStore.getStockOrders(symbol: instrument.symbol);
    }

    positionOrdersBalance = positionOrders.isNotEmpty
        ? positionOrders
            .map((e) =>
                (e.averagePrice != null ? e.averagePrice! * e.quantity! : 0.0) *
                (e.side == "buy" ? 1 : -1))
            .reduce((a, b) => a + b)
        : 0.0;

    var optionOrders = instrument.optionOrders ?? [];
    if (isPaper) {
      final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
      optionOrders = paperStore.getOptionOrders(symbol: instrument.symbol);
    }

    optionOrdersPremiumBalance = optionOrders.isNotEmpty
        ? optionOrders
            .map((e) =>
                (e.processedPremium != null ? e.processedPremium! : 0) *
                (e.direction == "credit" ? 1 : -1))
            .reduce((a, b) => a + b) as double
        : 0;
  }

  void _loadData() {
    var instrument = widget.instrument;
    var user = widget.brokerageUser;

    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final accountNumber = accountStore.items.isNotEmpty
        ? accountStore.items[0].accountNumber
        : 'default_account';

    widget.service
        .getInstrumentBuyingPower(user, accountNumber, instrument.id)
        .then((bp) {
      if (mounted && bp != null) {
        setState(() {
          _instrumentBuyingPower = InstrumentBuyingPower.fromJson(
              instrument.id, bp,
              defaultAccount: accountNumber);
        });
      }
    }).catchError((e) {
      debugPrint('Error fetching instrument buying power: $e');
    });

    widget.service.getInstrumentWarnings(user, instrument.id).then((warn) {
      if (mounted && warn != null) {
        setState(() {
          _instrumentWarnings =
              InstrumentTradeWarnings.fromJson(instrument.id, warn);
        });
      }
    }).catchError((e) {
      debugPrint('Error fetching instrument warnings: $e');
    });

    // _esgFuture = _esgService.getESGScore(instrument.symbol);
    // _institutionalOwnershipFuture =
    //     _yahooService.getInstitutionalOwnership(instrument.symbol);

    final isPaper = user.source == BrokerageSource.paper;
    final paperStore =
        isPaper ? Provider.of<PaperTradingStore>(context, listen: false) : null;

    var optionOrderStore =
        Provider.of<OptionOrderStore>(context, listen: false);

    if (isPaper && paperStore != null) {
      futureOptionOrders =
          Future.value(paperStore.getOptionOrders(symbol: instrument.symbol));
    } else {
      var optionOrders = optionOrderStore.items
          .where((element) => element.chainSymbol == widget.instrument.symbol)
          .toList();
      if (optionOrders.isNotEmpty) {
        futureOptionOrders = Future.value(optionOrders);
      } else if (widget.instrument.tradeableChainId != null) {
        futureOptionOrders = widget.service.getOptionOrders(
            widget.brokerageUser,
            optionOrderStore,
            widget.instrument.tradeableChainId!);
      } else {
        futureOptionOrders = Future.value([]);
      }
    }
    futureOptionOrders?.then((value) {
      if (mounted) {
        setState(() {
          instrument.optionOrders = value;
          _updateBalances();
        });
      }
    });

    var stockPositionOrderStore =
        Provider.of<InstrumentOrderStore>(context, listen: false);

    if (isPaper && paperStore != null) {
      futureInstrumentOrders = paperStore
          .loadOrdersForSymbol(instrument.symbol)
          .then((_) => paperStore.getStockOrders(symbol: instrument.symbol));
    } else {
      var positionOrders = stockPositionOrderStore.items
          .where((element) => element.instrumentId == widget.instrument.id)
          .toList();
      if (positionOrders.isNotEmpty) {
        futureInstrumentOrders = Future.value(positionOrders);
      } else {
        futureInstrumentOrders = widget.service.getInstrumentOrders(
            widget.brokerageUser,
            stockPositionOrderStore,
            [widget.instrument.url]);
      }
    }
    futureInstrumentOrders?.then((value) {
      if (mounted) {
        setState(() {
          instrument.positionOrders = value;
          _updateBalances();
        });
      }
    });

    if (widget.instrument.logoUrl == null &&
        RobinhoodService.logoUrls.containsKey(widget.instrument.symbol) &&
        auth.currentUser != null) {
      widget.instrument.logoUrl =
          RobinhoodService.logoUrls[widget.instrument.symbol];
      _firestoreService.upsertInstrument(widget.instrument);
    }

    //if (instrument.quoteObj == null) {
    futureQuote = widget.service.getQuote(user,
        Provider.of<QuoteStore>(context, listen: false), instrument.symbol);
    futureQuote?.then((value) {
      if (mounted) {
        setState(() {
          instrument.quoteObj = value;
        });
      }
    });
    //}

    if (instrument.fundamentalsObj == null) {
      futureFundamentals = widget.service.getFundamentals(user, instrument);
      futureFundamentals?.then((value) {
        if (mounted) {
          setState(() {
            instrument.fundamentalsObj = value;
          });
        }
      });
    }

    futureNews = widget.service.getNews(user, instrument.symbol);
    futureNews?.then((value) {
      if (mounted) {
        setState(() {
          instrument.newsObj = value;
        });
      }
    });

    futureLists = widget.service.getLists(user, instrument.id);
    futureLists?.then((value) {
      if (mounted) {
        setState(() {
          instrument.listsObj = value;
        });
      }
    });

    futureDividends = widget.service.getDividends(
        user,
        Provider.of<DividendStore>(context, listen: false),
        Provider.of<InstrumentStore>(context, listen: false),
        instrumentId: instrument.id);
    futureDividends?.then((value) {
      if (mounted) {
        setState(() {
          instrument.dividendsObj = value;
        });
      }
    });

    futureRatings = widget.service.getRatings(user, instrument.id);
    futureRatings?.then((value) {
      if (mounted) {
        setState(() {
          instrument.ratingsObj = value;
        });
      }
    });

    futureRatingsOverview =
        widget.service.getRatingsOverview(user, instrument.id);
    futureRatingsOverview?.then((value) {
      if (mounted) {
        setState(() {
          instrument.ratingsOverviewObj = value;
        });
      }
    });

    futureOptionEvents = widget.service
        .getOptionEventsByInstrumentUrl(widget.brokerageUser, instrument.url);
    futureOptionEvents?.then((value) {
      if (mounted) {
        setState(() {
          instrument.optionEvents = value;
        });
      }
    });

    futureEarnings = widget.service.getEarnings(user, instrument.id);
    futureEarnings?.then((value) {
      if (mounted) {
        setState(() {
          instrument.earningsObj = value;
        });
      }
    });

    futureSimilar = widget.service.getSimilar(user, instrument.id);
    futureSimilar?.then((value) {
      if (mounted) {
        setState(() {
          instrument.similarObj = value;
        });
      }
    });

    futureSplits = widget.service.getSplits(user, instrument);
    futureSplits?.then((value) {
      if (mounted) {
        setState(() {
          instrument.splitsObj = value;
        });
      }
    });

    futureHistoricals = widget.service.getInstrumentHistoricals(
        user,
        Provider.of<InstrumentHistoricalsStore>(context, listen: false),
        instrument.symbol,
        chartBoundsFilter: chartBoundsFilter,
        chartDateSpanFilter: chartDateSpanFilter);
    futureHistoricals?.then((value) {
      if (mounted) {
        setState(() {
          instrument.instrumentHistoricalsObj = value;
        });
      }
    });

    if (instrument.type == 'etp' && widget.service is RobinhoodService) {
      futureEtp =
          (widget.service as RobinhoodService).getEtpDetails(user, instrument);
      futureEtp?.then((value) {
        if (mounted) {
          setState(() {
            instrument.etpDetails = value;
            if (auth.currentUser != null) {
              _firestoreService.upsertInstrument(instrument);
            }
          });
        }
      });
    }
  }

  void _onFeatureAccessChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    FeatureAccessService.instance.addListener(_onFeatureAccessChanged);

    _selectedCategory =
        widget.scrollToTradeSignal ? 'Signals' : widget.initialCategory;

    if (widget.scrollToTradeSignal) {
      _showTechnicalDetailsNotifier.value = true;
    }

    if (widget.scrollToTradeSignal) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        // Add a small delay to ensure the widget is fully built and expanded
        await Future.delayed(const Duration(milliseconds: 300));
        if (tradeSignalKey.currentContext != null) {
          Scrollable.ensureVisible(tradeSignalKey.currentContext!,
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeInOut,
              alignment: 0.0);
        }
      });
    }

    _loadData();

    _startRefreshTimer();

    widget.analytics.logScreenView(
      screenName: 'Instrument/${widget.instrument.symbol}',
    );
    Provider.of<TradeSignalsProvider>(context, listen: false)
        .fetchTradeSignal(widget.instrument.symbol);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final categories = _getCategories();
      _scrollCategoryChipsIntoView(_selectedCategory, categories);
    });
  }

  List<InstrumentCategory> _getCategories() {
    TradeSignalsProvider? tradeSignalsProvider;
    try {
      tradeSignalsProvider =
          Provider.of<TradeSignalsProvider>(context, listen: false);
    } catch (_) {}
    return _buildCategories(context, widget.instrument, tradeSignalsProvider);
  }

  void _scrollCategoryChipsIntoView(
      String category, List<InstrumentCategory> categories) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_categoryChipsScrollController.hasClients) return;
      final index = categories.indexWhere((c) => c.key == category);
      if (index == -1) return;
      final screenWidth = MediaQuery.of(context).size.width;
      const estimatedChipWidth = 105.0;
      final chipCenter =
          (index * estimatedChipWidth) + (estimatedChipWidth / 2) + 16.0;
      final targetScroll = math.max(0.0, chipCenter - (screenWidth / 2));
      final maxScroll = _categoryChipsScrollController.position.maxScrollExtent;
      _categoryChipsScrollController.animateTo(
        targetScroll.clamp(0.0, maxScroll),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    });
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOutCubic,
    );
  }

  void _onCategorySelected(String category) {
    if (_selectedCategory == category) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCategory = category;
    });
    widget.analytics.logEvent(
      name: 'instrument_category_selected',
      parameters: {
        'category': category,
        'symbol': widget.instrument.symbol,
      },
    );

    final categories = _getCategories();
    _scrollCategoryChipsIntoView(category, categories);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final renderObject =
          _categoryHeaderKey.currentContext?.findRenderObject();
      if (renderObject is RenderSliver) {
        final pinnedAppBarHeight =
            kToolbarHeight + MediaQuery.paddingOf(context).top;
        final targetOffset = math.max(
          0.0,
          renderObject.constraints.precedingScrollExtent - pinnedAppBarHeight,
        );
        if ((_scrollController.offset - targetOffset).abs() > 2.0) {
          _scrollController.animateTo(
            targetOffset.clamp(0.0, _scrollController.position.maxScrollExtent),
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOutCubic,
          );
        }
      }
    });
  }

  @override
  void dispose() {
    FeatureAccessService.instance.removeListener(_onFeatureAccessChanged);
    _scrollController.dispose();
    _categoryChipsScrollController.dispose();
    _stopRefreshTimer();
    _showAIReasoningNotifier.dispose();
    _showAllSimilarNotifier.dispose();
    _showAllPositionOrdersNotifier.dispose();
    _showAllNewsNotifier.dispose();
    _showAllEarningsNotifier.dispose();
    _showTechnicalDetailsNotifier.dispose();
    _expandedIndicatorsNotifier.dispose();
    _showAllListsNotifier.dispose();
    _isGeneratingSignalNotifier.dispose();
    _isAssessingRiskNotifier.dispose();
    super.dispose();
  }

/*
  // scopes: [acats, balances, document_upload, edocs, funding:all:read, funding:ach:read, funding:ach:write, funding:wire:read, funding:wire:write, internal, investments, margin, read, signup, trade, watchlist, web_limited])
  Request to https://api.robinhood.com/marketdata/options/?instruments=942d3704-7247-454f-9fb6-1f98f5d41702 failed with status 400: Bad Request.
  */

  /// Builds a portfolio state map with cash and all stock positions.
  ///
  /// Returns a map containing:
  /// - 'cash': The available portfolio cash from the account
  /// - For each position: symbol -> {quantity, price} or just quantity if price unavailable
  Future<void> _generateTradeSignal(BuildContext context) async {
    if (_isGeneratingSignalNotifier.value) return;

    _isGeneratingSignalNotifier.value = true;

    final messenger = ScaffoldMessenger.of(context);
    final tradeSignalsProvider =
        Provider.of<TradeSignalsProvider>(context, listen: false);
    final agenticTradingProvider =
        Provider.of<AgenticTradingProvider>(context, listen: false);

    try {
      final portfolioState = _buildPortfolioState(context);
      final price = widget.instrument.quoteObj?.lastExtendedHoursTradePrice ??
          widget.instrument.quoteObj?.lastTradePrice;

      if (price == null) {
        throw Exception('Unable to fetch current price');
      }

      // Generate new signal via initiateTradeProposal
      final proposalResult = await tradeSignalsProvider.initiateTradeProposal(
        symbol: widget.instrument.symbol,
        currentPrice: price,
        portfolioState: portfolioState,
        config: agenticTradingProvider.config,
      );
      final proposalFailure =
          TradeSignalsProvider.proposalFailureMessage(proposalResult);
      if (proposalFailure != null) {
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(
              content: Text('Error generating signal: $proposalFailure'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 3),
            ),
          );
        }
        return;
      }

      // Wait briefly to ensure Firestore write has completed
      await Future.delayed(const Duration(milliseconds: 500));

      // Refresh the signal from Firestore
      await tradeSignalsProvider.fetchTradeSignal(widget.instrument.symbol);

      if (!mounted) return;

      if (_selectedCategory != 'Signals' && _selectedCategory != 'All') {
        setState(() {
          _selectedCategory = 'Signals';
        });
        await Future.delayed(const Duration(milliseconds: 100));
      }
      if (mounted && tradeSignalKey.currentContext != null) {
        Scrollable.ensureVisible(tradeSignalKey.currentContext!,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            alignment: 0.0);
      }
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Trade signal generated successfully!'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text('Error generating signal: $e'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } finally {
      if (mounted) {
        _isGeneratingSignalNotifier.value = false;
      }
    }
  }

  Future<void> _runRiskAssessment(
      Map<String, dynamic> signal, String signalType) async {
    if (_isAssessingRiskNotifier.value) return;

    _isAssessingRiskNotifier.value = true;

    try {
      final proposal = {
        'symbol': widget.instrument.symbol,
        'action': signalType,
        'quantity': signal['proposal']?['quantity'] ?? 1,
        'price': signal['proposal']?['price'] ?? 0,
      };

      final portfolioState = _buildPortfolioState(context);

      final tradeSignalsProvider =
          Provider.of<TradeSignalsProvider>(context, listen: false);
      final agenticTradingProvider =
          Provider.of<AgenticTradingProvider>(context, listen: false);
      final result = await tradeSignalsProvider.assessTradeRisk(
        proposal: proposal,
        portfolioState: portfolioState,
        config: agenticTradingProvider.config,
      );

      // Update assessment in the signal and refresh UI
      signal['assessment'] = result;
      if (mounted) {
        setState(() {});
      }

      if (mounted) {
        await showDialog(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Row(
              children: [
                Icon(
                  result['approved']
                      ? Icons.check_circle_outline
                      : Icons.error_outline,
                  color: result['approved'] ? Colors.green : Colors.red,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    result['approved']
                        ? 'Risk Assessment Passed'
                        : 'Risk Assessment Failed',
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12.0),
                  decoration: BoxDecoration(
                    color: result['approved']
                        ? Colors.green.withValues(alpha: 0.1)
                        : Colors.red.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Text(
                        'Status:',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade700,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        result['approved'] ? 'Approved' : 'Rejected',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: result['approved']
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                if (result['reason'] != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Reason:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    result['reason'],
                    style: const TextStyle(fontSize: 15),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error running risk assessment: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        _isAssessingRiskNotifier.value = false;
      }
    }
  }

  Map<String, dynamic> _buildPortfolioState(BuildContext context) {
    // Get actual portfolio cash from account (same as Home widget)
    double cash = 0.0;
    double buyingPower = 0.0;
    final accountStore = Provider.of<AccountStore>(context, listen: false);
    if (accountStore.items.isNotEmpty) {
      final account = accountStore.items.first;
      cash = account.portfolioCash ?? 0.0;
      buyingPower = account.buyingPower ?? cash;
    }

    final stockPositionStore =
        Provider.of<InstrumentPositionStore>(context, listen: false);

    final Map<String, dynamic> portfolioState = {
      'buyingPower': buyingPower,
      'cashAvailable': cash,
    };

    // Add all stock positions with their quantities and prices
    for (final position in stockPositionStore.items) {
      if (position.instrumentObj != null &&
          position.quantity != null &&
          position.quantity! > 0) {
        final posSymbol = position.instrumentObj!.symbol;
        final posQuantity = position.quantity!;
        final posPrice =
            position.instrumentObj!.quoteObj?.lastExtendedHoursTradePrice ??
                position.instrumentObj!.quoteObj?.lastTradePrice;

        if (posPrice != null) {
          // Store as object with quantity and price for accurate valuation
          portfolioState[posSymbol] = {
            'quantity': posQuantity,
            'price': posPrice,
          };
        } else {
          // Fallback to just quantity if price unavailable
          portfolioState[posSymbol] = posQuantity;
        }
      }
    }

    return portfolioState;
  }

  Future<void> _generateAIContent(
      GenerativeProvider provider, Prompt prompt) async {
    provider.startGenerating(prompt.key);
    try {
      // Using null for stores as we don't need portfolio context for symbol specific analysis usually,
      var response = await widget.generativeService.generateContentFromServer(
          prompt, null, null, null // Pass nulls for stores
          );
      provider.setGenerativeResponse(prompt.key, response);
    } catch (e) {
      provider.setGenerativeResponse(
          prompt.key, "Failed to generate insight. Please try again.");
    }
  }

  // The prompts are now exposed through the floating Market Assistant.
  // ignore: unused_element
  Widget _buildAIInsights(BuildContext context) {
    return Consumer<GenerativeProvider>(
        builder: (context, generativeProvider, child) {
      final summaryKey = 'insight-${widget.instrument.symbol}-summary';
      final sentimentKey = 'insight-${widget.instrument.symbol}-sentiment';
      final newsKey = 'insight-${widget.instrument.symbol}-news';
      final keyLevelsKey = 'insight-${widget.instrument.symbol}-key-levels';
      final strategyKey = 'insight-${widget.instrument.symbol}-strategy';

      // Check if we are currently generating for this instrument
      final isGeneratingSummary = generativeProvider.generating &&
          generativeProvider.generatingPrompt == summaryKey;
      final isGeneratingSentiment = generativeProvider.generating &&
          generativeProvider.generatingPrompt == sentimentKey;
      final isGeneratingNews = generativeProvider.generating &&
          generativeProvider.generatingPrompt == newsKey;
      final isGeneratingKeyLevels = generativeProvider.generating &&
          generativeProvider.generatingPrompt == keyLevelsKey;
      final isGeneratingStrategy = generativeProvider.generating &&
          generativeProvider.generatingPrompt == strategyKey;

      if (!generativeProvider.promptResponses.containsKey(summaryKey) &&
          !generativeProvider.promptResponses.containsKey(sentimentKey) &&
          !generativeProvider.promptResponses.containsKey(newsKey) &&
          !generativeProvider.promptResponses.containsKey(keyLevelsKey) &&
          !generativeProvider.promptResponses.containsKey(strategyKey) &&
          !isGeneratingSummary &&
          !isGeneratingSentiment &&
          !isGeneratingNews &&
          !isGeneratingKeyLevels &&
          !isGeneratingStrategy) {
        // Collapsed state visualization or just existing state
      }

      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Card(
            elevation: 0,
            color: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.4),
              ),
            ),
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.auto_awesome,
                    color: Theme.of(context).colorScheme.primary, size: 20),
              ),
              title: const Text('AI Market Insights',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Analysis & Trade Ideas'),
              initiallyExpanded: generativeProvider.promptResponses
                      .containsKey(summaryKey) ||
                  generativeProvider.promptResponses
                      .containsKey(sentimentKey) ||
                  generativeProvider.promptResponses.containsKey(newsKey) ||
                  generativeProvider.promptResponses
                      .containsKey(keyLevelsKey) ||
                  generativeProvider.promptResponses.containsKey(strategyKey),
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8.0,
                        runSpacing: 8.0,
                        children: [
                          ActionChip(
                            avatar: isGeneratingSummary
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.summarize, size: 16),
                            label: const Text('Summary'),
                            onPressed: () async {
                              if (isGeneratingSummary) return;
                              await _generateAIContent(
                                  generativeProvider,
                                  GenerativeService
                                      .buildInstrumentAnalysisPrompt(
                                          symbol: widget.instrument.symbol,
                                          type: 'summary'));
                            },
                          ),
                          ActionChip(
                            avatar: isGeneratingSentiment
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.bar_chart, size: 16),
                            label: const Text('Sentiment'),
                            onPressed: () async {
                              if (isGeneratingSentiment) return;
                              await _generateAIContent(
                                  generativeProvider,
                                  GenerativeService
                                      .buildInstrumentAnalysisPrompt(
                                          symbol: widget.instrument.symbol,
                                          type: 'sentiment'));
                            },
                          ),
                          ActionChip(
                            avatar: isGeneratingKeyLevels
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.layers, size: 16),
                            label: const Text('Key Levels'),
                            onPressed: () async {
                              if (isGeneratingKeyLevels) return;
                              await _generateAIContent(
                                  generativeProvider,
                                  GenerativeService
                                      .buildInstrumentAnalysisPrompt(
                                          symbol: widget.instrument.symbol,
                                          type: 'keyLevels'));
                            },
                          ),
                          ActionChip(
                            avatar: isGeneratingStrategy
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.lightbulb, size: 16),
                            label: const Text('Strategy'),
                            onPressed: () async {
                              if (isGeneratingStrategy) return;
                              await _generateAIContent(
                                  generativeProvider,
                                  GenerativeService
                                      .buildInstrumentAnalysisPrompt(
                                          symbol: widget.instrument.symbol,
                                          type: 'strategy'));
                            },
                          ),
                          ActionChip(
                            avatar: isGeneratingNews
                                ? const SizedBox(
                                    width: 12,
                                    height: 12,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2))
                                : const Icon(Icons.newspaper, size: 16),
                            label: const Text('News Analysis'),
                            onPressed: () async {
                              if (isGeneratingNews) return;
                              await _generateAIContent(
                                  generativeProvider,
                                  GenerativeService
                                      .buildInstrumentAnalysisPrompt(
                                          symbol: widget.instrument.symbol,
                                          type: 'news'));
                            },
                          ),
                          ActionChip(
                            avatar:
                                const Icon(Icons.chat_bubble_outline, size: 16),
                            label: const Text('Ask Assistant'),
                            onPressed: () =>
                                _openAIChat(context, widget.instrument),
                          ),
                        ],
                      ),
                      if (generativeProvider.promptResponses[summaryKey] !=
                          null) ...[
                        const SizedBox(height: 12),
                        _buildAIResponseBox(
                          icon: Icons.summarize_outlined,
                          title: "Executive Summary",
                          content:
                              generativeProvider.promptResponses[summaryKey]!,
                        ),
                      ],
                      if (generativeProvider.promptResponses[sentimentKey] !=
                          null) ...[
                        const SizedBox(height: 12),
                        _buildAIResponseBox(
                          icon: Icons.trending_up,
                          title: "Market Sentiment",
                          content:
                              generativeProvider.promptResponses[sentimentKey]!,
                        ),
                      ],
                      if (generativeProvider.promptResponses[keyLevelsKey] !=
                          null) ...[
                        const SizedBox(height: 12),
                        _buildAIResponseBox(
                          icon: Icons.layers_outlined,
                          title: "Key Support & Resistance",
                          content:
                              generativeProvider.promptResponses[keyLevelsKey]!,
                        ),
                      ],
                      if (generativeProvider.promptResponses[strategyKey] !=
                          null) ...[
                        const SizedBox(height: 12),
                        _buildAIResponseBox(
                          icon: Icons.lightbulb_outline,
                          title: "Strategy Suggestion",
                          content:
                              generativeProvider.promptResponses[strategyKey]!,
                        ),
                      ],
                      if (generativeProvider.promptResponses[newsKey] !=
                          null) ...[
                        const SizedBox(height: 12),
                        _buildAIResponseBox(
                          icon: Icons.newspaper_outlined,
                          title: "News Catalyst Analysis",
                          content: generativeProvider.promptResponses[newsKey]!,
                        ),
                      ],
                    ],
                  ),
                )
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildAIResponseBox({
    required IconData icon,
    required String title,
    required String content,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14.0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context)
              .colorScheme
              .outlineVariant
              .withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon,
                  size: 16, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MarkdownBody(data: content),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    var instrument = widget.instrument;
    return Scaffold(
      primary: false,
      body: PrimaryScrollController(
        controller: _scrollController,
        child: buildScrollView(instrument, done: instrument.quoteObj != null),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openAIChat(context, instrument),
        child: const Icon(Icons.auto_awesome),
      ),
    );
  }

  void _openAIChat(BuildContext context, Instrument instrument) {
    List<Prompt> prompts = GenerativeService.buildInstrumentPrompts(instrument);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ChatWidget(
          generativeService: widget.generativeService,
          user: widget.user,
          prompts: prompts,
        ),
      ),
    );
  }

  void _attachRobinhoodStreamIfAvailable() {
    if (_rhEquityTickSub != null) return;
    if (!widget.brokerageUser.refreshEnabled ||
        widget.brokerageUser.source != BrokerageSource.robinhood) {
      return;
    }
    final rhStreamer = RobinhoodStreamerService.activeInstance;
    if (rhStreamer == null || !rhStreamer.isConnected) return;
    final targetSym = widget.instrument.symbol.trim().toUpperCase();
    if (targetSym.isEmpty) return;
    rhStreamer.subscribeEquities([targetSym]);
    _rhEquityTickSub = rhStreamer.throttledEquityQuotes.listen((tick) {
      if (!mounted) return;
      if (tick.symbol.trim().toUpperCase() != targetSym) return;
      final tradePrice = tick.lastPrice;
      if (tradePrice == null || tradePrice <= 0) return;
      final quoteStore = Provider.of<QuoteStore>(context, listen: false);
      final existing = widget.instrument.quoteObj ??
          quoteStore.items.firstWhereOrNull(
            (q) => q.symbol.trim().toUpperCase() == targetSym,
          );
      final isExtendedHoursSession =
          !MarketHours.isMarketOpen(includeExtendedHours: false);
      if (isExtendedHoursSession && !tick.isExtendedHours) return;
      if (!isExtendedHoursSession && tick.isExtendedHours) return;
      final nextLastTradePrice =
          tick.isExtendedHours ? existing?.lastTradePrice : tradePrice;
      final nextExtPrice = tick.isExtendedHours
          ? tradePrice
          : existing?.lastExtendedHoursTradePrice;
      if (existing == null ||
          (existing.lastTradePrice == nextLastTradePrice &&
              existing.lastExtendedHoursTradePrice == nextExtPrice)) {
        return;
      }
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
      widget.instrument.quoteObj = updated;
      quoteStore.addOrUpdate(updated);
    }, onDone: () {
      _rhEquityTickSub = null;
    });
  }

  void _startRefreshTimer() {
    _attachRobinhoodStreamIfAvailable();
    // Start listening to clipboard
    refreshTriggerTime = Timer.periodic(
      const Duration(milliseconds: 15000),
      (timer) async {
        if (widget.brokerageUser.refreshEnabled) {
          _attachRobinhoodStreamIfAvailable();
          await widget.service.getInstrumentHistoricals(
              widget.brokerageUser,
              Provider.of<InstrumentHistoricalsStore>(context, listen: false),
              widget.instrument.symbol,
              chartBoundsFilter: chartBoundsFilter,
              chartDateSpanFilter: chartDateSpanFilter);

          if (!mounted) return;
          final rhStreamer = RobinhoodStreamerService.activeInstance;
          final isRhLive =
              widget.brokerageUser.source == BrokerageSource.robinhood &&
                  rhStreamer != null &&
                  rhStreamer.isConnected;
          if (isRhLive) {
            rhStreamer.subscribeEquities([widget.instrument.symbol]);
          } else {
            await widget.service.refreshQuote(
                widget.brokerageUser,
                Provider.of<QuoteStore>(context, listen: false),
                widget.instrument.symbol);
          }

          /*
          if (futureHistoricals != null) {
            setState(() {
              futureHistoricals = null;
            });
          }
          */
        }
      },
    );
  }

  void _stopRefreshTimer() {
    _rhEquityTickSub?.cancel();
    _rhEquityTickSub = null;
    if (refreshTriggerTime != null) {
      refreshTriggerTime!.cancel();
    }
  }

  void resetChart(ChartDateSpan span, Bounds bounds) {
    setState(() {
      chartDateSpanFilter = span;
      chartBoundsFilter = bounds;
      futureHistoricals = widget.service.getInstrumentHistoricals(
          widget.brokerageUser,
          Provider.of<InstrumentHistoricalsStore>(context, listen: false),
          widget.instrument.symbol,
          chartBoundsFilter: chartBoundsFilter,
          chartDateSpanFilter: chartDateSpanFilter);
      futureHistoricals?.then((value) {
        if (mounted) {
          setState(() {
            widget.instrument.instrumentHistoricalsObj = value;
          });
        }
      });
    });
  }

  RefreshIndicator buildScrollView(Instrument instrument,
      {List<OptionInstrument>? optionInstruments, bool done = false}) {
    return RefreshIndicator(
        onRefresh: _pullRefresh,
        child: PrimaryScrollController(
            controller: _scrollController,
            child: CustomScrollView(primary: true, slivers: [
              SliverLayoutBuilder(
                builder: (BuildContext context, constraints) {
                  const expandedHeight = 160.0; // 1800
                  final scrolled =
                      math.min(expandedHeight, constraints.scrollOffset) /
                          expandedHeight;
                  final t = (1 - scrolled).clamp(0.0, 1.0);
                  final opacity = 1.0 - Interval(0, 1).transform(t);
                  // debugPrint("transform: $t scrolled: $scrolled");
                  return SliverAppBar(
                    centerTitle: false,
                    title: AppBarUtils.buildScrollToTopGestureDetector(
                      context: context,
                      scrollController: _scrollController,
                      child: Consumer<QuoteStore>(
                          builder: (context, quoteStore, child) {
                        return Opacity(
                            opacity: opacity,
                            child: headerTitle(instrument, quoteStore));
                      }),
                    ),
                    expandedHeight: 160, // 240 // 280.0,
                    floating: false,
                    snap: false,
                    pinned: true,
                    flexibleSpace: Stack(
                      fit: StackFit.expand,
                      children: [
                        LayoutBuilder(builder:
                            (BuildContext context, BoxConstraints constraints) {
                          //var top = constraints.biggest.height;
                          //debugPrint(top.toString());
                          //debugPrint(kToolbarHeight.toString());

                          final settings =
                              context.dependOnInheritedWidgetOfExactType<
                                  FlexibleSpaceBarSettings>();
                          final deltaExtent =
                              settings!.maxExtent - settings.minExtent;
                          final t = (1.0 -
                                  (settings.currentExtent -
                                          settings.minExtent) /
                                      deltaExtent)
                              .clamp(0.0, 1.0);
                          final fadeStart = math.max(
                              0.0, 1.0 - kToolbarHeight * 2 / deltaExtent);
                          const fadeEnd = 1.0;
                          final opacity =
                              1.0 - Interval(fadeStart, fadeEnd).transform(t);
                          return FlexibleSpaceBar(
                              centerTitle: false,
                              titlePadding: const EdgeInsetsDirectional.only(
                                  start: 16.0, end: 16.0, bottom: 16.0),
                              //background: const FlutterLogo(),
                              background: Hero(
                                  tag: widget.heroTag != null
                                      ? '${widget.heroTag}'
                                      : 'logo_${instrument.symbol}',
                                  child: SizedBox(
                                      //width: double.infinity,
                                      child: instrument.logoUrl != null
                                          ? Image.network(
                                              instrument.logoUrl!,
                                              fit: BoxFit.none,
                                              errorBuilder:
                                                  (BuildContext context,
                                                      Object exception,
                                                      StackTrace? stackTrace) {
                                                debugPrint(
                                                    'Error with ${instrument.symbol} ${instrument.logoUrl}');
                                                RobinhoodService.removeLogo(
                                                    instrument);
                                                return Container(); // Text(instrument.symbol);
                                              },
                                            )
                                          : Container() //const FlutterLogo()
                                      /*Image.network(
                        Constants.flexibleSpaceBarBackground,
                        fit: BoxFit.cover,
                      ),*/
                                      )),
                              title: Opacity(
                                //duration: Duration(milliseconds: 300),
                                opacity:
                                    opacity, //top > kToolbarHeight * 3 ? 1.0 : 0.0,
                                child: Consumer<QuoteStore>(
                                    builder: (context, quoteStore, child) {
                                  return SingleChildScrollView(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: getHeaderWidgets(quoteStore)
                                              .toList()));
                                }),
                                /*
          ListTile(
            title: Text('${instrument.simpleName}'),
            subtitle: Text(instrument.name),
          )*/
                              ));
                        }),
                        AppBarUtils.buildScrollToTopGestureDetector(
                          context: context,
                          scrollController: _scrollController,
                          child: Container(color: Colors.transparent),
                        ),
                      ],
                    ),
                    actions: [
                      IconButton(
                        key: _shareButtonKey,
                        icon: const Icon(Icons.share),
                        tooltip: 'Share Instrument',
                        onPressed: () {
                          final symbol = widget.instrument.symbol;
                          final url =
                              'https://realizealpha.web.app/instrument/$symbol';
                          final shareText =
                              'Check out $symbol on RealizeAlpha: $url';

                          final RenderBox? renderBox =
                              _shareButtonKey.currentContext?.findRenderObject()
                                  as RenderBox?;
                          Rect? sharePositionOrigin;
                          if (renderBox != null &&
                              renderBox.size.width > 0 &&
                              renderBox.size.height > 0) {
                            final size = renderBox.size;
                            final offset = renderBox.localToGlobal(Offset.zero);
                            sharePositionOrigin = Rect.fromLTWH(
                              offset.dx,
                              offset.dy,
                              size.width,
                              size.height,
                            );
                          }

                          SharePlus.instance.share(
                            ShareParams(
                              text: shareText,
                              sharePositionOrigin: sharePositionOrigin,
                            ),
                          );
                        },
                      ),
                      if (auth.currentUser != null)
                        AutoTradeStatusBadgeWidget(
                          user: widget.user,
                          userDocRef: widget.userDocRef,
                          service: widget.service,
                          userAvatar: (widget.brokerageUser.source ==
                                      BrokerageSource.demo ||
                                  auth.currentUser!.photoURL == null)
                              ? const Icon(Icons.account_circle)
                              : CircleAvatar(
                                  maxRadius: 11,
                                  backgroundImage: CachedNetworkImageProvider(
                                      auth.currentUser!.photoURL!)),
                          onProfileTap: () async {
                            var response = await showProfile(
                                context,
                                auth,
                                _firestoreService,
                                widget.analytics,
                                widget.observer,
                                widget.brokerageUser,
                                widget.service);
                            if (response != null) {
                              setState(() {});
                            }
                          },
                        )
                      else
                        IconButton(
                            icon: const Icon(Icons.account_circle_outlined),
                            onPressed: () async {
                              var response = await showProfile(
                                  context,
                                  auth,
                                  _firestoreService,
                                  widget.analytics,
                                  widget.observer,
                                  widget.brokerageUser,
                                  widget.service);
                              if (response != null) {
                                setState(() {});
                              }
                            }),
                    ],
                    // actions: <Widget>[
                    //   IconButton(
                    //     icon: const Icon(Icons.more_vert),
                    //     // icon: const Icon(Icons.settings),
                    //     onPressed: () {
                    //       showModalBottomSheet<void>(
                    //         context: context,
                    //        showDragHandle: true,
                    //         //isScrollControlled: true,
                    //         //useRootNavigator: true,
                    //         //constraints: const BoxConstraints(maxHeight: 200),
                    //         builder: (_) => MoreMenuBottomSheet(
                    //           widget.user,
                    //           onSettingsChanged: _handleSettingsChanged,
                    //           analytics: widget.analytics,
                    //           observer: widget.observer,
                    //         ),
                    //       );
                    //     },
                    //   ),
                    // ],
                  );
                },
              ),
              SliverToBoxAdapter(
                  child: Stack(children: [
                if (done == false) ...[
                  SizedBox(
                    height: 3, //150.0,
                    child: Center(
                        child: LinearProgressIndicator(
                            //value: controller.value,
                            //semanticsLabel: 'Linear progress indicator',
                            ) //CircularProgressIndicator(),
                        ),
                  ),
                ],
                buildOverview(instrument)
              ])),
              SliverToBoxAdapter(
                child: InstrumentChartWidget(
                  instrument: instrument,
                  chartDateSpanFilter: chartDateSpanFilter,
                  chartBoundsFilter: chartBoundsFilter,
                  onFilterChanged: (span, bounds) {
                    resetChart(span, bounds);
                  },
                ),
              ),
              if (_instrumentWarnings != null &&
                  _instrumentWarnings!.hasWarnings)
                SliverToBoxAdapter(
                  child: InstrumentTradeWarningsBanner(
                    warnings: _instrumentWarnings!,
                    onTapDetails: _showInstrumentBuyingPowerSheet,
                  ),
                ),
              Consumer<TradeSignalsProvider>(
                builder: (context, tradeSignalsProvider, child) {
                  final categories = _buildCategories(
                      context, instrument, tradeSignalsProvider);
                  return SliverPersistentHeader(
                    key: _categoryHeaderKey,
                    pinned: true,
                    delegate: InstrumentCategoryHeaderDelegate(
                      selectedCategory: _selectedCategory,
                      onCategorySelected: _onCategorySelected,
                      categories: categories,
                      categoryScrollController: _categoryChipsScrollController,
                    ),
                  );
                },
              ),
              ..._buildCategorySlivers(instrument),
              Consumer<TradeSignalsProvider>(
                builder: (context, tradeSignalsProvider, child) {
                  final categories = _buildCategories(
                      context, instrument, tradeSignalsProvider);
                  return _buildCategoryTransitionSliver(instrument, categories);
                },
              ),
              ..._buildFooterSlivers(),
            ])));
  }

  List<Widget> _buildCategorySlivers(Instrument instrument) {
    switch (_selectedCategory) {
      case 'Signals':
        return [
          _buildAgenticTradeSignals(instrument),
          _buildEarningsImpliedMoveSliver(instrument),
          _buildQuickIntelligenceCardsSliver(instrument, expandedTools: true),
          _buildAlertsSliver(instrument),
        ];
      case 'Financials':
        return _buildFinancialsSlivers(instrument);
      case 'Research':
        return _buildResearchSlivers(instrument);
      case 'Activity':
        return _buildActivitySlivers(instrument);
      case 'News':
        return _buildNewsSlivers(instrument);
      case 'All':
        return [
          // 1. Market Overview (at the top)
          _buildMarketQuoteSliver(instrument),
          // 2. Holdings & Activity
          _buildPositionSliver(instrument),
          _buildOptionPositionsSliver(instrument),
          _buildHistoricalPositionsSliver(instrument),
          _buildStockOrdersSliver(instrument),
          _buildOptionOrdersSliver(instrument),
          _buildComboOrdersSliver(instrument),
          // 3. Technical Signals & AI
          _buildAgenticTradeSignals(instrument),
          // 4. Intelligence & Quantitative Tools
          _buildQuickIntelligenceCardsSliver(instrument, expandedTools: true),
          _buildAlertsSliver(instrument),
          // 5. Financials & Valuation
          ..._buildFinancialsSlivers(instrument),
          // 6. Research & Smart Money
          ..._buildResearchSlivers(instrument),
          // 7. News & Community
          ..._buildNewsSlivers(instrument),
          // Note: Deep Dive (_buildExploreSectionsCard) is omitted in 'All'
          // because all sections are already presented inline.
        ];
      case 'Overview':
      default:
        return [
          // Lead with the live market context before the user's holdings.
          _buildMarketQuoteSliver(instrument),
          _buildEarningsImpliedMoveSliver(instrument),
          // Pending/working orders front and center for immediate feedback.
          _buildWorkingOrdersSliver(instrument),
          // Current holdings belong on the initial Overview, not Activity.
          _buildPositionSliver(instrument),
          _buildOptionPositionsSliver(instrument),
        ];
    }
  }

  (String, String, IconData, Color) _getCategoryInfo(
      String key, ThemeData theme) {
    switch (key) {
      case 'Overview':
        return (
          'Overview',
          'Market summary, real-time quote & your current positions',
          Icons.dashboard_outlined,
          theme.colorScheme.primary,
        );
      case 'Signals':
        return (
          'Signals & Technicals',
          'Trade signals, 20 technical indicators, GEX & order flow',
          Icons.bolt_outlined,
          Colors.amber.shade700,
        );
      case 'Financials':
        return (
          'Financials & Valuation',
          'Quarterly earnings, revenue, balance sheet & dividend yield',
          Icons.account_balance_outlined,
          Colors.blue.shade700,
        );
      case 'Research':
        return (
          'Analyst Research',
          'Wall Street price targets, analyst consensus & smart money',
          Icons.psychology_outlined,
          Colors.purple.shade700,
        );
      case 'Activity':
        return (
          'Trading Activity',
          'Execution history, order fills & stock/options orders',
          Icons.receipt_long_outlined,
          Colors.teal.shade700,
        );
      case 'News':
        return (
          'News & Notes',
          'Latest market news, sentiment headlines & personal notes',
          Icons.newspaper_outlined,
          Colors.indigo.shade700,
        );
      case 'All':
      default:
        return (
          'All Sections',
          'Combined comprehensive overview of all analysis sections',
          Icons.view_agenda_outlined,
          Colors.deepPurple,
        );
    }
  }

  Widget _buildCategoryTransitionSliver(
      Instrument instrument, List<InstrumentCategory> categories) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final orderedCategories = categories.where((c) => c.key != 'All').toList();
    final currentIndex =
        orderedCategories.indexWhere((c) => c.key == _selectedCategory);

    final nextCategory = _selectedCategory == 'All'
        ? orderedCategories.first
        : (currentIndex != -1 && currentIndex + 1 < orderedCategories.length
            ? orderedCategories[currentIndex + 1]
            : orderedCategories.first);

    final prevCategory = (_selectedCategory != 'All' && currentIndex > 0)
        ? orderedCategories[currentIndex - 1]
        : null;

    final nextInfo = _getCategoryInfo(nextCategory.key, theme);
    final currentInfo = _getCategoryInfo(_selectedCategory, theme);

    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: GestureDetector(
          onHorizontalDragEnd: (details) {
            if (details.primaryVelocity != null) {
              if (details.primaryVelocity! < -250) {
                // Swiped left -> Go to Next category
                _onCategorySelected(nextCategory.key);
              } else if (details.primaryVelocity! > 250 &&
                  prevCategory != null) {
                // Swiped right -> Go to Previous category
                _onCategorySelected(prevCategory.key);
              }
            }
          },
          child: Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            color: theme.colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Header: Section indicator & progress
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8.0, vertical: 3.0),
                        decoration: BoxDecoration(
                          color:
                              theme.colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _selectedCategory == 'Overview'
                                  ? Icons.explore_outlined
                                  : Icons.check_circle_outline,
                              size: 13,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _selectedCategory == 'All'
                                  ? 'ALL SECTIONS'
                                  : (_selectedCategory == 'Overview'
                                      ? 'OVERVIEW COMPLETE'
                                      : 'FINISHED ${currentInfo.$1.toUpperCase()}'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_selectedCategory != 'All' && currentIndex != -1)
                        Text(
                          'Section ${currentIndex + 1} of ${orderedCategories.length}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // 2. UP NEXT Hero Card (Primary transition trigger)
                  Material(
                    color: isDark
                        ? theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.35)
                        : theme.colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _onCategorySelected(nextCategory.key),
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: nextInfo.$4.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                nextCategory.selectedIcon,
                                size: 22,
                                color: nextInfo.$4,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Next: ${nextCategory.label}',
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      if (nextCategory.badge != null) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6.0, vertical: 1.0),
                                          decoration: BoxDecoration(
                                            color: nextCategory.badgeColor ??
                                                theme.colorScheme.primary
                                                    .withValues(alpha: 0.15),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            nextCategory.badge!,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color:
                                                  nextCategory.badgeTextColor ??
                                                      theme.colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    nextInfo.$2,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: theme.textTheme.bodySmall?.color,
                                      height: 1.25,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 6),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () =>
                                  _onCategorySelected(nextCategory.key),
                              icon: const Icon(Icons.arrow_forward_rounded,
                                  size: 15),
                              label: const Text('Go',
                                  style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // 3. Navigation Actions: Previous Section & Back to Top
                  Row(
                    children: [
                      if (prevCategory != null)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 4),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () =>
                              _onCategorySelected(prevCategory.key),
                          icon: const Icon(Icons.arrow_back_rounded, size: 14),
                          label: Text(
                            'Back: ${prevCategory.label}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      const Spacer(),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: _scrollToTop,
                        icon: const Icon(Icons.arrow_upward_rounded, size: 14),
                        label: const Text('Back to Top',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMarketQuoteSliver(Instrument instrument) {
    if (instrument.quoteObj == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    return quoteWidget(instrument);
  }

  void _showInstrumentBuyingPowerSheet() {
    InstrumentBuyingPowerSheet.show(
      context,
      symbol: widget.instrument.symbol,
      name: widget.instrument.simpleName ?? widget.instrument.name,
      buyingPower: _instrumentBuyingPower,
      warnings: _instrumentWarnings,
    );
  }

  double? _calculateConcentration(Instrument instrument) {
    final symbol = instrument.symbol;
    if (symbol.isEmpty) return null;

    final isPaper = widget.brokerageUser.source == BrokerageSource.paper;
    double symbolValue = 0.0;
    double totalValue = 0.0;

    if (isPaper) {
      final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
      for (final p in paperStore.positions) {
        if (p.marketValue > 0) {
          totalValue += p.marketValue;
          if (p.instrument == instrument.url ||
              (p.instrumentObj?.symbol.toUpperCase() == symbol.toUpperCase())) {
            symbolValue += p.marketValue;
          }
        }
      }
      for (final op in paperStore.optionPositions) {
        if (op.marketValue > 0) {
          totalValue += op.marketValue;
          if (op.symbol.toUpperCase() == symbol.toUpperCase()) {
            symbolValue += op.marketValue;
          }
        }
      }
    } else {
      final stockStore =
          Provider.of<InstrumentPositionStore>(context, listen: false);
      final optionStore =
          Provider.of<OptionPositionStore>(context, listen: false);

      for (final p in stockStore.items) {
        if (p.marketValue > 0) {
          totalValue += p.marketValue;
          if (p.instrument == instrument.url ||
              (p.instrumentObj?.symbol.toUpperCase() == symbol.toUpperCase())) {
            symbolValue += p.marketValue;
          }
        }
      }
      for (final op in optionStore.items) {
        if (op.marketValue > 0) {
          totalValue += op.marketValue;
          if (op.symbol.toUpperCase() == symbol.toUpperCase()) {
            symbolValue += op.marketValue;
          }
        }
      }
    }

    if (totalValue <= 0 || symbolValue <= 0) return null;
    return symbolValue / totalValue;
  }

  Widget _buildPositionSliver(Instrument instrument) {
    return Consumer<InstrumentPositionStore>(
        builder: (context, stockPositionStore, child) {
      InstrumentPosition? position;
      if (widget.brokerageUser.source == BrokerageSource.paper) {
        final paperStore =
            Provider.of<PaperTradingStore>(context, listen: false);
        position = paperStore.positions
            .firstWhereOrNull((e) => e.instrument == widget.instrument.url);
      } else {
        position = stockPositionStore.items
            .firstWhereOrNull((e) => e.instrument == instrument.url);
      }
      if (position == null) {
        return const SliverToBoxAdapter(child: SizedBox.shrink());
      }
      final concentration = _calculateConcentration(instrument);
      final concentrationStr = concentration != null
          ? ' • ${(concentration * 100).toStringAsFixed(1)}% of portfolio'
          : '';

      return SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              title: "Position",
              subtitle:
                  '${formatNumber.format(position.quantity!)} shares$concentrationStr',
              icon: Icons.pie_chart_outline,
              trailing: Text(
                formatCurrency.format(position.marketValue),
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: Theme.of(context)
                      .colorScheme
                      .outlineVariant
                      .withValues(alpha: 0.4),
                ),
              ),
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (concentration != null && concentration >= 0.20)
                      Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: (concentration >= 0.30
                                  ? Theme.of(context).colorScheme.error
                                  : Colors.orange)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: (concentration >= 0.30
                                    ? Theme.of(context).colorScheme.error
                                    : Colors.orange)
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.pie_chart_outline,
                              size: 16,
                              color: concentration >= 0.30
                                  ? Theme.of(context).colorScheme.error
                                  : Colors.orange,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Concentration Alert: Drives ${(concentration * 100).toStringAsFixed(1)}% of total portfolio value.',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: concentration >= 0.30
                                      ? Theme.of(context).colorScheme.error
                                      : Colors.orange,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    _buildDetailScrollRow(
                      position,
                      badgeValueFontSize,
                      badgeLabelFontSize,
                      concentration: concentration,
                      iconSize: 27.0,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildOptionPositionsSliver(Instrument instrument) {
    return Consumer<OptionPositionStore>(
        builder: (context, optionPositionStore, child) {
      List<OptionAggregatePosition> optionPositions = [];
      if (widget.brokerageUser.source == BrokerageSource.paper) {
        final paperStore =
            Provider.of<PaperTradingStore>(context, listen: false);
        optionPositions = paperStore.optionPositions
            .where((e) => e.symbol == widget.instrument.symbol)
            .toList();
      } else {
        optionPositions = optionPositionStore.items
            .where((e) => e.symbol == widget.instrument.symbol)
            .toList();
      }
      optionPositions.sort((a, b) {
        int comp = a.legs.first.expirationDate!
            .compareTo(b.legs.first.expirationDate!);
        if (comp != 0) return comp;
        return a.legs.first.strikePrice!.compareTo(b.legs.first.strikePrice!);
      });

      var filteredOptionPositions = optionPositions
          .where((e) =>
              (hasQuantityFilters[0] && hasQuantityFilters[1]) ||
              (!hasQuantityFilters[0] || e.quantity! > 0) &&
                  (!hasQuantityFilters[1] || e.quantity! <= 0))
          .toList();
      filteredOptionPositions.sort((a, b) {
        int comp = a.legs.first.expirationDate!
            .compareTo(b.legs.first.expirationDate!);
        if (comp != 0) return comp;
        return a.legs.first.strikePrice!.compareTo(b.legs.first.strikePrice!);
      });

      if (filteredOptionPositions.isEmpty) {
        return const SliverToBoxAdapter(child: SizedBox.shrink());
      }

      return SliverToBoxAdapter(
          child:
              ShrinkWrappingViewport(offset: ViewportOffset.zero(), slivers: [
        OptionPositionsWidget(
            widget.brokerageUser, widget.service, filteredOptionPositions,
            showFooter: false,
            showGroupHeader: false,
            analytics: widget.analytics,
            observer: widget.observer,
            generativeService: widget.generativeService,
            user: widget.user,
            userDocRef: widget.userDocRef)
      ]));
    });
  }

  Widget _buildStockOrdersSliver(Instrument instrument) {
    return Consumer2<InstrumentOrderStore, PaperTradingStore>(
        builder: (context, stockOrderStore, paperStore, child) {
      List<InstrumentOrder>? positionOrders;
      if (widget.brokerageUser.source == BrokerageSource.paper) {
        positionOrders = paperStore.getStockOrders(symbol: instrument.symbol);
      } else {
        positionOrders = instrument.positionOrders;
      }

      if (positionOrders != null && positionOrders.isNotEmpty) {
        return positionOrdersWidget(positionOrders);
      }
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    });
  }

  Widget _buildHistoricalPositionsSliver(Instrument instrument) {
    return Consumer2<InstrumentOrderStore, PaperTradingStore>(
        builder: (context, stockOrderStore, paperStore, child) {
      List<InstrumentOrder>? positionOrders;
      if (widget.brokerageUser.source == BrokerageSource.paper) {
        positionOrders = paperStore.getStockOrders(symbol: instrument.symbol);
      } else {
        positionOrders = instrument.positionOrders;
      }

      if (positionOrders != null && positionOrders.isNotEmpty) {
        final summary = InstrumentCostBasisLookbackSummary.fromOrders(
          positionOrders,
          symbol: instrument.symbol,
          instrumentId: instrument.id,
          splits: instrument.splitsObj,
        );
        if (summary.hasHistory) {
          return SliverToBoxAdapter(
            child: InstrumentHistoricalPositionsWidget(
              summary: summary,
            ),
          );
        }
      }
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    });
  }

  Widget _buildOptionOrdersSliver(Instrument instrument) {
    return Consumer2<OptionOrderStore, PaperTradingStore>(
        builder: (context, optionOrderStore, paperStore, child) {
      List<OptionOrder>? optionOrders;
      if (widget.brokerageUser.source == BrokerageSource.paper) {
        optionOrders = paperStore.getOptionOrders(symbol: instrument.symbol);
      } else {
        optionOrders = instrument.optionOrders;
      }

      if (optionOrders != null && optionOrders.isNotEmpty) {
        return _buildOptionOrdersWidget(optionOrders);
      }
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    });
  }

  Widget _buildComboOrdersSliver(Instrument instrument) {
    return Consumer<ComboOrderStore>(
      builder: (context, comboOrderStore, child) {
        final matching = comboOrderStore.items.where((order) {
          if (order.primarySymbol.toUpperCase() ==
              instrument.symbol.toUpperCase()) {
            return true;
          }
          return order.legs.any((l) =>
              l.symbol != null &&
              l.symbol!.toUpperCase() == instrument.symbol.toUpperCase());
        }).toList();

        if (matching.isNotEmpty) {
          return ComboOrdersWidget(
            widget.brokerageUser,
            widget.service,
            matching,
            orderFilters,
            analytics: widget.analytics,
            observer: widget.observer,
            generativeService: widget.generativeService,
            authUser: widget.user,
            userDocRef: widget.userDocRef,
          );
        }
        return const SliverToBoxAdapter(child: SizedBox.shrink());
      },
    );
  }

  Widget _buildWorkingOrdersSliver(Instrument instrument) {
    final isPaper = widget.brokerageUser.source == BrokerageSource.paper;
    return Consumer4<InstrumentOrderStore, OptionOrderStore, PaperTradingStore,
        ComboOrderStore>(
      builder: (context, stockOrderStore, optionOrderStore, paperStore,
          comboStore, child) {
        List<InstrumentOrder> stockOrders = [];
        List<OptionOrder> optionOrders = [];
        List<ComboOrder> comboOrders = [];

        if (isPaper) {
          stockOrders = paperStore.getStockOrders(symbol: instrument.symbol);
          optionOrders = paperStore.getOptionOrders(symbol: instrument.symbol);
        } else {
          stockOrders = instrument.positionOrders ??
              stockOrderStore.items
                  .where((e) => e.instrumentId == instrument.id)
                  .toList();
          optionOrders = instrument.optionOrders ??
              optionOrderStore.items
                  .where((e) => e.chainSymbol == instrument.symbol)
                  .toList();
          comboOrders = comboStore.items.where((order) {
            if (order.primarySymbol.toUpperCase() ==
                instrument.symbol.toUpperCase()) {
              return true;
            }
            return order.legs.any((l) =>
                l.symbol != null &&
                l.symbol!.toUpperCase() == instrument.symbol.toUpperCase());
          }).toList();
        }

        final workingStockOrders = stockOrders
            .where((o) => _isOrderWorking(o.state, o.cancel))
            .toList();
        final workingOptionOrders = optionOrders
            .where((o) => _isOrderWorking(o.state, o.cancelUrl))
            .toList();
        final workingComboOrders = comboOrders.where((o) => o.isOpen).toList();

        final totalWorking = workingStockOrders.length +
            workingOptionOrders.length +
            workingComboOrders.length;

        if (totalWorking == 0) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }

        final orderTiles = <Widget>[];

        for (final order in workingStockOrders) {
          final sideStr = order.side == "buy"
              ? "Buy"
              : order.side == "sell"
                  ? "Sell"
                  : order.side;
          final priceStr = order.price != null
              ? formatCurrency.format(order.price)
              : "Market";
          final estTotal = order.price != null && order.quantity != null
              ? (order.side == "sell" ? "+" : "-") +
                  formatCurrency.format(order.price! * order.quantity!)
              : "";
          orderTiles.add(
            ListTile(
              leading: CircleAvatar(
                child: Text(
                  '${order.quantity?.round() ?? 1}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              title: Text(
                "$sideStr ${order.quantity ?? 1} shares at $priceStr",
                style: const TextStyle(
                  fontSize: 15.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Row(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 4, right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      order.state.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  Text(
                    order.type.toUpperCase(),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
              trailing: estTotal.isNotEmpty
                  ? Text(
                      estTotal,
                      style: const TextStyle(
                        fontSize: 15.0,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : null,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => PositionOrderWidget(
                      widget.brokerageUser,
                      widget.service,
                      order,
                      generativeService: widget.generativeService,
                      user: widget.user,
                      userDocRef: widget.userDocRef,
                      analytics: widget.analytics,
                      observer: widget.observer,
                    ),
                  ),
                );
              },
            ),
          );
        }

        for (final order in workingOptionOrders) {
          final title =
              "${order.direction.isNotEmpty ? '${order.direction[0].toUpperCase()}${order.direction.substring(1)} ' : ''}${order.strategy}";
          final priceStr = order.price != null
              ? formatCurrency.format(order.price)
              : "Market";
          final qty = order.quantity ?? 1.0;
          final estTotal = order.price != null && order.quantity != null
              ? (order.direction == "credit" ? "+" : "-") +
                  formatCurrency.format(order.price! * qty * 100)
              : (order.processedPremium != null
                  ? (order.direction == "credit" ? "+" : "-") +
                      formatCurrency.format(order.processedPremium)
                  : "");
          orderTiles.add(
            ListTile(
              leading: CircleAvatar(
                child: Text(
                  '${qty.round()}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              title: Text(
                title,
                style: const TextStyle(
                  fontSize: 15.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Row(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 4, right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      order.state.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  Text(
                    "${order.type.toUpperCase()} @ $priceStr",
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
              trailing: estTotal.isNotEmpty
                  ? Text(
                      estTotal,
                      style: const TextStyle(
                        fontSize: 15.0,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : null,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => OptionOrderWidget(
                      widget.brokerageUser,
                      widget.service,
                      order,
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
          );
        }

        for (final order in workingComboOrders) {
          final priceStr = order.price != null
              ? formatCurrency.format(order.price)
              : "Market";
          final estTotal = order.price != null
              ? formatCurrency.format(order.price! * order.quantity * 100)
              : "";
          orderTiles.add(
            ListTile(
              leading: CircleAvatar(
                child: Text(
                  '${order.quantity.round()}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              title: Text(
                "${order.directionDisplay} ${order.strategyDisplay}",
                style: const TextStyle(
                  fontSize: 15.0,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Row(
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 4, right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      order.state.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  Text(
                    "${order.type.toUpperCase()} @ $priceStr",
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).textTheme.bodySmall?.color,
                    ),
                  ),
                ],
              ),
              trailing: estTotal.isNotEmpty
                  ? Text(
                      estTotal,
                      style: const TextStyle(
                        fontSize: 15.0,
                        fontWeight: FontWeight.bold,
                      ),
                    )
                  : null,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ComboOrderWidget(
                      widget.brokerageUser,
                      widget.service,
                      order,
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
          );
        }

        return SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionHeader(
                title: "Pending Orders",
                subtitle:
                    "$totalWorking active order${totalWorking > 1 ? 's' : ''}",
                icon: Icons.pending_actions_outlined,
              ),
              Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: orderTiles.length,
                  separatorBuilder: (context, index) => const Divider(
                    height: 1,
                    indent: 72,
                    endIndent: 16,
                  ),
                  itemBuilder: (context, index) => orderTiles[index],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _buildActivitySlivers(Instrument instrument) {
    return [
      _buildHistoricalPositionsSliver(instrument),
      _buildStockOrdersSliver(instrument),
      _buildOptionOrdersSliver(instrument),
      _buildComboOrdersSliver(instrument),
      _buildActivityEmptyStateSliver(instrument),
    ];
  }

  Widget _buildActivityEmptyStateSliver(Instrument instrument) {
    final isPaper = widget.brokerageUser.source == BrokerageSource.paper;
    return Consumer2<PaperTradingStore, ComboOrderStore>(
      builder: (context, paperStore, comboStore, child) {
        bool hasStockOrders = false;
        bool hasOptOrders = false;
        bool hasComboOrders = false;

        if (isPaper) {
          hasStockOrders =
              paperStore.getStockOrders(symbol: instrument.symbol).isNotEmpty;
          hasOptOrders =
              paperStore.getOptionOrders(symbol: instrument.symbol).isNotEmpty;
        } else {
          hasStockOrders = (instrument.positionOrders != null &&
              instrument.positionOrders!.isNotEmpty);
          hasOptOrders = (instrument.optionOrders != null &&
              instrument.optionOrders!.isNotEmpty);
          hasComboOrders = comboStore.items.any((order) =>
              order.primarySymbol.toUpperCase() ==
                  instrument.symbol.toUpperCase() ||
              order.legs.any((l) =>
                  l.symbol != null &&
                  l.symbol!.toUpperCase() == instrument.symbol.toUpperCase()));
        }

        if (hasStockOrders || hasOptOrders || hasComboOrders) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }

        return SliverToBoxAdapter(
          child: Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            elevation: 0,
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.4),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 40,
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.7),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No Trading Activity',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'There are no recent executions or orders for ${instrument.symbol}.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (instrument.tradeable) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      icon: const Icon(Icons.swap_horiz, size: 18),
                      label: Text('Trade ${instrument.symbol}'),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => TradeInstrumentWidget(
                              widget.brokerageUser,
                              widget.service,
                              instrument: widget.instrument,
                              positionType: "Buy",
                              analytics: widget.analytics,
                              observer: widget.observer,
                              initialIsPaperTrade: widget.initialIsPaperTrade,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEarningsImpliedMoveSliver(Instrument instrument) {
    _maybeLoadEarningsMoveAnalysis(instrument);
    final analysis = _earningsMoveAnalysis;
    if (analysis == null ||
        analysis.daysToEarnings == null ||
        analysis.daysToEarnings! > 30) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    bool showBalance = true;
    try {
      showBalance =
          Provider.of<AccountStore>(context, listen: true).showBalances;
    } catch (_) {}
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: EarningsImpliedMoveCard(
          analysis: analysis,
          hideDollarValues: !showBalance,
          onTap: () {
            HapticFeedback.lightImpact();
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => EarningsIvCrushWidget(
                  symbol: instrument.symbol,
                  spotPrice: instrument.quoteObj?.lastTradePrice,
                  user: widget.user,
                  brokerageUser: widget.brokerageUser,
                  service: widget.service,
                  instrument: instrument,
                  rawEarnings: instrument.earningsObj,
                  optionsChains: instrument.optionChainObj != null
                      ? [instrument.optionChainObj!.toJson()]
                      : null,
                  precomputedAnalysis: analysis,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildQuickIntelligenceCardsSliver(Instrument instrument,
      {bool expandedTools = false}) {
    if (!instrument.tradeable) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    if (!FeatureAccessService.instance.isFeatureEnabled(
      FeatureBundle.advancedResearch,
      userRole: userRole,
    )) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Card(
                    elevation: 0,
                    margin: EdgeInsets.zero,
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
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => OptionsFlowWidget(
                              initialSymbol: instrument.symbol,
                              brokerageUser: widget.brokerageUser,
                              service: widget.service,
                              analytics: widget.analytics,
                              observer: widget.observer,
                              generativeService: widget.generativeService,
                              user: widget.user,
                              userDocRef: widget.userDocRef,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16.0),
                      child: Padding(
                        padding: const EdgeInsets.all(14.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8.0),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10.0),
                                  ),
                                  child: const Icon(Icons.water,
                                      color: Colors.blue, size: 20),
                                ),
                                const Spacer(),
                                Icon(Icons.arrow_forward_ios,
                                    size: 12,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant),
                              ],
                            ),
                            const SizedBox(height: 12.0),
                            const Text(
                              'Options Flow',
                              style: TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2.0),
                            Text(
                              'Whale & smart money',
                              style: TextStyle(
                                fontSize: 12.0,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.color,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12.0),
                Expanded(
                  child: Card(
                    elevation: 0,
                    margin: EdgeInsets.zero,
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
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => GammaExposurePage(
                              symbol: instrument.symbol,
                              spotPrice: instrument.quoteObj?.lastTradePrice,
                              generativeService: widget.generativeService,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16.0),
                      child: Padding(
                        padding: const EdgeInsets.all(14.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8.0),
                                  decoration: BoxDecoration(
                                    color:
                                        Colors.purple.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10.0),
                                  ),
                                  child: const Icon(Icons.adjust,
                                      color: Colors.purple, size: 20),
                                ),
                                const Spacer(),
                                Icon(Icons.arrow_forward_ios,
                                    size: 12,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant),
                              ],
                            ),
                            const SizedBox(height: 12.0),
                            const Text(
                              'Gamma Exposure',
                              style: TextStyle(
                                fontSize: 15.0,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2.0),
                            Text(
                              'GEX levels & pinning',
                              style: TextStyle(
                                fontSize: 12.0,
                                color: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.color,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Builder(
              builder: (context) {
                final peer = PairsTradingService.findPeerResult(
                  instrument.symbol,
                  PairsTradingService.evaluateDemoPairs(windowSize: 60),
                );
                if (peer == null) return const SizedBox.shrink();
                final zStr =
                    '${peer.zScore >= 0 ? "+" : ""}${peer.zScore.toStringAsFixed(2)}σ';
                return Padding(
                  padding: const EdgeInsets.only(top: 12.0),
                  child: Card(
                    elevation: 0,
                    margin: EdgeInsets.zero,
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
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PairsScreenerPage(
                              initialSymbol: instrument.symbol,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14.0),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8.0),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .primary
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10.0),
                              ),
                              child: Icon(
                                Icons.compare_arrows_rounded,
                                color: Theme.of(context).colorScheme.primary,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Peer Spread · ${peer.pairId}',
                                    style: const TextStyle(
                                      fontSize: 14.0,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${peer.signal.label} · Z = $zStr · '
                                    'β = ${peer.hedgeRatio.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 12.0,
                                      color: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.color,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_ios,
                              size: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            if (expandedTools) ...[
              const SizedBox(height: 12.0),
              Row(
                children: [
                  Expanded(
                    child: Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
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
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => BacktestingWidget(
                                user: widget.user,
                                userDocRef: widget.userDocRef,
                                brokerageUser: widget.brokerageUser,
                                service: widget.service,
                                prefilledSymbol: instrument.symbol,
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(16.0),
                        child: Padding(
                          padding: const EdgeInsets.all(14.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8.0),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.teal.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10.0),
                                    ),
                                    child: const Icon(Icons.science_outlined,
                                        color: Colors.teal, size: 20),
                                  ),
                                  const Spacer(),
                                  Icon(Icons.arrow_forward_ios,
                                      size: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant),
                                ],
                              ),
                              const SizedBox(height: 12.0),
                              const Text(
                                'Strategy Backtest',
                                style: TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2.0),
                              Text(
                                '20-indicator simulation',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12.0),
                  Expanded(
                    child: Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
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
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => EventStudyWidget(
                                initialSymbol: instrument.symbol,
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(16.0),
                        child: Padding(
                          padding: const EdgeInsets.all(14.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8.0),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.indigo.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10.0),
                                    ),
                                    child: const Icon(Icons.analytics_outlined,
                                        color: Colors.indigo, size: 20),
                                  ),
                                  const Spacer(),
                                  Icon(Icons.arrow_forward_ios,
                                      size: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant),
                                ],
                              ),
                              const SizedBox(height: 12.0),
                              const Text(
                                'Event Study',
                                style: TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2.0),
                              Text(
                                'Historical impact analysis',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12.0),
              Card(
                elevation: 0,
                margin: EdgeInsets.zero,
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
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EarningsIvCrushWidget(
                          symbol: instrument.symbol,
                          spotPrice: instrument.quoteObj?.lastTradePrice,
                          user: widget.user,
                          brokerageUser: widget.brokerageUser,
                          service: widget.service,
                          instrument: instrument,
                          rawEarnings: instrument.earningsObj,
                          optionsChains: instrument.optionChainObj != null
                              ? [instrument.optionChainObj!.toJson()]
                              : null,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(16.0),
                  child: Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8.0),
                          decoration: BoxDecoration(
                            color: Colors.deepOrange.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10.0),
                          ),
                          child: const Icon(Icons.compress_rounded,
                              color: Colors.deepOrange, size: 20),
                        ),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Earnings IV Crush & Straddles',
                                style: TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2.0),
                              Text(
                                '12-quarter implied vs. actual moves & post-earnings crush',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios,
                            size: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12.0),
              Card(
                elevation: 0,
                margin: EdgeInsets.zero,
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
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => VolatilityConeWidget(
                          symbol: instrument.symbol,
                          spotPrice: instrument.quoteObj?.lastTradePrice,
                          user: widget.user,
                          brokerageUser: widget.brokerageUser,
                          service: widget.service,
                          instrument: instrument,
                          optionsChains: instrument.optionChainObj != null
                              ? [instrument.optionChainObj!.toJson()]
                              : null,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(16.0),
                  child: Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8.0),
                          decoration: BoxDecoration(
                            color: Colors.purple.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10.0),
                          ),
                          child: const Icon(Icons.stacked_line_chart_rounded,
                              color: Colors.purple, size: 20),
                        ),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Volatility Cone & IV Rank',
                                style: TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2.0),
                              Text(
                                'Realized vs. implied vol cone, 30d/60d/90d rank & strike skew',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios,
                            size: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12.0),
              Card(
                elevation: 0,
                margin: EdgeInsets.zero,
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
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => IvSurface3dWidget(
                          symbol: instrument.symbol,
                          spotPrice: instrument.quoteObj?.lastTradePrice,
                          user: widget.user,
                          brokerageUser: widget.brokerageUser,
                          service: widget.service,
                          instrument: instrument,
                          optionsChains: instrument.optionChainObj != null
                              ? [instrument.optionChainObj!.toJson()]
                              : null,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(16.0),
                  child: Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8.0),
                          decoration: BoxDecoration(
                            color: Colors.teal.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10.0),
                          ),
                          child: const Icon(Icons.view_in_ar_rounded,
                              color: Colors.teal, size: 20),
                        ),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '3D Volatility Surface',
                                style: TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2.0),
                              Text(
                                'Interactive 3D surface, strike interpolation & Dupire local vol',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios,
                            size: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12.0),
              Card(
                elevation: 0,
                margin: EdgeInsets.zero,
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
                child: InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => DeltaNeutralBuilderWidget(
                          symbol: instrument.symbol,
                          spotPrice: instrument.quoteObj?.lastTradePrice,
                          user: widget.user,
                          brokerageUser: widget.brokerageUser,
                          service: widget.service,
                          instrument: instrument,
                          optionsChains: instrument.optionChainObj != null
                              ? [instrument.optionChainObj!.toJson()]
                              : null,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(16.0),
                  child: Padding(
                    padding: const EdgeInsets.all(14.0),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8.0),
                          decoration: BoxDecoration(
                            color: Colors.cyan.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10.0),
                          ),
                          child: const Icon(Icons.balance_rounded,
                              color: Colors.cyan, size: 20),
                        ),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Delta-Neutral Builder',
                                style: TextStyle(
                                  fontSize: 15.0,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 2.0),
                              Text(
                                'Multi-leg hedging tool, dynamic delta offsets & rebalancing',
                                style: TextStyle(
                                  fontSize: 12.0,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios,
                            size: 12,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _buildFinancialsSlivers(Instrument instrument) {
    final hasFinancialData = instrument.fundamentalsObj != null ||
        (instrument.earningsObj != null &&
            instrument.earningsObj!.isNotEmpty) ||
        (instrument.dividendsObj != null &&
            instrument.dividendsObj!.isNotEmpty) ||
        (instrument.splitsObj != null && instrument.splitsObj!.isNotEmpty);

    if (!hasFinancialData) {
      return [_buildFinancialsEmptyStateSliver(instrument)];
    }

    return [
      if (instrument.fundamentalsObj != null) ...[
        fundamentalsWidget(instrument),
      ],
      if (instrument.earningsObj != null &&
          instrument.earningsObj!.isNotEmpty) ...[
        _buildEarningsWidget(instrument),
      ],
      if (instrument.dividendsObj != null &&
          instrument.dividendsObj!.isNotEmpty) ...[
        _buildDividendsWidget(instrument),
      ],
      if (instrument.splitsObj != null && instrument.splitsObj!.isNotEmpty) ...[
        _buildSplitsWidget(instrument),
      ],
    ];
  }

  Widget _buildFinancialsEmptyStateSliver(Instrument instrument) {
    return SliverToBoxAdapter(
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        elevation: 0,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: Theme.of(context)
                .colorScheme
                .outlineVariant
                .withValues(alpha: 0.4),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            children: [
              Icon(
                Icons.account_balance_outlined,
                size: 40,
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.7),
              ),
              const SizedBox(height: 12),
              Text(
                'No Financial Data Available',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Financial metrics, earnings, and dividend data are not available for ${instrument.symbol}.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildResearchSlivers(Instrument instrument) {
    final isStock = instrument.type == 'stock' || instrument.type.isEmpty;
    final activeTab = isStock ? _selectedResearchTab : ResearchSubTab.aiSummary;
    final devilsKey = '${instrument.symbol}_devils_advocate';

    final aiBuilders = <WidgetBuilder>[
      (_) => UnifiedConvictionWidget(
            symbol: instrument.symbol,
            generativeService: widget.generativeService,
            currentPrice: instrument.quoteObj?.lastTradePrice,
          ),
      (_) => PriceTargetsWidget(
            symbol: instrument.symbol,
            generativeService: widget.generativeService,
          ),
      (_) => DeferredResearchCard(
            title: "Devil's Advocate",
            subtitle: 'Load AI bear case, key risks & counter-arguments',
            icon: Icons.balance_outlined,
            isExpanded: _expandedResearchKeys.contains(devilsKey),
            onToggle: () {
              setState(() {
                _expandedResearchKeys.add(devilsKey);
              });
            },
            childBuilder: (_) => DevilsAdvocateWidget(
              symbol: instrument.symbol,
              generativeService: widget.generativeService,
              currentPrice: instrument.quoteObj?.lastTradePrice,
            ),
          ),
    ];

    final smartMoneyBuilders = isStock
        ? <WidgetBuilder>[
            (_) => ShortInterestWidget(
                  brokerageUser: widget.brokerageUser,
                  service: widget.service,
                  instrument: instrument,
                ),
            (_) => RetailOrderFlowWidget(
                  brokerageUser: widget.brokerageUser,
                  service: widget.service,
                  instrument: instrument,
                ),
            (_) => InsiderActivityWidget(
                  brokerageUser: widget.brokerageUser,
                  service: widget.service,
                  instrument: instrument,
                  symbol: instrument.symbol,
                ),
            (_) => CongressTradingWidget(
                  symbol: instrument.symbol,
                  instrument: instrument,
                  brokerageUser: widget.brokerageUser,
                ),
            (_) => HedgeFundActivityWidget(
                  brokerageUser: widget.brokerageUser,
                  service: widget.service,
                  instrument: instrument,
                  symbol: instrument.symbol,
                ),
          ]
        : const <WidgetBuilder>[];

    final filingBuilders = isStock
        ? <WidgetBuilder>[
            (_) => SecDisclosuresWidget(symbol: instrument.symbol),
          ]
        : const <WidgetBuilder>[];

    final showAi = activeTab == ResearchSubTab.aiSummary ||
        activeTab == ResearchSubTab.all;
    final showSmartMoney = activeTab == ResearchSubTab.smartMoney ||
        activeTab == ResearchSubTab.all;
    final showFilings =
        activeTab == ResearchSubTab.filings || activeTab == ResearchSubTab.all;

    final lazyBuilders = <WidgetBuilder>[
      if (showAi) ...aiBuilders,
      if (showSmartMoney) ...smartMoneyBuilders,
      if (showFilings) ...filingBuilders,
    ];

    return [
      if (isStock)
        SliverToBoxAdapter(
          child: ResearchSubTabChips(
            selected: activeTab,
            showStockOnlyTabs: isStock,
            onSelected: (tab) {
              if (_selectedResearchTab == tab) return;
              setState(() {
                _selectedResearchTab = tab;
              });
            },
          ),
        ),
      if (showAi &&
          instrument.ratingsObj != null &&
          instrument.ratingsObj["summary"] != null) ...[
        _buildRatingsWidget(instrument),
      ],
      if (showAi && instrument.ratingsOverviewObj != null) ...[
        _buildRatingsOverviewWidget(instrument),
      ],
      if (lazyBuilders.isNotEmpty) buildLazyResearchSliverList(lazyBuilders),
    ];
  }

  Widget _buildNotesSliver(Instrument instrument) {
    if (auth.currentUser == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: InstrumentNoteWidget(
          instrument: instrument,
          userId: auth.currentUser?.uid,
          firestoreService: _firestoreService,
          generativeService: widget.generativeService,
        ),
      ),
    );
  }

  Widget _buildAlertsSliver(Instrument instrument) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        child: InstrumentAlertsWidget(
          instrument: instrument,
          userId: auth.currentUser?.uid,
        ),
      ),
    );
  }

  List<Widget> _buildNewsSlivers(Instrument instrument) {
    return [
      if (instrument.newsObj != null) ...[
        _buildNewsWidget(instrument),
      ],
      _buildNotesSliver(instrument),
      if (instrument.listsObj != null && instrument.listsObj!.isNotEmpty) ...[
        _buildListsWidget(instrument),
      ],
      if (instrument.similarObj != null &&
          instrument.similarObj!.isNotEmpty) ...[
        _buildSimilarWidget(instrument),
      ],
    ];
  }

  List<Widget> _buildFooterSlivers() {
    return [
      if (!kIsWeb) ...[
        const SliverToBoxAdapter(
            child: SizedBox(
          height: 25.0,
        )),
        SliverToBoxAdapter(
            child: AdBannerWidget(
          size: AdSize.mediumRectangle,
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
    ];
  }

  Future<void> _pullRefresh() async {
    setState(() {
      futureQuote = null;
      futureFundamentals = null;
      futureHistoricals = null;
      futureNews = null;
      //futureInstrumentOrders = null;
      //futureOptionOrders = null;
    });
  }

  /*
  void _handleSettingsChanged(dynamic settings) {
    setState(() {
      hasQuantityFilters = settings['hasQuantityFilters'];
      optionFilters = settings['optionFilters'];
      positionFilters = settings['positionFilters'];
    });
  }
  */

  Widget buildOverview(Instrument instrument) {
    // Keep the action row (and especially the Trade button) available even
    // while the quote is still loading or failed to load — the trade sheet
    // handles a missing market price with a clear error for market orders,
    // and limit orders don't need one.
    if (instrument.quoteObj == null && !instrument.tradeable) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      child: Row(
        children: <Widget>[
          if (instrument.tradeableChainId != null) ...[
            Expanded(
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  elevation: 0,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.table_chart_outlined, size: 18),
                label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Option Chain',
                        style: TextStyle(fontWeight: FontWeight.w600))),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => InstrumentOptionChainWidget(
                                widget.brokerageUser,
                                widget.service,
                                instrument,
                                analytics: widget.analytics,
                                observer: widget.observer,
                                generativeService: widget.generativeService,
                                user: widget.user,
                                userDocRef: widget.userDocRef,
                              )));
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  elevation: 0,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.tune, size: 18),
                label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Strategy',
                        style: TextStyle(fontWeight: FontWeight.w600))),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => StrategyBuilderWidget(
                                user: widget.brokerageUser,
                                service: widget.service,
                                instrument: instrument,
                                analytics: widget.analytics,
                                observer: widget.observer,
                                generativeService: widget.generativeService,
                                appUser: widget.user,
                                userDocRef: widget.userDocRef,
                              )));
                },
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (instrument.tradeable) ...[
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  elevation: 0,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.swap_horiz, size: 20),
                label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Trade',
                        style: TextStyle(fontWeight: FontWeight.bold))),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (context) => TradeInstrumentWidget(
                                widget.brokerageUser,
                                widget.service,
                                instrument: instrument,
                                positionType: "Buy",
                                analytics: widget.analytics,
                                observer: widget.observer,
                                initialIsPaperTrade: widget.initialIsPaperTrade,
                              )));
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Badge helpers extracted for reuse across detail & quote scroll rows.

  SingleChildScrollView _buildDetailScrollRow(
      InstrumentPosition ops, double valueFontSize, double labelFontSize,
      {double? concentration, double iconSize = 23.0}) {
    List<Widget> tiles = [];

    double? totalReturn = widget.brokerageUser
        .getDisplayValueInstrumentPosition(ops,
            displayValue: DisplayValue.totalReturn);
    String? totalReturnText = widget.brokerageUser
        .getDisplayText(totalReturn, displayValue: DisplayValue.totalReturn);

    double? totalReturnPercent = widget.brokerageUser
        .getDisplayValueInstrumentPosition(ops,
            displayValue: DisplayValue.totalReturnPercent);
    String? totalReturnPercentText = widget.brokerageUser.getDisplayText(
        totalReturnPercent,
        displayValue: DisplayValue.totalReturnPercent);

    double? todayReturn = widget.brokerageUser
        .getDisplayValueInstrumentPosition(ops,
            displayValue: DisplayValue.todayReturn);
    String? todayReturnText = widget.brokerageUser
        .getDisplayText(todayReturn, displayValue: DisplayValue.todayReturn);

    double? todayReturnPercent = widget.brokerageUser
        .getDisplayValueInstrumentPosition(ops,
            displayValue: DisplayValue.todayReturnPercent);
    String? todayReturnPercentText = widget.brokerageUser.getDisplayText(
        todayReturnPercent,
        displayValue: DisplayValue.todayReturnPercent);

    tiles = [
      if (concentration != null)
        Padding(
            padding: const EdgeInsets.all(summaryEgdeInset),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              PnlBadge(
                text: '${(concentration * 100).toStringAsFixed(1)}%',
                value: concentration >= 0.20 ? -1.0 : 0.0,
                fontSize: valueFontSize,
                neutral: concentration < 0.20,
              ),
              Text("Concentration", style: TextStyle(fontSize: labelFontSize))
            ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: todayReturnText,
                value: todayReturn,
                fontSize: valueFontSize),
            Text("Return Today", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: todayReturnPercentText,
                value: todayReturnPercent,
                fontSize: valueFontSize),
            Text("Return Today %", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: totalReturnText,
                value: totalReturn,
                fontSize: valueFontSize),
            Text("Total Return", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: totalReturnPercentText,
                value: totalReturnPercent,
                fontSize: valueFontSize),
            Text("Total Return %", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: widget.brokerageUser.getDisplayText(ops.totalCost,
                    displayValue: DisplayValue.totalCost),
                fontSize: valueFontSize,
                neutral: true),
            Text("Cost", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: widget.brokerageUser.getDisplayText(ops.averageBuyPrice!,
                    displayValue: DisplayValue.lastPrice),
                fontSize: valueFontSize,
                neutral: true),
            Text("Cost per share", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: formatCompactDateYear.format(ops.createdAt!),
                fontSize: valueFontSize,
                neutral: true),
            Text("Opened", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: formatCompactDateYear.format(ops.updatedAt!),
                fontSize: valueFontSize,
                neutral: true),
            Text("Updated", style: TextStyle(fontSize: labelFontSize))
          ])),
    ];
    return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ...tiles,
            ])));
  }

  SingleChildScrollView _buildQuoteScrollRow(
      Instrument ops, double valueFontSize, double labelFontSize,
      {double iconSize = 23.0}) {
    List<Widget> tiles = [];

    // double? totalReturn = 0;
    // widget.user
    //     .getPositionDisplayValue(ops, displayValue: DisplayValue.totalReturn);
    // String? totalReturnText = '';
    // widget.user
    //     .getDisplayText(totalReturn!, displayValue: DisplayValue.totalReturn);

    // double? totalReturnPercent = 0;
    // widget.user.getPositionDisplayValue(ops,
    //     displayValue: DisplayValue.totalReturnPercent);
    // String? totalReturnPercentText = widget.user.getDisplayText(
    //     totalReturnPercent!,
    //     displayValue: DisplayValue.totalReturnPercent);

    double? todayReturn = ops.quoteObj?.changeToday;
    String? todayReturnText = widget.brokerageUser.getDisplayText(
        todayReturn ?? 0,
        displayValue: DisplayValue.todayReturn);

    double? todayReturnPercent = ops.quoteObj?.changePercentToday;
    String? todayReturnPercentText = widget.brokerageUser.getDisplayText(
        todayReturnPercent ?? 0,
        displayValue: DisplayValue.todayReturnPercent);

    tiles = [
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: todayReturnText,
                value: todayReturn,
                fontSize: valueFontSize),
            Text("Change Today", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: todayReturnPercentText,
                value: todayReturnPercent,
                fontSize: valueFontSize),
            Text("Change Today %", style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: widget.brokerageUser.getDisplayText(
                    ops.quoteObj?.bidPrice ?? 0,
                    displayValue: DisplayValue.lastPrice),
                fontSize: valueFontSize,
                neutral: true),
            Text("Bid x ${ops.quoteObj?.bidSize ?? 0}",
                style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: widget.brokerageUser.getDisplayText(
                    ops.quoteObj?.askPrice ?? 0,
                    displayValue: DisplayValue.lastPrice),
                fontSize: valueFontSize,
                neutral: true),
            Text("Ask x ${ops.quoteObj?.askSize ?? 0}",
                style: TextStyle(fontSize: labelFontSize))
          ])),
      Padding(
          padding: const EdgeInsets.all(summaryEgdeInset),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            PnlBadge(
                text: widget.brokerageUser.getDisplayText(
                    ops.quoteObj?.adjustedPreviousClose ?? 0,
                    displayValue: DisplayValue.lastPrice),
                fontSize: valueFontSize,
                neutral: true),
            Text("Previous Close", style: TextStyle(fontSize: labelFontSize))
          ])),
    ];
    return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ...tiles,
            ])));
  }

  Widget quoteWidget(Instrument instrument) {
    if (instrument.quoteObj == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final quote = instrument.quoteObj!;
    final displayPrice =
        quote.lastExtendedHoursTradePrice ?? quote.lastTradePrice ?? 0.0;
    final isExtendedHours = quote.lastExtendedHoursTradePrice != null;

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            title: "Market Quote",
            subtitle: isExtendedHours
                ? 'Extended hours trading'
                : 'Real-time market quote',
            icon: Icons.show_chart_outlined,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isExtendedHours) ...[
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'EXTENDED',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.purple,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  formatCurrency.format(displayPrice),
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.4),
              ),
            ),
            color: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.25),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildQuoteScrollRow(
                    instrument,
                    badgeValueFontSize,
                    badgeLabelFontSize,
                    iconSize: 27.0,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget fundamentalsWidget(Instrument instrument) {
    if (instrument.fundamentalsObj == null) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final f = instrument.fundamentalsObj!;
    final etp = instrument.etpDetails;

    final stats = <Map<String, String>>[];
    if (f.open != null) {
      stats.add({"label": "Open", "value": formatCurrency.format(f.open)});
    }
    if (f.high != null) {
      stats.add({"label": "High", "value": formatCurrency.format(f.high)});
    }
    if (f.low != null) {
      stats.add({"label": "Low", "value": formatCurrency.format(f.low)});
    }
    if (f.high52Weeks != null) {
      stats.add(
          {"label": "52W High", "value": formatCurrency.format(f.high52Weeks)});
    }
    if (f.low52Weeks != null) {
      stats.add(
          {"label": "52W Low", "value": formatCurrency.format(f.low52Weeks)});
    }
    if (f.volume != null) {
      stats.add(
          {"label": "Volume", "value": formatCompactNumber.format(f.volume)});
    }
    if (f.averageVolume != null) {
      stats.add({
        "label": "Avg Vol",
        "value": formatCompactNumber.format(f.averageVolume)
      });
    }
    if (f.averageVolume30Days != null) {
      stats.add({
        "label": "Avg Vol (30D)",
        "value": formatCompactNumber.format(f.averageVolume30Days)
      });
    }
    if (f.marketCap != null) {
      stats.add({
        "label": "Mkt Cap",
        "value": formatCompactNumber.format(f.marketCap)
      });
    }
    if (f.sharesOutstanding != null) {
      stats.add({
        "label": "Shares Out",
        "value": formatCompactNumber.format(f.sharesOutstanding)
      });
    }
    if (f.float != null) {
      stats.add(
          {"label": "Float", "value": formatCompactNumber.format(f.float)});
    }
    if (instrument.maintenanceRatio != null) {
      stats.add({
        "label": "Maint Req",
        "value": formatPercentage.format(instrument.maintenanceRatio)
      });
    }
    if (f.peRatio != null) {
      stats
          .add({"label": "P/E Ratio", "value": formatNumber.format(f.peRatio)});
    }
    if (f.pbRatio != null) {
      stats
          .add({"label": "P/B Ratio", "value": formatNumber.format(f.pbRatio)});
    }
    if (f.dividendYield != null) {
      stats.add({
        "label": "Div Yield",
        "value": formatNumber.format(f.dividendYield)
      });
    }
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            title: "Fundamentals",
            icon: Icons.analytics_outlined,
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8.0),
                    child: Wrap(
                      runSpacing: 12,
                      children: stats
                          .map((s) => SizedBox(
                              width: (MediaQuery.of(context).size.width - 64) /
                                  3, // 3 columns approx
                              child: _buildStatItem(s["label"]!, s["value"]!)))
                          .toList(),
                    ),
                  ),
                  if (f.description.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Divider(),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text("About",
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Text(f.description,
                            style: const TextStyle(
                                height: 1.4, fontSize: 14, color: Colors.grey)))
                  ],
                  if (f.sector.isNotEmpty ||
                      f.industry.isNotEmpty ||
                      f.ceo.isNotEmpty) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Divider(),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: Text("Profile",
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                    if (f.sector.isNotEmpty)
                      _buildFundamentalRow("Sector", f.sector),
                    if (f.industry.isNotEmpty)
                      _buildFundamentalRow("Industry", f.industry),
                    if (f.numEmployees != null)
                      _buildFundamentalRow("Employees",
                          formatCompactNumber.format(f.numEmployees!)),
                    if (f.yearFounded != null)
                      _buildFundamentalRow("Founded", f.yearFounded.toString()),
                    if (instrument.listDate != null)
                      _buildFundamentalRow("List Date",
                          formatShortDate.format(instrument.listDate!)),
                    if (f.headquartersCity.isNotEmpty)
                      _buildFundamentalRow("Headquarters",
                          "${f.headquartersCity}, ${f.headquartersState}"),
                    if (instrument.country.isNotEmpty)
                      _buildFundamentalRow("Country", instrument.country),
                    if (f.ceo.isNotEmpty) _buildFundamentalRow("CEO", f.ceo),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8.0),
                    child: Divider(),
                  ),
                  _buildFundamentalRow(
                      "Type",
                      instrument.type == "stock"
                          ? "Stock"
                          : (instrument.type == "etp"
                              ? "Exchange Traded Product"
                              : instrument.type)),
                  if (instrument.type == "etp" && etp != null) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text("ETF Details",
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold))),
                    ),
                    if (etp["inception_date"] != null)
                      _buildFundamentalRow(
                          "Inception",
                          formatShortDate
                              .format(DateTime.parse(etp["inception_date"]))),
                    if (etp["aum"] != null)
                      _buildFundamentalRow(
                          "AUM",
                          formatCompactCurrency
                              .format(double.parse(etp["aum"]))),
                    if (etp["gross_expense_ratio"] != null)
                      _buildFundamentalRow(
                          "Expense Ratio",
                          formatPercentage.format(
                              double.tryParse(etp["gross_expense_ratio"])! /
                                  100)),
                    if (etp["sec_yield"] != null)
                      _buildFundamentalRow(
                          "SEC Yield",
                          formatPercentage.format(
                              double.tryParse(etp["sec_yield"])! / 100)),
                    if (etp["month_end_date"] != null &&
                        etp["month_end_performance"]?["market"]?["1Y"] != null)
                      ListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -3),
                        title: const Text("Month Performance",
                            style: TextStyle(fontSize: 14)),
                        subtitle: Text("1 year to ${etp["month_end_date"]}",
                            style: const TextStyle(fontSize: 12)),
                        trailing: Text(
                            formatPercentage.format(double.tryParse(
                                    etp["month_end_performance"]["market"]
                                        ["1Y"])! /
                                100),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w500)),
                      ),
                    if (etp["quarter_end_date"] != null &&
                        etp["quarter_end_performance"]?["market"]
                                ?["since_inception"] !=
                            null)
                      ListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -3),
                        title: const Text("Quarter Performance",
                            style: TextStyle(fontSize: 14)),
                        subtitle: Text(
                            "Since inception to ${etp["quarter_end_date"]}",
                            style: const TextStyle(fontSize: 12)),
                        trailing: Text(
                            formatPercentage.format(double.tryParse(
                                    etp["quarter_end_performance"]["market"]
                                        ["since_inception"])! /
                                100),
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w500)),
                      ),
                    if (etp["is_inverse"] == true ||
                        etp["is_leveraged"] == true ||
                        etp["is_volatility_linked"] == true ||
                        etp["is_crypto_futures"] == true ||
                        etp["is_actively_managed"] == true)
                      ListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -2),
                        title: const Text("Characteristics",
                            style: TextStyle(fontSize: 14)),
                        subtitle: Wrap(
                          spacing: 6,
                          runSpacing: 0,
                          children: [
                            if (etp["is_inverse"] == true)
                              const Chip(
                                  label: Text("Inverse",
                                      style: TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  labelPadding:
                                      EdgeInsets.symmetric(horizontal: 8)),
                            if (etp["is_leveraged"] == true)
                              const Chip(
                                  label: Text("Leveraged",
                                      style: TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  labelPadding:
                                      EdgeInsets.symmetric(horizontal: 8)),
                            if (etp["is_volatility_linked"] == true)
                              const Chip(
                                  label: Text("Volatility",
                                      style: TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  labelPadding:
                                      EdgeInsets.symmetric(horizontal: 8)),
                            if (etp["is_crypto_futures"] == true)
                              const Chip(
                                  label: Text("Crypto",
                                      style: TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  labelPadding:
                                      EdgeInsets.symmetric(horizontal: 8)),
                            if (etp["is_actively_managed"] == true)
                              const Chip(
                                  label: Text("Active",
                                      style: TextStyle(fontSize: 11)),
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  labelPadding:
                                      EdgeInsets.symmetric(horizontal: 8)),
                          ],
                        ),
                      ),
                    if (etp["total_holdings"] != null)
                      ListTile(
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -3),
                        title: const Text("Holdings",
                            style: TextStyle(fontSize: 14)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(formatNumber.format(etp["total_holdings"]),
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w500)),
                            const SizedBox(width: 4),
                            SizedBox(
                              height: 24,
                              width: 24,
                              child: IconButton(
                                iconSize: 16,
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.info_outline),
                                onPressed: () =>
                                    _showHoldingsDialog(context, instrument),
                              ),
                            )
                          ],
                        ),
                      ),
                  ],
                  if (f.marketDate != null) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.0),
                      child: Divider(),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        "Data as of ${formatShortDate.format(f.marketDate!)}",
                        style:
                            const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required String title,
    Widget? trailing,
    String? subtitle,
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 6.0),
      child: Row(
        children: [
          if (icon != null) ...[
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
                icon,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        fontSize: 19,
                      ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _buildFundamentalRow(String title, String value) {
    return ListTile(
      dense: true,
      visualDensity: const VisualDensity(vertical: -3),
      title: Text(title, style: const TextStyle(fontSize: 14)),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 200),
        child: Text(value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 2),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  void _showHoldingsDialog(BuildContext context, Instrument instrument) {
    showDialog<String>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
              title: Text('${instrument.symbol} Holdings'),
              content: SizedBox(
                width: double.maxFinite,
                child: SingleChildScrollView(
                  child: Table(
                    border: TableBorder.all(
                        color: Theme.of(context).dividerColor, width: 0.5),
                    columnWidths: const {
                      0: FlexColumnWidth(4),
                      1: FlexColumnWidth(1)
                    },
                    children: [
                      for (var holding
                          in instrument.etpDetails["holdings"]) ...[
                        TableRow(children: [
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: SelectableText(holding["name"]),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(8.0),
                            child: SelectableText(holding["weight"]),
                          ),
                        ])
                      ]
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text('OK'),
                ),
              ],
            ));
  }

  Widget _buildRatingsWidget(Instrument instrument) {
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            title: "Analyst Ratings",
            icon: Icons.rate_review_outlined,
          ),
          GridView.count(
            crossAxisCount: 3,
            childAspectRatio: 1.0,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              _buildRatingCard(
                context,
                "Buy",
                instrument.ratingsObj["summary"]["num_buy_ratings"],
                Colors.green,
                instrument.ratingsObj["ratings"],
                "buy",
              ),
              _buildRatingCard(
                context,
                "Hold",
                instrument.ratingsObj["summary"]["num_hold_ratings"],
                Colors.amber.shade700,
                instrument.ratingsObj["ratings"],
                "hold",
              ),
              _buildRatingCard(
                context,
                "Sell",
                instrument.ratingsObj["summary"]["num_sell_ratings"],
                Colors.red,
                instrument.ratingsObj["ratings"],
                "sell",
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRatingCard(BuildContext context, String title, int? count,
      Color color, List<dynamic> ratings, String type) {
    IconData icon;
    switch (type) {
      case 'buy':
        icon = Icons.trending_up;
        break;
      case 'sell':
        icon = Icons.trending_down;
        break;
      default:
        icon = Icons.trending_flat;
    }

    return Card(
      elevation: 0,
      color: color.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          showDialog<String>(
            context: context,
            builder: (BuildContext context) => AlertDialog(
              title: Text('$title Ratings'),
              content: SingleChildScrollView(
                  child: Column(children: [
                for (var rating in ratings) ...[
                  if (rating["type"] == type) ...[
                    if (rating["text"] != null) Text("${rating["text"]}\n"),
                    if (rating["published_at"] != null) ...[
                      Text(
                          "${formatLongDate.format(DateTime.tryParse(rating["published_at"].toString()) ?? DateTime.now())}\n",
                          style: const TextStyle(fontSize: 11.0)),
                    ]
                  ]
                ]
              ])),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.pop(context, 'OK'),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(
              count != null ? formatCompactNumber.format(count) : "-",
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRatingsOverviewWidget(Instrument instrument) {
    final overview = instrument.ratingsOverviewObj;
    if (overview == null || overview is! Map) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }

    final fairValueMap = overview["fair_value"];
    final fairValueVal = (fairValueMap is Map && fairValueMap["value"] != null)
        ? double.tryParse(fairValueMap["value"].toString())
        : null;

    final economicMoat = overview["economic_moat"]?.toString();
    final starRatingStr = overview["star_rating"]?.toString();
    final starRating =
        starRatingStr != null ? int.tryParse(starRatingStr) : null;
    final stewardship = overview["stewardship"]?.toString();
    final uncertainty = overview["uncertainty"]?.toString();
    final reportTitle = overview["report_title"]?.toString();

    final updatedAt = overview["report_updated_at"] != null
        ? DateTime.tryParse(overview["report_updated_at"].toString())
        : null;
    final publishedAt = overview["report_published_at"] != null
        ? DateTime.tryParse(overview["report_published_at"].toString())
        : null;
    final source = overview["source"]?.toString();
    final sourceSuffix =
        (source != null && source.isNotEmpty && source != 'null')
            ? " by ${source.capitalize()}"
            : "";

    String? reportSubtitle;
    if (updatedAt != null) {
      reportSubtitle = "Updated ${formatDate.format(updatedAt)}$sourceSuffix";
    } else if (publishedAt != null) {
      reportSubtitle =
          "Published ${formatDate.format(publishedAt)}$sourceSuffix";
    } else if (sourceSuffix.isNotEmpty) {
      reportSubtitle = source!.capitalize();
    }

    final downloadUrl = overview["download_url"]?.toString();

    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            title: "Research & Valuation",
            icon: Icons.menu_book_outlined,
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (fairValueVal != null) ...[
                  ListTile(
                    title: const Text("Fair Value"),
                    trailing: Text(formatCurrency.format(fairValueVal),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w500)),
                  ),
                ],
                if (economicMoat != null &&
                    economicMoat.isNotEmpty &&
                    economicMoat != "null") ...[
                  ListTile(
                    title: const Text("Economic Moat"),
                    trailing: Text(economicMoat.capitalize(),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w500)),
                  ),
                ],
                if (starRating != null && starRating > 0) ...[
                  ListTile(
                      title: const Text("Star Rating"),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < starRating; i++) ...[
                            const Icon(Icons.star, color: Colors.amber),
                          ]
                        ],
                      )),
                ],
                if (stewardship != null &&
                    stewardship.isNotEmpty &&
                    stewardship != "null") ...[
                  ListTile(
                    title: const Text("Stewardship"),
                    trailing: Text(stewardship.capitalize(),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w500)),
                  ),
                ],
                if (uncertainty != null &&
                    uncertainty.isNotEmpty &&
                    uncertainty != "null") ...[
                  ListTile(
                    title: const Text("Uncertainty"),
                    trailing: Text(
                        uncertainty.replaceAll('_', ' ').capitalize(),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w500)),
                  ),
                ],
                if ((reportTitle != null && reportTitle.isNotEmpty) ||
                    reportSubtitle != null) ...[
                  ListTile(
                    title: (reportTitle != null && reportTitle.isNotEmpty)
                        ? Text(
                            reportTitle,
                            style: const TextStyle(
                                fontSize: 16.0, fontWeight: FontWeight.w500),
                          )
                        : null,
                    subtitle: reportSubtitle != null
                        ? Text(reportSubtitle,
                            style: const TextStyle(fontSize: 14))
                        : null,
                  ),
                ],
                if (downloadUrl != null &&
                    downloadUrl.isNotEmpty &&
                    downloadUrl != "null") ...[
                  Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        TextButton(
                          child: const Text('DOWNLOAD REPORT'),
                          onPressed: () async {
                            var uri = Uri.tryParse(downloadUrl);
                            if (uri != null && await canLaunchUrl(uri)) {
                              await launchUrl(uri);
                            }
                          },
                        ),
                      ]),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEarningsWidget(Instrument instrument) {
    dynamic futureEarning;
    dynamic pastEarning;
    final earnings = instrument.earningsObj!;
    if (earnings.isNotEmpty) {
      futureEarning = earnings[earnings.length - 1];
      pastEarning = earnings[earnings.length - 2];
    }

    return SliverToBoxAdapter(
      child: ValueListenableBuilder<bool>(
          valueListenable: _showAllEarningsNotifier,
          builder: (context, showAllEarnings, child) {
            final displayCount = showAllEarnings
                ? earnings.length
                : (earnings.length > 3 ? 3 : earnings.length);
            final displayEarnings = earnings.take(displayCount).toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSectionHeader(
                  title: "Earnings Reports",
                  icon: Icons.event_note_outlined,
                ),
                Card(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displayEarnings.length,
                    separatorBuilder: (context, index) => const Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                    ),
                    itemBuilder: (context, index) {
                      var earning = displayEarnings[index];
                      final reportDate = earning["report"]?["date"];
                      final eventDate = reportDate is String
                          ? DateTime.tryParse(reportDate)
                          : null;
                      final isFutureEvent = eventDate != null &&
                          eventDate.isAfter(DateTime.now());
                      return Column(
                        children: [
                          ListTile(
                            onTap: eventDate == null || isFutureEvent
                                ? null
                                : () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => EventStudyWidget(
                                          initialSymbol: instrument.symbol,
                                          initialEventDate: eventDate,
                                        ),
                                      ),
                                    );
                                  },
                            leading: eventDate == null
                                ? null
                                : Icon(Icons.event_available,
                                    color: isFutureEvent
                                        ? Colors.grey
                                        : Colors.teal),
                            title: Text(
                              "${earning!["year"] ?? ''} Q${earning!["quarter"] ?? ''}"
                                  .trim(),
                              style: const TextStyle(
                                  fontSize: 16.0, fontWeight: FontWeight.w500),
                            ),
                            subtitle: earning!["report"] != null
                                ? Text(
                                    "Report${earning!["report"]["verified"] == true ? "ed" : "ing"}${earning!["report"]["date"] != null ? " ${formatDate.format(DateTime.tryParse(earning!["report"]["date"].toString()) ?? DateTime.now())}" : ""}${earning!["report"]["timing"] != null ? " ${earning!["report"]["timing"]}" : ""}",
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.color,
                                    ))
                                : null,
                            trailing: (earning!["eps"] != null &&
                                    (earning!["eps"]["estimate"] != null ||
                                        earning!["eps"]["actual"] != null))
                                ? Wrap(spacing: 16.0, children: [
                                    if (earning!["eps"]["estimate"] != null &&
                                        double.tryParse(earning!["eps"]
                                                    ["estimate"]
                                                .toString()) !=
                                            null) ...[
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text("Estimate",
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  color: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.color)),
                                          Text(
                                              formatCurrency.format(
                                                  double.tryParse(
                                                      earning!["eps"]
                                                              ["estimate"]
                                                          .toString())!),
                                              style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w500)),
                                        ],
                                      )
                                    ],
                                    if (earning!["eps"]["actual"] != null &&
                                        double.tryParse(earning!["eps"]
                                                    ["actual"]
                                                .toString()) !=
                                            null) ...[
                                      Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text("Actual",
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  color: Theme.of(context)
                                                      .textTheme
                                                      .bodySmall
                                                      ?.color)),
                                          Text(
                                              formatCurrency.format(
                                                  double.tryParse(
                                                      earning!["eps"]["actual"]
                                                          .toString())!),
                                              style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.bold))
                                        ],
                                      )
                                    ]
                                  ])
                                : (eventDate == null
                                    ? null
                                    : const Icon(Icons.chevron_right)),
                          ),
                          if (earning!["call"] != null &&
                              ((pastEarning != null &&
                                      pastEarning["year"] == earning!["year"] &&
                                      pastEarning["quarter"] ==
                                          earning!["quarter"]) ||
                                  (futureEarning != null &&
                                      futureEarning["year"] ==
                                          earning!["year"] &&
                                      futureEarning["quarter"] ==
                                          earning!["quarter"]))) ...[
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (earning!["report"] != null &&
                                      earning!["report"]["verified"] !=
                                          true) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      "Report${earning!["report"]["verified"] == true ? "ed" : "ing"}${earning!["report"]["date"] != null ? " ${formatDate.format(DateTime.tryParse(earning!["report"]["date"].toString()) ?? DateTime.now())}" : ""}${earning!["report"]["timing"] != null ? " ${earning!["report"]["timing"]}" : ""}",
                                      style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w500),
                                    ),
                                    if (earning!["call"]["datetime"] != null)
                                      Text(
                                        formatLongDate.format(DateTime.tryParse(
                                                earning!["call"]["datetime"]
                                                    .toString()) ??
                                            DateTime.now()),
                                        style: TextStyle(
                                            fontSize: 14,
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.color),
                                      ),
                                  ],
                                  Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: <Widget>[
                                        if (earning!["call"]["replay_url"] !=
                                            null) ...[
                                          TextButton(
                                            child:
                                                const Text('LISTEN TO REPLAY'),
                                            onPressed: () async {
                                              var url = earning!["call"]
                                                  ["replay_url"];
                                              var uri = Uri.parse(url);
                                              await canLaunchUrl(uri)
                                                  ? await launchUrl(uri)
                                                  : throw 'Could not launch $url';
                                            },
                                          ),
                                        ],
                                        if (earning!["call"]["broadcast_url"] !=
                                            null) ...[
                                          const SizedBox(width: 8),
                                          TextButton(
                                            child: const Text(
                                                'LISTEN TO BROADCAST'),
                                            onPressed: () async {
                                              var url = earning!["call"]
                                                  ["broadcast_url"];
                                              var uri = Uri.parse(url);
                                              await canLaunchUrl(uri)
                                                  ? await launchUrl(uri)
                                                  : throw 'Could not launch $url';
                                            },
                                          ),
                                        ],
                                      ])
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                if (earnings.length > 3)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                        onPressed: () {
                          _showAllEarningsNotifier.value = !showAllEarnings;
                        },
                        icon: Icon(showAllEarnings
                            ? Icons.expand_less
                            : Icons.expand_more),
                        label: Text(showAllEarnings
                            ? 'Show Less'
                            : 'Show All (${earnings.length})')),
                  ),
                const SizedBox(height: 16),
              ],
            );
          }),
    );
  }

  Widget _buildDividendsWidget(Instrument instrument) {
    return SliverToBoxAdapter(
        child: ShrinkWrappingViewport(offset: ViewportOffset.zero(), slivers: [
      SliverToBoxAdapter(
        child: _buildSectionHeader(
          title: "Income",
          icon: Icons.payments_outlined,
        ),
      ),
      IncomeTransactionsWidget(
          widget.brokerageUser,
          widget.service,
          Provider.of<DividendStore>(context, listen: false),
          Provider.of<InstrumentPositionStore>(context, listen: false),
          Provider.of<InstrumentOrderStore>(context, listen: false),
          Provider.of<ChartSelectionStore>(context, listen: false),
          transactionSymbolFilters: [instrument.symbol],
          showChips: false,
          showList: true,
          showFooter: false,
          showYield: true,
          showHeader: false,
          analytics: widget.analytics,
          observer: widget.observer),
      const SliverToBoxAdapter(child: SizedBox(height: 16)),
    ]));
  }

  Widget _buildSplitsWidget(Instrument instrument) {
    var splits = instrument.splitsObj ?? [];
    return SliverToBoxAdapter(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            title: "Stock Splits",
            icon: Icons.call_split_outlined,
            trailing: TextButton.icon(
              icon: const Icon(Icons.history, size: 14),
              label: const Text('Adjustments', style: TextStyle(fontSize: 12)),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => CorporateActionsWidget(
                      brokerageUser: widget.brokerageUser,
                      service: widget.service,
                      filterSymbol: instrument.symbol,
                      filterInstrumentId: instrument.id,
                    ),
                  ),
                );
              },
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 4),
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: splits.length,
              separatorBuilder: (context, index) => const Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
              ),
              itemBuilder: (BuildContext context, int index) {
                var rawSplit =
                    splits[index]; // Note: Assumes splitsObj existence
                model.Split splitObj;
                if (rawSplit is model.Split) {
                  splitObj = rawSplit;
                } else {
                  splitObj = model.Split.fromJson(rawSplit);
                }
                var splitText = splitObj.formattedRatio;
                var dateStr = splitObj.executionDate != null
                    ? formatDate.format(splitObj.executionDate!)
                    : (rawSplit is Map && rawSplit['execution_date'] != null
                        ? rawSplit['execution_date'].toString()
                        : 'Unknown date');
                return ListTile(
                  title: Text(
                    splitText,
                    style: const TextStyle(
                        fontSize: 16.0, fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text("Ex-Date: $dateStr",
                      style: TextStyle(
                          fontSize: 14,
                          color: Theme.of(context).textTheme.bodySmall?.color)),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildSimilarWidget(Instrument instrument) {
    final similar = instrument.similarObj!;

    return SliverToBoxAdapter(
        child: ValueListenableBuilder<bool>(
            valueListenable: _showAllSimilarNotifier,
            builder: (context, showAllSimilar, child) {
              final displayCount = showAllSimilar
                  ? similar.length
                  : (similar.length > 3 ? 3 : similar.length);

              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionHeader(
                      title: "People Also Own",
                      icon: Icons.interests_outlined,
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
                      child: ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: displayCount,
                          separatorBuilder: (context, index) => const Divider(
                                height: 1,
                                indent: 72,
                                endIndent: 16,
                              ),
                          itemBuilder: (BuildContext context, int index) {
                            var logoUrl = similar[index]["logo_url"]
                                ?.toString()
                                .replaceAll("https:////", "https://");
                            return InkWell(
                              onTap: () async {
                                var similarInstruments = await widget.service
                                    .getInstrumentsByIds(
                                        widget.brokerageUser,
                                        Provider.of<InstrumentStore>(context,
                                            listen: false),
                                        [similar[index]["instrument_id"]]);
                                if (logoUrl != null &&
                                    logoUrl != similarInstruments[0].logoUrl &&
                                    auth.currentUser != null) {
                                  similarInstruments[0].logoUrl = logoUrl;
                                  await _firestoreService
                                      .upsertInstrument(similarInstruments[0]);
                                }
                                if (context.mounted) {
                                  Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                          builder: (context) =>
                                              InstrumentWidget(
                                                widget.brokerageUser,
                                                widget.service,
                                                similarInstruments[0],
                                                analytics: widget.analytics,
                                                observer: widget.observer,
                                                generativeService:
                                                    widget.generativeService,
                                                user: widget.user,
                                                userDocRef: widget.userDocRef,
                                              )));
                                }
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16.0, vertical: 12.0),
                                child: Row(
                                  children: [
                                    Hero(
                                      tag: 'logo_${similar[index]["symbol"]}',
                                      child: logoUrl != null
                                          ? ClipOval(
                                              child: CachedNetworkImage(
                                                imageUrl: logoUrl,
                                                width: 40,
                                                height: 40,
                                                fit: BoxFit.cover,
                                                errorWidget: (context, url,
                                                        error) =>
                                                    CircleAvatar(
                                                        radius: 20,
                                                        child: Text(
                                                            similar[index]
                                                                    ["symbol"]
                                                                .substring(
                                                                    0, 1),
                                                            style:
                                                                const TextStyle(
                                                                    fontSize:
                                                                        16))),
                                              ),
                                            )
                                          : CircleAvatar(
                                              radius: 20,
                                              child: Text(
                                                  similar[index]["symbol"]
                                                      .substring(0, 1),
                                                  style: const TextStyle(
                                                      fontSize: 16))),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "${similar[index]["symbol"]}",
                                            style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w500),
                                          ),
                                          Text(
                                            "${similar[index]["name"]}",
                                            style: TextStyle(
                                                fontSize: 14,
                                                color: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.color),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right,
                                      color: Colors.grey,
                                    )
                                  ],
                                ),
                              ),
                            );
                          }),
                    ),
                    if (similar.length > 5)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                            onPressed: () {
                              _showAllSimilarNotifier.value = !showAllSimilar;
                            },
                            icon: Icon(showAllSimilar
                                ? Icons.expand_less
                                : Icons.expand_more),
                            label: Text(showAllSimilar
                                ? 'Show Less'
                                : 'Show All (${similar.length})')),
                      ),
                    const SizedBox(height: 16),
                  ]);
            }));
  }

  void _showCreateListDialog(Function onListCreated) {
    final TextEditingController nameController = TextEditingController();
    String selectedEmoji = "💡";
    final List<String> emojis = [
      "💡",
      "🔥",
      "🚀",
      "💰",
      "📈",
      "📉",
      "👀",
      "❤️",
      "⭐",
      "⚠️"
    ];

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStateDialog) {
          return AlertDialog(
            title: const Text("Create New List"),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: "List Name"),
                ),
                const SizedBox(height: 16),
                const Text("Select Icon"),
                Wrap(
                  spacing: 8.0,
                  children: emojis.map((emoji) {
                    return ChoiceChip(
                      label: Text(emoji, style: const TextStyle(fontSize: 24)),
                      selected: selectedEmoji == emoji,
                      onSelected: (bool selected) {
                        setStateDialog(() {
                          selectedEmoji = emoji;
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
            actions: [
              TextButton(
                child: const Text("Cancel"),
                onPressed: () => Navigator.pop(context),
              ),
              TextButton(
                child: const Text("Create"),
                onPressed: () async {
                  if (nameController.text.isNotEmpty) {
                    try {
                      await widget.service.createList(
                          widget.brokerageUser, nameController.text,
                          emoji: selectedEmoji);
                      if (context.mounted) {
                        Navigator.pop(context);
                        onListCreated();
                      }
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text("Error: $e")));
                      }
                    }
                  }
                },
              ),
            ],
          );
        });
      },
    );
  }

  void _showAddToListDialog() {
    var futureAllLists = widget.service.getAllLists(widget.brokerageUser);
    Set<String>? selectedListIds;
    showDialog(
        context: context,
        builder: (context) {
          return StatefulBuilder(builder: (context, setStateDialog) {
            return AlertDialog(
              title: const Text("Add to List"),
              content: FutureBuilder<List<Watchlist>>(
                future: futureAllLists,
                builder: (context, snapshot) {
                  if (snapshot.hasData) {
                    var allLists = snapshot.data!;
                    selectedListIds ??= widget.instrument.listsObj
                            ?.map((e) => e['id'].toString())
                            .toSet() ??
                        {};

                    return SizedBox(
                      width: double.maxFinite,
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: allLists.length,
                        itemBuilder: (context, index) {
                          var list = allLists[index];
                          var isInList = selectedListIds!.contains(list.id);
                          return CheckboxListTile(
                            title: Text(
                                "${list.iconEmoji ?? ''} ${list.displayName}"
                                    .trim()),
                            value: isInList,
                            onChanged: (value) async {
                              setStateDialog(() {
                                if (value == true) {
                                  selectedListIds!.add(list.id);
                                } else {
                                  selectedListIds!.remove(list.id);
                                }
                              });
                              try {
                                if (value == true) {
                                  await widget.service.addToList(
                                      widget.brokerageUser,
                                      list.id,
                                      widget.instrument.id);
                                } else {
                                  await widget.service.removeFromList(
                                      widget.brokerageUser,
                                      list.id,
                                      widget.instrument.id);
                                }

                                // Refresh lists in main widget
                                var newLists = await widget.service.getLists(
                                    widget.brokerageUser, widget.instrument.id);

                                if (mounted) {
                                  setState(() {
                                    widget.instrument.listsObj = newLists;
                                  });
                                  // setStateDialog(() {});
                                }
                              } catch (e) {
                                setStateDialog(() {
                                  if (value == true) {
                                    selectedListIds!.remove(list.id);
                                  } else {
                                    selectedListIds!.add(list.id);
                                  }
                                });
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text("Error: $e")));
                                }
                              }
                            },
                          );
                        },
                      ),
                    );
                  } else if (snapshot.hasError) {
                    return Text("Error: ${snapshot.error}");
                  }
                  return const Center(child: CircularProgressIndicator());
                },
              ),
              actions: [
                TextButton(
                    child: const Text("Create List"),
                    onPressed: () {
                      _showCreateListDialog(() {
                        setStateDialog(() {
                          futureAllLists =
                              widget.service.getAllLists(widget.brokerageUser);
                        });
                      });
                    }),
                TextButton(
                  child: const Text("Close"),
                  onPressed: () => Navigator.pop(context),
                )
              ],
            );
          });
        });
  }

  Widget _buildListsWidget(Instrument instrument) {
    final lists = instrument.listsObj!;
    final userLists = lists.where((l) => l["owner_type"] == "custom").toList();
    final rhLists = lists.where((l) => l["owner_type"] != "custom").toList();

    return SliverToBoxAdapter(
      child: ValueListenableBuilder<bool>(
          valueListenable: _showAllListsNotifier,
          builder: (context, showAllLists, child) {
            final rhDisplayCount = showAllLists
                ? rhLists.length
                : (rhLists.length > 3 ? 3 : rhLists.length);

            List<Widget> slivers = [];

            slivers.add(SliverToBoxAdapter(
              child: _buildSectionHeader(
                title: "Watchlists & Lists",
                icon: Icons.format_list_bulleted_outlined,
                trailing: IconButton(
                  icon: const Icon(Icons.playlist_add),
                  tooltip: 'Add to List',
                  onPressed: _showAddToListDialog,
                ),
              ),
            ));

            if (userLists.isNotEmpty) {
              if (rhLists.isNotEmpty) {
                slivers.add(const SliverToBoxAdapter(
                    child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 4.0),
                        child: Text("Your Lists",
                            style: TextStyle(fontWeight: FontWeight.bold)))));
              }
              slivers.add(SliverList(
                delegate: SliverChildBuilderDelegate(
                    (BuildContext context, int index) {
                  return _buildListItem(userLists[index]);
                }, childCount: userLists.length),
              ));
            }

            if (rhLists.isNotEmpty) {
              if (userLists.isNotEmpty) {
                slivers.add(const SliverToBoxAdapter(
                    child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 4.0),
                        child: Text("Robinhood Lists",
                            style: TextStyle(fontWeight: FontWeight.bold)))));
              }
              slivers.add(SliverList(
                delegate: SliverChildBuilderDelegate(
                    (BuildContext context, int index) {
                  return _buildListItem(rhLists[index]);
                }, childCount: rhDisplayCount),
              ));

              if (rhLists.length > 3) {
                slivers.add(SliverToBoxAdapter(
                    child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                      onPressed: () {
                        _showAllListsNotifier.value = !showAllLists;
                      },
                      icon: Icon(
                          showAllLists ? Icons.expand_less : Icons.expand_more),
                      label: Text(showAllLists
                          ? 'Show Less'
                          : 'Show All (${rhLists.length})')),
                )));
              }
              slivers
                  .add(const SliverToBoxAdapter(child: SizedBox(height: 16)));
            }

            return ShrinkWrappingViewport(
                offset: ViewportOffset.zero(), slivers: slivers);
          }),
    );
  }

  Widget _buildListItem(dynamic list) {
    return Column(
      children: [
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16.0),
          leading: list["image_urls"] != null
              ? ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: list["image_urls"]["circle_64:3"],
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorWidget: (context, url, error) =>
                        const CircleAvatar(child: Icon(Icons.list)),
                  ),
                )
              : (list["icon_emoji"] != null
                  ? CircleAvatar(
                      backgroundColor: Colors.transparent,
                      child: Text(list["icon_emoji"],
                          style: const TextStyle(fontSize: 24)))
                  : const CircleAvatar(
                      child: Icon(Icons.list),
                    )),
          title: Text(
            "${list["display_name"]}",
            style: const TextStyle(fontSize: 16.0, fontWeight: FontWeight.w500),
          ),
          subtitle: Text(
            "${list["item_count"]} items${list["display_description"] != null ? " • ${list["display_description"]}" : ""}",
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).textTheme.bodySmall?.color),
          ),
          trailing: const Icon(Icons.chevron_right, color: Colors.grey),
          onTap: () async {
            Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => ListWidget(widget.brokerageUser,
                        widget.service, list["id"].toString(),
                        analytics: widget.analytics,
                        observer: widget.observer,
                        generativeService: widget.generativeService,
                        user: widget.user,
                        userDocRef: widget.userDocRef,
                        ownerType: list["owner_type"] ?? "robinhood")));
          },
        ),
        const Divider(
          height: 1,
          indent: 72,
          endIndent: 16,
        )
      ],
    );
  }

  Widget _buildNewsWidget(Instrument instrument) {
    final news = instrument.newsObj!;

    return SliverToBoxAdapter(
      child: ValueListenableBuilder<bool>(
          valueListenable: _showAllNewsNotifier,
          builder: (context, showAllNews, child) {
            final displayCount =
                showAllNews ? news.length : (news.length > 3 ? 3 : news.length);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSectionHeader(
                  title: "News & Catalysts",
                  icon: Icons.newspaper_outlined,
                  trailing: TextButton.icon(
                    icon: const Icon(Icons.auto_awesome,
                        size: 16, color: Colors.amber),
                    label: const Text("AI Intelligence"),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => NewsIntelligenceWidget(
                            symbol: instrument.symbol,
                            rawArticles: instrument.newsObj,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Card(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: displayCount,
                    separatorBuilder: (context, index) => const Divider(
                      height: 1,
                    ),
                    itemBuilder: (BuildContext context, int index) {
                      var item = news[index];
                      return InkWell(
                        onTap: () async {
                          var url = item["url"];
                          var uri = Uri.parse(url);
                          await canLaunchUrl(uri)
                              ? await launchUrl(uri)
                              : throw 'Could not launch $url';
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16.0, vertical: 12.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          "${item["source"]}",
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12),
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          "• ${formatDate.format(DateTime.parse(item["published_at"]!))}",
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      "${item["title"]}",
                                      style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500),
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              if (item["preview_image_url"] != null &&
                                  item["preview_image_url"]
                                      .toString()
                                      .isNotEmpty) ...[
                                const SizedBox(width: 16),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8.0),
                                  child: CachedNetworkImage(
                                    imageUrl: item["preview_image_url"],
                                    width: 80,
                                    height: 80,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) => Container(
                                        color:
                                            Colors.grey.withValues(alpha: 0.1)),
                                    errorWidget: (context, url, error) =>
                                        const Icon(Icons.error),
                                  ),
                                ),
                              ]
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (news.length > 3)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                        onPressed: () {
                          _showAllNewsNotifier.value = !showAllNews;
                        },
                        icon: Icon(showAllNews
                            ? Icons.expand_less
                            : Icons.expand_more),
                        label: Text(showAllNews
                            ? 'Show Less'
                            : 'Show All (${news.length})')),
                  ),
                const SizedBox(height: 16),
              ],
            );
          }),
    );
  }

  Widget positionOrdersWidget(List<InstrumentOrder> positionOrders) {
    _updateBalances();
    var filteredPositionOrders = positionOrders
        .where((element) =>
            orderFilters.isEmpty || orderFilters.contains(element.state))
        .toList();
    filteredPositionOrders.sort((a, b) =>
        (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)));

    return SliverToBoxAdapter(
        child: ValueListenableBuilder<bool>(
            valueListenable: _showAllPositionOrdersNotifier,
            builder: (context, showAllPositionOrders, child) {
              final displayCount = showAllPositionOrders
                  ? filteredPositionOrders.length
                  : (filteredPositionOrders.length > 3
                      ? 3
                      : filteredPositionOrders.length);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    title: "Stock Orders",
                    subtitle:
                        "${formatCompactNumber.format(positionOrders.length)} orders • balance: ${positionOrdersBalance > 0 ? "+" : positionOrdersBalance < 0 ? "-" : ""}${formatCurrency.format(positionOrdersBalance.abs())}",
                    icon: Icons.receipt_long_outlined,
                    trailing: IconButton(
                        icon: const Icon(Icons.filter_list),
                        tooltip: 'Filter Orders',
                        onPressed: () {
                          showModalBottomSheet<void>(
                            context: context,
                            showDragHandle: true,
                            constraints: const BoxConstraints(maxHeight: 260),
                            builder: (BuildContext context) {
                              return Column(
                                mainAxisAlignment: MainAxisAlignment.start,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const ListTile(
                                    leading: Icon(Icons.filter_list),
                                    title: Text(
                                      "Filter Stock Orders",
                                      style: TextStyle(fontSize: 20.0),
                                    ),
                                  ),
                                  orderFilterWidget,
                                ],
                              );
                            },
                          );
                        }),
                  ),
                  Card(
                    margin:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                    child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: displayCount,
                        separatorBuilder: (context, index) => const Divider(
                              height: 1,
                              indent: 72,
                              endIndent: 16,
                            ),
                        itemBuilder: (BuildContext context, int index) {
                          var order = filteredPositionOrders[index];
                          return ListTile(
                            leading: CircleAvatar(
                                child: Text('${order.quantity!.round()}',
                                    style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold))),
                            title: Text(
                                "${order.side == "buy" ? "Buy" : order.side == "sell" ? "Sell" : order.side} ${order.quantity} at ${order.averagePrice != null ? formatCurrency.format(order.averagePrice) : (order.price != null ? formatCurrency.format(order.price) : "")}",
                                style: const TextStyle(
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.w500)),
                            subtitle: Text(
                                "${order.state} ${formatLocalDateTime(order.updatedAt!)}${order.trailingPeg != null ? "\nTrailing: ${order.trailingPeg!['percentage'] != null ? "${order.trailingPeg!['percentage']}%" : (order.trailingPeg!['price'] != null ? formatCompactNumber.format(double.tryParse(order.trailingPeg!['price']['amount'] ?? "0")) : "")}" : ""}",
                                style: TextStyle(
                                    fontSize: 14,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.color)),
                            trailing: Text(
                              (order.side == "sell" ? "+" : "-") +
                                  (order.averagePrice != null
                                      ? formatCurrency.format(
                                          order.averagePrice! * order.quantity!)
                                      : ""),
                              style: const TextStyle(
                                  fontSize: 16.0, fontWeight: FontWeight.bold),
                              textAlign: TextAlign.right,
                            ),
                            onTap: () {
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) => PositionOrderWidget(
                                            widget.brokerageUser,
                                            widget.service,
                                            order,
                                            generativeService:
                                                widget.generativeService,
                                            user: widget.user,
                                            userDocRef: widget.userDocRef,
                                            analytics: widget.analytics,
                                            observer: widget.observer,
                                          )));
                            },
                          );
                        }),
                  ),
                  if (filteredPositionOrders.length > 3)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                          onPressed: () {
                            _showAllPositionOrdersNotifier.value =
                                !showAllPositionOrders;
                          },
                          icon: Icon(showAllPositionOrders
                              ? Icons.expand_less
                              : Icons.expand_more),
                          label: Text(showAllPositionOrders
                              ? 'Show Less'
                              : 'Show All (${filteredPositionOrders.length})')),
                    ),
                  const SizedBox(height: 16),
                ],
              );
            }));
  }

  Widget _buildOptionOrdersWidget(List<OptionOrder> optionOrders) {
    _updateBalances();
    var filteredOptionOrders = optionOrders
        .where((element) =>
            orderFilters.isEmpty || orderFilters.contains(element.state))
        .toList();
    filteredOptionOrders.sort((a, b) =>
        (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)));

    return SliverToBoxAdapter(
        child: ValueListenableBuilder<bool>(
            valueListenable: _showAllOptionOrdersNotifier,
            builder: (context, showAllOptionOrders, child) {
              final displayCount = showAllOptionOrders
                  ? filteredOptionOrders.length
                  : (filteredOptionOrders.length > 3
                      ? 3
                      : filteredOptionOrders.length);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    title: "Option Orders",
                    subtitle:
                        "${formatCompactNumber.format(optionOrders.length)} orders • balance: ${optionOrdersPremiumBalance > 0 ? "+" : optionOrdersPremiumBalance < 0 ? "-" : ""}${formatCurrency.format(optionOrdersPremiumBalance.abs())}",
                    icon: Icons.receipt_outlined,
                    trailing: IconButton(
                        icon: const Icon(Icons.filter_list),
                        tooltip: 'Filter Orders',
                        onPressed: () {
                          showModalBottomSheet<void>(
                            context: context,
                            showDragHandle: true,
                            constraints: const BoxConstraints(maxHeight: 260),
                            builder: (BuildContext context) {
                              return Column(
                                mainAxisAlignment: MainAxisAlignment.start,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const ListTile(
                                    leading: Icon(Icons.filter_list),
                                    title: Text(
                                      "Filter Option Orders",
                                      style: TextStyle(fontSize: 20.0),
                                    ),
                                  ),
                                  orderFilterWidget,
                                ],
                              );
                            },
                          );
                        }),
                  ),
                  Card(
                    margin:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                    child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: displayCount,
                        separatorBuilder: (context, index) => const Divider(
                              height: 1,
                              indent: 72,
                              endIndent: 16,
                            ),
                        itemBuilder: (BuildContext context, int index) {
                          var optionOrder = filteredOptionOrders[index];

                          var subtitle = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    "${optionOrder.state.capitalize()} ${formatLocalDateTime(optionOrder.updatedAt!)}",
                                    style: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.color)),
                                if (optionOrder.optionEvents != null) ...[
                                  Text(
                                      "${optionOrder.optionEvents!.first.type == "expiration" ? "Expired" : (optionOrder.optionEvents!.first.type == "assignment" ? "Assigned" : (optionOrder.optionEvents!.first.type == "exercise" ? "Exercised" : optionOrder.optionEvents!.first.type))} ${formatCompactDate.format(optionOrder.optionEvents!.first.eventDate!)} at ${optionOrder.optionEvents!.first.underlyingPrice != null ? formatCurrency.format(optionOrder.optionEvents!.first.underlyingPrice) : ""}",
                                      style: TextStyle(
                                          fontSize: 14,
                                          color: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.color))
                                ]
                              ]);

                          return ListTile(
                            leading: CircleAvatar(
                                child: optionOrder.optionEvents != null
                                    ? const Icon(Icons.check)
                                    : Text('${optionOrder.quantity!.round()}',
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold))),
                            title: Text(
                                optionOrder.legs.isNotEmpty
                                    ? "${optionOrder.chainSymbol} \$${formatCompactNumber.format(optionOrder.legs.first.strikePrice)} ${optionOrder.strategy} ${optionOrder.legs.first.expirationDate != null ? formatCompactDate.format(optionOrder.legs.first.expirationDate!) : ''}"
                                        .trim()
                                    : "${optionOrder.chainSymbol} ${optionOrder.strategy}"
                                        .trim(),
                                style: const TextStyle(
                                    fontSize: 16.0,
                                    fontWeight: FontWeight.w500)),
                            subtitle: subtitle,
                            trailing: Text(
                              (optionOrder.direction == "credit" ? "+" : "-") +
                                  (optionOrder.processedPremium != null
                                      ? formatCurrency
                                          .format(optionOrder.processedPremium)
                                      : ""),
                              style: const TextStyle(
                                  fontSize: 16.0, fontWeight: FontWeight.bold),
                              textAlign: TextAlign.right,
                            ),
                            onTap: () {
                              Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (context) => OptionOrderWidget(
                                            widget.brokerageUser,
                                            widget.service,
                                            optionOrder,
                                            generativeService:
                                                widget.generativeService,
                                            user: widget.user,
                                            userDocRef: widget.userDocRef,
                                            analytics: widget.analytics,
                                            observer: widget.observer,
                                          )));
                            },
                          );
                        }),
                  ),
                  if (filteredOptionOrders.length > 3)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                          onPressed: () {
                            _showAllOptionOrdersNotifier.value =
                                !showAllOptionOrders;
                          },
                          icon: Icon(showAllOptionOrders
                              ? Icons.expand_less
                              : Icons.expand_more),
                          label: Text(showAllOptionOrders
                              ? 'Show Less'
                              : 'Show All (${filteredOptionOrders.length})')),
                    ),
                  const SizedBox(height: 16),
                ],
              );
            }));
  }

  Widget get openClosedFilterWidget {
    return SizedBox(
        height: 56,
        child: ListView.builder(
          padding: const EdgeInsets.all(4.0),
          scrollDirection: Axis.horizontal,
          itemBuilder: (context, index) {
            return Row(children: [
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.new_releases_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Open'),
                  selected: hasQuantityFilters[0],
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        hasQuantityFilters[0] = true;
                      } else {
                        hasQuantityFilters[0] = false;
                      }
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: Container(),
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Closed'),
                  selected: hasQuantityFilters[1],
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        hasQuantityFilters[1] = true;
                      } else {
                        hasQuantityFilters[1] = false;
                      }
                    });
                  },
                ),
              ),
              /*
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Long'),
                  selected: positionFilters.contains("long"),
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        positionFilters.add("long");
                      } else {
                        positionFilters.removeWhere((String name) {
                          return name == "long";
                        });
                      }
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Short'),
                  selected: positionFilters.contains("short"),
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        positionFilters.add("short");
                      } else {
                        positionFilters.removeWhere((String name) {
                          return name == "short";
                        });
                      }
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Call'),
                  selected: optionFilters.contains("call"),
                  //selected: optionFilters[0],
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        optionFilters.add("call");
                      } else {
                        optionFilters.removeWhere((String name) {
                          return name == "call";
                        });
                      }
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Put'),
                  selected: optionFilters.contains("put"),
                  //selected: optionFilters[1],
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        optionFilters.add("put");
                      } else {
                        optionFilters.removeWhere((String name) {
                          return name == "put";
                        });
                      }
                    });
                  },
                ),
              )
              */
            ]);
          },
          itemCount: 1,
        ));
  }

  Widget get optionTypeFilterWidget {
    return SizedBox(
        height: 56,
        child: ListView.builder(
          padding: const EdgeInsets.all(4.0),
          scrollDirection: Axis.horizontal,
          itemBuilder: (context, index) {
            return Row(
              children: [
                Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: FilterChip(
                    //avatar: const Icon(Icons.history_outlined),
                    //avatar: CircleAvatar(child: Text(optionCount.toString())),
                    label: const Text('Long'), // Positions
                    selected: positionFilters.contains("long"),
                    onSelected: (bool value) {
                      setState(() {
                        if (value) {
                          positionFilters.add("long");
                        } else {
                          positionFilters.removeWhere((String name) {
                            return name == "long";
                          });
                        }
                      });
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: FilterChip(
                    //avatar: const Icon(Icons.history_outlined),
                    //avatar: CircleAvatar(child: Text(optionCount.toString())),
                    label: const Text('Short'), // Positions
                    selected: positionFilters.contains("short"),
                    onSelected: (bool value) {
                      setState(() {
                        if (value) {
                          positionFilters.add("short");
                        } else {
                          positionFilters.removeWhere((String name) {
                            return name == "short";
                          });
                        }
                      });
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: FilterChip(
                    //avatar: const Icon(Icons.history_outlined),
                    //avatar: CircleAvatar(child: Text(optionCount.toString())),
                    label: const Text('Call'), // Options
                    selected: optionFilters.contains("call"),
                    onSelected: (bool value) {
                      setState(() {
                        if (value) {
                          optionFilters.add("call");
                        } else {
                          optionFilters.removeWhere((String name) {
                            return name == "call";
                          });
                        }
                      });
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(4.0),
                  child: FilterChip(
                    //avatar: const Icon(Icons.history_outlined),
                    //avatar: CircleAvatar(child: Text(optionCount.toString())),
                    label: const Text('Put'), // Options
                    selected: optionFilters.contains("put"),
                    onSelected: (bool value) {
                      setState(() {
                        if (value) {
                          optionFilters.add("put");
                        } else {
                          optionFilters.removeWhere((String name) {
                            return name == "put";
                          });
                        }
                      });
                    },
                  ),
                )
              ],
            );
          },
          itemCount: 1,
        ));
  }

  Widget get orderFilterWidget {
    return SizedBox(
        height: 56,
        child: ListView.builder(
          padding: const EdgeInsets.all(4.0),
          scrollDirection: Axis.horizontal,
          itemBuilder: (context, index) {
            return Row(children: [
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Queued'),
                  selected: orderFilters.contains("queued"),
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        orderFilters.add("queued");
                      } else {
                        orderFilters.removeWhere((String name) {
                          return name == "queued";
                        });
                      }
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Confirmed'),
                  selected: orderFilters.contains("confirmed"),
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        orderFilters.add("confirmed");
                      } else {
                        orderFilters.removeWhere((String name) {
                          return name == "confirmed";
                        });
                      }
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Filled'),
                  selected: orderFilters.contains("filled"),
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        orderFilters.add("filled");
                      } else {
                        orderFilters.removeWhere((String name) {
                          return name == "filled";
                        });
                      }
                    });
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(4.0),
                child: FilterChip(
                  //avatar: const Icon(Icons.history_outlined),
                  //avatar: CircleAvatar(child: Text(optionCount.toString())),
                  label: const Text('Cancelled'),
                  selected: orderFilters.contains("cancelled"),
                  onSelected: (bool value) {
                    setState(() {
                      if (value) {
                        orderFilters.add("cancelled");
                      } else {
                        orderFilters.removeWhere((String name) {
                          return name == "cancelled";
                        });
                      }
                    });
                  },
                ),
              ),
            ]);
          },
          itemCount: 1,
        ));
  }

  Widget headerTitle(Instrument instrument, QuoteStore store) {
    var quoteObj = store.items
        .firstWhereOrNull((element) => element.symbol == instrument.symbol);
    quoteObj ??= instrument.quoteObj;

    return CollapsedAssetHeader(
      symbol: instrument.symbol,
      subtitle: (instrument.simpleName != null || instrument.name != '')
          ? (instrument.simpleName ?? instrument.name)
          : null,
      showPaperBadge: widget.brokerageUser.source == BrokerageSource.paper,
      price: quoteObj?.lastExtendedHoursTradePrice ?? quoteObj?.lastTradePrice,
      changeToday: quoteObj?.changeToday,
      changePercentToday: quoteObj?.changePercentToday,
      formatCurrency: formatCurrency,
      formatPercentage: formatPercentage,
    );
  }

  Widget _buildMultiIndicatorDisplay(Map<String, dynamic> multiIndicator) {
    final indicators = multiIndicator['indicators'] as Map<String, dynamic>?;
    if (indicators == null) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Consumer<AgenticTradingProvider>(
      builder: (context, agenticProvider, child) {
        final enabledIndicators =
            agenticProvider.config.strategyConfig.enabledIndicators;
        final enabledCount =
            enabledIndicators.values.where((v) => v == true).length;

        // Recalculate signals based on only enabled indicators
        bool displayAllGreen = true;
        bool displayAllRed = true;

        if (enabledCount > 0) {
          for (final key in [
            'priceMovement',
            'momentum',
            'marketDirection',
            'volume',
            'macd',
            'bollingerBands',
            'stochastic',
            'atr',
            'obv',
            'vwap',
            'adx',
            'williamsR',
            'ichimoku',
            'cci',
            'parabolicSar',
            'roc',
            'chaikinMoneyFlow',
            'fibonacciRetracements',
            'pivotPoints',
            'gammaExposure',
          ]) {
            if (enabledIndicators[key] == true) {
              final indicator = indicators[key] as Map<String, dynamic>?;
              final signal = indicator?['signal'];
              if (indicator == null || signal != 'BUY') {
                displayAllGreen = false;
              }
              if (indicator == null || signal != 'SELL') {
                displayAllRed = false;
              }
            }
          }
        } else {
          final overall = multiIndicator['overallSignal'];
          displayAllGreen = overall == 'BUY';
          displayAllRed = overall == 'SELL';
        }

        // Extract signal strength
        final overallSignalStrength = multiIndicator['signalStrength'] as int?;

        // Calculate enabled signal strength using weighted indicators like backend does
        int? enabledSignalStrength;
        int buyCount = 0;
        int sellCount = 0;
        int holdCount = 0;
        double weightedScore = 0;
        double totalWeight = 0;

        // Use same weights as backend
        const weights = {
          'priceMovement': 2.0,
          'momentum': 1.5,
          'macd': 1.5,
          'ichimoku': 1.5,
          'bollingerBands': 1.2,
          'adx': 1.2,
          'vwap': 1.2,
          'marketDirection': 1.2,
          'stochastic': 1.0,
          'atr': 1.0,
          'obv': 1.0,
          'cci': 1.0,
          'parabolicSar': 1.0,
          'williamsR': 1.0,
          'volume': 1.0,
          'roc': 1.0,
          'chaikinMoneyFlow': 1.0,
          'fibonacciRetracements': 1.2,
          'pivotPoints': 1.2,
          'gammaExposure': 1.5,
        };

        if (enabledCount > 0) {
          for (final entry in {
            'priceMovement': 'priceMovement',
            'momentum': 'momentum',
            'marketDirection': 'marketDirection',
            'volume': 'volume',
            'macd': 'macd',
            'bollingerBands': 'bollingerBands',
            'stochastic': 'stochastic',
            'atr': 'atr',
            'obv': 'obv',
            'vwap': 'vwap',
            'adx': 'adx',
            'williamsR': 'williamsR',
            'ichimoku': 'ichimoku',
            'cci': 'cci',
            'parabolicSar': 'parabolicSar',
            'roc': 'roc',
            'chaikinMoneyFlow': 'chaikinMoneyFlow',
            'fibonacciRetracements': 'fibonacciRetracements',
            'pivotPoints': 'pivotPoints',
            'gammaExposure': 'gammaExposure',
          }.entries) {
            final configKey = entry.key;
            final indicatorKey = entry.value;

            if (enabledIndicators[configKey] == true) {
              final indicator =
                  indicators[indicatorKey] as Map<String, dynamic>?;
              final signal = indicator?['signal'];
              final weight = weights[configKey] ?? 1.0;

              totalWeight += weight;
              if (signal == 'BUY') {
                buyCount++;
                weightedScore += weight;
              } else if (signal == 'SELL') {
                sellCount++;
                weightedScore -= weight;
              } else {
                holdCount++;
              }
            }
          }
          // Use same normalization formula as backend
          if (totalWeight > 0) {
            final normalizedScore =
                (weightedScore + totalWeight) / (2 * totalWeight);
            enabledSignalStrength = (normalizedScore * 100).round();
          }
        }

        final Color borderColor = displayAllGreen
            ? (isDark ? Colors.green.shade700 : Colors.green.shade200)
            : displayAllRed
                ? (isDark ? Colors.red.shade700 : Colors.red.shade200)
                : (isDark ? Colors.orange.shade700 : Colors.orange.shade200);

        return ValueListenableBuilder<bool>(
            valueListenable: _showTechnicalDetailsNotifier,
            builder: (context, showTechnicalDetails, child) {
              return Container(
                margin: const EdgeInsets.only(top: 12.0),
                padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 16.0),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.grey.shade900.withValues(alpha: 0.5)
                      : Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: borderColor,
                    width: 2,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () {
                        _showTechnicalDetailsNotifier.value =
                            !showTechnicalDetails;
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.analytics_outlined,
                              size: 20,
                              color: isDark
                                  ? Colors.grey.shade400
                                  : Colors.grey.shade700,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Technical Indicators',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16),
                                  ),
                                  if (enabledCount > 0)
                                    Row(
                                      children: [
                                        if (buyCount > 0)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                right: 8.0),
                                            child: Text(
                                              '$buyCount Buy',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.green.shade700,
                                              ),
                                            ),
                                          ),
                                        if (sellCount > 0)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                right: 8.0),
                                            child: Text(
                                              '$sellCount Sell',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.red.shade700,
                                              ),
                                            ),
                                          ),
                                        if (holdCount > 0)
                                          Text(
                                            '$holdCount Hold',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.grey.shade600,
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.settings,
                                size: 20,
                                color: isDark
                                    ? Colors.grey.shade400
                                    : Colors.grey.shade700,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              tooltip: 'Automated Trading: Entry Strategies',
                              onPressed: () async {
                                if (widget.user == null ||
                                    widget.userDocRef == null) {
                                  return;
                                }
                                final result = await Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (context) =>
                                        AgenticTradingSettingsWidget(
                                      user: widget.user!,
                                      userDocRef: widget.userDocRef!,
                                      service: widget.service,
                                      initialSection: 'entryStrategies',
                                    ),
                                  ),
                                );
                                if (result == true && context.mounted) {
                                  final tradeSignalsProvider =
                                      Provider.of<TradeSignalsProvider>(context,
                                          listen: false);
                                  tradeSignalsProvider.fetchTradeSignal(
                                      widget.instrument.symbol,
                                      interval: tradeSignalsProvider
                                          .selectedInterval);
                                }
                              },
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              icon: Icon(
                                Icons.info_outline,
                                size: 20,
                                color: isDark
                                    ? Colors.grey.shade400
                                    : Colors.grey.shade700,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              tooltip: 'Indicator Documentation',
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Technical Indicators'),
                                    content: SingleChildScrollView(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _buildSignalStrengthDocumentation(),
                                          const SizedBox(height: 16),
                                          const Divider(),
                                          const SizedBox(height: 16),
                                          _buildDocSection('priceMovement'),
                                          _buildDocSection('momentum'),
                                          _buildDocSection('marketDirection'),
                                          _buildDocSection('volume'),
                                          _buildDocSection('macd'),
                                          _buildDocSection('bollingerBands'),
                                          _buildDocSection('stochastic'),
                                          _buildDocSection('atr'),
                                          _buildDocSection('obv'),
                                          _buildDocSection('vwap'),
                                          _buildDocSection('adx'),
                                          _buildDocSection('williamsR'),
                                          _buildDocSection('ichimoku'),
                                          _buildDocSection('cci'),
                                          _buildDocSection('sar'),
                                          _buildDocSection('roc'),
                                          _buildDocSection('chaikinMoneyFlow'),
                                          _buildDocSection(
                                              'fibonacciRetracements'),
                                          _buildDocSection('pivotPoints'),
                                          _buildDocSection('gammaExposure'),
                                        ],
                                      ),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('Close'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              showTechnicalDetails
                                  ? Icons.keyboard_arrow_up
                                  : Icons.keyboard_arrow_down,
                              size: 20,
                              color: isDark
                                  ? Colors.grey.shade400
                                  : Colors.grey.shade700,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (overallSignalStrength != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        enabledSignalStrength != null
                                            ? 'Signal Strength (Adjusted)${enabledSignalStrength >= Constants.signalStrengthStrongMin ? (sellCount > buyCount ? ' - Strong Sell' : ' - Strong Buy') : enabledSignalStrength >= Constants.signalStrengthModerateMin ? (sellCount > buyCount ? ' - Moderate Sell' : ' - Moderate Buy') : ' - Weak Signal'}'
                                            : 'Signal Strength',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                      Text(
                                        '${enabledSignalStrength ?? overallSignalStrength}%',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: (enabledSignalStrength ??
                                                      overallSignalStrength) >=
                                                  Constants
                                                      .signalStrengthStrongMin
                                              ? Colors.green
                                              : ((enabledSignalStrength ??
                                                          overallSignalStrength) >=
                                                      Constants
                                                          .signalStrengthModerateMin
                                                  ? Colors.amber
                                                  : Colors.red),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final strength = enabledSignalStrength ??
                                          overallSignalStrength;
                                      return Stack(
                                        children: [
                                          Container(
                                            height: 6,
                                            width: constraints.maxWidth,
                                            decoration: BoxDecoration(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .surfaceContainerHighest,
                                              borderRadius:
                                                  BorderRadius.circular(3),
                                            ),
                                          ),
                                          Container(
                                            height: 6,
                                            width: constraints.maxWidth *
                                                (strength / 100),
                                            decoration: BoxDecoration(
                                              gradient: LinearGradient(
                                                colors: [
                                                  strength >=
                                                          Constants
                                                              .signalStrengthStrongMin
                                                      ? Colors.green.shade300
                                                      : (strength >=
                                                              Constants
                                                                  .signalStrengthModerateMin
                                                          ? Colors
                                                              .orange.shade300
                                                          : Colors
                                                              .red.shade300),
                                                  strength >=
                                                          Constants
                                                              .signalStrengthStrongMin
                                                      ? Colors.green
                                                      : (strength >=
                                                              Constants
                                                                  .signalStrengthModerateMin
                                                          ? Colors.orange
                                                          : Colors.red),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(3),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    if (showTechnicalDetails) ...[
                      const SizedBox(height: 8),
                      Builder(builder: (context) {
                        final List<Map<String, String>> indicatorDefs = [
                          {'label': 'Price Movement', 'key': 'priceMovement'},
                          {'label': 'RSI (Momentum)', 'key': 'momentum'},
                          {
                            'label': 'Market Direction',
                            'key': 'marketDirection'
                          },
                          {'label': 'Volume Analysis', 'key': 'volume'},
                          {'label': 'MACD', 'key': 'macd'},
                          {'label': 'Bollinger Bands', 'key': 'bollingerBands'},
                          {
                            'label': 'Stochastic Oscillator',
                            'key': 'stochastic'
                          },
                          {'label': 'Average True Range', 'key': 'atr'},
                          {'label': 'On-Balance Volume', 'key': 'obv'},
                          {'label': 'VWAP', 'key': 'vwap'},
                          {'label': 'ADX (Trend Strength)', 'key': 'adx'},
                          {'label': 'Williams %R', 'key': 'williamsR'},
                          {'label': 'Ichimoku Cloud', 'key': 'ichimoku'},
                          {'label': 'CCI', 'key': 'cci'},
                          {'label': 'Parabolic SAR', 'key': 'parabolicSar'},
                          {'label': 'Rate of Change', 'key': 'roc'},
                          {
                            'label': 'Chaikin Money Flow',
                            'key': 'chaikinMoneyFlow'
                          },
                          {
                            'label': 'Fibonacci Retracements',
                            'key': 'fibonacciRetracements'
                          },
                          {'label': 'Pivot Points', 'key': 'pivotPoints'},
                          {
                            'label': 'Gamma Exposure (GEX)',
                            'key': 'gammaExposure'
                          },
                        ];

                        final enabledList = <Widget>[];
                        final disabledList = <Widget>[];

                        for (var def in indicatorDefs) {
                          final key = def['key']!;
                          final label = def['label']!;
                          final configKey = key;
                          final isEnabled = enabledCount > 0
                              ? (enabledIndicators[configKey] == true)
                              : true;

                          final row = _buildIndicatorRow(
                              label,
                              key,
                              indicators[key] as Map<String, dynamic>?,
                              isEnabled);

                          if (isEnabled) {
                            enabledList.add(row);
                          } else {
                            disabledList.add(row);
                          }
                        }

                        return Column(
                          children: [
                            if (enabledList.isNotEmpty)
                              Column(
                                children: enabledList,
                              ),
                            if (disabledList.isNotEmpty)
                              Theme(
                                data: Theme.of(context)
                                    .copyWith(dividerColor: Colors.transparent),
                                child: Material(
                                  color: Colors.transparent,
                                  child: ExpansionTile(
                                    tilePadding: EdgeInsets.zero,
                                    title: Row(
                                      children: [
                                        Text(
                                          'Disabled Indicators (${disabledList.length})',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: Colors.grey,
                                          ),
                                        ),
                                        if (enabledCount > 0 &&
                                            overallSignalStrength != null &&
                                            overallSignalStrength !=
                                                enabledSignalStrength) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: _getSignalStrengthColor(
                                                      overallSignalStrength)
                                                  .withValues(alpha: 0.15),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.speed,
                                                    size: 10,
                                                    color: _getSignalStrengthColor(
                                                        overallSignalStrength)),
                                                const SizedBox(width: 3),
                                                Text(
                                                  '$overallSignalStrength% Overall',
                                                  style: TextStyle(
                                                    fontSize: 10.0,
                                                    fontWeight: FontWeight.bold,
                                                    color: _getSignalStrengthColor(
                                                        overallSignalStrength),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    children: disabledList,
                                  ),
                                ),
                              ),
                          ],
                        );
                      }),
                    ],
                  ],
                ),
              );
            });
      },
    );
  }

  Widget _buildIndicatorRow(String name, String key,
      Map<String, dynamic>? indicator, bool isEnabled) {
    if (indicator == null) return const SizedBox.shrink();

    // Now that disabled indicators are shown in the collapsible `Disabled Indicators`
    // section, we always treat them as enabled for display purposes
    isEnabled = true;

    final signal = indicator['signal'] as String? ?? 'HOLD';
    final reason = indicator['reason'] as String? ?? '';
    final metadata = indicator['metadata'] as Map<String, dynamic>?;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    Color signalColor;
    Color bgColor;

    switch (signal) {
      case 'BUY':
        signalColor = Colors.green.shade700;
        bgColor = Colors.green.withValues(alpha: 0.1);
        break;
      case 'SELL':
        signalColor = Colors.red.shade700;
        bgColor = Colors.red.withValues(alpha: 0.1);
        break;
      default:
        signalColor = isDark ? Colors.grey.shade400 : Colors.grey.shade700;
        bgColor = isDark
            ? Colors.grey.shade800.withValues(alpha: 0.5)
            : Colors.grey.shade200;
    }

    return ValueListenableBuilder<Set<String>>(
      valueListenable: _expandedIndicatorsNotifier,
      builder: (context, expandedIndicators, child) {
        final isExpanded = expandedIndicators.contains(key);
        final hasMetadata =
            metadata != null && metadata.isNotEmpty && isEnabled;

        return Opacity(
          opacity: isEnabled ? 1.0 : 0.5,
          child: InkWell(
            onTap: hasMetadata
                ? () {
                    final newSet = Set<String>.from(expandedIndicators);
                    if (isExpanded) {
                      newSet.remove(key);
                    } else {
                      newSet.add(key);
                    }
                    _expandedIndicatorsNotifier.value = newSet;
                  }
                : null,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              margin: const EdgeInsets.symmetric(vertical: 4.0),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14,
                                        ),
                                      ),
                                      if (!isEnabled) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: isDark
                                                ? Colors.grey.shade800
                                                : Colors.grey.shade200,
                                            borderRadius:
                                                BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            'DISABLED',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: isDark
                                                  ? Colors.grey.shade400
                                                  : Colors.grey.shade600,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (hasMetadata) ...[
                                        const SizedBox(width: 4),
                                        AnimatedRotation(
                                          turns: isExpanded ? 0.5 : 0.0,
                                          duration:
                                              const Duration(milliseconds: 200),
                                          child: Icon(
                                            Icons.keyboard_arrow_down,
                                            size: 16,
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.color
                                                ?.withValues(alpha: 0.5),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  if (reason.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(
                                          top: 2.0, right: 8.0),
                                      child: Text(
                                        reason,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.color
                                              ?.withValues(alpha: 0.8),
                                          height: 1.3,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: signalColor.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          signal,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: signalColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 200),
                    alignment: Alignment.topCenter,
                    curve: Curves.easeInOut,
                    child: (hasMetadata && isExpanded)
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                  top: 8.0, right: 8.0, bottom: 4.0),
                              child: Wrap(
                                spacing: 6.0,
                                runSpacing: 6.0,
                                children: metadata.entries
                                    .where((e) =>
                                        e.value != null &&
                                        (e.value is String ||
                                            e.value is num ||
                                            e.value is bool))
                                    .map((e) {
                                  var value = e.value;
                                  if (value is double) {
                                    if (value.abs() >= 10000) {
                                      value = formatCompactNumber.format(value);
                                    } else if (value.abs() < 1 && value != 0) {
                                      value = value.toStringAsFixed(4);
                                    } else {
                                      value = value.toStringAsFixed(2);
                                    }
                                  }

                                  // Friendly label mapping
                                  String label = e.key;
                                  const labelMap = {
                                    'ma5': 'SMA 5',
                                    'ma10': 'SMA 10',
                                    'ma20': 'SMA 20',
                                    'ma50': 'SMA 50',
                                    'ma200': 'SMA 200',
                                    'ema12': 'EMA 12',
                                    'ema26': 'EMA 26',
                                    'rsi': 'RSI',
                                    'k': '%K',
                                    'd': '%D',
                                    'upper': 'Upper',
                                    'lower': 'Lower',
                                    'middle': 'Mid',
                                    'plusDI': '+DI',
                                    'minusDI': '-DI',
                                    'histogram': 'Hist',
                                    'conversionLine': 'Tenkan',
                                    'baseLine': 'Kijun',
                                    'leadingSpanA': 'Span A',
                                    'leadingSpanB': 'Span B',
                                    'laggingSpan': 'Chikou',
                                    'currentPrice': 'Price',
                                    'volume': 'Vol',
                                    'gammaExposure': 'GEX',
                                  };

                                  if (labelMap.containsKey(label)) {
                                    label = labelMap[label]!;
                                  } else {
                                    // Format key: camelCase to Title Case
                                    label = label.replaceAllMapped(
                                        RegExp(r'([a-z])([A-Z])'),
                                        (Match m) => '${m[1]} ${m[2]}');
                                    label = label.isNotEmpty
                                        ? '${label[0].toUpperCase()}${label.substring(1)}'
                                        : label;
                                  }

                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Theme.of(context)
                                              .colorScheme
                                              .surfaceContainerHighest
                                              .withValues(alpha: 0.3)
                                          : Colors.grey.shade100,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: Theme.of(context)
                                            .dividerColor
                                            .withValues(alpha: 0.1),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          "$label: ",
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w500,
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.color
                                                ?.withValues(alpha: 0.7),
                                          ),
                                        ),
                                        Text(
                                          "$value",
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            fontFamily: 'Monospace',
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.color,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSignalStrengthDocumentation() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Signal Strength',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          'A weighted consensus score (0-100) measuring how strongly enabled indicators align in their trading signals.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Text(
          'Formula:',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.only(left: 8.0),
          child: Text(
            'signalStrength = (weightedScore + totalWeight) / (2 × totalWeight) × 100',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  color: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.color
                      ?.withValues(alpha: 0.7),
                ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Indicator Weights:',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        _buildWeightCategory(
            'Critical (2.0)', ['Price Movement'], Colors.green),
        const SizedBox(height: 8),
        _buildWeightCategory(
            'High (1.5)', ['Momentum', 'MACD', 'Ichimoku'], Colors.blue),
        const SizedBox(height: 8),
        _buildWeightCategory(
          'Standard (1.2)',
          [
            'Bollinger Bands',
            'ADX',
            'VWAP',
            'Market Direction',
            'Fibonacci',
            'Pivot Points'
          ],
          Colors.orange,
        ),
        const SizedBox(height: 8),
        _buildWeightCategory(
          'Supporting (1.0)',
          [
            'Stochastic',
            'ATR',
            'OBV',
            'CCI',
            'Parabolic SAR',
            'Williams %R',
            'Volume',
            'ROC',
            'Chaikin Money Flow'
          ],
          Colors.grey,
        ),
        const SizedBox(height: 12),
        Text(
          'Interpretation:',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        _buildStrengthRange(
            '90-100%', 'Extreme — All indicators aligned', Colors.green),
        _buildStrengthRange(
            '75-89%', 'Very Strong — High confidence BUY', Colors.green),
        _buildStrengthRange(
            '60-74%', 'Strong — Actionable BUY signal', Colors.green),
        _buildStrengthRange(
            '40-59%', 'Moderate — Mixed signals, HOLD', Colors.amber),
        _buildStrengthRange('25-39%', 'Weak — Caution, rare SELL', Colors.red),
        _buildStrengthRange(
            '0-24%', 'No Consensus — Avoid trading', Colors.red),
      ],
    );
  }

  Widget _buildWeightCategory(
      String title, List<String> indicators, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            indicators.join(', '),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontSize: 11,
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildStrengthRange(String range, String description, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 65,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.2),
              border: Border.all(color: color.withValues(alpha: 0.5)),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              range,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 10,
                    color: color,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              description,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocSection(String key) {
    return IndicatorDocumentationWidget(
      indicatorKey: key,
      showContainer: false,
    );
  }

  Widget _buildSparkline(List<double> data, Color color) {
    if (data.isEmpty) return const SizedBox.shrink();
    final minVal = data.reduce(math.min);
    final maxVal = data.reduce(math.max);
    final range = maxVal - minVal == 0 ? 1.0 : maxVal - minVal;

    return CustomPaint(
      painter: _SparklinePainter(data, color, minVal, range),
    );
  }

  Widget _buildSignalTypePill(String signalType) {
    bool isBuy = signalType == 'BUY';
    bool isSell = signalType == 'SELL';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isBuy
            ? Colors.green.withValues(alpha: 0.1)
            : (isSell
                ? Colors.red.withValues(alpha: 0.1)
                : Colors.grey.withValues(alpha: 0.1)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isBuy
              ? Colors.green.withValues(alpha: 0.3)
              : (isSell
                  ? Colors.red.withValues(alpha: 0.3)
                  : Colors.grey.withValues(alpha: 0.3)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isBuy
                ? Icons.trending_up
                : (isSell ? Icons.trending_down : Icons.trending_flat),
            color: isBuy ? Colors.green : (isSell ? Colors.red : Colors.grey),
            size: 18,
          ),
          const SizedBox(width: 6),
          Text(
            signalType,
            style: TextStyle(
              fontSize: 13.0,
              fontWeight: FontWeight.w700,
              color: isBuy ? Colors.green : (isSell ? Colors.red : Colors.grey),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStrengthBadge(int strength) {
    final color = _getSignalStrengthColor(strength);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Confidence',
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 60,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$strength%',
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.bold, color: color),
              ),
              const SizedBox(height: 2),
              LinearProgressIndicator(
                value: strength / 100,
                backgroundColor: color.withValues(alpha: 0.1),
                color: color,
                minHeight: 4,
                borderRadius: BorderRadius.circular(2),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _getTimeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);
    if (diff.inDays > 0) {
      return '${diff.inDays}d ago';
    } else if (diff.inHours > 0) {
      return '${diff.inHours}h ago';
    } else if (diff.inMinutes > 0) {
      return '${diff.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  DateTime? _parseSignalDiagnosticDate(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is num) {
      final milliseconds =
          value > 1000000000000 ? value.toInt() : (value * 1000).toInt();
      return DateTime.fromMillisecondsSinceEpoch(milliseconds);
    }
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  String _formatSignalDiagnosticDate(dynamic value) {
    final date = _parseSignalDiagnosticDate(value);
    if (date == null) return 'Unavailable';
    final localDate = date.toLocal();
    return '${formatCompactDateTimeWithHour.format(localDate)} '
        '(${_getTimeAgo(localDate)})';
  }

  String _signalDataSourceLabel(dynamic value) {
    final source = value?.toString().toLowerCase();
    if (source == null || source.isEmpty || source == 'unknown') {
      return 'Unavailable';
    }
    return source == 'internal' ? 'Internal' : 'External';
  }

  String _signalCalculationStatusLabel(dynamic value) {
    switch (value?.toString().toLowerCase()) {
      case 'success':
        return 'Successful';
      case 'stale_data':
        return 'Completed with stale data';
      case 'failed':
        return 'Latest calculation failed';
      case 'running':
        return 'Calculation in progress';
      default:
        return 'Unavailable';
    }
  }

  String? _signalDiagnosticsWarning(
    Map<String, dynamic> signal,
    Map<String, dynamic> diagnostics,
    String interval,
  ) {
    final storedWarning = diagnostics['warning'];
    if (storedWarning is String && storedWarning.trim().isNotEmpty) {
      return storedWarning;
    }

    final status = diagnostics['calculationStatus']?.toString();
    if (status == 'failed') {
      return 'The latest calculation could not be completed. The displayed '
          'signal may be outdated; confirm current market conditions before '
          'making a trading decision.';
    }
    if (status == 'running') {
      final lastAttempt = _parseSignalDiagnosticDate(
        diagnostics['lastAttemptAt'],
      );
      if (lastAttempt != null &&
          DateTime.now().difference(lastAttempt) >
              const Duration(minutes: 10)) {
        return 'The latest calculation attempt has not completed. The '
            'displayed signal may be outdated; confirm current market '
            'conditions before making a trading decision.';
      }
    }
    if (diagnostics['usedStaleCache'] == true || status == 'stale_data') {
      return 'This signal was calculated using cached market data that may '
          'be outdated. Confirm current market conditions before making a '
          'trading decision.';
    }

    final hasCalculationMetadata = diagnostics.containsKey('lastAttemptAt') ||
        diagnostics.containsKey('lastSuccessfulCalculationAt') ||
        diagnostics.containsKey('calculationStatus') ||
        diagnostics.containsKey('marketDataAsOf');
    if (!hasCalculationMetadata) {
      return 'Calculation diagnostics were not recorded for this signal. '
          'The signal timestamp does not confirm the freshness of its '
          'underlying market data.';
    }

    final lastSuccess = _parseSignalDiagnosticDate(
      diagnostics['lastSuccessfulCalculationAt'] ?? signal['timestamp'],
    );
    if (lastSuccess == null) {
      return 'Calculation freshness details are unavailable for this signal. '
          'Confirm current market conditions before making a trading decision.';
    }

    final age = DateTime.now().difference(lastSuccess);
    final isStale = interval == '15m'
        ? age >
            (MarketHours.isMarketOpen()
                ? const Duration(minutes: 45)
                : const Duration(hours: 24))
        : interval == '1h'
            ? age >
                (MarketHours.isMarketOpen()
                    ? const Duration(hours: 2)
                    : const Duration(hours: 24))
            : age > const Duration(hours: 96);
    if (isStale) {
      return 'This signal may be stale for the selected interval. Confirm '
          'current prices and market conditions before making a trading '
          'decision.';
    }
    return null;
  }

  Widget _buildSignalDiagnosticRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showSignalDiagnostics(
    Map<String, dynamic> signal,
    String interval,
  ) {
    final diagnostics = signal['diagnostics'] is Map
        ? Map<String, dynamic>.from(signal['diagnostics'] as Map)
        : <String, dynamic>{};
    final multiIndicator = signal['multiIndicatorResult'] is Map
        ? Map<String, dynamic>.from(signal['multiIndicatorResult'] as Map)
        : <String, dynamic>{};
    final warning = _signalDiagnosticsWarning(signal, diagnostics, interval);
    final usedStaleCache = diagnostics['usedStaleCache'];
    final staleCacheLabel = usedStaleCache is bool
        ? (usedStaleCache ? 'Yes' : 'No')
        : 'Unavailable';
    final bars = diagnostics['barCount'] ?? multiIndicator['bars'];

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.info_outline),
            SizedBox(width: 8),
            Expanded(child: Text('Signal Calculation Details')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildSignalDiagnosticRow(
                'Last Attempt At',
                _formatSignalDiagnosticDate(diagnostics['lastAttemptAt']),
              ),
              _buildSignalDiagnosticRow(
                'Last Successful Calculation At',
                _formatSignalDiagnosticDate(
                  diagnostics['lastSuccessfulCalculationAt'],
                ),
              ),
              _buildSignalDiagnosticRow(
                'Signal Changed At',
                _formatSignalDiagnosticDate(
                  diagnostics['signalChangedAt'] ?? signal['timestamp'],
                ),
              ),
              _buildSignalDiagnosticRow(
                'Market Data As Of',
                _formatSignalDiagnosticDate(diagnostics['marketDataAsOf']),
              ),
              _buildSignalDiagnosticRow('Used Stale Cache', staleCacheLabel),
              _buildSignalDiagnosticRow(
                'Data Source',
                _signalDataSourceLabel(diagnostics['dataSource']),
              ),
              _buildSignalDiagnosticRow(
                'Calculation Status',
                _signalCalculationStatusLabel(
                  diagnostics['calculationStatus'],
                ),
              ),
              _buildSignalDiagnosticRow('Interval', interval),
              _buildSignalDiagnosticRow(
                'Bars Evaluated',
                bars?.toString() ?? 'Unavailable',
              ),
              if (warning == null)
                _buildSignalDiagnosticRow('Warning', 'None reported'),
              if (warning != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: Colors.amber.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 20,
                        color: Colors.amber.shade700,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Warning',
                              style: TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(warning, style: const TextStyle(fontSize: 12)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Returns color based on signal strength value (0-100).
  /// Matches filter categories:
  /// Strong (75-100): Green
  /// Moderate (50-74): Orange
  /// Weak (0-49): Red
  Color _getSignalStrengthColor(int strength) {
    if (strength >= Constants.signalStrengthStrongMin) {
      return Colors.green;
    } else if (strength >= Constants.signalStrengthModerateMin) {
      return Colors.orange;
    } else {
      return Colors.red;
    }
  }

  Widget _buildAgenticTradeSignals(Instrument instrument,
      {bool summaryOnly = false}) {
    return SliverToBoxAdapter(
      key: tradeSignalKey,
      child: Column(
        children: [
          Consumer<TradeSignalsProvider>(
            builder: (context, provider, child) {
              final selectorSignal = provider.tradeSignal;
              final selectorMultiIndicator =
                  selectorSignal?['multiIndicatorResult'];
              final hasBarDetails = selectorMultiIndicator is Map &&
                  selectorMultiIndicator['bars'] != null;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionHeader(
                    title: "Trade Signal",
                    icon: Icons.hub_outlined,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: Icon(
                            Icons.notifications_outlined,
                            size: 20,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          tooltip: 'Notification Settings',
                          onPressed: () {
                            if (widget.user != null &&
                                widget.userDocRef != null) {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (context) =>
                                      TradeSignalNotificationSettingsWidget(
                                    user: widget.user!,
                                    userDocRef: widget.userDocRef!,
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                        if (provider.tradeSignal != null)
                          ValueListenableBuilder<bool>(
                            valueListenable: _isAssessingRiskNotifier,
                            builder: (context, isAssessingRisk, _) {
                              return IconButton(
                                icon: isAssessingRisk
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.shield_outlined),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8.0),
                                constraints: const BoxConstraints(),
                                tooltip:
                                    provider.tradeSignal!['assessment'] == null
                                        ? 'Run Risk Guard'
                                        : 'Re-assess Risk',
                                onPressed: isAssessingRisk
                                    ? null
                                    : () => _runRiskAssessment(
                                        provider.tradeSignal!,
                                        provider.tradeSignal!['signal'] ??
                                            'HOLD'),
                              );
                            },
                          ),
                        ValueListenableBuilder<bool>(
                          valueListenable: _isGeneratingSignalNotifier,
                          builder: (context, isGeneratingSignal, _) {
                            return IconButton(
                              icon: isGeneratingSignal
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.refresh_outlined),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8.0),
                              constraints: const BoxConstraints(),
                              tooltip: 'Generate Trade Signal',
                              onPressed: isGeneratingSignal
                                  ? null
                                  : () => _generateTradeSignal(context),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  if (provider.tradeSignal?['assessment'] != null &&
                      (provider.tradeSignal?['assessment']['skipped'] == null ||
                          provider.tradeSignal?['assessment']['skipped'] !=
                              true)) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16.0, vertical: 8.0),
                      child: Container(
                        padding: const EdgeInsets.all(12.0),
                        decoration: BoxDecoration(
                          color: provider.tradeSignal!['assessment']
                                      ['approved'] ==
                                  true
                              ? Colors.green.withValues(alpha: 0.1)
                              : Colors.red.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: provider.tradeSignal!['assessment']
                                        ['approved'] ==
                                    true
                                ? Colors.green.shade300
                                : Colors.red.shade300,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              Icon(Icons.shield_outlined,
                                  size: 16,
                                  color: provider.tradeSignal!['assessment']
                                              ['approved'] ==
                                          true
                                      ? Colors.green.shade700
                                      : Colors.red.shade700),
                              const SizedBox(width: 8),
                              Text("Risk Assessment",
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: provider.tradeSignal!['assessment']
                                                  ['approved'] ==
                                              true
                                          ? Colors.green.shade700
                                          : Colors.red.shade700)),
                            ]),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(
                                  provider.tradeSignal!['assessment']
                                              ['approved'] ==
                                          true
                                      ? Icons.check_circle
                                      : Icons.cancel,
                                  color: provider.tradeSignal!['assessment']
                                              ['approved'] ==
                                          true
                                      ? Colors.green.shade700
                                      : Colors.red.shade700,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  provider.tradeSignal!['assessment']
                                              ['approved'] ==
                                          true
                                      ? 'Trade Approved'
                                      : 'Trade Rejected',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: provider.tradeSignal!['assessment']
                                                ['approved'] ==
                                            true
                                        ? Colors.green.shade700
                                        : Colors.red.shade700,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            if (provider.tradeSignal!['assessment']['reason'] !=
                                null) ...[
                              const SizedBox(height: 4),
                              SelectableText(
                                provider.tradeSignal!['assessment']['reason'] ??
                                    '',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.color),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      children: [
                        Expanded(
                          child: SegmentedButton<String>(
                            segments: const [
                              ButtonSegment<String>(
                                value: '15m',
                                label: Text('15m'),
                                icon: Icon(Icons.timer_outlined, size: 16),
                              ),
                              ButtonSegment<String>(
                                value: '1h',
                                label: Text('Hourly'),
                                icon: Icon(Icons.schedule, size: 16),
                              ),
                              ButtonSegment<String>(
                                value: '1d',
                                label: Text('Daily'),
                                icon: Icon(Icons.calendar_today, size: 16),
                              ),
                            ],
                            selected: {provider.selectedInterval},
                            onSelectionChanged: (Set<String> newSelection) {
                              provider.setSelectedInterval(newSelection.first);
                              provider.fetchTradeSignal(
                                widget.instrument.symbol,
                                interval: newSelection.first,
                              );
                            },
                            style: ButtonStyle(
                              visualDensity: VisualDensity.compact,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: WidgetStateProperty.all(EdgeInsets.zero),
                            ),
                            showSelectedIcon: false,
                          ),
                        ),
                        if (hasBarDetails && selectorSignal != null) ...[
                          const SizedBox(width: 8),
                          IconButton(
                            onPressed: () => _showSignalDiagnostics(
                              selectorSignal,
                              selectorSignal['interval']?.toString() ??
                                  provider.selectedInterval,
                            ),
                            icon: const Icon(Icons.info_outline),
                            iconSize: 20,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Signal calculation details',
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Consumer2<TradeSignalsProvider, AccountStore>(
            builder: (context, tradeSignalsProvider, accountStore, child) {
              if (tradeSignalsProvider.isLoading) {
                return const Padding(
                  padding: EdgeInsets.all(32.0),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final signal = tradeSignalsProvider.tradeSignal;
              if (signal == null || signal.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        Icon(
                          Icons.signal_cellular_nodata,
                          size: 48,
                          color: Colors.grey.shade400,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          "No trade signal found for this instrument.",
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade600,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }
              final timestamp = DateTime.fromMillisecondsSinceEpoch(
                  signal['timestamp'] as int);
              var signalType = signal['signal'] ?? 'HOLD';
              // String? recalculatedReason;
              // final assessment = signal['assessment'] as Map<String, dynamic>?;
              final multiIndicator =
                  signal['multiIndicatorResult'] as Map<String, dynamic>?;
              final optimization =
                  signal['optimization'] as Map<String, dynamic>?;

              if (optimization != null &&
                  optimization['refinedSignal'] != null) {
                signalType = optimization['refinedSignal'];
              }

              // // Recalculate overall signal based on enabled indicators
              // if (multiIndicator != null) {
              //   final indicators =
              //       multiIndicator['indicators'] as Map<String, dynamic>?;
              //   if (indicators != null) {
              //     final agenticTradingProvider =
              //         Provider.of<AgenticTradingProvider>(context,
              //             listen: false);
              //     final enabledIndicators =
              //         agenticTradingProvider.config['enabledIndicators']
              //                 as Map<String, dynamic>? ??
              //             {};
              //     final enabledCount =
              //         enabledIndicators.values.where((v) => v == true).length;

              //     if (enabledCount > 0) {
              //       final enabledSignals = <String>[];
              //       for (final key in [
              //         'priceMovement',
              //         'momentum',
              //         'marketDirection',
              //         'volume',
              //         'macd',
              //         'bollingerBands',
              //         'stochastic',
              //         'atr',
              //         'obv',
              //         'vwap',
              //         'adx',
              //         'williamsR',
              //       ]) {
              //         if (enabledIndicators[key] == true) {
              //           final indicator =
              //               indicators[key] as Map<String, dynamic>?;
              //           final sig = indicator?['signal'] as String?;
              //           if (sig != null) {
              //             enabledSignals.add(sig);
              //           }
              //         }
              //       }

              //       if (enabledSignals.isNotEmpty) {
              //         final allBuy = enabledSignals.every((s) => s == 'BUY');
              //         final allSell = enabledSignals.every((s) => s == 'SELL');
              //         final buyCount =
              //             enabledSignals.where((s) => s == 'BUY').length;
              //         final sellCount =
              //             enabledSignals.where((s) => s == 'SELL').length;
              //         final holdCount =
              //             enabledSignals.where((s) => s == 'HOLD').length;

              //         if (allBuy) {
              //           signalType = 'BUY';
              //           recalculatedReason =
              //               'All $enabledCount enabled indicators are GREEN - Strong BUY signal';
              //         } else if (allSell) {
              //           signalType = 'SELL';
              //           recalculatedReason =
              //               'All $enabledCount enabled indicators are RED - Strong SELL signal';
              //         } else {
              //           signalType = 'HOLD';
              //           recalculatedReason =
              //               'Mixed signals ($enabledCount enabled) - BUY: $buyCount, SELL: $sellCount, HOLD: $holdCount. Need all $enabledCount indicators aligned for action.';
              //         }
              //       }
              //     } else {
              //       signalType = 'HOLD';
              //       recalculatedReason =
              //           'No indicators enabled - cannot generate signal';
              //     }
              //   }
              // }

              // Determine signal color and icon
              Color signalColor;
              switch (signalType) {
                case 'BUY':
                  signalColor = Colors.green;
                  break;
                case 'SELL':
                  signalColor = Colors.red;
                  break;
                default:
                  signalColor = Colors.grey;
              }

              final isMarketOpen = MarketHours.isMarketOpen();

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Timestamp and Status
                  Container(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${formatCompactDateTimeWithHour.format(timestamp)} '
                            '· ${_getTimeAgo(timestamp)}'
                            '${multiIndicator?['bars'] != null ? ' · ${multiIndicator?['bars']} bars' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).brightness ==
                                      Brightness.dark
                                  ? Colors.grey.shade300
                                  : Colors.grey.shade700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isMarketOpen
                                ? Colors.amber.withValues(alpha: 0.15)
                                : Colors.blue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isMarketOpen
                                  ? Colors.amber.withValues(alpha: 0.3)
                                  : Colors.blue.withValues(alpha: 0.3),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isMarketOpen
                                    ? Icons.wb_sunny_rounded
                                    : Icons.nightlight_round,
                                size: 10,
                                color: isMarketOpen
                                    ? Colors.amber.shade700
                                    : Colors.blue.shade700,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isMarketOpen ? 'Market Open' : 'After Hours',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: isMarketOpen
                                      ? Colors.amber.shade800
                                      : Colors.blue.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Card(
                    elevation: 2,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        // Sparkline, Signal Strength Row - Header
                        if (multiIndicator?['sparkline'] != null ||
                            multiIndicator?['signalStrength'] != null)
                          Container(
                            padding: const EdgeInsets.all(16.0),
                            decoration: BoxDecoration(
                              color: signalColor.withValues(alpha: 0.1),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(12),
                                topRight: Radius.circular(12),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _buildSignalTypePill(signalType),
                                if (multiIndicator?['sparkline'] != null)
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 16),
                                      child: SizedBox(
                                        height: 30,
                                        child: _buildSparkline(
                                            (multiIndicator!['sparkline']
                                                    as List)
                                                .map((e) =>
                                                    (e as num).toDouble())
                                                .toList(),
                                            signalColor),
                                      ),
                                    ),
                                  ),
                                if (multiIndicator?['signalStrength'] != null)
                                  _buildStrengthBadge(
                                      multiIndicator!['signalStrength'] as int),
                              ],
                            ),
                          ),

                        // ML Optimization Section - Content Only if expanded or relevant
                        if (optimization != null &&
                            optimization['reasoning'] != null)
                          ValueListenableBuilder<bool>(
                            valueListenable: _showAIReasoningNotifier,
                            builder: (context, showAIReasoning, child) {
                              if (!showAIReasoning) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16.0, vertical: 12.0),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? [
                                              Colors.purple.shade900
                                                  .withValues(alpha: 0.3),
                                              Colors.blue.shade900
                                                  .withValues(alpha: 0.3)
                                            ]
                                          : [
                                              Colors.purple.shade50,
                                              Colors.blue.shade50
                                            ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? Colors.purpleAccent
                                              .withValues(alpha: 0.2)
                                          : Colors.purple
                                              .withValues(alpha: 0.1),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        ShaderMask(
                                          shaderCallback: (bounds) =>
                                              const LinearGradient(
                                            colors: [
                                              Colors.purple,
                                              Colors.blue
                                            ],
                                          ).createShader(bounds),
                                          child: const Icon(
                                            Icons.auto_awesome,
                                            size: 18,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text("AI Insight",
                                            style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.bold,
                                                foreground: Paint()
                                                  ..shader =
                                                      const LinearGradient(
                                                    colors: [
                                                      Colors.purple,
                                                      Colors.blue
                                                    ],
                                                  ).createShader(
                                                          const Rect.fromLTWH(
                                                              0.0,
                                                              0.0,
                                                              200.0,
                                                              70.0))))
                                      ]),
                                      const SizedBox(height: 12),
                                      SelectableText(
                                        optimization['reasoning'],
                                        style: TextStyle(
                                            fontSize: 14,
                                            color: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.color,
                                            height: 1.5),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                        // Multi-Indicator Display
                        if (multiIndicator != null)
                          if (summaryOnly)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  16.0, 4.0, 16.0, 16.0),
                              child: OutlinedButton.icon(
                                icon: const Icon(Icons.analytics_outlined,
                                    size: 18),
                                label: const Text(
                                    'View Full Technical Analysis (20 Indicators)'),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(44),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () => _onCategorySelected('Signals'),
                              ),
                            )
                          else
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                  16.0, 0, 16.0, 16.0),
                              child:
                                  _buildMultiIndicatorDisplay(multiIndicator),
                            ),

                        // Action Buttons
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /* Widget _buildESGCard() {
    return FutureBuilder<ESGScore?>(
      future: _esgFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const SizedBox.shrink();
        }

        var score = snapshot.data!;
        Color scoreColor = score.totalScore >= 70
            ? Colors.green
            : (score.totalScore >= 50 ? Colors.orange : Colors.red);

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: Theme.of(context)
                  .colorScheme
                  .outlineVariant
                  .withValues(alpha: 0.5),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.eco, color: scoreColor),
                        const SizedBox(width: 8),
                        Text(
                          'ESG Score',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: scoreColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '${score.totalScore.toStringAsFixed(1)} (${score.rating})',
                        style: TextStyle(
                          color: scoreColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                if (score.description != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    score.description!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                        child: _buildMiniESGBar(
                            'Env', score.environmentalScore, Colors.green)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: _buildMiniESGBar(
                            'Soc', score.socialScore, Colors.blue)),
                    const SizedBox(width: 8),
                    Expanded(
                        child: _buildMiniESGBar(
                            'Gov', score.governanceScore, Colors.purple)),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMiniESGBar(String label, double score, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12)),
            Text(score.toStringAsFixed(0),
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: score / 100,
            backgroundColor: color.withValues(alpha: 0.1),
            valueColor: AlwaysStoppedAnimation<Color>(color),
            minHeight: 4,
          ),
        ),
      ],
    );
  } */

  Iterable<Widget> getHeaderWidgets(QuoteStore quoteStore) sync* {
    var instrument = widget.instrument;
    var quoteObj = quoteStore.items
        .firstWhereOrNull((element) => element.symbol == instrument.symbol);
    quoteObj ??= instrument.quoteObj;

    yield Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            instrument.symbol,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                fontSize: 14, // 19
                // style: TextStyle(
                //     fontSize: 14.0,
                color: Theme.of(context).appBarTheme.foregroundColor),
            textAlign: TextAlign.left,
          ),
          const SizedBox(height: 4),
          Text(
            '${instrument.name != "" ? instrument.name : instrument.simpleName}',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontSize: 13.0,
                color: Theme.of(context).appBarTheme.foregroundColor),
            textAlign: TextAlign.left,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          // if (quoteObj != null) ...[
          //   const SizedBox(height: 4),
          //   AnimatedPriceText(
          //     price: quoteObj.lastTradePrice!,
          //     format: formatCurrency,
          //     style: TextStyle(
          //         fontSize: 24.0,
          //         fontWeight: FontWeight.bold,
          //         color: Theme.of(context).appBarTheme.foregroundColor),
          //   ),
          //   const SizedBox(height: 4),
          //   Row(
          //     children: [
          //       Icon(
          //           quoteObj.changeToday > 0
          //               ? Icons.trending_up
          //               : (quoteObj.changeToday < 0
          //                   ? Icons.trending_down
          //                   : Icons.trending_flat),
          //           color: (quoteObj.changeToday > 0
          //               ? (Theme.of(context).brightness == Brightness.light
          //                   ? Colors.green
          //                   : Colors.lightGreenAccent)
          //               : (quoteObj.changeToday < 0
          //                   ? Colors.red
          //                   : Colors.grey)),
          //           size: 20.0),
          //       const SizedBox(width: 4),
          //       Text(
          //         formatPercentage.format(quoteObj.changePercentToday),
          //         style: TextStyle(
          //             fontSize: 16.0,
          //             color: Theme.of(context).appBarTheme.foregroundColor),
          //       ),
          //       const SizedBox(width: 8),
          //       Text(
          //         "${quoteObj.changeToday > 0 ? "+" : quoteObj.changeToday < 0 ? "-" : ""}${formatCurrency.format(quoteObj.changeToday.abs())}",
          //         style: TextStyle(
          //             fontSize: 16.0,
          //             color: Theme.of(context).appBarTheme.foregroundColor),
          //       ),
          //     ],
          //   ),
          //   if (quoteObj.lastExtendedHoursTradePrice != null) ...[
          //     const SizedBox(height: 4),
          //     Text(
          //       "After Hours: ${formatCurrency.format(quoteObj.lastExtendedHoursTradePrice)}",
          //       style: const TextStyle(fontSize: 12.0, color: Colors.grey),
          //     ),
          //   ]
          // ]
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> data;
  final Color color;
  final double minVal;
  final double range;

  _SparklinePainter(this.data, this.color, this.minVal, this.range);

  @override
  void paint(Canvas canvas, Size size) {
    if (data.length < 2) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final stepX = size.width / (data.length - 1);

    for (var i = 0; i < data.length; i++) {
      final x = i * stepX;
      final y = size.height - ((data[i] - minVal) / range * size.height);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }

    canvas.drawPath(path, paint);

    // Add a gradient fill under the line
    final fillPath = Path();
    fillPath.moveTo(0, size.height);
    for (var i = 0; i < data.length; i++) {
      final x = i * stepX;
      final y = size.height - ((data[i] - minVal) / range * size.height);
      fillPath.lineTo(x, y);
    }
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [color.withValues(alpha: 0.3), color.withValues(alpha: 0.0)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    canvas.drawPath(fillPath, fillPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// Risk Guard Button Widget
