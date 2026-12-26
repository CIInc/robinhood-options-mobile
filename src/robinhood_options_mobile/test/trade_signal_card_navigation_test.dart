import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/chart_selection_store.dart';
import 'package:robinhood_options_mobile/model/combo_order_store.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_selection_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_order_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/trade_signal_notifications_store.dart';
import 'package:robinhood_options_mobile/model/trade_signals_provider.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/offline_sync_service.dart';
import 'package:robinhood_options_mobile/widgets/instrument_widget.dart';
import 'package:robinhood_options_mobile/widgets/trade_signals_page.dart';
import 'package:robinhood_options_mobile/widgets/trade_signals_widget.dart';
import 'firebase_mocks.dart';

class _FailingProposalTradeSignalsProvider extends TradeSignalsProvider {
  _FailingProposalTradeSignalsProvider({required FirebaseFirestore firestore})
      : super(firestore: firestore);

  int fetchTradeSignalCalls = 0;

  @override
  Future<void> fetchTradeSignal(String symbol, {String? interval}) {
    fetchTradeSignalCalls++;
    return super.fetchTradeSignal(symbol, interval: interval);
  }

  @override
  Future<Map<String, dynamic>> initiateTradeProposal({
    required String symbol,
    required double currentPrice,
    required Map<String, dynamic> portfolioState,
    required AgenticTradingConfig config,
    String? interval,
    bool skipSignalUpdate = false,
  }) async {
    return {
      'status': 'error',
      'message': 'Proposal service unavailable',
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await setupFirebaseMocks();
  });

  List<SingleChildWidget> buildProviders({
    required BrokerageUserStore userStore,
    required TradeSignalsProvider tradeSignalsProvider,
    required FakeFirebaseAnalytics fakeAnalytics,
  }) {
    return [
      ChangeNotifierProvider.value(value: userStore),
      ChangeNotifierProvider.value(value: AccountStore()),
      ChangeNotifierProvider.value(value: PortfolioStore()),
      ChangeNotifierProvider<OfflineSyncService>.value(
          value: OfflineSyncService()),
      ChangeNotifierProvider.value(
          value: AgenticTradingProvider(analytics: fakeAnalytics)),
      ChangeNotifierProvider.value(value: TradeSignalNotificationsStore()),
      ChangeNotifierProvider.value(value: tradeSignalsProvider),
      ChangeNotifierProvider.value(value: QuoteStore()),
      ChangeNotifierProvider.value(value: InstrumentPositionStore()),
      ChangeNotifierProvider.value(value: InstrumentStore()),
      ChangeNotifierProvider.value(value: OptionPositionStore()),
      ChangeNotifierProvider.value(value: OptionOrderStore()),
      ChangeNotifierProvider.value(value: ComboOrderStore()),
      ChangeNotifierProvider.value(value: InstrumentOrderStore()),
      ChangeNotifierProvider.value(value: DividendStore()),
      ChangeNotifierProvider.value(value: InstrumentHistoricalsStore()),
      ChangeNotifierProvider.value(
          value: InstrumentHistoricalsSelectionStore()),
      ChangeNotifierProvider.value(value: ChartSelectionStore()),
    ];
  }

  testWidgets(
      'Clicking on Signal entry in demo account navigates to InstrumentWidget',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fakeAnalytics = FakeFirebaseAnalytics();
    final observer = FirebaseAnalyticsObserver(analytics: fakeAnalytics);
    final demoUser =
        BrokerageUser(BrokerageSource.demo, "Demo Account", null, null);
    final userStore = BrokerageUserStore([demoUser], 0);

    final tradeSignalsProvider = TradeSignalsProvider();
    final now = DateTime.now();
    final signals = [
      {
        'symbol': 'AAPL',
        'signal': 'BUY',
        'timestamp': now,
        'multiIndicatorResult': {
          'signalStrength': 85,
          'indicators': {
            'priceMovement': {'signal': 'BUY', 'value': 225.50},
          },
        },
      },
    ];
    tradeSignalsProvider.setTradeSignalsForTesting(signals);

    await tester.pumpWidget(
      MultiProvider(
        providers: buildProviders(
          userStore: userStore,
          tradeSignalsProvider: tradeSignalsProvider,
          fakeAnalytics: fakeAnalytics,
        ),
        child: MaterialApp(
          home: TradeSignalsPage(
            user: null,
            userDocRef: null,
            brokerageUser: demoUser,
            service: DemoService(),
            analytics: fakeAnalytics,
            observer: observer,
            generativeService: GenerativeService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify AAPL signal card is rendered
    expect(find.text('AAPL'), findsOneWidget);

    // Tap on the AAPL signal card
    await tester.tap(find.text('AAPL'));
    await tester.pumpAndSettle();

    // Verify navigation to InstrumentWidget succeeded
    expect(find.byType(InstrumentWidget), findsOneWidget);
  });

  testWidgets(
      'Clicking on Signal entry with null service/brokerageUser in demo mode falls back to demo account and navigates',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fakeAnalytics = FakeFirebaseAnalytics();
    final observer = FirebaseAnalyticsObserver(analytics: fakeAnalytics);
    final demoUser =
        BrokerageUser(BrokerageSource.demo, "Demo Account", null, null);
    final userStore = BrokerageUserStore([demoUser], 0);

    final tradeSignalsProvider = TradeSignalsProvider();
    final now = DateTime.now();
    final signals = [
      {
        'symbol': 'NVDA',
        'signal': 'BUY',
        'timestamp': now,
        'multiIndicatorResult': {
          'signalStrength': 90,
          'indicators': {
            'priceMovement': {'signal': 'BUY', 'value': 120.0},
          },
        },
      },
    ];
    tradeSignalsProvider.setTradeSignalsForTesting(signals);

    // Instantiate with null brokerageUser and null service to test fallback resolution
    await tester.pumpWidget(
      MultiProvider(
        providers: buildProviders(
          userStore: userStore,
          tradeSignalsProvider: tradeSignalsProvider,
          fakeAnalytics: fakeAnalytics,
        ),
        child: MaterialApp(
          home: TradeSignalsPage(
            user: null,
            userDocRef: null,
            brokerageUser: null,
            service: null,
            analytics: fakeAnalytics,
            observer: observer,
            generativeService: GenerativeService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Verify NVDA signal card is rendered
    expect(find.text('NVDA'), findsOneWidget);

    // Tap on the NVDA signal card
    await tester.tap(find.text('NVDA'));
    await tester.pumpAndSettle();

    // Verify navigation to InstrumentWidget succeeded
    expect(find.byType(InstrumentWidget), findsOneWidget);
  });

  testWidgets(
      'keeps existing signals visible while refreshing on narrow screens',
      (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fakeAnalytics = FakeFirebaseAnalytics();
    final observer = FirebaseAnalyticsObserver(analytics: fakeAnalytics);
    final userStore = BrokerageUserStore([], 0);
    final tradeSignalsProvider = TradeSignalsProvider();
    addTearDown(tradeSignalsProvider.dispose);
    tradeSignalsProvider.setTradeSignalsForTesting([
      {
        'symbol': 'AAPL',
        'signal': 'BUY',
        'timestamp': DateTime.now(),
        'multiIndicatorResult': {
          'signalStrength': 85,
          'indicators': {
            'priceMovement': {'signal': 'BUY', 'value': 225.50},
          },
        },
      },
    ]);

    await tester.pumpWidget(
      MultiProvider(
        providers: buildProviders(
          userStore: userStore,
          tradeSignalsProvider: tradeSignalsProvider,
          fakeAnalytics: fakeAnalytics,
        ),
        child: MaterialApp(
          home: TradeSignalsPage(
            user: null,
            userDocRef: null,
            brokerageUser: null,
            service: null,
            analytics: fakeAnalytics,
            observer: observer,
            generativeService: GenerativeService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    tradeSignalsProvider.setLoadingForTesting(true);
    await tester.pump();

    expect(find.text('AAPL'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is LinearProgressIndicator && widget.value == null,
      ),
      findsOneWidget,
    );
    expect(find.byType(SingleChildScrollView), findsAtLeastNWidgets(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Pro signal list loads through 1,000 results and shows the cap',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final firestore = FakeFirebaseFirestore();
    for (var start = 0; start < 1001; start += 250) {
      final batch = firestore.batch();
      final end = (start + 250).clamp(0, 1001);
      for (var index = start; index < end; index++) {
        final timestamp =
            DateTime.utc(2026, 1, 1).millisecondsSinceEpoch + index;
        batch.set(firestore.collection('signals').doc('signal-$index'), {
          'symbol': 'SYM${index.toString().padLeft(4, '0')}',
          'signal': 'BUY',
          'interval': '1d',
          'date': timestamp,
          'timestamp': timestamp,
          'multiIndicatorResult': {
            'signalStrength': 50,
            'indicators': <String, dynamic>{},
          },
        });
      }
      await batch.commit();
    }

    final fakeAnalytics = FakeFirebaseAnalytics();
    final provider = TradeSignalsProvider(firestore: firestore)
      ..setSelectedInterval('1d');
    addTearDown(provider.dispose);
    final key = GlobalKey<TradeSignalsWidgetState>();

    await tester.pumpWidget(
      MultiProvider(
        providers: buildProviders(
          userStore: BrokerageUserStore([], 0),
          tradeSignalsProvider: provider,
          fakeAnalytics: fakeAnalytics,
        ),
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                TradeSignalsWidget(
                  key: key,
                  user: null,
                  brokerageUser: null,
                  userDocRef: null,
                  service: null,
                  analytics: fakeAnalytics,
                  observer: FirebaseAnalyticsObserver(analytics: fakeAnalytics),
                  generativeService: GenerativeService(),
                  showHeader: false,
                  isSubscribed: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(provider.tradeSignals, hasLength(50));
    for (var page = 1; page < 20; page++) {
      await tester.scrollUntilVisible(
        find.text('Load More Signals'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Load More Signals'));
      await tester.pumpAndSettle();
    }

    expect(key.currentState!.tradeSignalLimit, 1000);
    expect(provider.tradeSignals, hasLength(1000));
    expect(provider.tradeSignals.first['symbol'], 'SYM1000');
    expect(provider.tradeSignals.last['symbol'], 'SYM0001');
    expect(find.text('Load More Signals'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Showing up to 1,000 signals.'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Showing up to 1,000 signals.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'proposal failure shows an error without refreshing or reporting success',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final fakeAnalytics = FakeFirebaseAnalytics();
    final observer = FirebaseAnalyticsObserver(analytics: fakeAnalytics);
    final provider = _FailingProposalTradeSignalsProvider(
      firestore: FakeFirebaseFirestore(),
    );
    addTearDown(provider.dispose);
    final instrument = Instrument.forSymbol('AAPL')
      ..quoteObj = const Quote(
        askSize: 0,
        bidSize: 0,
        symbol: 'AAPL',
        tradingHalted: false,
        hasTraded: true,
        lastTradePrice: 150,
        lastTradePriceSource: 'test',
        instrument: 'instrument-url',
        instrumentId: 'instrument-id',
      );
    final demoUser =
        BrokerageUser(BrokerageSource.demo, 'Demo Account', null, null);

    await tester.pumpWidget(
      MultiProvider(
        providers: buildProviders(
          userStore: BrokerageUserStore([demoUser], 0),
          tradeSignalsProvider: provider,
          fakeAnalytics: fakeAnalytics,
        ),
        child: MaterialApp(
          home: InstrumentWidget(
            demoUser,
            DemoService(),
            instrument,
            analytics: fakeAnalytics,
            observer: observer,
            generativeService: GenerativeService(),
            user: null,
            userDocRef: null,
            initialCategory: 'Signals',
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final fetchCallsBeforeProposal = provider.fetchTradeSignalCalls;
    await tester.scrollUntilVisible(
      find.byTooltip('Generate Trade Signal'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byTooltip('Generate Trade Signal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.text('Error generating signal: Proposal service unavailable'),
      findsOneWidget,
    );
    expect(find.text('Trade signal generated successfully!'), findsNothing);
    expect(provider.fetchTradeSignalCalls, fetchCallsBeforeProposal);
    expect(tester.takeException(), isNull);
  });
}
