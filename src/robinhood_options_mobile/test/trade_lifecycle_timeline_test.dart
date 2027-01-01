import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/risk_circuit_breaker_config.dart';
import 'package:robinhood_options_mobile/model/trade_lifecycle_event.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/services/agentic_approval_notification_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/paper_service.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
import 'package:robinhood_options_mobile/widgets/automated_trading_approvals_widget.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/trade_lifecycle_timeline_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/trade_execution_detail_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_mocks.dart';

class _FakeAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object?>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class _FakeLiveBrokerageService extends PaperService
    implements IBrokerageService {
  int orderCallCount = 0;

  @override
  Future<http.Response> placeInstrumentOrder(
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
    orderCallCount++;
    return http.Response(
      '{"id":"live_1","state":"filled","average_price":${(price ?? 0.0).toStringAsFixed(2)}}',
      201,
    );
  }
}

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('TradeLifecycleAudit & Slippage Math', () {
    test('calculates signed bps slippage for BUY and SELL orders', () {
      // BUY: paying higher than signal price -> positive adverse slippage
      final buyAdverse = TradeLifecycleAudit.calculateSlippageBps(
        action: 'BUY',
        signalPrice: 100.0,
        fillPrice: 100.25,
      );
      expect(buyAdverse, closeTo(25.0, 0.01));

      // BUY: paying lower than signal price -> negative price improvement
      final buyImproved = TradeLifecycleAudit.calculateSlippageBps(
        action: 'BUY',
        signalPrice: 100.0,
        fillPrice: 99.80,
      );
      expect(buyImproved, closeTo(-20.0, 0.01));

      // SELL: selling lower than signal price -> positive adverse slippage
      final sellAdverse = TradeLifecycleAudit.calculateSlippageBps(
        action: 'SELL',
        signalPrice: 200.0,
        fillPrice: 199.50,
      );
      expect(sellAdverse, closeTo(25.0, 0.01));

      // Invalid / missing prices return null
      expect(
        TradeLifecycleAudit.calculateSlippageBps(
          action: 'BUY',
          signalPrice: 0,
          fillPrice: 100.0,
        ),
        isNull,
      );
      expect(
        TradeLifecycleAudit.calculateSlippageBps(
          action: 'BUY',
          signalPrice: 100.0,
          fillPrice: null,
        ),
        isNull,
      );
    });

    test('hydrates all 5 milestones and enriches open Stage 5 bracket', () {
      final trade = <String, dynamic>{
        'symbol': 'MSFT',
        'action': 'BUY',
        'quantity': 3,
        'price': 410.41,
        'signalPrice': 410.00,
        'liveQuotePrice': 410.41,
        'paperMode': true,
        'macroStatus': 'BULLISH',
        'proposal': {
          'price': 410.00,
          'reason': 'Multi-cluster momentum alignment',
          'dynamicSizingDetails': {'sizingMode': 'dynamicRisk'},
          'multiIndicatorResult': {
            'signalStrength': 82,
            'indicators': {
              'macd': {'signal': 'BUY'},
              'momentum': {'signal': 'BUY'},
              'atr': {'signal': 'HOLD'},
              'vwap': {'signal': 'BUY'},
              'gammaExposure': {'signal': 'BUY'},
            },
            'gexData': {
              'positioning': 'POSITIVE_GAMMA',
              'gammaFlip': 405.0,
              'pTrans': 420.0,
              'nTrans': 395.0,
            },
          },
        },
        'assessment': {'approved': true, 'reason': 'Cleared RiskGuard'},
      };

      final activeTrackedBuy = <String, dynamic>{
        'symbol': 'MSFT',
        'entryPrice': 410.41,
        'highestPrice': 418.20,
        'executedStages': [0],
      };

      final strategyConfig = TradeStrategyConfig(
        stopLossPercent: 5.0,
        takeProfitPercent: 10.0,
        enablePartialExits: true,
      );

      final audit = TradeLifecycleAudit.fromTradeMap(
        trade,
        activeTrackedBuy: activeTrackedBuy,
        strategyConfig: strategyConfig,
      );

      expect(audit.milestones.length, 5);
      expect(audit.slippageBps, closeTo(10.0, 0.1));
      expect(audit.isOpenPosition, isTrue);
      expect(audit.highestPrice, 418.20);
      expect(audit.executedStages, [0]);
      expect(audit.clusters.length, 5);
      expect(
        audit.milestones[4].status,
        TradeLifecycleStageStatus.active,
      );
      expect(
        audit.milestones[1].summary,
        contains('Macro regime: Bullish'),
      );
    });

    test('humanizes RISK_OFF macro status in Stage 2 summary', () {
      final audit = TradeLifecycleAudit.fromTradeMap(<String, dynamic>{
        'symbol': 'GLW',
        'action': 'BUY',
        'quantity': 100,
        'price': 102.80,
        'macroStatus': 'RISK_OFF',
      });
      expect(audit.milestones[1].status, TradeLifecycleStageStatus.warning);
      expect(
        audit.milestones[1].summary,
        'Macro regime: Risk-Off • Dealer GEX: Neutral / Uncached.',
      );
    });
  });

  group('AgenticTradingProvider Lifecycle & Risk Circuit Breaker', () {
    test(
        'approveOrder & rejectOrder preserve metadata and enforce live lockout',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userDocRef = firestore.collection('user').doc('test@example.com');
      await userDocRef.set({'name': 'Test'});

      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());
      provider.config.paperTradingMode = true;
      final paperStore = PaperTradingStore();
      final fakeService = _FakeLiveBrokerageService();

      final pendingOrder = <String, dynamic>{
        'id': 'p1',
        'symbol': 'NVDA',
        'action': 'BUY',
        'quantity': 2,
        'price': 140.0,
        'signalPrice': 140.0,
        'reason': 'Breakout signal',
        'proposal': {
          'price': 140.0,
          'reason': 'Breakout signal',
          'multiIndicatorResult': {
            'signalStrength': 88,
            'indicators': {
              'macd': {'signal': 'BUY'},
            },
          },
        },
        'assessment': {'approved': true, 'reason': 'RiskGuard passed'},
      };

      provider.pendingOrders.add(pendingOrder);
      final approved = await provider.approveOrder(
        pendingOrder,
        brokerageUser: null,
        account: null,
        brokerageService: fakeService,
        userDocRef: userDocRef,
        paperTradingStore: paperStore,
      );

      expect(approved, isTrue);
      expect(provider.autoTradeHistory.length, 1);
      final approvedRecord = provider.autoTradeHistory.first;
      expect(approvedRecord['proposal'], isNotNull);
      expect(approvedRecord['assessment'], isNotNull);
      expect(approvedRecord['signalPrice'], 140.0);
      expect(approvedRecord['lifecycleEvents'], isList);
      expect((approvedRecord['lifecycleEvents'] as List).length, 5);

      // Rejection also preserves proposal & lifecycle audit
      final pendingReject = <String, dynamic>{
        'id': 'p2',
        'symbol': 'AMD',
        'action': 'BUY',
        'quantity': 1,
        'price': 160.0,
        'signalPrice': 160.0,
        'proposal': {'price': 160.0},
        'assessment': {'approved': true},
      };
      provider.pendingOrders.add(pendingReject);
      await provider.rejectOrder(pendingReject, userDocRef: userDocRef);
      expect(provider.autoTradeHistory.first['rejected'], isTrue);
      expect(provider.autoTradeHistory.first['proposal'], isNotNull);
      expect(provider.autoTradeHistory.first['lifecycleEvents'], isList);

      // Live mode respects active RiskCircuitBreakerService lockout
      provider.config.paperTradingMode = false;
      final lockedOrder = <String, dynamic>{
        'id': 'p3',
        'symbol': 'SPY',
        'action': 'BUY',
        'quantity': 1,
        'price': 550.0,
      };
      provider.pendingOrders.add(lockedOrder);
      final cbService = RiskCircuitBreakerService(
        initialConfig: RiskCircuitBreakerConfig(
          enabled: true,
          isTripped: true,
          tripReason: 'Daily max loss reached',
        ),
      );

      final blockedLive = await provider.approveOrder(
        lockedOrder,
        brokerageUser: BrokerageUser(
          BrokerageSource.robinhood,
          'live',
          null,
          null,
        ),
        account: null,
        brokerageService: fakeService,
        userDocRef: userDocRef,
        riskCircuitBreakerService: cbService,
      );
      expect(blockedLive, isFalse);
      expect(fakeService.orderCallCount, 0);
    });
  });

  group('TradeLifecycleTimelineCard & Privacy Masking UI', () {
    testWidgets(
        'renders 5 stages, expands details, masks balances, and fits 320px width',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final accountStore = AccountStore();
      accountStore.toggleShowBalances(); // hidden -> false
      expect(accountStore.showBalances, isFalse);

      final trade = <String, dynamic>{
        'symbol': 'AAPL',
        'action': 'BUY',
        'quantity': 5,
        'price': 210.50,
        'signalPrice': 210.00,
        'liveQuotePrice': 210.50,
        'slippageBps': 23.8,
        'paperMode': true,
        'timestamp': DateTime(2026, 12, 1, 9, 30).millisecondsSinceEpoch,
        'proposal': {
          'price': 210.00,
          'reason': 'Trend + Volume breakout',
          'multiIndicatorResult': {
            'signalStrength': 85,
            'indicators': {
              'macd': {'signal': 'BUY'},
              'vwap': {'signal': 'BUY'},
            },
          },
        },
        'assessment': {'approved': true, 'reason': 'Passed'},
      };

      await tester.pumpWidget(
        ChangeNotifierProvider<AccountStore>.value(
          value: accountStore,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: TradeLifecycleTimelineCard(
                  trade: trade,
                  strategyConfig: TradeStrategyConfig(),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('trade-lifecycle-timeline-card')),
          findsOneWidget);
      expect(find.text('1. Signal Qualification'), findsOneWidget);
      expect(find.text('4. Execution & Slippage'), findsOneWidget);
      expect(find.text('5. Exit Bracket State'), findsOneWidget);
      expect(find.text('+23.8 bps'), findsOneWidget);

      // Expand Stage 4 Execution & Slippage
      await tester.tap(find.byKey(const ValueKey('lifecycle-stage-3')));
      await tester.pumpAndSettle();

      // Dollar prices must be masked while bps remains visible
      expect(find.textContaining(r'$••••'), findsWidgets);
      expect(find.textContaining('+23.8 bps'), findsWidgets);
      expect(find.textContaining(r'$210.50'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'TradeExecutionDetailSheet masks price/value/P&L when showBalances is false',
        (tester) async {
      final accountStore = AccountStore();
      accountStore.toggleShowBalances(); // false

      final trade = <String, dynamic>{
        'symbol': 'TSLA',
        'action': 'SELL',
        'quantity': 2,
        'price': 350.0,
        'profitLoss': 125.0,
        'paperMode': true,
        'reason': 'Take Profit Hit',
      };

      await tester.pumpWidget(
        ChangeNotifierProvider<AccountStore>.value(
          value: accountStore,
          child: MaterialApp(
            home: Scaffold(
              body: TradeExecutionDetailSheet(trade: trade),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(r'$••••'), findsWidgets);
      expect(find.text(r'$350.00'), findsNothing);
      expect(find.text(r'$125.00'), findsNothing);
      expect(find.byKey(const ValueKey('trade-lifecycle-timeline-card')),
          findsOneWidget);
    });

    test('renderSparklinePng generates valid PNG bytes', () async {
      final bytes = await AgenticApprovalNotificationService.renderSparklinePng(
        prices: const [100.0, 101.5, 101.0, 103.2, 104.8],
        entryPrice: 104.8,
        stopLossPrice: 99.5,
        takeProfitPrice: 115.0,
      );
      expect(bytes, isNotNull);
      expect(bytes!.length, greaterThan(100));
      // PNG magic bytes: 89 50 4E 47
      expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });

    testWidgets(
        'AutomatedTradingApprovalsWidget handles REJECT & Live APPROVE_SUBMIT actions',
        (tester) async {
      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());
      provider.config.paperTradingMode = true;
      provider.pendingOrders.add({
        'id': 'notif_reject_1',
        'symbol': 'META',
        'action': 'BUY',
        'quantity': 1,
        'price': 590.0,
        'timestamp': DateTime.now().toIso8601String(),
        'status': 'pending',
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AgenticTradingProvider>.value(
                value: provider),
            ChangeNotifierProvider<BrokerageUserStore>(
                create: (_) => BrokerageUserStore([], 0)),
            ChangeNotifierProvider<AccountStore>(create: (_) => AccountStore()),
            ChangeNotifierProvider<PaperTradingStore>(
                create: (_) => PaperTradingStore()),
            ChangeNotifierProvider<QuoteStore>(create: (_) => QuoteStore()),
            ChangeNotifierProvider<InstrumentPositionStore>(
                create: (_) => InstrumentPositionStore()),
          ],
          child: const MaterialApp(
            home: AutomatedTradingApprovalsWidget(
              initialProposalId: 'notif_reject_1',
              initialNotificationAction: 'REJECT',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(provider.pendingOrders, isEmpty);
      expect(provider.autoTradeHistory.first['rejected'], isTrue);

      // Live mode APPROVE_SUBMIT prompts explicit confirmation dialog
      provider.config.paperTradingMode = false;
      provider.pendingOrders.add({
        'id': 'notif_live_1',
        'symbol': 'MSFT',
        'action': 'BUY',
        'quantity': 2,
        'price': 420.0,
        'timestamp': DateTime.now().toIso8601String(),
        'status': 'pending',
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AgenticTradingProvider>.value(
                value: provider),
            ChangeNotifierProvider<BrokerageUserStore>(
                create: (_) => BrokerageUserStore([], 0)),
            ChangeNotifierProvider<AccountStore>(create: (_) => AccountStore()),
            ChangeNotifierProvider<PaperTradingStore>(
                create: (_) => PaperTradingStore()),
            ChangeNotifierProvider<QuoteStore>(create: (_) => QuoteStore()),
            ChangeNotifierProvider<InstrumentPositionStore>(
                create: (_) => InstrumentPositionStore()),
          ],
          child: const MaterialApp(
            home: AutomatedTradingApprovalsWidget(
              key: ValueKey('approvals-live-test'),
              initialProposalId: 'notif_live_1',
              initialNotificationAction: 'APPROVE_SUBMIT',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Approve Live BUY Order?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(provider.pendingOrders.length, 1);
    });
  });
}
