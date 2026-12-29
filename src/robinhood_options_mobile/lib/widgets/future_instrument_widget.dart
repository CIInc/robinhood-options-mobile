import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_brokerage_service_factory.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/future_historicals.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_selection_store.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';
import 'package:robinhood_options_mobile/widgets/animated_price_text.dart';
import 'package:robinhood_options_mobile/widgets/asset_detail_sliver_app_bar.dart';
import 'package:robinhood_options_mobile/widgets/auto_trade_status_badge_widget.dart';
import 'package:robinhood_options_mobile/widgets/disclaimer_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_live_activity_sheet.dart';
import 'package:robinhood_options_mobile/widgets/futures_order_entry_sheet.dart';
import 'package:robinhood_options_mobile/widgets/instrument_chart_widget.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';

class FutureInstrumentWidget extends StatefulWidget {
  final BrokerageUser brokerageUser;
  final IBrokerageService service;
  final Map<String, dynamic> position;
  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final GenerativeService generativeService;
  final User? user;
  final DocumentReference<User>? userDocRef;
  final String? heroTag;

  const FutureInstrumentWidget({
    super.key,
    required this.brokerageUser,
    required this.service,
    required this.position,
    required this.analytics,
    required this.observer,
    required this.generativeService,
    required this.user,
    required this.userDocRef,
    this.heroTag,
  });

  @override
  State<FutureInstrumentWidget> createState() => _FutureInstrumentWidgetState();
}

class _FutureInstrumentWidgetState extends State<FutureInstrumentWidget> {
  final ScrollController _scrollController = ScrollController();
  FirestoreService? _firestoreService;
  Timer? _quoteRefreshTimer;
  bool _isRefreshingQuote = false;
  Map<String, dynamic>? _position;
  Map<String, dynamic> get _effectivePosition => _position ?? widget.position;
  ChartDateSpan _chartDateSpan = ChartDateSpan.day;
  Bounds _chartBounds = Bounds.regular;
  Future<FutureHistoricals?>? _futureHistoricals;
  InstrumentHistoricalsStore? _chartHistoricalsStore;
  QuoteStore? _chartQuoteStore;
  Instrument? _chartInstrument;
  InstrumentHistoricalsStore get _effectiveHistoricalsStore =>
      _chartHistoricalsStore ??= InstrumentHistoricalsStore();
  QuoteStore get _effectiveQuoteStore => _chartQuoteStore ??= QuoteStore();

  Instrument _buildChartInstrument(Map<String, dynamic> pos) {
    final contract = pos['contract'];
    final product = pos['product'];
    final symbol = OptionLiveActivitySession.futuresDisplaySymbol(pos);
    final contractId = pos['contractId']?.toString() ?? symbol;
    final description = product is Map
        ? (product['description']?.toString() ?? symbol)
        : symbol;
    final lastPrice = double.tryParse(pos['lastTradePrice']?.toString() ?? '');
    final prevClose =
        double.tryParse(pos['previousClosePrice']?.toString() ?? '');
    final quote = Quote(
      askSize: 0,
      bidSize: 0,
      lastTradePrice: lastPrice,
      previousClose: prevClose,
      adjustedPreviousClose: prevClose,
      symbol: symbol,
      tradingHalted: false,
      hasTraded: true,
      lastTradePriceSource: 'futures',
      updatedAt: DateTime.now(),
      instrument: contractId,
      instrumentId: contractId,
    );
    return Instrument(
      id: contractId,
      url: '',
      quote: '',
      fundamentals: '',
      splits: '',
      state: 'active',
      market: contract is Map ? (contract['exchange']?.toString() ?? '') : '',
      simpleName: description,
      name: description,
      tradeable: true,
      tradability: 'tradable',
      symbol: symbol,
      bloombergUnique: contractId,
      country: 'US',
      type: 'futures',
      rhsTradability: 'tradable',
      fractionalTradability: 'untradable',
      isSpac: false,
      isTest: false,
      ipoAccessSupportsDsp: false,
      quoteObj: quote,
      dateCreated: DateTime.now(),
    );
  }

  Instrument _ensureChartInstrument(Map<String, dynamic> pos) {
    final existing = _chartInstrument;
    final symbol = OptionLiveActivitySession.futuresDisplaySymbol(pos);
    if (existing == null || existing.symbol != symbol) {
      _chartInstrument = _buildChartInstrument(pos);
    }
    return _chartInstrument!;
  }

  void _syncQuoteToChart(Map<String, dynamic> pos) {
    final inst = _ensureChartInstrument(pos);
    final lastPrice = double.tryParse(pos['lastTradePrice']?.toString() ?? '');
    final prevClose =
        double.tryParse(pos['previousClosePrice']?.toString() ?? '');
    final quote = Quote(
      askSize: 0,
      bidSize: 0,
      lastTradePrice: lastPrice,
      previousClose: prevClose,
      adjustedPreviousClose: prevClose,
      symbol: inst.symbol,
      tradingHalted: false,
      hasTraded: true,
      lastTradePriceSource: 'futures',
      updatedAt: DateTime.now(),
      instrument: inst.id,
      instrumentId: inst.id,
    );
    inst.quoteObj = quote;
    _effectiveQuoteStore.addOrUpdate(quote);
  }

  @override
  void initState() {
    super.initState();
    _position = Map<String, dynamic>.from(widget.position);
    _syncQuoteToChart(_effectivePosition);
    _loadHistoricals();
    _syncRefreshTimer();
  }

  @override
  void didUpdateWidget(covariant FutureInstrumentWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position) {
      _position = Map<String, dynamic>.from(widget.position);
      _syncQuoteToChart(_effectivePosition);
    }
    if (oldWidget.brokerageUser.refreshEnabled !=
        widget.brokerageUser.refreshEnabled) {
      _syncRefreshTimer();
    }
  }

  void _syncRefreshTimer() {
    _quoteRefreshTimer?.cancel();
    _quoteRefreshTimer = null;
    if (widget.brokerageUser.refreshEnabled) {
      _quoteRefreshTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => _refreshLiveQuote(),
      );
    }
  }

  @override
  void dispose() {
    _quoteRefreshTimer?.cancel();
    _chartHistoricalsStore?.dispose();
    _chartQuoteStore?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<bool> _refreshLiveQuote() async {
    if (_isRefreshingQuote) return false;
    final contractId = _effectivePosition['contractId']?.toString();
    if (contractId == null || contractId.isEmpty) return false;
    _isRefreshingQuote = true;
    try {
      final quote = await widget.service
          .getFuturesQuote(widget.brokerageUser, contractId);
      if (quote != null && quote.isFinite && quote > 0) {
        final updated = Map<String, dynamic>.from(_effectivePosition);
        final quantity =
            double.tryParse(updated['quantity']?.toString() ?? '0') ?? 0.0;
        final avg =
            double.tryParse(updated['avgTradePrice']?.toString() ?? '0') ?? 0.0;
        final prevClose =
            double.tryParse(updated['previousClosePrice']?.toString() ?? '');
        final contract = updated['contract'];
        final multiplier = contract is Map
            ? double.tryParse(contract['multiplier']?.toString() ?? '1') ?? 1.0
            : 1.0;

        updated['lastTradePrice'] = quote;
        updated['notionalValue'] = quote * quantity.abs() * multiplier;
        updated['openPnlCalc'] = (quote - avg) * quantity * multiplier;
        if (prevClose != null && prevClose > 0) {
          updated['dayPnlCalc'] = (quote - prevClose) * quantity * multiplier;
        }

        final trackingId = OptionLiveActivitySession.futuresPositionId(updated);
        if (LiveActivityService.instance.isPositionTracked(trackingId)) {
          await LiveActivityService.instance
              .updateFuturesPositionActivity(trackingId, updated);
        }

        if (mounted) {
          setState(() {
            _position = updated;
            _syncQuoteToChart(updated);
          });
        }
        return true;
      }
      return false;
    } catch (_) {
      return false;
    } finally {
      _isRefreshingQuote = false;
    }
  }

  void _loadHistoricals() {
    final pos = _effectivePosition;
    final contractId = pos['contractId'];
    if (contractId == null) return;
    final requestedSpan = _chartDateSpan;
    final requestedBounds = _chartBounds;
    final inst = _ensureChartInstrument(pos);
    var quoteUser = widget.brokerageUser;
    var quoteService = widget.service;
    if (widget.brokerageUser.source == BrokerageSource.paper) {
      final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
      final resolved = AgenticTradingProvider.resolvePaperQuoteUser(
        userStore: userStore,
        source: PaperQuoteSource.selectedBrokerage,
      );
      if (resolved != null) {
        final resolvedSvc =
            AgenticTradingBrokerageServiceFactory.forSource(resolved.source);
        if (resolvedSvc != null) {
          quoteUser = resolved;
          quoteService = resolvedSvc;
        }
      }
    }
    final future = quoteService.getFuturesHistoricals(
      quoteUser,
      contractId.toString(),
      chartBoundsFilter: requestedBounds,
      chartDateSpanFilter: requestedSpan,
    );
    _futureHistoricals = future;
    future.then((data) {
      if (!mounted) return;
      if (data == null) {
        setState(() => _futureHistoricals = null);
        return;
      }
      final prevClose =
          double.tryParse(pos['previousClosePrice']?.toString() ?? '');
      final openPrice = data.historicals.isNotEmpty
          ? (data.historicals.first.openPrice ??
              data.historicals.first.closePrice)
          : null;
      final converted = InstrumentHistoricals(
        '',
        inst.symbol,
        data.interval,
        convertChartSpanFilter(requestedSpan),
        convertChartBoundsFilter(requestedBounds),
        prevClose,
        null,
        openPrice,
        data.historicals.isNotEmpty ? data.historicals.first.beginsAt : null,
        contractId.toString(),
        contractId.toString(),
        data.historicals,
      );
      inst.instrumentHistoricalsObj = converted;
      _effectiveHistoricalsStore.set(converted);
    }).catchError((_) {});
  }

  Future<void> _pullRefresh() async {
    await _refreshLiveQuote();
    if (mounted) {
      setState(() {
        _loadHistoricals();
      });
    }
    if (_futureHistoricals != null) {
      try {
        await _futureHistoricals;
      } catch (_) {}
    }
  }

  bool _shouldShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
      return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pos = _effectivePosition;
    final showBalances = _shouldShowBalances(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final trackingId = OptionLiveActivitySession.futuresPositionId(pos);

    String displaySymbol = '—';
    String description = '';
    String contractSymbol = '';
    String rootSymbol = '—';
    double quantity = 0.0;
    double avg = 0.0;
    double? openPnl;
    double? dayPnl;
    double? realizedPnl;
    double? lastPrice;
    double? multiplier;
    double? previousClosePrice;
    double? notionalValue;
    double? marginRequirement;
    String? expirationDateRaw;

    final product = pos['product'];
    if (product is Map) {
      displaySymbol = product['displaySymbol']?.toString() ?? '—';
      description = product['description']?.toString() ?? '';
    }

    final contract = pos['contract'];
    if (contract is Map) {
      contractSymbol = contract['displaySymbol']?.toString() ?? '';
      rootSymbol = contract['rootSymbol']?.toString() ?? '—';
      final multiplierStr = contract['multiplier']?.toString();
      if (multiplierStr != null) {
        multiplier = double.tryParse(multiplierStr);
      }
      expirationDateRaw = contract['expirationDate']?.toString();
    }

    if (displaySymbol == '—') {
      displaySymbol =
          (pos['rootSymbol'] ?? pos['symbol'] ?? pos['contractId'] ?? '—')
              .toString();
    }

    quantity = double.tryParse(pos['quantity']?.toString() ?? '0') ?? 0.0;
    final isShort = quantity < 0;
    avg = double.tryParse(pos['avgTradePrice']?.toString() ?? '0') ?? 0.0;

    if (pos['openPnlCalc'] != null) {
      openPnl = double.tryParse(pos['openPnlCalc'].toString());
    }
    if (pos['dayPnlCalc'] != null) {
      dayPnl = double.tryParse(pos['dayPnlCalc'].toString());
    }
    if (pos['realizedPnl'] != null) {
      realizedPnl = double.tryParse(pos['realizedPnl'].toString());
    }
    if (pos['lastTradePrice'] != null) {
      lastPrice = double.tryParse(pos['lastTradePrice'].toString());
    }
    if (pos['previousClosePrice'] != null) {
      previousClosePrice =
          double.tryParse(pos['previousClosePrice'].toString());
    }
    if (pos['notionalValue'] != null) {
      notionalValue = double.tryParse(pos['notionalValue'].toString());
    }
    if (pos['marginRequirement'] != null) {
      marginRequirement = double.tryParse(pos['marginRequirement'].toString());
    }

    final effectiveMultiplier = multiplier ?? 1.0;
    final signedMarketValue =
        lastPrice != null ? lastPrice * quantity * effectiveMultiplier : null;
    final costBasis = avg * quantity.abs() * effectiveMultiplier;
    final totalReturnPct =
        (openPnl != null && costBasis > 0) ? openPnl / costBasis : null;

    final priceChangeToday = (lastPrice != null && previousClosePrice != null)
        ? lastPrice - previousClosePrice
        : dayPnl ?? 0.0;
    final priceChangePercentToday = (lastPrice != null &&
            previousClosePrice != null &&
            previousClosePrice > 0)
        ? (lastPrice - previousClosePrice) / previousClosePrice
        : 0.0;

    final expDate =
        OptionLiveActivitySession.parseFuturesExpiration(expirationDateRaw);
    final isZeroDte = OptionLiveActivitySession.calculateIs0DTE(expDate);
    final dte = OptionLiveActivitySession.calculateDTE(expDate);
    final formattedExp = expDate != null
        ? formatDate.format(expDate)
        : (expirationDateRaw?.isNotEmpty == true ? expirationDateRaw! : '—');

    final subtitleParts = <String>[
      if (contractSymbol.isNotEmpty && contractSymbol != displaySymbol)
        contractSymbol,
      if (description.isNotEmpty) description,
    ];
    final subtitle = subtitleParts.join(' · ');

    final qtyFormatted = quantity.toStringAsFixed(
      quantity.truncateToDouble() == quantity ? 0 : 2,
    );

    final mask = OptionLiveActivitySession.maskedPlaceholder;
    String money(double value) =>
        showBalances ? formatCurrency.format(value) : mask;
    String signedMoney(double value) {
      if (!showBalances) return mask;
      if (value.abs() < 0.005) return formatCurrency.format(0);
      return '${value > 0 ? '+' : ''}${formatCurrency.format(value)}';
    }

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _pullRefresh,
        child: CustomScrollView(
          controller: _scrollController,
          primary: false,
          slivers: [
            AssetDetailSliverAppBar(
              expandedHeight: 150.0,
              scrollController: _scrollController,
              heroTag: widget.heroTag ?? 'futures_$trackingId',
              collapsedTitle: CollapsedAssetHeader(
                symbol: displaySymbol,
                subtitle: subtitle.isNotEmpty ? subtitle : null,
                price: lastPrice,
                changeToday: priceChangeToday,
                changePercentToday: priceChangePercentToday,
                formatCurrency: formatCurrency,
                formatPercentage: formatPercentage,
              ),
              expandedTitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          displaySymbol,
                          style: TextStyle(
                            fontSize: 22.0,
                            fontWeight: FontWeight.bold,
                            color: theme.appBarTheme.foregroundColor,
                          ),
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: (isShort ? Colors.red : Colors.teal)
                              .withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isShort ? 'SHORT' : 'LONG',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isShort ? Colors.red : Colors.teal,
                          ),
                        ),
                      ),
                      if (expDate != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isZeroDte
                                ? Colors.deepOrange
                                : colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            isZeroDte ? '0DTE' : '${dte}DTE',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isZeroDte
                                  ? Colors.white
                                  : colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.normal,
                        color: theme.appBarTheme.foregroundColor
                            ?.withValues(alpha: 0.85),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
              actions: [
                ValueListenableBuilder<Map<String, OptionLiveActivitySession>>(
                  valueListenable:
                      LiveActivityService.instance.activeSessionsNotifier,
                  builder: (context, sessions, _) {
                    final tracked = sessions.containsKey(trackingId);
                    return IconButton(
                      icon: Icon(
                        Icons.sensors,
                        color: tracked ? colorScheme.primary : null,
                      ),
                      tooltip: 'Live Activity & Dynamic Island',
                      onPressed: () {
                        showModalBottomSheet(
                          context: context,
                          showDragHandle: true,
                          isScrollControlled: true,
                          builder: (context) => FuturesLiveActivitySheet(
                            position: pos,
                            onSessionChanged: () {
                              if (mounted) setState(() {});
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
                () {
                  try {
                    final firebaseUser = auth.currentUser;
                    if (firebaseUser != null) {
                      final avatar = (widget.brokerageUser.source ==
                                  BrokerageSource.demo ||
                              firebaseUser.photoURL == null)
                          ? const Icon(Icons.account_circle)
                          : CircleAvatar(
                              maxRadius: 12,
                              backgroundImage: CachedNetworkImageProvider(
                                firebaseUser.photoURL!,
                              ),
                            );
                      return AutoTradeStatusBadgeWidget(
                        user: widget.user,
                        userDocRef: widget.userDocRef,
                        service: widget.service,
                        userAvatar: avatar,
                        onProfileTap: () async {
                          final response = await showProfile(
                            context,
                            auth,
                            _firestoreService ??= FirestoreService(),
                            widget.analytics,
                            widget.observer,
                            widget.brokerageUser,
                            widget.service,
                          );
                          if (response != null && mounted) {
                            setState(() {});
                          }
                        },
                      );
                    }
                  } catch (_) {}
                  return IconButton(
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () async {
                      final response = await showProfile(
                        context,
                        auth,
                        _firestoreService ??= FirestoreService(),
                        widget.analytics,
                        widget.observer,
                        widget.brokerageUser,
                        widget.service,
                      );
                      if (response != null && mounted) {
                        setState(() {});
                      }
                    },
                  );
                }(),
              ],
            ),

            // Hero price header (shown only when no chart is available;
            // InstrumentChartWidget renders its own price and period delta).
            if (_futureHistoricals == null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16.0, 4.0, 16.0, 12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedPriceText(
                        price: lastPrice ?? 0.0,
                        format: formatCurrency,
                        style: TextStyle(
                          fontSize: 32.0,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      DefaultTextStyle.merge(
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                        child: PriceChangeIndicator(
                          changeToday: priceChangeToday,
                          changePercentToday: priceChangePercentToday,
                          formatPercentage: formatPercentage,
                          formatCurrency: formatCurrency,
                          fontSize: 15.0,
                          iconSize: 18.0,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

            // Historical chart section (full parity via InstrumentChartWidget)
            if (_futureHistoricals != null)
              SliverToBoxAdapter(
                child: FutureBuilder<FutureHistoricals?>(
                  future: _futureHistoricals,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        _effectiveHistoricalsStore.items.isEmpty) {
                      return const SizedBox(
                        height: 240,
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError &&
                        _effectiveHistoricalsStore.items.isEmpty) {
                      return const SizedBox(
                        height: 80,
                        child: Center(child: Text('Error loading chart')),
                      );
                    }
                    final inst = _ensureChartInstrument(pos);
                    return MultiProvider(
                      providers: [
                        ChangeNotifierProvider<
                            InstrumentHistoricalsStore>.value(
                          value: _effectiveHistoricalsStore,
                        ),
                        ChangeNotifierProvider<QuoteStore>.value(
                          value: _effectiveQuoteStore,
                        ),
                        ChangeNotifierProvider<
                            InstrumentHistoricalsSelectionStore>(
                          create: (_) => InstrumentHistoricalsSelectionStore(),
                        ),
                      ],
                      child: InstrumentChartWidget(
                        instrument: inst,
                        chartDateSpanFilter: _chartDateSpan,
                        chartBoundsFilter: _chartBounds,
                        onFilterChanged: (span, bounds) {
                          setState(() {
                            _chartDateSpan = span;
                            _chartBounds = bounds;
                            _loadHistoricals();
                          });
                        },
                      ),
                    );
                  },
                ),
              ),

            // Position card
            SliverToBoxAdapter(
              child: _buildSectionCard(
                context,
                title: 'Position',
                icon: Icons.account_balance_wallet_outlined,
                children: [
                  _buildMetricRow(
                    context,
                    'Quantity',
                    '${quantity > 0 ? '+' : ''}$qtyFormatted',
                  ),
                  _buildMetricRow(
                    context,
                    'Avg Price',
                    formatCurrency.format(avg),
                  ),
                  _buildMetricRow(
                    context,
                    'Current Price',
                    lastPrice != null ? formatCurrency.format(lastPrice) : '—',
                  ),
                  _buildMetricRow(
                    context,
                    'Market Value',
                    signedMarketValue != null ? money(signedMarketValue) : '—',
                  ),
                  if (dayPnl != null)
                    _buildMetricRow(
                      context,
                      'Day P&L',
                      signedMoney(dayPnl),
                      valueColor: _pnlColor(context, dayPnl),
                    ),
                  if (openPnl != null)
                    _buildMetricRow(
                      context,
                      'Total Return',
                      totalReturnPct != null
                          ? '${signedMoney(openPnl)} (${formatPercentage.format(totalReturnPct)})'
                          : signedMoney(openPnl),
                      valueColor: _pnlColor(context, openPnl),
                    ),
                  if (realizedPnl != null && realizedPnl != 0)
                    _buildMetricRow(
                      context,
                      'Realized P&L',
                      signedMoney(realizedPnl),
                      valueColor: _pnlColor(context, realizedPnl),
                    ),
                ],
              ),
            ),

            // Risk Metrics card
            SliverToBoxAdapter(
              child: _buildSectionCard(
                context,
                title: 'Risk Metrics',
                icon: Icons.shield_outlined,
                children: [
                  _buildMetricRow(
                    context,
                    'Notional Value',
                    notionalValue != null ? money(notionalValue) : '—',
                  ),
                  if (marginRequirement != null)
                    _buildMetricRow(
                      context,
                      'Margin Requirement',
                      money(marginRequirement),
                    ),
                  _buildMetricRow(
                    context,
                    'Multiplier',
                    multiplier != null
                        ? '${multiplier.toStringAsFixed(0)}x'
                        : '—',
                  ),
                  if (expDate != null)
                    _buildMetricRow(
                      context,
                      'Days to Expiration',
                      isZeroDte ? '0DTE (Today)' : '$dte days',
                      valueColor: isZeroDte ? Colors.deepOrange : null,
                    ),
                ],
              ),
            ),

            // Contract Details card
            SliverToBoxAdapter(
              child: _buildSectionCard(
                context,
                title: 'Contract Details',
                icon: Icons.description_outlined,
                children: [
                  _buildMetricRow(
                    context,
                    'Symbol',
                    contractSymbol.isNotEmpty ? contractSymbol : displaySymbol,
                  ),
                  _buildMetricRow(context, 'Root Symbol', rootSymbol),
                  if (description.isNotEmpty)
                    _buildMetricRow(context, 'Description', description),
                  _buildMetricRow(context, 'Expiration', formattedExp),
                  _buildMetricRow(
                    context,
                    'Previous Close',
                    previousClosePrice != null
                        ? formatCurrency.format(previousClosePrice)
                        : '—',
                  ),
                ],
              ),
            ),

            // Trade Futures action button
            if (widget.brokerageUser.source == BrokerageSource.robinhood &&
                (pos['accountId']?.toString().isNotEmpty ?? false) &&
                (pos['contractId']?.toString().isNotEmpty ?? false))
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('trade-futures'),
                      icon: const Icon(Icons.swap_vert),
                      label: const Text('Trade Futures'),
                      onPressed: () async {
                        final orderSubmitted = await showModalBottomSheet<bool>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (context) => FuturesOrderEntrySheet(
                            service: widget.service,
                            brokerageUser: widget.brokerageUser,
                            accountId: pos['accountId'].toString(),
                            contractId: pos['contractId'].toString(),
                            symbol: contractSymbol.isNotEmpty
                                ? contractSymbol
                                : displaySymbol,
                            positionQuantity: double.tryParse(
                                pos['quantity']?.toString() ?? ''),
                          ),
                        );
                        if (orderSubmitted == true && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Futures order submitted.'),
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 12)),
            const SliverToBoxAdapter(child: DisclaimerWidget()),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  Color? _pnlColor(BuildContext context, double value) {
    if (value.abs() < 0.005) {
      return Theme.of(context).colorScheme.onSurfaceVariant;
    }
    return value > 0 ? Colors.green : Colors.red;
  }

  Widget _buildSectionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      elevation: 0,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildMetricRow(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: valueColor ?? colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
