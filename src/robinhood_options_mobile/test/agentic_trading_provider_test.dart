import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/custom_indicator_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/macro_assessment.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/trade_signals_provider.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_background_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';
import 'package:robinhood_options_mobile/widgets/home/agentic_trading_card_widget.dart';

class FakeFirebaseAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class FakeBrokerageService extends Fake implements IBrokerageService {}

class RecordingSchwabBrokerageService extends Fake
    implements IBrokerageService {
  final List<Map<String, dynamic>> placedInstrumentOrders = [];
  int orderStatusCode;
  String orderResponseBody;

  RecordingSchwabBrokerageService({
    this.orderStatusCode = 200,
    this.orderResponseBody = '{"id":"schwab-order-1"}',
  });

  @override
  Future<dynamic> placeInstrumentOrder(
    BrokerageUser user,
    Account account,
    Instrument instrument,
    String symbol,
    String side,
    double? price,
    int quantity, {
    String type = 'limit',
    String trigger = 'immediate',
    double? stopPrice,
    String timeInForce = 'gtc',
    Map<String, dynamic>? trailingPeg,
    String? taxLotSelectionType,
    List<Map<String, dynamic>>? taxLots,
  }) async {
    placedInstrumentOrders.add({
      'source': user.source,
      'accountNumber': account.accountNumber,
      'symbol': symbol,
      'side': side,
      'price': price,
      'quantity': quantity,
      'type': type,
    });
    return http.Response(orderResponseBody, orderStatusCode);
  }
}

class RejectingTradeSignalsProvider {
  Future<Map<String, dynamic>> initiateTradeProposal({
    required String symbol,
    required double currentPrice,
    required Map<String, dynamic> portfolioState,
    required dynamic config,
    String? interval,
    bool skipSignalUpdate = false,
  }) async {
    return {
      'status': 'rejected',
      'message': 'Risk threshold exceeded',
    };
  }
}

class FailingTradeSignalsProvider {
  final String message;
  int calls = 0;

  FailingTradeSignalsProvider(this.message);

  Future<Map<String, dynamic>> initiateTradeProposal({
    required String symbol,
    required double currentPrice,
    required Map<String, dynamic> portfolioState,
    required dynamic config,
    String? interval,
    bool skipSignalUpdate = false,
  }) async {
    calls++;
    throw Exception(message);
  }
}

class ApprovingTradeSignalsProvider {
  Map<String, dynamic> proposalData;
  final List<String> requestedSymbols = [];
  final void Function()? beforeProposalComplete;
  ApprovingTradeSignalsProvider({
    this.proposalData = const {},
    this.beforeProposalComplete,
  });

  Future<Map<String, dynamic>> initiateTradeProposal({
    required String symbol,
    required double currentPrice,
    required Map<String, dynamic> portfolioState,
    required dynamic config,
    String? interval,
    bool skipSignalUpdate = false,
  }) async {
    requestedSymbols.add(symbol);
    beforeProposalComplete?.call();
    return {
      'status': 'approved',
      'proposal': {
        'action': proposalData['action'] ?? 'BUY',
        'quantity': proposalData['quantity'] ?? 10,
        if (proposalData['price'] != null) 'price': proposalData['price'],
        'reason': proposalData['reason'] ?? 'Strong momentum signal',
      },
      'analysis': {
        'score': proposalData['confidence'] ?? 85,
      },
      'assessment': {
        'marketCondition': 'Bullish',
      },
    };
  }
}

class EmergencyStopDuringProposalProvider {
  final AgenticTradingProvider provider;

  EmergencyStopDuringProposalProvider(this.provider);

  Future<Map<String, dynamic>> initiateTradeProposal({
    required String symbol,
    required double currentPrice,
    required Map<String, dynamic> portfolioState,
    required dynamic config,
    String? interval,
    bool skipSignalUpdate = false,
  }) async {
    await provider.activateEmergencyStop();
    return {
      'status': 'approved',
      'proposal': {'action': 'BUY', 'quantity': 1},
    };
  }
}

class FakeQuote extends Quote {
  const FakeQuote(double? lastTradePrice)
      : super(
          askSize: 0,
          bidSize: 0,
          lastTradePrice: lastTradePrice,
          symbol: 'AAPL',
          tradingHalted: false,
          hasTraded: true,
          lastTradePriceSource: 'test',
          instrument: '',
          instrumentId: '',
        );
}

class FakeQuoteService {
  final double? livePrice;
  FakeQuoteService(this.livePrice);

  Future<FakeQuote> getQuote(
          dynamic user, dynamic store, String symbol) async =>
      FakeQuote(livePrice);
}

void main() {
  group('AgenticTradingProvider Tests', () {
    late AgenticTradingProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = AgenticTradingProvider(analytics: FakeFirebaseAnalytics());
    });

    tearDown(() {
      provider.dispose();
    });

    test('Initial state should have correct default values', () {
      expect(provider.isAutoTrading, equals(false));
      expect(provider.dailyTradeCount, equals(0));
      expect(provider.lastAutoTradeTime, isNull);
      expect(provider.emergencyStopActivated, equals(false));
      expect(provider.autoTradeHistory, isEmpty);
    });

    test('auto-trading supports Robinhood and Schwab quote sources', () {
      expect(
        AgenticTradingProvider.supportsAutoTradingBrokerage(
            BrokerageSource.robinhood),
        isTrue,
      );
      expect(
        AgenticTradingProvider.supportsAutoTradingBrokerage(
            BrokerageSource.schwab),
        isTrue,
      );
      expect(
        AgenticTradingProvider.supportsAutoTradingBrokerage(
            BrokerageSource.paper),
        isFalse,
      );
      expect(
        AgenticTradingProvider.supportsAutoTradingBrokerage(null),
        isFalse,
      );
    });

    test('Automatic Paper quote source prefers active then first linked broker',
        () {
      final firstRobinhood =
          BrokerageUser(BrokerageSource.robinhood, 'rh-first', null, null);
      final activeRobinhood =
          BrokerageUser(BrokerageSource.robinhood, 'rh-active', null, null);
      final schwab =
          BrokerageUser(BrokerageSource.schwab, 'schwab', null, null);
      final activeUserStore =
          BrokerageUserStore([firstRobinhood, activeRobinhood, schwab], 1);
      final demo = BrokerageUser(BrokerageSource.demo, 'demo-user', null, null);
      final fallbackUserStore =
          BrokerageUserStore([firstRobinhood, schwab, demo], 2);

      expect(
        AgenticTradingProvider.resolvePaperQuoteUser(
          userStore: activeUserStore,
          source: PaperQuoteSource.selectedBrokerage,
        ),
        same(activeRobinhood),
      );
      expect(
        AgenticTradingProvider.resolvePaperQuoteUser(
          userStore: fallbackUserStore,
          source: PaperQuoteSource.selectedBrokerage,
        ),
        same(firstRobinhood),
      );
      expect(
        AgenticTradingProvider.resolvePaperQuoteUser(
          userStore: activeUserStore,
          source: PaperQuoteSource.schwab,
        ),
        same(schwab),
      );
      expect(
        AgenticTradingProvider.resolvePaperQuoteUser(
          userStore: activeUserStore,
          source: PaperQuoteSource.robinhood,
        ),
        same(firstRobinhood),
      );
      activeUserStore.dispose();
      fallbackUserStore.dispose();
    });

    test('schedules while enabled even if quote source is unavailable', () {
      expect(
        AgenticTradingBackgroundService.shouldRegisterPeriodicTask(
          hasUserDocument: true,
          autoTradeEnabled: true,
        ),
        isTrue,
      );
      expect(
        AgenticTradingBackgroundService.shouldRegisterPeriodicTask(
          hasUserDocument: true,
          autoTradeEnabled: false,
        ),
        isFalse,
      );
      expect(
        AgenticTradingBackgroundService.shouldRegisterPeriodicTask(
          hasUserDocument: false,
          autoTradeEnabled: true,
        ),
        isFalse,
      );
    });

    test('background failure diagnostics retain platform code, not message',
        () {
      final error = PlatformException(
        code: 'permission-denied',
        message: 'Sensitive details',
      );

      final reason =
          AgenticTradingBackgroundService.diagnosticFailureReason(error);

      expect(reason, 'PlatformException:permission-denied');
      expect(reason, isNot(contains('Sensitive details')));
    });

    test('background auto-trading selects the matching brokerage service', () {
      final robinhoodService = FakeBrokerageService();
      final schwabService = FakeBrokerageService();
      expect(
        AgenticTradingBackgroundService.brokerageServiceForSource(
          BrokerageSource.robinhood,
          robinhoodFactory: () => robinhoodService,
        ),
        same(robinhoodService),
      );
      expect(
        AgenticTradingBackgroundService.brokerageServiceForSource(
          BrokerageSource.schwab,
          schwabFactory: () => schwabService,
        ),
        same(schwabService),
      );
      expect(
        AgenticTradingBackgroundService.brokerageServiceForSource(
            BrokerageSource.demo),
        isNull,
      );
    });

    test('market-close date helpers handle DST, weekends, and exit deadline',
        () {
      final springClose = DateTime.utc(2026, 3, 9, 20);
      final fallClose = DateTime.utc(2026, 11, 2, 21);
      final beforeSpringClose = DateTime.utc(2026, 3, 9, 17);
      final saturday = DateTime.utc(2026, 10, 24, 16);

      expect(MarketHours.easternDateKey(springClose), '2026-03-09');
      expect(MarketHours.easternDateKey(fallClose), '2026-11-02');
      expect(
        MarketHours.mostRecentCompletedTradingDate(beforeSpringClose),
        DateTime.utc(2026, 3, 6),
      );
      expect(
        MarketHours.mostRecentCompletedTradingDate(saturday),
        DateTime.utc(2026, 10, 23),
      );
      expect(
        MarketHours.marketCloseDeadlineUtc(DateTime.utc(2026, 3, 9), 15),
        DateTime.utc(2026, 3, 9, 19, 45),
      );
      expect(
        MarketHours.marketCloseDeadlineUtc(DateTime.utc(2026, 11, 2), 15),
        DateTime.utc(2026, 11, 2, 20, 45),
      );
    });

    test('market calendar handles holidays and early-close EOD timing', () {
      try {
        MarketHours.testTime = DateTime.utc(2026, 7, 3, 14);
        expect(MarketHours.getCurrentTradingSession(), TradingSession.closed);
        expect(MarketHours.isMarketHoliday(DateTime.utc(2026, 7, 3)), isTrue);

        MarketHours.testTime = DateTime.utc(2026, 4, 3, 14);
        expect(MarketHours.getCurrentTradingSession(), TradingSession.closed);
        expect(MarketHours.isMarketHoliday(DateTime.utc(2026, 4, 3)), isTrue);

        MarketHours.testTime = DateTime.utc(2026, 11, 27, 17, 45);
        expect(MarketHours.getCurrentTradingSession(), TradingSession.regular);
        expect(MarketHours.minutesUntilMarketClose(), 15);
        expect(
          MarketHours.marketCloseDeadlineUtc(DateTime.utc(2026, 11, 27), 15),
          DateTime.utc(2026, 11, 27, 17, 45),
        );

        MarketHours.testTime = DateTime.utc(2026, 11, 27, 18, 15);
        expect(
            MarketHours.getCurrentTradingSession(), TradingSession.afterHours);
        expect(
          MarketHours.mostRecentCompletedTradingDate(MarketHours.testTime!),
          DateTime.utc(2026, 11, 27),
        );
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('extended-hours toggles only allow their selected session', () {
      try {
        MarketHours.testTime = DateTime.utc(2026, 10, 26, 12);
        expect(
          MarketHours.isTradingSessionAllowed(
            allowPreMarket: true,
            allowAfterHours: false,
          ),
          isTrue,
        );
        expect(
          MarketHours.isTradingSessionAllowed(
            allowPreMarket: false,
            allowAfterHours: true,
          ),
          isFalse,
        );

        MarketHours.testTime = DateTime.utc(2026, 10, 26, 21);
        expect(
          MarketHours.isTradingSessionAllowed(
            allowPreMarket: false,
            allowAfterHours: true,
          ),
          isTrue,
        );
        expect(
          MarketHours.isTradingSessionAllowed(
            allowPreMarket: true,
            allowAfterHours: false,
          ),
          isFalse,
        );
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('loadConfigFromUser should load configuration correctly', () {
      // Load with null config (should use defaults)
      provider.loadConfigFromUser(null);

      expect(provider.config.autoTradeEnabled, equals(false));
      expect(provider.config.strategyConfig.dailyTradeLimit, equals(5));
      expect(provider.config.autoTradeCooldownMinutes, equals(60));
      expect(provider.config.strategyConfig.tradeQuantity, equals(1));
      expect(provider.config.strategyConfig.maxPositionSize, equals(100));
      expect(provider.config.strategyConfig.maxPortfolioConcentration,
          equals(0.5));
    });

    test('activateEmergencyStop should set emergency stop flag', () async {
      var notified = false;
      provider.addListener(() {
        notified = true;
      });

      expect(provider.emergencyStopActivated, equals(false));

      await provider.activateEmergencyStop();

      expect(provider.emergencyStopActivated, equals(true));
      expect(notified, equals(true));
    });

    test('deactivateEmergencyStop should clear emergency stop flag', () async {
      // First activate
      await provider.activateEmergencyStop();
      expect(provider.emergencyStopActivated, equals(true));

      var notified = false;
      provider.addListener(() {
        notified = true;
      });

      // Then deactivate
      await provider.deactivateEmergencyStop();

      expect(provider.emergencyStopActivated, equals(false));
      expect(notified, equals(true));
    });

    test('emergency stop persists and is restored before trading', () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');
      final restoredProvider =
          AgenticTradingProvider(analytics: FakeFirebaseAnalytics());

      await provider.activateEmergencyStop(userDocRef: userRef);
      expect(
          (await userRef.get()).data()?['agenticTradingEmergencyStop'], true);

      expect(await restoredProvider.refreshEmergencyStopState(userRef), isTrue);
      expect(restoredProvider.emergencyStopActivated, isTrue);

      await restoredProvider.deactivateEmergencyStop(userDocRef: userRef);
      expect(
          (await userRef.get()).data()?['agenticTradingEmergencyStop'], false);
      restoredProvider.dispose();
    });

    test('emergency stop sync retries before trusting a later Firestore read',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');

      await provider.activateEmergencyStop();

      expect(await provider.refreshEmergencyStopState(userRef), isTrue);
      expect(
          (await userRef.get()).data()?['agenticTradingEmergencyStop'], true);
      expect(provider.emergencyStopActivated, isTrue);
    });

    test('indicatorDocumentation should return correct info for all indicators',
        () {
      final indicators = [
        'priceMovement',
        'momentum',
        'marketDirection',
        'volume',
        'macd',
        'bollingerBands',
        'stochastic',
        'atr',
        'obv',
        'sma',
        'ema',
        'ttmSqueeze',
      ];

      for (final indicator in indicators) {
        final doc = TradeSignalsProvider.indicatorDocumentation(indicator);

        expect(doc, isNotNull);
        expect(doc['title'], isNotNull);
        expect(doc['title'], isNotEmpty);
        expect(doc['description'], isNotNull);
        expect(doc['description'], isNotEmpty);
      }
    });

    test('indicatorDocumentation should return default for unknown indicator',
        () {
      final doc = TradeSignalsProvider.indicatorDocumentation('unknown');

      expect(doc['title'], equals('Technical Indicator'));
      expect(
          doc['description'], contains('Technical indicator used to analyze'));
    });

    test('isMarketOpen should return boolean value', () {
      // Just verify it doesn't throw and returns a boolean
      final isOpen = provider.isMarketOpen;

      expect(isOpen, isA<bool>());
    });

    test('Paper TP/SL monitoring does not require a brokerage account',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.paperTradingMode = true;
      final paperTradingStore =
          PaperTradingStore(firestore: FakeFirebaseFirestore());

      final result = await provider.monitorTakeProfitStopLoss(
        positions: <InstrumentPosition>[],
        brokerageUser: 'mock',
        account: null,
        brokerageService: FakeBrokerageService(),
        instrumentStore: 'mock',
        paperTradingStore: paperTradingStore,
      );

      expect(result['message'], 'No exits triggered');
      expect(
        provider.activityLog.where(
          (entry) => entry.contains('Missing required parameters'),
        ),
        isEmpty,
      );
      paperTradingStore.dispose();
    });

    test(
        'Paper TP/SL outside market open places resting order and executes at market open',
        () async {
      provider.loadConfigFromUser(AgenticTradingConfig(
        paperTradingMode: true,
        strategyConfig: TradeStrategyConfig(
          takeProfitPercent: 5.0,
          stopLossPercent: 5.0,
        ),
      ));

      final paperTradingStore =
          PaperTradingStore(firestore: FakeFirebaseFirestore());

      final quote = FakeQuote(165.0);
      final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

      // 1. Establish initial stock position in paper store (bought at 150)
      await paperTradingStore.executeStockOrder(
        instrument: instrument,
        quantity: 10,
        price: 150.0,
        side: 'buy',
      );

      // Track automated buy trade in provider
      provider.automatedBuyTrades.add({
        'symbol': 'AAPL',
        'quantity': 10,
        'entryPrice': 150.0,
        'paperMode': true,
        'timestamp': DateTime.now().toIso8601String(),
      });

      // 2. Set test time to Sunday (market closed)
      MarketHours.testTime = DateTime.utc(2023, 10, 22, 12, 0);

      try {
        // Monitor TP/SL while market is closed
        final resultClosed = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );

        // Verify: Exit is placed/confirmed, NOT executed/filled
        expect(resultClosed['success'], isTrue);
        expect(resultClosed['exitsExecuted'], equals(0));
        expect(resultClosed['exitsPlaced'], equals(1));
        expect(resultClosed['message'],
            contains('Placed 1 exit(s) queued for market open'));
        expect(provider.autoTradeHistory, isEmpty);
        expect(paperTradingStore.pendingOrders, hasLength(1));
        expect(paperTradingStore.pendingOrders.first.symbol, equals('AAPL'));
        expect(paperTradingStore.pendingOrders.first.side, equals('sell'));
        expect(provider.automatedBuyTrades, hasLength(1));
        final pendingOrderId =
            provider.automatedBuyTrades.first['pendingExitOrderId'];
        expect(pendingOrderId, isNotNull);
        expect(
            pendingOrderId, equals(paperTradingStore.pendingOrders.first.id));

        // 3. Re-running while still closed skips the position because exit is already queued
        final resultStillClosed = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );
        expect(resultStillClosed['exitsExecuted'], equals(0));
        expect(resultStillClosed['exitsPlaced'], equals(0));
        expect(paperTradingStore.pendingOrders, hasLength(1));

        // 4. Advance time to Wednesday 10:00 AM EDT (regular market open)
        MarketHours.testTime = DateTime.utc(2023, 10, 25, 14, 0);

        final resultOpen = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );

        // Verify: Resting order executed at market open and reconciled into history
        expect(resultOpen['success'], isTrue);
        expect(resultOpen['exitsExecuted'], equals(1));
        expect(paperTradingStore.pendingOrders, isEmpty);
        expect(provider.autoTradeHistory, hasLength(1));
        expect(provider.autoTradeHistory.first['symbol'], equals('AAPL'));
        expect(provider.autoTradeHistory.first['action'], equals('SELL'));
        expect(provider.autoTradeHistory.first['quantity'], equals(10));
        expect(provider.autoTradeHistory.first['status'], equals('filled'));
        expect(provider.automatedBuyTrades, isEmpty);
      } finally {
        MarketHours.testTime = null;
        paperTradingStore.dispose();
      }
    });

    test('Live TP/SL monitoring still requires a brokerage account', () async {
      provider.loadConfigFromUser(null);
      provider.config.paperTradingMode = false;

      final result = await provider.monitorTakeProfitStopLoss(
        positions: <InstrumentPosition>[],
        brokerageUser: 'mock',
        account: null,
        brokerageService: FakeBrokerageService(),
        instrumentStore: 'mock',
      );

      expect(result['message'], 'Missing required parameters');
      expect(
        provider.activityLog,
        contains(
          contains('Missing required parameters for take profit/stop loss'),
        ),
      );
    });

    test(
        'Dynamic ATR stop-loss triggers when price breaches ATR-calibrated stop loss',
        () async {
      provider.loadConfigFromUser(AgenticTradingConfig(
        paperTradingMode: true,
        strategyConfig: TradeStrategyConfig(
          dynamicAtrStopsEnabled: true,
          atrStopMultiplier: 1.5,
          atrProfitMultiplier: 3.0,
          atrRatchetEnabled: false,
        ),
      ));

      final paperTradingStore =
          PaperTradingStore(firestore: FakeFirebaseFirestore());
      final quote = FakeQuote(96.50); // Entry 100, ATR 2.0 -> stop at 97.0
      final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

      await paperTradingStore.executeStockOrder(
        instrument: instrument,
        quantity: 10,
        price: 100.0,
        side: 'buy',
      );

      provider.automatedBuyTrades.add({
        'symbol': 'AAPL',
        'quantity': 10,
        'entryPrice': 100.0,
        'paperMode': true,
        'atr': 2.0,
        'timestamp': DateTime.now().toIso8601String(),
      });

      MarketHours.testTime = DateTime.utc(2023, 10, 25, 14, 0);

      try {
        final result = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );

        expect(result['success'], isTrue);
        expect(result['exitsExecuted'], equals(1));
        expect(provider.autoTradeHistory, hasLength(1));
        expect(provider.autoTradeHistory.first['reason'],
            contains('Dynamic ATR Stop Loss'));
        expect(provider.autoTradeHistory.first['reason'], contains('1.5x ATR'));
      } finally {
        MarketHours.testTime = null;
        paperTradingStore.dispose();
      }
    });

    test(
        'Dynamic ATR take-profit triggers when price reaches ATR-calibrated target',
        () async {
      provider.loadConfigFromUser(AgenticTradingConfig(
        paperTradingMode: true,
        strategyConfig: TradeStrategyConfig(
          dynamicAtrStopsEnabled: true,
          atrStopMultiplier: 1.5,
          atrProfitMultiplier: 3.0,
          atrRatchetEnabled: false,
        ),
      ));

      final paperTradingStore =
          PaperTradingStore(firestore: FakeFirebaseFirestore());
      final quote = FakeQuote(106.50); // Entry 100, ATR 2.0 -> target at 106.0
      final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

      await paperTradingStore.executeStockOrder(
        instrument: instrument,
        quantity: 10,
        price: 100.0,
        side: 'buy',
      );

      provider.automatedBuyTrades.add({
        'symbol': 'AAPL',
        'quantity': 10,
        'entryPrice': 100.0,
        'paperMode': true,
        'atr': 2.0,
        'timestamp': DateTime.now().toIso8601String(),
      });

      MarketHours.testTime = DateTime.utc(2023, 10, 25, 14, 0);

      try {
        final result = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );

        expect(result['success'], isTrue);
        expect(result['exitsExecuted'], equals(1));
        expect(provider.autoTradeHistory, hasLength(1));
        expect(provider.autoTradeHistory.first['reason'],
            contains('Dynamic ATR Take Profit'));
        expect(provider.autoTradeHistory.first['reason'], contains('3.0x ATR'));
      } finally {
        MarketHours.testTime = null;
        paperTradingStore.dispose();
      }
    });

    test('Dynamic ATR trailing stop trails from highest price reached',
        () async {
      provider.loadConfigFromUser(AgenticTradingConfig(
        paperTradingMode: true,
        strategyConfig: TradeStrategyConfig(
          trailingStopEnabled: true,
          dynamicAtrStopsEnabled: true,
          atrStopMultiplier: 1.5,
          atrRatchetEnabled: false,
        ),
      ));

      final paperTradingStore =
          PaperTradingStore(firestore: FakeFirebaseFirestore());
      // Entry 100, Peak 110, ATR 2.0 -> Trail stop at 110 - (2.0 * 1.5) = 107.0
      final quote = FakeQuote(106.50);
      final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

      await paperTradingStore.executeStockOrder(
        instrument: instrument,
        quantity: 10,
        price: 100.0,
        side: 'buy',
      );

      provider.automatedBuyTrades.add({
        'symbol': 'AAPL',
        'quantity': 10,
        'entryPrice': 100.0,
        'highestPrice': 110.0,
        'paperMode': true,
        'atr': 2.0,
        'timestamp': DateTime.now().toIso8601String(),
      });

      MarketHours.testTime = DateTime.utc(2023, 10, 25, 14, 0);

      try {
        final result = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );

        expect(result['success'], isTrue);
        expect(result['exitsExecuted'], equals(1));
        expect(provider.autoTradeHistory, hasLength(1));
        expect(provider.autoTradeHistory.first['reason'],
            contains('Dynamic ATR Trailing Stop'));
      } finally {
        MarketHours.testTime = null;
        paperTradingStore.dispose();
      }
    });

    test(
        'Adaptive Volatility Ratchet widens in compression and tightens in expansion',
        () async {
      provider.loadConfigFromUser(AgenticTradingConfig(
        paperTradingMode: true,
        strategyConfig: TradeStrategyConfig(
          dynamicAtrStopsEnabled: true,
          atrStopMultiplier: 2.0,
          atrRatchetEnabled: true,
        ),
      ));

      final paperTradingStore =
          PaperTradingStore(firestore: FakeFirebaseFirestore());

      // Case A: Low Volatility Compression (NATR < 1.0%)
      // Entry 100, ATR 0.5 (NATR = 0.5%). Base stop: 2.0x, widened to 2.5x -> stop = 100 - (0.5 * 2.5) = 98.75
      // Current price = 98.90 (would breach unadjusted 2.0x ATR at 99.00, but saved by compression widening)
      final quoteA = FakeQuote(98.90);
      final instrumentA = Instrument.forSymbol('AAPL')..quoteObj = quoteA;

      await paperTradingStore.executeStockOrder(
        instrument: instrumentA,
        quantity: 10,
        price: 100.0,
        side: 'buy',
      );

      provider.automatedBuyTrades.add({
        'symbol': 'AAPL',
        'quantity': 10,
        'entryPrice': 100.0,
        'paperMode': true,
        'atr': 0.5,
        'timestamp': DateTime.now().toIso8601String(),
      });

      MarketHours.testTime = DateTime.utc(2023, 10, 25, 14, 0);

      try {
        final resultA = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );

        // Position was preserved thanks to compression widening
        expect(resultA['exitsExecuted'], equals(0));
        expect(provider.autoTradeHistory, isEmpty);

        // Case B: High Volatility Expansion (NATR > 3.0%)
        // Entry 100, ATR 4.0 (NATR = 4.0%). Base stop 2.0x, tightened to 1.5x -> stop = 100 - (4.0 * 1.5) = 94.00
        // Current price = 93.50 -> breaches tightened stop
        provider.automatedBuyTrades.clear();
        final quoteB = FakeQuote(93.50);
        final instrumentB = Instrument.forSymbol('NVDA')..quoteObj = quoteB;

        await paperTradingStore.executeStockOrder(
          instrument: instrumentB,
          quantity: 10,
          price: 100.0,
          side: 'buy',
        );

        provider.automatedBuyTrades.add({
          'symbol': 'NVDA',
          'quantity': 10,
          'entryPrice': 100.0,
          'paperMode': true,
          'atr': 4.0,
          'timestamp': DateTime.now().toIso8601String(),
        });

        final resultB = await provider.monitorTakeProfitStopLoss(
          positions: paperTradingStore.positions,
          brokerageUser: 'mock',
          account: null,
          brokerageService: FakeBrokerageService(),
          instrumentStore: 'mock',
          paperTradingStore: paperTradingStore,
        );

        expect(resultB['exitsExecuted'], equals(1));
        expect(provider.autoTradeHistory, hasLength(1));
        expect(provider.autoTradeHistory.first['symbol'], equals('NVDA'));
        expect(provider.autoTradeHistory.first['reason'],
            contains('Expansion (Tightened 0.75x)'));
      } finally {
        MarketHours.testTime = null;
        paperTradingStore.dispose();
      }
    });

    test('autoTrade should fail when auto-trade is not enabled', () async {
      // Ensure auto-trade is not enabled
      provider.loadConfigFromUser(null);

      // Note: Full autoTrade method requires brokerageUser, account,
      // brokerageService, and instrumentStore which are difficult to mock
      // This test verifies the basic pre-flight check logic
      final result = await provider.autoTrade(
        tradeSignals: [],
        tradeSignalsProvider: null,
        portfolioState: {},
        brokerageUser: 'mock',
        account: 'mock',
        brokerageService: 'mock',
        instrumentStore: 'mock',
      );

      expect(result['success'], equals(false));
      expect(result['tradesExecuted'], equals(0));
      expect(result['message'], contains('conditions not met'));
    });

    test('autoTrade should fail when emergency stop is activated', () async {
      // Enable auto-trade in config
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;

      // Activate emergency stop
      await provider.activateEmergencyStop();

      final result = await provider.autoTrade(
        tradeSignals: [],
        tradeSignalsProvider: null,
        portfolioState: {},
        brokerageUser: 'mock',
        account: 'mock',
        brokerageService: 'mock',
        instrumentStore: 'mock',
      );

      expect(result['success'], equals(false));
      expect(result['tradesExecuted'], equals(0));
      expect(result['message'], contains('conditions not met'));
    });

    test('autoTrade should fail when no BUY signals available', () async {
      // Enable auto-trade
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;

      // Set market to OPEN (Wed Oct 25 2023 11:00 AM EDT = 15:00 UTC)
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      // No signals in the list (empty by default)
      final result = await provider.autoTrade(
        tradeSignals: [],
        tradeSignalsProvider: null,
        portfolioState: {},
        brokerageUser: 'mock',
        account: 'mock',
        brokerageService: 'mock',
        instrumentStore: 'mock',
      );

      // Reset test time
      MarketHours.testTime = null;

      expect(result['success'], equals(false));
      expect(result['tradesExecuted'], equals(0));
      expect(result['message'],
          contains('No BUY signals matching enabled indicators'));
    });

    test('systematic autoTrade rejects a non-BUY signal for a symbol filter',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.tradingMode = TradingMode.systematic;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        enabledIndicators: {'priceMovement': true},
        symbolFilter: ['AAPL'],
      );
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      try {
        final result = await provider.autoTrade(
          tradeSignals: [
            {
              'symbol': 'AAPL',
              'signal': 'SELL',
              'currentPrice': 150.0,
              'multiIndicatorResult': {
                'signalStrength': 90,
                'indicators': {
                  'priceMovement': {'signal': 'BUY'},
                },
              },
            },
          ],
          tradeSignalsProvider: null,
          portfolioState: {},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        final processedSignals =
            result['processedSignals'] as List<Map<String, dynamic>>;
        expect(processedSignals, hasLength(1));
        expect(processedSignals.single['processedStatus'], 'Rejected');
        expect(processedSignals.single['rejectionReason'],
            'Signal is SELL, not BUY');
      } finally {
        MarketHours.testTime = null;
      }
    });

    test(
        'systematic autoTrade accepts a HOLD signal when the enabled indicator is BUY',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.tradingMode = TradingMode.systematic;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        enabledIndicators: {'macd': true},
      );
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      try {
        final result = await provider.autoTrade(
          tradeSignals: [
            {
              'symbol': 'AAPL',
              'signal': 'HOLD',
              'currentPrice': 150.0,
              'multiIndicatorResult': {
                'signalStrength': 55,
                'indicators': {
                  'macd': {'signal': 'BUY'},
                },
              },
            },
          ],
          tradeSignalsProvider: RejectingTradeSignalsProvider(),
          portfolioState: {},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        final processedSignals =
            result['processedSignals'] as List<Map<String, dynamic>>;
        expect(processedSignals.single['processedStatus'], 'Accepted');
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('strict entry accepts a custom-only strategy when all rules are green',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.requireApproval = true;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        requireAllIndicatorsGreen: true,
        customIndicators: [
          CustomIndicatorConfig(
            id: 'custom-rsi',
            name: 'Custom RSI',
            type: IndicatorType.RSI,
            parameters: {'period': 14},
            condition: SignalCondition.LessThan,
            threshold: 30,
          ),
        ],
      );
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      try {
        final result = await provider.autoTrade(
          tradeSignals: [
            {
              'symbol': 'AAPL',
              'signal': 'BUY',
              'currentPrice': 150.0,
              'multiIndicatorResult': {
                'signalStrength': 80,
                'indicators': {
                  'priceMovement': {'signal': 'HOLD'},
                },
                'customIndicators': {
                  'custom-rsi': {'signal': 'BUY'},
                },
              },
            },
          ],
          tradeSignalsProvider: ApprovingTradeSignalsProvider(),
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        final processedSignals =
            result['processedSignals'] as List<Map<String, dynamic>>;
        expect(processedSignals.single['processedStatus'], 'Accepted');
        expect(provider.pendingOrders, hasLength(1));
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('autoTrade does not queue a BUY for a held or repeated symbol',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.requireApproval = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      Map<String, dynamic> signal(String symbol, String interval) => {
            'symbol': symbol,
            'interval': interval,
            'currentPrice': 100.0,
          };

      try {
        await provider.autoTrade(
          tradeSignals: [
            signal('HELD', '1d'),
            signal('NEW', '15m'),
            signal('NEW', '1h'),
          ],
          tradeSignalsProvider: ApprovingTradeSignalsProvider(),
          portfolioState: {
            'buyingPower': 10000.0,
            'HELD': {'quantity': 5, 'price': 100.0},
          },
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );
      } finally {
        MarketHours.testTime = null;
      }

      expect(provider.pendingOrders.map((o) => o['symbol']), ['NEW']);
    });

    test('rejectOrder resolves a stale order by firestoreId before symbol',
        () async {
      provider.pendingOrders.addAll([
        {'symbol': 'AAPL', 'action': 'BUY', 'firestoreId': 'first'},
        {'symbol': 'AAPL', 'action': 'BUY', 'firestoreId': 'second'},
      ]);

      await provider.rejectOrder(
          {'symbol': 'AAPL', 'action': 'BUY', 'firestoreId': 'second'});

      expect(provider.pendingOrders.map((o) => o['firestoreId']), ['first']);
    });

    test('approveOrder drops a BUY for a symbol that is now held', () async {
      provider.pendingOrders.add({
        'symbol': 'AAPL',
        'action': 'BUY',
        'quantity': 3,
        'price': 100.0,
      });

      final approved = await provider.approveOrder(
        provider.pendingOrders.first,
        brokerageUser: null,
        account: null,
        brokerageService: null,
        heldQuantity: 5,
      );

      expect(approved, isFalse);
      expect(provider.pendingOrders, isEmpty);
    });

    test('isEntryPriceStale flags prices more than 3% from the live quote', () {
      expect(AgenticTradingProvider.isEntryPriceStale(320.32, 471.83), isTrue);
      expect(AgenticTradingProvider.isEntryPriceStale(470.0, 471.83), isFalse);
      expect(AgenticTradingProvider.isEntryPriceStale(100.0, 0), isFalse);
    });

    test('background quote freshness rejects stale, future, or invalid quotes',
        () {
      final now = DateTime.utc(2026, 10, 26, 15);
      expect(
        AgenticTradingProvider.isQuoteFresh(
          updatedAt: now.subtract(const Duration(minutes: 5)),
          price: 100,
          now: now,
        ),
        isTrue,
      );
      expect(
        AgenticTradingProvider.isQuoteFresh(
          updatedAt: now.subtract(const Duration(minutes: 6)),
          price: 100,
          now: now,
        ),
        isFalse,
      );
      expect(
        AgenticTradingProvider.isQuoteFresh(
          updatedAt: now.add(const Duration(seconds: 1)),
          price: 100,
          now: now,
        ),
        isFalse,
      );
      expect(
        AgenticTradingProvider.isQuoteFresh(
          updatedAt: now,
          price: 0,
          now: now,
        ),
        isFalse,
      );
    });

    test('execution prices use the market side and fall back to last trade',
        () {
      final quote = Quote(
        askPrice: 100.25,
        askSize: 10,
        bidPrice: 99.75,
        bidSize: 12,
        lastTradePrice: 100,
        symbol: 'AAPL',
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'consolidated',
        updatedAt: DateTime.now(),
        instrument: '',
        instrumentId: '',
      );

      expect(
        AgenticTradingProvider.executablePriceFromQuote(
          quote: quote,
          isBuy: true,
        ),
        100.25,
      );
      expect(
        AgenticTradingProvider.executablePriceFromQuote(
          quote: quote,
          isBuy: false,
        ),
        99.75,
      );

      final noSideQuote = Quote(
        askSize: 0,
        bidSize: 0,
        lastTradePrice: 100,
        symbol: 'AAPL',
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'consolidated',
        instrument: '',
        instrumentId: '',
      );
      expect(
        AgenticTradingProvider.executablePriceFromQuote(
          quote: noSideQuote,
          isBuy: false,
        ),
        100,
      );

      final zeroLastTradeQuote = Quote(
        askSize: 0,
        bidSize: 0,
        lastTradePrice: 0,
        lastExtendedHoursTradePrice: 101.5,
        symbol: 'AAPL',
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'consolidated',
        instrument: '',
        instrumentId: '',
      );
      expect(
        AgenticTradingProvider.executablePriceFromQuote(
          quote: zeroLastTradeQuote,
          isBuy: false,
        ),
        101.5,
      );

      final nonFiniteQuote = Quote(
        askPrice: double.infinity,
        askSize: 0,
        bidPrice: double.infinity,
        bidSize: 0,
        lastTradePrice: double.nan,
        lastExtendedHoursTradePrice: double.infinity,
        symbol: 'AAPL',
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'test',
        instrument: '',
        instrumentId: '',
      );
      expect(
        AgenticTradingProvider.executablePriceFromQuote(
          quote: nonFiniteQuote,
          isBuy: false,
        ),
        isNull,
      );
      expect(
        AgenticTradingProvider.isQuoteFresh(
          updatedAt: DateTime.now(),
          price: double.infinity,
        ),
        isFalse,
      );
    });

    test('approveOrder refuses and drops a BUY priced far from the live quote',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.paperTradingMode = true;
      provider.pendingOrders.add({
        'symbol': 'MPC',
        'action': 'BUY',
        'quantity': 100,
        'price': 320.32,
      });

      final approved = await provider.approveOrder(
        provider.pendingOrders.first,
        brokerageUser: 'user',
        account: null,
        brokerageService: FakeQuoteService(471.83),
        quoteStore: 'store',
      );

      expect(approved, isFalse);
      expect(provider.pendingOrders, isEmpty);
      expect(provider.autoTradeHistory, isEmpty);
    });

    test('approveOrder is blocked while emergency stop is active', () async {
      provider.loadConfigFromUser(null);
      provider.config.paperTradingMode = true;
      provider.pendingOrders.add({
        'symbol': 'MPC',
        'action': 'BUY',
        'quantity': 1,
        'price': 100.0,
      });
      await provider.activateEmergencyStop();

      final approved = await provider.approveOrder(
        provider.pendingOrders.first,
        brokerageUser: 'user',
        account: null,
        brokerageService: FakeQuoteService(100),
        quoteStore: 'store',
      );

      expect(approved, isFalse);
      expect(provider.pendingOrders, hasLength(1));
      expect(provider.autoTradeHistory, isEmpty);
    });

    test('approveOrder keeps a BUY pending during the market-close window',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.paperTradingMode = true;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        marketCloseExitEnabled: true,
        marketCloseExitMinutes: 15,
      );
      provider.pendingOrders.add({
        'symbol': 'MPC',
        'action': 'BUY',
        'quantity': 1,
        'price': 100.0,
      });
      MarketHours.testTime = DateTime.utc(2026, 11, 27, 17, 45);

      try {
        final approved = await provider.approveOrder(
          provider.pendingOrders.first,
          brokerageUser: 'user',
          account: null,
          brokerageService: FakeQuoteService(100),
          quoteStore: 'store',
        );

        expect(approved, isFalse);
        expect(provider.pendingOrders, hasLength(1));
        expect(provider.autoTradeHistory, isEmpty);
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('approveOrder can still execute a SELL during the market-close window',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.paperTradingMode = true;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        marketCloseExitEnabled: true,
        marketCloseExitMinutes: 15,
      );
      provider.pendingOrders.add({
        'symbol': 'MPC',
        'action': 'SELL',
        'quantity': 1,
        'price': 100.0,
      });
      MarketHours.testTime = DateTime.utc(2026, 11, 27, 17, 45);

      try {
        final approved = await provider.approveOrder(
          provider.pendingOrders.first,
          brokerageUser: 'user',
          account: null,
          brokerageService: null,
        );

        expect(approved, isTrue);
        expect(provider.pendingOrders, isEmpty);
        expect(provider.autoTradeHistory.single['action'], 'SELL');
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('approveOrder fills a BUY at the live quote when it is close',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.paperTradingMode = true;
      provider.pendingOrders.add({
        'symbol': 'MPC',
        'action': 'BUY',
        'quantity': 100,
        'price': 470.0,
      });

      final approved = await provider.approveOrder(
        provider.pendingOrders.first,
        brokerageUser: 'user',
        account: null,
        brokerageService: FakeQuoteService(471.83),
        quoteStore: 'store',
      );

      expect(approved, isTrue);
      expect(provider.autoTradeHistory.first['price'], 471.83);
    });

    test('autoTrade clears pending BUYs for symbols already held', () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);
      provider.pendingOrders.addAll([
        {'symbol': 'HELD', 'action': 'BUY'},
        {'symbol': 'NEW', 'action': 'BUY'},
      ]);

      try {
        await provider.autoTrade(
          tradeSignals: [],
          tradeSignalsProvider: null,
          portfolioState: {
            'HELD': {'quantity': 5, 'price': 100.0},
          },
          brokerageUser: 'mock',
          account: 'mock',
          brokerageService: 'mock',
          instrumentStore: 'mock',
        );
      } finally {
        MarketHours.testTime = null;
      }

      expect(provider.pendingOrders.map((o) => o['symbol']), ['NEW']);
    });

    test('saving tracked trades upserts by stable id and drops untracked docs',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');
      final collection = userRef.collection('automated_buy_trades');
      await collection.doc('legacy-random-id').set({'symbol': 'OLD'});

      final trade = {
        'symbol': 'AAPL',
        'quantity': 3,
        'initialQuantity': 3,
        'entryPrice': 100.0,
        'timestamp': '2026-10-12T14:00:00.000',
      };
      provider.automatedBuyTrades.add(trade);

      await provider.saveAutomatedBuyTrades(userRef);
      await provider.saveAutomatedBuyTrades(userRef);

      final ids = (await collection.get()).docs.map((d) => d.id).toList();
      expect(ids, [AgenticTradingProvider.automatedTradeDocId(trade)]);
    });

    test('market-close exit claims and missed status are idempotent', () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');
      final trade = {
        'symbol': 'AAPL',
        'quantity': 3,
        'entryPrice': 100.0,
        'timestamp': '2026-10-20T14:00:00.000Z',
        'paperMode': true,
      };
      final tradingDate = DateTime.utc(2026, 10, 23);

      expect(
        await provider.claimMarketCloseExitAttempt(
          userDocRef: userRef,
          trade: trade,
          tradingDate: tradingDate,
          quantity: 3,
        ),
        isTrue,
      );
      expect(
        await provider.claimMarketCloseExitAttempt(
          userDocRef: userRef,
          trade: trade,
          tradingDate: tradingDate,
          quantity: 3,
        ),
        isFalse,
      );
      expect(
        await provider.markMarketCloseExitMissed(
          userDocRef: userRef,
          trade: trade,
          tradingDate: tradingDate,
        ),
        isTrue,
      );
      expect(
        await provider.markMarketCloseExitMissed(
          userDocRef: userRef,
          trade: trade,
          tradingDate: tradingDate,
        ),
        isFalse,
      );

      final id = AgenticTradingProvider.marketCloseExitStatusDocId(
        trade,
        tradingDate,
      );
      final status =
          await userRef.collection('agentic_trading_exit_status').doc(id).get();
      expect(status.data()?['status'], 'missed');
      expect(provider.latestMarketCloseExitStatus?['status'], 'missed');
    });

    test('signal execution claim is idempotent across cycles', () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');
      final signal = {
        'symbol': 'AAPL',
        'timestamp': 1792843200000,
        'interval': '15m',
      };

      expect(
        await provider.claimSignalExecution(
          userDocRef: userRef,
          signal: signal,
        ),
        isTrue,
      );
      expect(
        await provider.claimSignalExecution(
          userDocRef: userRef,
          signal: signal,
        ),
        isFalse,
      );

      await provider.updateSignalExecutionClaim(
        userDocRef: userRef,
        signal: signal,
        status: 'failed',
      );
      expect(
        await provider.claimSignalExecution(
          userDocRef: userRef,
          signal: signal,
        ),
        isTrue,
      );

      await provider.updateSignalExecutionClaim(
        userDocRef: userRef,
        signal: signal,
        status: 'unknown',
      );
      expect(
        await provider.claimSignalExecution(
          userDocRef: userRef,
          signal: signal,
        ),
        isFalse,
      );

      await provider.updateSignalExecutionClaim(
        userDocRef: userRef,
        signal: signal,
        status: 'completed',
      );
      expect(
        await provider.claimSignalExecution(
          userDocRef: userRef,
          signal: signal,
        ),
        isFalse,
      );

      final claims =
          await userRef.collection('agentic_trading_execution_claims').get();
      expect(claims.docs, hasLength(1));
      expect(claims.docs.single.data()['status'], 'completed');
      expect(claims.docs.single.data()['attemptCount'], 2);
    });

    test('cycle lease excludes concurrent runs and releases after completion',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');

      final firstLease = await provider.claimAutoTradeCycleLease(userRef);
      expect(firstLease.owner, isNotNull);
      expect(firstLease.failureReason, isNull);
      final blockedLease = await provider.claimAutoTradeCycleLease(userRef);
      expect(blockedLease.owner, isNull);
      expect(blockedLease.failureReason, 'lease_held');

      String? skipReason;
      await provider.runAutoTradeCycle(
        brokerageService: FakeBrokerageService(),
        userDocRef: userRef,
        onCycleSkipped: (reason) => skipReason = reason,
      );
      expect(skipReason, 'lease_held');

      await provider.releaseAutoTradeCycleLease(userRef, firstLease.owner!);

      final nextLease = await provider.claimAutoTradeCycleLease(userRef);
      expect(nextLease.owner, isNotNull);
      await provider.releaseAutoTradeCycleLease(userRef, nextLease.owner!);
    });

    test('execution safeguards fail closed without a user document', () async {
      final result = await provider.claimAutoTradeCycleLease(null);
      expect(result.owner, isNull);
      expect(result.failureReason, 'missing_user_document');
    });

    test('execution limits restore from persisted trade history', () {
      final now = DateTime(2026, 10, 26, 12);
      provider.autoTradeHistory.addAll([
        {'timestamp': DateTime(2026, 10, 26, 10).toIso8601String()},
        {'timestamp': DateTime(2026, 10, 25, 15).toIso8601String()},
      ]);

      provider.restoreExecutionLimitsFromHistory(now: now);

      expect(provider.dailyTradeCount, 1);
      expect(provider.lastAutoTradeTime, DateTime(2026, 10, 26, 10));
    });

    test('latest market-close status loads for paused strategy settings',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');
      await userRef.collection('agentic_trading_exit_status').doc('latest').set(
        {
          'status': 'missed',
          'symbol': 'AAPL',
          'tradingDate': '2026-10-23',
          'updatedAt': DateTime.utc(2026, 10, 23, 21),
        },
      );

      await provider.loadLatestMarketCloseExitStatus(userRef);

      expect(provider.latestMarketCloseExitStatus?['status'], 'missed');
      expect(provider.latestMarketCloseExitStatus?['symbol'], 'AAPL');
    });

    test('completed market-close exit is never downgraded to missed', () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');
      final trade = {
        'symbol': 'MSFT',
        'quantity': 2,
        'entryPrice': 300.0,
        'timestamp': '2026-10-20T14:00:00.000Z',
        'paperMode': false,
      };
      final tradingDate = DateTime.utc(2026, 10, 23);
      await provider.claimMarketCloseExitAttempt(
        userDocRef: userRef,
        trade: trade,
        tradingDate: tradingDate,
        quantity: 2,
      );
      await provider.updateMarketCloseExitStatus(
        userDocRef: userRef,
        trade: trade,
        tradingDate: tradingDate,
        status: 'completed',
        message: 'Order accepted.',
      );

      expect(
        await provider.markMarketCloseExitMissed(
          userDocRef: userRef,
          trade: trade,
          tradingDate: tradingDate,
        ),
        isFalse,
      );
      final id = AgenticTradingProvider.marketCloseExitStatusDocId(
        trade,
        tradingDate,
      );
      final status =
          await userRef.collection('agentic_trading_exit_status').doc(id).get();
      expect(status.data()?['status'], 'completed');
    });

    test('autoTrade logs a rejected trade proposal once', () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      try {
        await provider.autoTrade(
          tradeSignals: [
            {
              'symbol': 'NUE',
              'currentPrice': 150.0,
            }
          ],
          tradeSignalsProvider: RejectingTradeSignalsProvider(),
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );
      } finally {
        MarketHours.testTime = null;
      }

      final rejectionEntries = provider.activityLog
          .where((entry) => entry.contains('Trade proposal rejected for NUE'));
      expect(rejectionEntries, hasLength(1));
      expect(rejectionEntries.single, contains('Risk threshold exceeded'));
    });

    testWidgets('duplicate activity is logged once and shown on stock card',
        (tester) async {
      Future<void> runDisabledAutoTrade() => provider.autoTrade(
            tradeSignals: [],
            tradeSignalsProvider: null,
            portfolioState: {},
            brokerageUser: 'mock',
            account: 'mock',
            brokerageService: 'mock',
            instrumentStore: 'mock',
          );
      await runDisabledAutoTrade();
      await runDisabledAutoTrade();

      final conditionEntries = provider.activityLog.where(
        (entry) => entry.contains('Conditions not met: Auto-trade disabled'),
      );
      expect(conditionEntries, hasLength(1));

      await tester.pumpWidget(
        ChangeNotifierProvider<AgenticTradingProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AgenticTradingCardWidget(),
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('Conditions not met: Auto-trade disabled'),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
    });

    test('Emergency stop should prevent auto-trading', () async {
      // Setup: Enable auto-trade
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;

      // Activate emergency stop
      await provider.activateEmergencyStop();

      // Attempt to auto-trade
      final result = await provider.autoTrade(
        tradeSignals: [],
        tradeSignalsProvider: null,
        portfolioState: {},
        brokerageUser: 'mock',
        account: 'mock',
        brokerageService: 'mock',
        instrumentStore: 'mock',
      );

      // Verify trade was blocked
      expect(result['success'], equals(false));
      expect(provider.emergencyStopActivated, equals(true));
    });

    test('emergency stop activated during proposal blocks its order', () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2026, 10, 26, 15);

      try {
        final result = await provider.autoTrade(
          tradeSignals: [
            {
              'symbol': 'AAPL',
              'signal': 'BUY',
              'currentPrice': 100.0,
              'timestamp': 1793026800000,
              'interval': '15m',
            },
          ],
          portfolioState: {'buyingPower': 1000.0},
          brokerageUser: 'mock',
          account: null,
          brokerageService: 'mock',
          instrumentStore: 'mock',
          tradeSignalsProvider: EmergencyStopDuringProposalProvider(provider),
        );

        expect(result['tradesExecuted'], 0);
        expect(provider.emergencyStopActivated, isTrue);
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('Daily trade limit should prevent excessive trading', () async {
      // This test verifies the concept; actual implementation requires
      // mocking time and adding signals

      // Setup: Enable auto-trade with limit of 1
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;

      // Note: dailyTradeLimit is in strategyConfig which is final.
      // We need to create a new strategy config to change it.
      final newStrategy =
          provider.config.strategyConfig.copyWith(dailyTradeLimit: 1);
      provider.config.strategyConfig = newStrategy;

      // After one trade, dailyTradeCount would be 1
      // Next trade attempt should fail
      // (This would require mocking the trade execution and signals)
    });

    test(
        'autoTrade with requireApproval does not append duplicate pending order when recommendation is repeated',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.requireApproval = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      final approvingProvider = ApprovingTradeSignalsProvider(proposalData: {
        'action': 'BUY',
        'quantity': 10,
        'reason': 'Technical breakout',
        'confidence': 88,
      });

      try {
        // First autoTrade cycle - adds pending approval
        await provider.autoTrade(
          tradeSignals: [
            {'symbol': 'AAPL', 'currentPrice': 150.0}
          ],
          tradeSignalsProvider: approvingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        expect(provider.pendingOrders.length, equals(1));
        final initialOrder = provider.pendingOrders.first;
        expect(initialOrder['symbol'], equals('AAPL'));
        expect(initialOrder['action'], equals('BUY'));
        expect(initialOrder['quantity'], equals(10));
        expect(initialOrder['price'], equals(150.0));
        expect(initialOrder['reason'], equals('Technical breakout'));
        expect(initialOrder['confidence'], equals(88));

        // Second autoTrade cycle with exact same recommendation - must NOT append duplicate
        await provider.autoTrade(
          tradeSignals: [
            {'symbol': 'AAPL', 'currentPrice': 150.0}
          ],
          tradeSignalsProvider: approvingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        expect(provider.pendingOrders.length, equals(1));
        expect(provider.pendingOrders.first['id'], equals(initialOrder['id']));
      } finally {
        MarketHours.testTime = null;
      }
    });

    test(
        'autoTrade with requireApproval updates existing pending order when recommendation changes',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.requireApproval = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      final approvingProvider = ApprovingTradeSignalsProvider(proposalData: {
        'action': 'BUY',
        'quantity': 10,
        'reason': 'Technical breakout',
        'confidence': 88,
      });

      try {
        // Initial recommendation
        await provider.autoTrade(
          tradeSignals: [
            {'symbol': 'AAPL', 'currentPrice': 150.0}
          ],
          tradeSignalsProvider: approvingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        expect(provider.pendingOrders.length, equals(1));
        final initialId = provider.pendingOrders.first['id'];

        // Updated recommendation: price moved to 155.0, quantity changed to 12, confidence 92
        approvingProvider.proposalData = {
          'action': 'BUY',
          'quantity': 12,
          'reason': 'Stronger continuation breakout',
          'confidence': 92,
        };

        await provider.autoTrade(
          tradeSignals: [
            {'symbol': 'AAPL', 'currentPrice': 155.0}
          ],
          tradeSignalsProvider: approvingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        // Still exactly 1 pending order, but updated in place!
        expect(provider.pendingOrders.length, equals(1));
        final updatedOrder = provider.pendingOrders.first;
        expect(updatedOrder['id'], equals(initialId));
        expect(updatedOrder['symbol'], equals('AAPL'));
        expect(updatedOrder['price'], equals(155.0));
        expect(updatedOrder['quantity'], equals(12));
        expect(updatedOrder['confidence'], equals(92));
        expect(
            updatedOrder['reason'], equals('Stronger continuation breakout'));
      } finally {
        MarketHours.testTime = null;
      }
    });

    test(
        'autoTrade with requireApproval appends distinct pending orders for different symbols',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.requireApproval = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);

      final approvingProvider = ApprovingTradeSignalsProvider(proposalData: {
        'action': 'BUY',
        'quantity': 5,
        'reason': 'Bullish signal',
        'confidence': 80,
      });

      try {
        await provider.autoTrade(
          tradeSignals: [
            {'symbol': 'AAPL', 'currentPrice': 150.0},
            {'symbol': 'MSFT', 'currentPrice': 300.0},
          ],
          tradeSignalsProvider: approvingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        expect(provider.pendingOrders.length, equals(2));
        final symbols = provider.pendingOrders.map((o) => o['symbol']).toSet();
        expect(symbols, containsAll(['AAPL', 'MSFT']));
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('loadPendingOrdersFromFirestore deduplicates duplicate orders',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userDocRef = firestore.collection('users').doc('test-user');
      final ordersCollection = userDocRef.collection('pending_orders');

      // Add older duplicate
      await ordersCollection.add({
        'symbol': 'AAPL',
        'action': 'BUY',
        'quantity': 5,
        'price': 150.0,
        'timestamp': DateTime(2023, 10, 25, 10, 0).toIso8601String(),
      });

      // Add newer duplicate
      await ordersCollection.add({
        'symbol': 'AAPL',
        'action': 'BUY',
        'quantity': 10,
        'price': 152.0,
        'timestamp': DateTime(2023, 10, 25, 10, 30).toIso8601String(),
      });

      // Add distinct order
      await ordersCollection.add({
        'symbol': 'MSFT',
        'action': 'BUY',
        'quantity': 2,
        'price': 300.0,
        'timestamp': DateTime(2023, 10, 25, 10, 15).toIso8601String(),
      });

      await provider.loadPendingOrdersFromFirestore(userDocRef);

      expect(provider.pendingOrders.length, equals(2));
      final aaplOrder =
          provider.pendingOrders.firstWhere((o) => o['symbol'] == 'AAPL');
      expect(aaplOrder['price'], equals(152.0));
      expect(aaplOrder['quantity'], equals(10));

      // Older duplicate document should have been cleaned up from Firestore
      final remainingDocs = await ordersCollection.get();
      expect(remainingDocs.docs.length, equals(2));
    });
  });

  group('AgenticTradingProvider Risk Management Tests', () {
    late AgenticTradingProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = AgenticTradingProvider(analytics: FakeFirebaseAnalytics());
    });

    tearDown(() {
      provider.dispose();
    });

    test('Configuration should include all risk management parameters', () {
      provider.loadConfigFromUser(null);

      // Verify all risk parameters are present
      expect(provider.config.strategyConfig.maxPositionSize, isNotNull);
      expect(
          provider.config.strategyConfig.maxPortfolioConcentration, isNotNull);
      expect(provider.config.strategyConfig.dailyTradeLimit, isNotNull);
      expect(provider.config.autoTradeCooldownMinutes, isNotNull);
    });

    test('Daily counters should reset on new day', () {
      // This tests the concept; actual implementation would require
      // mocking DateTime to simulate day changes

      // Initial state
      expect(provider.dailyTradeCount, equals(0));

      // After reset (would be called internally)
      // dailyTradeCount should be 0
      // dailyLossAmount should be 0
    });
  });

  group('Trade history summary helpers', () {
    test('countTradesOn counts buys and exits from the given local day', () {
      final day = DateTime(2026, 10, 14, 15);
      final history = [
        {'timestamp': DateTime(2026, 10, 14, 9, 45).toIso8601String()},
        {'timestamp': DateTime(2026, 10, 14, 14).toIso8601String()},
        {'timestamp': DateTime(2026, 10, 13, 15).toIso8601String()},
        {'timestamp': null},
      ];

      expect(AgenticTradingProvider.countTradesOn(history, day), equals(2));
      expect(AgenticTradingProvider.countTradesOn([], day), equals(0));

      final historyWithRejected = [
        {'timestamp': DateTime(2026, 10, 14, 9, 45).toIso8601String()},
        {
          'timestamp': DateTime(2026, 10, 14, 11).toIso8601String(),
          'rejected': true,
          'status': 'rejected',
        },
      ];
      expect(AgenticTradingProvider.countTradesOn(historyWithRejected, day),
          equals(1));
    });

    test('withDerivedProfitLoss backfills dollar P&L on legacy exits', () {
      final exit = AgenticTradingProvider.withDerivedProfitLoss({
        'action': 'SELL',
        'entryPrice': 100.0,
        'exitPrice': 95.5,
        'quantity': 4,
      });

      expect(exit['profitLoss'], closeTo(-18.0, 1e-9));
    });

    test('withDerivedProfitLoss keeps recorded P&L and skips buys', () {
      final recorded = {'profitLoss': 7.5, 'entryPrice': 1, 'exitPrice': 9};
      expect(
          AgenticTradingProvider.withDerivedProfitLoss(recorded)['profitLoss'],
          equals(7.5));

      final buy = AgenticTradingProvider.withDerivedProfitLoss(
          {'action': 'BUY', 'price': 10.0, 'quantity': 2});
      expect(buy.containsKey('profitLoss'), isFalse);
    });
  });

  group('Signals blocked before evaluation', () {
    Map<String, dynamic> signal(String symbol, int timestamp) =>
        {'symbol': symbol, 'timestamp': timestamp};

    late AgenticTradingProvider provider;
    setUp(() => provider = AgenticTradingProvider(
          analytics: FakeFirebaseAnalytics(),
        ));
    tearDown(() => provider.dispose());

    test('a blocked cycle leaves its signals eligible for the next cycle', () {
      provider.rememberProcessedSignals(
          [signal('CTRA', 1)], {'blocked': true, 'tradesExecuted': 0});

      expect(provider.hasProcessedSignal('CTRA', 1), isFalse);
    });

    test('cycle diagnostics distinguish blocked, empty, and rejected signals',
        () {
      expect(
        AgenticTradingProvider.cycleDiagnosticOutcome(
          blocked: true,
          signalsEvaluated: 2,
          signalsAccepted: 1,
        ),
        (phase: 'blocked', reason: 'cycle_blocked'),
      );
      expect(
        AgenticTradingProvider.cycleDiagnosticOutcome(
          blocked: false,
          signalsEvaluated: 0,
          signalsAccepted: 0,
        ),
        (phase: 'completed', reason: 'no_signals'),
      );
      expect(
        AgenticTradingProvider.cycleDiagnosticOutcome(
          blocked: false,
          signalsEvaluated: 0,
          signalsAccepted: 0,
          fetchFailed: true,
        ),
        (phase: 'failed', reason: 'signal_fetch_failed'),
      );
      expect(
        AgenticTradingProvider.cycleDiagnosticOutcome(
          blocked: false,
          signalsEvaluated: 2,
          signalsAccepted: 0,
        ),
        (phase: 'completed', reason: 'no_qualified_signals'),
      );
      expect(
        AgenticTradingProvider.cycleDiagnosticOutcome(
          blocked: true,
          signalsEvaluated: 0,
          signalsAccepted: 0,
          fetchFailed: true,
        ),
        (phase: 'blocked', reason: 'cycle_blocked'),
      );
    });

    test('cycle diagnostics count accepted signals awaiting approval', () {
      expect(
        AgenticTradingProvider.countAcceptedCycleSignals([
          {'processedStatus': 'Accepted'},
          {'processedStatus': 'Rejected'},
        ]),
        1,
      );
    });

    test('an evaluated cycle consumes its signals', () {
      provider
          .rememberProcessedSignals([signal('CTRA', 1)], {'tradesExecuted': 0});

      expect(provider.hasProcessedSignal('CTRA', 1), isTrue);
    });

    test('a retryable proposal failure leaves its signal eligible', () {
      provider.rememberProcessedSignals(
        [signal('CTRA', 1)],
        {
          'processedSignals': [
            {...signal('CTRA', 1), 'processedStatus': 'Retry'},
          ],
        },
      );

      expect(provider.hasProcessedSignal('CTRA', 1), isFalse);
    });

    test('only transient proposal failures are retried', () async {
      expect(
        TradeSignalsProvider.isRetryableProposalFailure(
          FirebaseFunctionsException(
            code: 'unknown',
            message: 'The network connection was lost.',
          ),
        ),
        isTrue,
      );
      expect(
        TradeSignalsProvider.isRetryableProposalFailure(
          FirebaseFunctionsException(
            code: 'permission-denied',
            message: 'Request is not permitted.',
          ),
        ),
        isFalse,
      );

      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);
      final signal = {
        'symbol': 'NUE',
        'currentPrice': 150.0,
        'timestamp': 123,
      };
      final failingProvider = FailingTradeSignalsProvider(
        '[firebase_functions/unknown] The network connection was lost.',
      );

      try {
        final result = await provider.autoTrade(
          tradeSignals: [signal],
          tradeSignalsProvider: failingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );
        final processedSignal =
            (result['processedSignals'] as List<Map<String, dynamic>>).single;

        expect(processedSignal['processedStatus'], 'Retry');
        provider.rememberProcessedSignals([signal], result);
        expect(provider.hasProcessedSignal('NUE', 123), isFalse);

        final retryResult = await provider.autoTrade(
          tradeSignals: [signal],
          tradeSignalsProvider: failingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );
        expect(failingProvider.calls, 2);
        expect(
          (retryResult['processedSignals'] as List<Map<String, dynamic>>)
              .single['processedStatus'],
          'Retry',
        );
        expect(
          provider.activityLog,
          contains(contains('will be retried next eligible cycle')),
        );
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('permanent proposal failure is rejected and marked processed',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.tradingMode = TradingMode.reasoning;
      MarketHours.testTime = DateTime.utc(2023, 10, 25, 15, 0);
      final signal = {
        'symbol': 'NUE',
        'currentPrice': 150.0,
        'timestamp': 123,
      };
      final failingProvider = FailingTradeSignalsProvider(
        '[firebase_functions/permission-denied] Request is not permitted.',
      );

      try {
        final result = await provider.autoTrade(
          tradeSignals: [signal],
          tradeSignalsProvider: failingProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );
        final processedSignal =
            (result['processedSignals'] as List<Map<String, dynamic>>).single;

        expect(processedSignal['processedStatus'], 'Rejected');
        provider.rememberProcessedSignals([signal], result);
        expect(provider.hasProcessedSignal('NUE', 123), isTrue);
        expect(failingProvider.calls, 1);
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('autoTrade flags a market-closed cycle as blocked', () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      // Saturday, so the market is closed.
      MarketHours.testTime = DateTime.utc(2023, 10, 28, 15, 0);
      try {
        final result = await provider.autoTrade(
          tradeSignals: [signal('CTRA', 1)],
          tradeSignalsProvider: null,
          portfolioState: {},
          brokerageUser: 'mock',
          account: 'mock',
          brokerageService: 'mock',
          instrumentStore: 'mock',
        );

        expect(result['blocked'], isTrue);
        expect(result['message'], contains('Market is closed'));
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('blocks new entries during the configured market-close exit window',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        marketCloseExitEnabled: true,
        marketCloseExitMinutes: 15,
      );
      final proposalProvider = FailingTradeSignalsProvider('should not run');
      MarketHours.testTime = DateTime.utc(2026, 11, 27, 17, 45);

      try {
        final result = await provider.autoTrade(
          tradeSignals: [signal('CTRA', 1)],
          tradeSignalsProvider: proposalProvider,
          portfolioState: {},
          brokerageUser: 'mock',
          account: 'mock',
          brokerageService: 'mock',
          instrumentStore: 'mock',
        );

        expect(result['blocked'], isTrue);
        expect(result['message'], contains('exit window'));
        expect(proposalProvider.calls, 0);
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('blocks after-hours entries when market-close exit mode is enabled',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.allowAfterHoursTrading = true;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        marketCloseExitEnabled: true,
      );
      final proposalProvider = FailingTradeSignalsProvider('should not run');
      MarketHours.testTime = DateTime.utc(2026, 11, 12, 22);

      try {
        final result = await provider.autoTrade(
          tradeSignals: [signal('CTRA', 1)],
          tradeSignalsProvider: proposalProvider,
          portfolioState: {},
          brokerageUser: 'mock',
          account: 'mock',
          brokerageService: 'mock',
          instrumentStore: 'mock',
        );

        expect(result['blocked'], isTrue);
        expect(result['message'], contains('after the regular close'));
        expect(proposalProvider.calls, 0);
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('keeps entries eligible before the configured market-close window',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        marketCloseExitEnabled: true,
        marketCloseExitMinutes: 15,
      );
      MarketHours.testTime = DateTime.utc(2026, 11, 27, 17, 30);

      try {
        final result = await provider.autoTrade(
          tradeSignals: [],
          tradeSignalsProvider: null,
          portfolioState: {},
          brokerageUser: 'mock',
          account: 'mock',
          brokerageService: 'mock',
          instrumentStore: 'mock',
        );

        expect(result['blocked'], isNot(true));
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('retries a BUY when the market-close cutoff starts during proposal',
        () async {
      provider.loadConfigFromUser(null);
      provider.config.autoTradeEnabled = true;
      provider.config.paperTradingMode = true;
      provider.config.tradingMode = TradingMode.reasoning;
      provider.config.strategyConfig = provider.config.strategyConfig.copyWith(
        marketCloseExitEnabled: true,
        marketCloseExitMinutes: 15,
      );
      MarketHours.testTime = DateTime.utc(2026, 11, 27, 17, 30);

      final signal = {
        'symbol': 'CTRA',
        'currentPrice': 40.0,
        'timestamp': 123,
      };
      final proposalProvider = ApprovingTradeSignalsProvider(
        proposalData: {'action': 'BUY', 'quantity': 1},
        beforeProposalComplete: () {
          MarketHours.testTime = DateTime.utc(2026, 11, 27, 17, 45);
        },
      );

      try {
        final result = await provider.autoTrade(
          tradeSignals: [signal],
          tradeSignalsProvider: proposalProvider,
          portfolioState: {'buyingPower': 10000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );
        final processedSignal =
            (result['processedSignals'] as List<Map<String, dynamic>>).single;

        expect(processedSignal['processedStatus'], 'Retry');
        provider.rememberProcessedSignals([signal], result);
        expect(provider.hasProcessedSignal('CTRA', 123), isFalse);
        expect(provider.autoTradeHistory, isEmpty);
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('turning Require Approval off re-evaluates queued signals', () {
      provider.loadConfigFromUser(AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        requireApproval: true,
      ));
      provider
          .rememberProcessedSignals([signal('CTRA', 1)], {'tradesExecuted': 0});
      expect(provider.hasProcessedSignal('CTRA', 1), isTrue);

      provider.loadConfigFromUser(AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        requireApproval: false,
      ));

      expect(provider.hasProcessedSignal('CTRA', 1), isFalse);
    });
  });

  group('Turning Require Approval off', () {
    late AgenticTradingProvider provider;
    late FakeFirebaseFirestore firestore;
    late DocumentReference<Map<String, dynamic>> userRef;

    AgenticTradingConfig config({required bool requireApproval}) =>
        AgenticTradingConfig(
          strategyConfig: TradeStrategyConfig(),
          requireApproval: requireApproval,
        );

    setUp(() async {
      provider = AgenticTradingProvider(analytics: FakeFirebaseAnalytics());
      firestore = FakeFirebaseFirestore();
      userRef = firestore.collection('user').doc('u1');
      await userRef.set({'name': 'Test'});
      await userRef
          .collection('pending_orders')
          .add({'symbol': 'CTRA', 'action': 'BUY', 'quantity': 5});
      provider.pendingOrders.add({'symbol': 'CTRA', 'action': 'BUY'});
    });
    tearDown(() => provider.dispose());

    test('clears queued approvals locally and in Firestore', () async {
      provider.loadConfigFromUser(config(requireApproval: true));

      await provider.updateConfig(config(requireApproval: false), userRef);

      expect(provider.pendingOrders, isEmpty);
      expect((await userRef.collection('pending_orders').get()).docs, isEmpty);
    });

    test('keeps queued approvals while it stays on', () async {
      provider.loadConfigFromUser(config(requireApproval: true));

      await provider.updateConfig(config(requireApproval: true), userRef);

      expect(provider.pendingOrders, hasLength(1));
      expect((await userRef.collection('pending_orders').get()).docs,
          hasLength(1));
    });

    test('keeps queued approvals when it was already off', () async {
      provider.loadConfigFromUser(config(requireApproval: false));

      await provider.updateConfig(config(requireApproval: false), userRef);

      expect(provider.pendingOrders, hasLength(1));
    });
  });

  group('syncPositions', () {
    InstrumentPosition position(String account, String instrumentId,
            {String quantity = '1.0000'}) =>
        InstrumentPosition.fromJson({
          'url': 'https://api.robinhood.com/positions/$account/$instrumentId/',
          'instrument': 'https://api.robinhood.com/instruments/$instrumentId/',
          'account': 'https://api.robinhood.com/accounts/$account/',
          'account_number': account,
          'quantity': quantity,
          'average_buy_price': '10.0000',
          'avg_cost_affected': false,
        });

    test('removes sold-out positions and keeps and updates the rest', () {
      final store = InstrumentPositionStore()
        ..add(position('A1', 'sold'))
        ..add(position('A1', 'held', quantity: '1.0000'));

      AgenticTradingProvider.syncPositions(
          store, [position('A1', 'held', quantity: '5.0000')], {'A1'});

      expect(store.items.map((p) => p.instrumentId), ['held']);
      expect(store.items.single.quantity, 5.0);
    });

    test('removes everything for an account when nothing is returned', () {
      final store = InstrumentPositionStore()..add(position('A1', 'sold'));

      AgenticTradingProvider.syncPositions(store, [], {'A1'});

      expect(store.items, isEmpty);
    });

    test('leaves positions from other accounts untouched', () {
      final store = InstrumentPositionStore()
        ..add(position('A1', 'sold'))
        ..add(position('B2', 'other'));

      AgenticTradingProvider.syncPositions(store, [], {'A1'});

      expect(store.items.map((p) => p.instrumentId), ['other']);
    });

    test('adds newly opened positions', () {
      final store = InstrumentPositionStore();

      AgenticTradingProvider.syncPositions(
          store, [position('A1', 'new')], {'A1'});

      expect(store.items.map((p) => p.instrumentId), ['new']);
    });
  });

  group('Schwab Market-Close Exit & Market-Calendar Acceptance (#282)', () {
    late AgenticTradingProvider provider;
    late FakeFirebaseFirestore firestore;
    late DocumentReference<Map<String, dynamic>> userRef;
    late BrokerageUser schwabUser;
    late Account schwabAccount;

    InstrumentPosition buildSchwabPosition(String symbol, double price,
        {String quantity = '5.0000'}) {
      final position = InstrumentPosition.fromJson({
        'url': 'https://api.schwabapi.com/positions/SCHWAB-123/$symbol',
        'instrument': 'https://api.schwabapi.com/instruments/$symbol',
        'account': 'https://api.schwabapi.com/accounts/SCHWAB-123',
        'account_number': 'SCHWAB-123',
        'quantity': quantity,
        'average_buy_price': '145.0000',
        'avg_cost_affected': false,
      });
      position.instrumentObj = Instrument.forSymbol(symbol)
        ..quoteObj = FakeQuote(price);
      return position;
    }

    setUp(() async {
      provider = AgenticTradingProvider(analytics: FakeFirebaseAnalytics());
      provider.loadConfigFromUser(AgenticTradingConfig(
        autoTradeEnabled: true,
        paperTradingMode: false,
        strategyConfig: TradeStrategyConfig(
          marketCloseExitEnabled: true,
          marketCloseExitMinutes: 15,
          takeProfitPercent: 50.0,
          stopLossPercent: 50.0,
        ),
      ));
      firestore = FakeFirebaseFirestore();
      userRef = firestore.collection('user').doc('schwab-u1');
      await userRef.set({'agenticTradingEmergencyStop': false});
      schwabUser =
          BrokerageUser(BrokerageSource.schwab, 'schwab-u1', null, null);
      schwabAccount = Account(
        'https://api.schwabapi.com/accounts/SCHWAB-123',
        25000.0,
        'SCHWAB-123',
        'margin',
        25000.0,
        'tier_2',
        0.0,
        0.0,
        0.0,
      );
    });

    tearDown(() {
      MarketHours.testTime = null;
      provider.dispose();
    });

    test('completes Schwab EOD exit in regular 15:46 ET window once per day',
        () async {
      final service = RecordingSchwabBrokerageService();
      final trade = {
        'symbol': 'AAPL',
        'quantity': 5,
        'entryPrice': 145.0,
        'paperMode': false,
        'timestamp': '2025-11-26T15:00:00.000Z',
      };
      provider.automatedBuyTrades.add(Map<String, dynamic>.from(trade));
      final position = buildSchwabPosition('AAPL', 150.0);

      // Wednesday Nov 26, 2025 at 15:46 EST (20:46 UTC): 14 min to 16:00 close
      final tradingDate = DateTime.utc(2025, 11, 26);
      MarketHours.testTime = DateTime.utc(2025, 11, 26, 20, 46);
      expect(MarketHours.minutesUntilMarketClose(), 14);

      final result = await provider.monitorTakeProfitStopLoss(
        positions: [position],
        brokerageUser: schwabUser,
        account: schwabAccount,
        brokerageService: service,
        instrumentStore: 'mock',
        userDocRef: userRef,
      );

      expect(result['success'], isTrue);
      expect(result['exitsExecuted'], 1);
      expect(service.placedInstrumentOrders, hasLength(1));
      expect(service.placedInstrumentOrders.single['source'],
          BrokerageSource.schwab);
      expect(service.placedInstrumentOrders.single['side'], 'sell');
      expect(service.placedInstrumentOrders.single['quantity'], 5);
      expect(provider.automatedBuyTrades, isEmpty);

      final statusId =
          AgenticTradingProvider.marketCloseExitStatusDocId(trade, tradingDate);
      final statusDoc = await userRef
          .collection('agentic_trading_exit_status')
          .doc(statusId)
          .get();
      expect(statusDoc.data()?['status'], 'completed');
      expect(statusDoc.data()?['symbol'], 'AAPL');

      // Re-tracking the same trade in the same session cannot submit twice.
      provider.automatedBuyTrades.add(Map<String, dynamic>.from(trade));
      final duplicateRun = await provider.monitorTakeProfitStopLoss(
        positions: [position],
        brokerageUser: schwabUser,
        account: schwabAccount,
        brokerageService: service,
        instrumentStore: 'mock',
        userDocRef: userRef,
      );
      expect(duplicateRun['exitsExecuted'], 0);
      expect(service.placedInstrumentOrders, hasLength(1));
    });

    test('completes Schwab EOD exit during 1:00 PM ET early-close window',
        () async {
      final service = RecordingSchwabBrokerageService();
      final trade = {
        'symbol': 'AAPL',
        'quantity': 5,
        'entryPrice': 145.0,
        'paperMode': false,
        'timestamp': '2025-11-28T15:00:00.000Z',
      };
      provider.automatedBuyTrades.add(Map<String, dynamic>.from(trade));
      final position = buildSchwabPosition('AAPL', 150.0);

      // Day After Thanksgiving (Nov 28, 2025) closes at 13:00 EST -> 12:46 EST = 17:46 UTC
      final tradingDate = DateTime.utc(2025, 11, 28);
      MarketHours.testTime = DateTime.utc(2025, 11, 28, 17, 46);
      expect(MarketHours.minutesUntilMarketClose(), 14);

      final result = await provider.monitorTakeProfitStopLoss(
        positions: [position],
        brokerageUser: schwabUser,
        account: schwabAccount,
        brokerageService: service,
        instrumentStore: 'mock',
        userDocRef: userRef,
      );

      expect(result['success'], isTrue);
      expect(result['exitsExecuted'], 1);
      expect(service.placedInstrumentOrders, hasLength(1));

      final statusId =
          AgenticTradingProvider.marketCloseExitStatusDocId(trade, tradingDate);
      final statusDoc = await userRef
          .collection('agentic_trading_exit_status')
          .doc(statusId)
          .get();
      expect(statusDoc.data()?['status'], 'completed');
    });

    test(
        'records attempted status and blocks duplicate retry on Schwab failure',
        () async {
      final service = RecordingSchwabBrokerageService(
        orderStatusCode: 500,
        orderResponseBody: 'Schwab order rejected',
      );
      final trade = {
        'symbol': 'AAPL',
        'quantity': 5,
        'entryPrice': 145.0,
        'paperMode': false,
        'timestamp': '2025-11-26T15:00:00.000Z',
      };
      provider.automatedBuyTrades.add(Map<String, dynamic>.from(trade));
      final position = buildSchwabPosition('AAPL', 150.0);

      final tradingDate = DateTime.utc(2025, 11, 26);
      MarketHours.testTime = DateTime.utc(2025, 11, 26, 20, 46);

      final firstAttempt = await provider.monitorTakeProfitStopLoss(
        positions: [position],
        brokerageUser: schwabUser,
        account: schwabAccount,
        brokerageService: service,
        instrumentStore: 'mock',
        userDocRef: userRef,
      );

      expect(firstAttempt['success'], isFalse);
      expect(firstAttempt['exitsExecuted'], 0);
      expect(service.placedInstrumentOrders, hasLength(1));
      expect(provider.automatedBuyTrades, hasLength(1));

      final statusId =
          AgenticTradingProvider.marketCloseExitStatusDocId(trade, tradingDate);
      final statusDoc = await userRef
          .collection('agentic_trading_exit_status')
          .doc(statusId)
          .get();
      expect(statusDoc.data()?['status'], 'attempted');
      expect(statusDoc.data()?['message'], contains('500'));

      // Second monitor cycle does not blindly retry a claimed failed EOD exit.
      final secondAttempt = await provider.monitorTakeProfitStopLoss(
        positions: [position],
        brokerageUser: schwabUser,
        account: schwabAccount,
        brokerageService: service,
        instrumentStore: 'mock',
        userDocRef: userRef,
      );
      expect(secondAttempt['exitsExecuted'], 0);
      expect(service.placedInstrumentOrders, hasLength(1));
    });

    test(
        'reconciles missed exits after regular close, early close, and holidays without after-hours orders',
        () async {
      final service = RecordingSchwabBrokerageService();
      final regularTrade = {
        'symbol': 'AAPL',
        'quantity': 5,
        'entryPrice': 145.0,
        'paperMode': false,
        'timestamp': '2025-11-26T15:00:00.000Z',
      };
      final completedTrade = {
        'symbol': 'AAPL',
        'quantity': 2,
        'entryPrice': 140.0,
        'paperMode': false,
        'timestamp': '2025-11-26T15:10:00.000Z',
      };
      provider.automatedBuyTrades
          .addAll([regularTrade, Map<String, dynamic>.from(completedTrade)]);
      final position = buildSchwabPosition('AAPL', 150.0, quantity: '7.0000');

      final regularDate = DateTime.utc(2025, 11, 26);
      await provider.claimMarketCloseExitAttempt(
        userDocRef: userRef,
        trade: completedTrade,
        tradingDate: regularDate,
        quantity: 2,
      );
      await provider.updateMarketCloseExitStatus(
        userDocRef: userRef,
        trade: completedTrade,
        tradingDate: regularDate,
        status: 'completed',
        message: 'Order accepted.',
      );

      // Wednesday 16:05 EST (21:05 UTC): after regular close.
      MarketHours.testTime = DateTime.utc(2025, 11, 26, 21, 5);
      final afterHoursResult = await provider.monitorTakeProfitStopLoss(
        positions: [position],
        brokerageUser: schwabUser,
        account: schwabAccount,
        brokerageService: service,
        instrumentStore: 'mock',
        userDocRef: userRef,
      );
      expect(afterHoursResult['exitsExecuted'], 0);
      expect(service.placedInstrumentOrders, isEmpty);

      final missedDoc = await userRef
          .collection('agentic_trading_exit_status')
          .doc(AgenticTradingProvider.marketCloseExitStatusDocId(
              regularTrade, regularDate))
          .get();
      expect(missedDoc.data()?['status'], 'missed');

      final completedDoc = await userRef
          .collection('agentic_trading_exit_status')
          .doc(AgenticTradingProvider.marketCloseExitStatusDocId(
              completedTrade, regularDate))
          .get();
      expect(completedDoc.data()?['status'], 'completed');

      // Thanksgiving Day (2025-11-27) is a market holiday; Day After Thanksgiving closes at 13:00 EST.
      expect(MarketHours.isMarketHoliday(DateTime.utc(2025, 11, 27)), isTrue);

      provider.automatedBuyTrades.clear();
      final earlyCloseTrade = {
        'symbol': 'AAPL',
        'quantity': 5,
        'entryPrice': 145.0,
        'paperMode': false,
        'timestamp': '2025-11-28T15:00:00.000Z',
      };
      provider.automatedBuyTrades.add(earlyCloseTrade);

      // Friday Nov 28, 2025 at 13:05 EST (18:05 UTC) and Saturday Nov 29 resolve to 2025-11-28.
      final earlyDate = DateTime.utc(2025, 11, 28);
      await provider.reconcileMissedMarketCloseExits(
        positions: [position],
        userDocRef: userRef,
        now: DateTime.utc(2025, 11, 28, 18, 5),
      );
      final earlyMissedDoc = await userRef
          .collection('agentic_trading_exit_status')
          .doc(AgenticTradingProvider.marketCloseExitStatusDocId(
              earlyCloseTrade, earlyDate))
          .get();
      expect(earlyMissedDoc.data()?['status'], 'missed');
      expect(service.placedInstrumentOrders, isEmpty);
    });
  });

  group('Reasoning ranking, deferral & proposal price confirmation', () {
    late AgenticTradingProvider provider;
    setUp(() => provider = AgenticTradingProvider(
          analytics: FakeFirebaseAnalytics(),
        ));
    tearDown(() => provider.dispose());

    test(
        'reasoning mode ranks by enabled indicators and marks capped signals Deferred',
        () async {
      provider.loadConfigFromUser(
        AgenticTradingConfig(
          autoTradeEnabled: true,
          paperTradingMode: true,
          requireApproval: true,
          tradingMode: TradingMode.reasoning,
          strategyConfig: TradeStrategyConfig(
            enabledIndicators: {
              'marketDirection': true,
              'macd': true,
            },
          ),
        ),
      );
      MarketHours.testTime = DateTime.utc(2026, 10, 26, 15, 0);

      final signals = <Map<String, dynamic>>[
        {
          'symbol': 'WEAK',
          'interval': '1d',
          'currentPrice': 100.0,
          'timestamp': 1000,
          'multiIndicatorResult': {
            'signalStrength': 70,
            'indicators': {
              'marketDirection': {'signal': 'SELL'},
              'macd': {'signal': 'SELL'},
            },
          },
        },
        for (int i = 0; i < 16; i++)
          {
            'symbol': 'SYM$i',
            'interval': '1d',
            'currentPrice': 100.0 + i,
            'timestamp': 2000 + i,
            'multiIndicatorResult': {
              'signalStrength': 50 + i,
              'indicators': {
                'marketDirection': {'signal': 'BUY'},
                'macd': {'signal': 'BUY'},
              },
            },
          },
      ];

      final approvingProvider = ApprovingTradeSignalsProvider();
      try {
        final result = await provider.autoTrade(
          tradeSignals: signals,
          tradeSignalsProvider: approvingProvider,
          portfolioState: {'buyingPower': 100000.0},
          brokerageUser: null,
          account: null,
          brokerageService: null,
          instrumentStore: 'mock',
        );

        expect(approvingProvider.requestedSymbols, hasLength(15));
        expect(approvingProvider.requestedSymbols, isNot(contains('WEAK')));
        expect(approvingProvider.requestedSymbols.first, 'SYM15');

        provider.rememberProcessedSignals(signals, result);
        expect(provider.hasProcessedSignal('SYM15', 2015), isTrue);
        expect(provider.hasProcessedSignal('SYM0', 2000), isFalse);
        expect(provider.hasProcessedSignal('WEAK', 1000), isFalse);
      } finally {
        MarketHours.testTime = null;
      }
    });

    test('autoTrade checks 3% live-quote guard against proposal price',
        () async {
      provider.loadConfigFromUser(
        AgenticTradingConfig(
          autoTradeEnabled: true,
          paperTradingMode: true,
          requireApproval: true,
          tradingMode: TradingMode.reasoning,
          strategyConfig: TradeStrategyConfig(),
        ),
      );
      MarketHours.testTime = DateTime.utc(2026, 10, 26, 15, 0);

      try {
        // Stored signal price is stale (400), but fresh proposal price (470)
        // is within 3% of live quote (471.83) -> should succeed.
        await provider.autoTrade(
          tradeSignals: [
            {
              'symbol': 'MCO',
              'interval': '1d',
              'currentPrice': 400.0,
              'timestamp': 3001,
            },
          ],
          tradeSignalsProvider: ApprovingTradeSignalsProvider(
            proposalData: {'price': 470.0, 'quantity': 2},
          ),
          portfolioState: {'buyingPower': 100000.0},
          brokerageUser: 'user',
          account: null,
          brokerageService: FakeQuoteService(471.83),
          quoteStore: 'store',
          instrumentStore: 'mock',
        );

        expect(provider.pendingOrders, hasLength(1));
        expect(provider.pendingOrders.first['price'], 471.83);

        // Fresh proposal price (320.32) is >3% away from live quote (471.83)
        // -> should be skipped.
        provider.pendingOrders.clear();
        await provider.autoTrade(
          tradeSignals: [
            {
              'symbol': 'MPC',
              'interval': '1d',
              'currentPrice': 470.0,
              'timestamp': 3002,
            },
          ],
          tradeSignalsProvider: ApprovingTradeSignalsProvider(
            proposalData: {'price': 320.32, 'quantity': 2},
          ),
          portfolioState: {'buyingPower': 100000.0},
          brokerageUser: 'user',
          account: null,
          brokerageService: FakeQuoteService(471.83),
          quoteStore: 'store',
          instrumentStore: 'mock',
        );

        expect(provider.pendingOrders, isEmpty);
      } finally {
        MarketHours.testTime = null;
      }
    });

    group('Stop 4 Macro Regime Stop & Transition Awareness Tests', () {
      test(
          'does not exit on RISK_OFF when 5-tier exit stops are off by default',
          () async {
        provider.loadConfigFromUser(
          AgenticTradingConfig(
            paperTradingMode: true,
            strategyConfig:
                TradeStrategyConfig(), // All 5 tiers default to false
          ),
        );
        provider.macroAssessmentForTesting = MacroAssessment.fromMap({
          'status': 'RISK_OFF',
          'score': 20,
          'reason': 'High volatility',
        });

        final paperStore =
            PaperTradingStore(firestore: FakeFirebaseFirestore());
        final quote = FakeQuote(100.0);
        final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

        await paperStore.executeStockOrder(
          instrument: instrument,
          quantity: 10,
          price: 100.0,
          side: 'buy',
        );

        provider.automatedBuyTrades.add({
          'symbol': 'AAPL',
          'quantity': 10,
          'entryPrice': 100.0,
          'paperMode': true,
          'timestamp': DateTime.now().toIso8601String(),
          'entryMacroStatus': 'RISK_ON',
        });

        MarketHours.testTime = DateTime.utc(2026, 11, 23, 15, 0);
        try {
          final result = await provider.monitorTakeProfitStopLoss(
            positions: paperStore.positions,
            brokerageUser: 'mock',
            account: null,
            brokerageService: FakeBrokerageService(),
            instrumentStore: 'mock',
            paperTradingStore: paperStore,
          );

          expect(result['exitsExecuted'], equals(0));
          expect(provider.autoTradeHistory, isEmpty);
        } finally {
          MarketHours.testTime = null;
          paperStore.dispose();
        }
      });

      test(
          'transition awareness prevents Stop 4 exit when trade was entered in RISK_OFF with reduceSize',
          () async {
        provider.loadConfigFromUser(
          AgenticTradingConfig(
            paperTradingMode: true,
            strategyConfig: TradeStrategyConfig(
              enableMacroRegimeStop: true,
              macroRiskOffPolicy: MacroRiskOffPolicy.reduceSize,
            ),
          ),
        );
        provider.macroAssessmentForTesting = MacroAssessment.fromMap({
          'status': 'RISK_OFF',
          'score': 20,
          'reason': 'Market stress',
        });

        final paperStore =
            PaperTradingStore(firestore: FakeFirebaseFirestore());
        final quote = FakeQuote(100.0);
        final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

        await paperStore.executeStockOrder(
          instrument: instrument,
          quantity: 10,
          price: 100.0,
          side: 'buy',
        );

        // Trade was entered when macro was already RISK_OFF
        provider.automatedBuyTrades.add({
          'symbol': 'AAPL',
          'quantity': 10,
          'entryPrice': 100.0,
          'paperMode': true,
          'timestamp': DateTime.now().toIso8601String(),
          'entryMacroStatus': 'RISK_OFF',
        });

        MarketHours.testTime = DateTime.utc(2026, 11, 23, 15, 0);
        try {
          final result = await provider.monitorTakeProfitStopLoss(
            positions: paperStore.positions,
            brokerageUser: 'mock',
            account: null,
            brokerageService: FakeBrokerageService(),
            instrumentStore: 'mock',
            paperTradingStore: paperStore,
          );

          expect(result['exitsExecuted'], equals(0));
          expect(provider.autoTradeHistory, isEmpty);
        } finally {
          MarketHours.testTime = null;
          paperStore.dispose();
        }
      });

      test(
          'Stop 4 triggers exit when trade was entered in RISK_ON and macro transitions to RISK_OFF',
          () async {
        provider.loadConfigFromUser(
          AgenticTradingConfig(
            paperTradingMode: true,
            strategyConfig: TradeStrategyConfig(
              enableMacroRegimeStop: true,
              macroRiskOffPolicy: MacroRiskOffPolicy.reduceSize,
            ),
          ),
        );
        provider.macroAssessmentForTesting = MacroAssessment.fromMap({
          'status': 'RISK_OFF',
          'score': 15,
          'reason': 'Severe stress',
        });

        final paperStore =
            PaperTradingStore(firestore: FakeFirebaseFirestore());
        final quote = FakeQuote(100.0);
        final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

        await paperStore.executeStockOrder(
          instrument: instrument,
          quantity: 10,
          price: 100.0,
          side: 'buy',
        );

        // Trade was entered when macro was RISK_ON
        provider.automatedBuyTrades.add({
          'symbol': 'AAPL',
          'quantity': 10,
          'entryPrice': 100.0,
          'paperMode': true,
          'timestamp': DateTime.now().toIso8601String(),
          'entryMacroStatus': 'RISK_ON',
        });

        MarketHours.testTime = DateTime.utc(2026, 11, 23, 15, 0);
        try {
          final result = await provider.monitorTakeProfitStopLoss(
            positions: paperStore.positions,
            brokerageUser: 'mock',
            account: null,
            brokerageService: FakeBrokerageService(),
            instrumentStore: 'mock',
            paperTradingStore: paperStore,
          );

          expect(result['exitsExecuted'], equals(1));
          expect(provider.autoTradeHistory, hasLength(1));
          expect(provider.autoTradeHistory.first['reason'],
              contains('Stop 4: Macro Regime Stop (RISK_OFF)'));
        } finally {
          MarketHours.testTime = null;
          paperStore.dispose();
        }
      });

      test(
          'Stop 4 triggers exit during RISK_OFF when macroRiskOffPolicy is blockEntries',
          () async {
        provider.loadConfigFromUser(
          AgenticTradingConfig(
            paperTradingMode: true,
            strategyConfig: TradeStrategyConfig(
              enableMacroRegimeStop: true,
              macroRiskOffPolicy: MacroRiskOffPolicy.blockEntries,
            ),
          ),
        );
        provider.macroAssessmentForTesting = MacroAssessment.fromMap({
          'status': 'RISK_OFF',
          'score': 10,
          'reason': 'Crashing market',
        });

        final paperStore =
            PaperTradingStore(firestore: FakeFirebaseFirestore());
        final quote = FakeQuote(100.0);
        final instrument = Instrument.forSymbol('AAPL')..quoteObj = quote;

        await paperStore.executeStockOrder(
          instrument: instrument,
          quantity: 10,
          price: 100.0,
          side: 'buy',
        );

        provider.automatedBuyTrades.add({
          'symbol': 'AAPL',
          'quantity': 10,
          'entryPrice': 100.0,
          'paperMode': true,
          'timestamp': DateTime.now().toIso8601String(),
          'entryMacroStatus': 'RISK_OFF',
        });

        MarketHours.testTime = DateTime.utc(2026, 11, 23, 15, 0);
        try {
          final result = await provider.monitorTakeProfitStopLoss(
            positions: paperStore.positions,
            brokerageUser: 'mock',
            account: null,
            brokerageService: FakeBrokerageService(),
            instrumentStore: 'mock',
            paperTradingStore: paperStore,
          );

          expect(result['exitsExecuted'], equals(1));
          expect(provider.autoTradeHistory, hasLength(1));
          expect(provider.autoTradeHistory.first['reason'],
              contains('Stop 4: Macro Regime Stop (RISK_OFF)'));
        } finally {
          MarketHours.testTime = null;
          paperStore.dispose();
        }
      });
    });
  });
}
