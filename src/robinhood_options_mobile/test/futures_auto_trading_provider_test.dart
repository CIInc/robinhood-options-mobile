import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/model/futures_strategy_config.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_mocks.dart';

void main() {
  group('FuturesAutoTradingProvider Tests', () {
    late FuturesAutoTradingProvider provider;
    late FakeFirebaseFirestore firestore;
    late FakeFirebaseAnalytics analytics;

    setUpAll(() async {
      await setupFirebaseMocks();
    });

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
        'dev.flutter.pigeon.workmanager_platform_interface.WorkmanagerHostApi.registerPeriodicTask',
        (_) async => const StandardMessageCodec().encodeMessage([null]),
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
        'dev.flutter.pigeon.workmanager_platform_interface.WorkmanagerHostApi.cancelByUniqueName',
        (_) async => const StandardMessageCodec().encodeMessage([null]),
      );
      analytics = FakeFirebaseAnalytics();
      firestore = FakeFirebaseFirestore();
      provider = FuturesAutoTradingProvider(analytics: analytics);
    });

    test('Initial state should have correct default values', () {
      expect(provider.isAutoTrading, equals(false));
      expect(provider.autoTradeHistory, isEmpty);
      expect(provider.lastAutoTradeTime, isNull);
    });

    test('loadConfig should load configuration correctly', () async {
      final userDocRef = firestore.collection('users').doc('test-user');
      await userDocRef.set({'email': 'test@example.com'});

      final config = FuturesTradingConfig(
        strategyConfig: FuturesStrategyConfig(
          contractIds: ['ES', 'NQ'],
          tradeQuantity: 2,
          stopLossPct: 3.5,
          takeProfitPct: 7.0,
          trailingStopEnabled: true,
          trailingStopAtrMultiplier: 3.0,
          autoExitEnabled: true,
          autoExitBufferMinutes: 20,
          allowContractRollover: true,
          skipRiskGuard: true,
          multiIntervalAnalysis: true,
        ),
        autoTradeEnabled: true,
        paperTradingMode: true,
      );

      await provider.updateConfig(config, userDocRef);

      expect(provider.config.autoTradeEnabled, equals(true));
      expect(provider.config.paperTradingMode, equals(true));
      expect(provider.config.strategyConfig.contractIds, equals(['ES', 'NQ']));
      expect(provider.config.strategyConfig.tradeQuantity, equals(2));
      expect(provider.config.strategyConfig.stopLossPct, equals(3.5));
      expect(provider.config.strategyConfig.takeProfitPct, equals(7.0));
      expect(provider.config.strategyConfig.trailingStopEnabled, equals(true));
      expect(provider.config.strategyConfig.trailingStopAtrMultiplier,
          equals(3.0));
      expect(provider.config.strategyConfig.autoExitEnabled, equals(true));
      expect(provider.config.strategyConfig.autoExitBufferMinutes, equals(20));
      expect(
          provider.config.strategyConfig.allowContractRollover, equals(true));
      expect(provider.config.strategyConfig.skipRiskGuard, equals(true));
      expect(
          provider.config.strategyConfig.multiIntervalAnalysis, equals(true));

      // Verify Firestore update
      final doc = await userDocRef.get();
      expect(doc.data()!['futuresTradingConfig'], isNotNull);
      expect(doc.data()!['futuresTradingConfig']['autoTradeEnabled'],
          equals(true));
    });

    test('loadPendingOrdersFromFirestore deduplicates duplicate orders',
        () async {
      final userDocRef = firestore.collection('users').doc('test-user');
      final ordersCollection = userDocRef.collection('futures_pending_orders');

      // Add older duplicate
      await ordersCollection.add({
        'contractId': 'ES',
        'symbol': 'ES=F',
        'action': 'BUY',
        'quantity': 1,
        'price': 4500.0,
        'timestamp': DateTime(2023, 10, 25, 10, 0).toIso8601String(),
      });

      // Add newer duplicate
      await ordersCollection.add({
        'contractId': 'ES',
        'symbol': 'ES=F',
        'action': 'BUY',
        'quantity': 2,
        'price': 4510.0,
        'timestamp': DateTime(2023, 10, 25, 10, 30).toIso8601String(),
      });

      // Add distinct order
      await ordersCollection.add({
        'contractId': 'NQ',
        'symbol': 'NQ=F',
        'action': 'BUY',
        'quantity': 1,
        'price': 15000.0,
        'timestamp': DateTime(2023, 10, 25, 10, 15).toIso8601String(),
      });

      await provider.loadPendingOrdersFromFirestore(userDocRef);

      expect(provider.pendingOrders.length, equals(2));
      final esOrder =
          provider.pendingOrders.firstWhere((o) => o['contractId'] == 'ES');
      expect(esOrder['price'], equals(4510.0));
      expect(esOrder['quantity'], equals(2));

      // Older ES document should have been cleaned up from Firestore
      final remainingDocs = await ordersCollection.get();
      expect(remainingDocs.docs.length, equals(2));
    });

    test('isLiveQuoteDeviationBlocked enforces >3% BUY guard', () {
      expect(
        FuturesAutoTradingProvider.isLiveQuoteDeviationBlocked(
          signalPrice: 100.0,
          livePrice: 102.9,
        ),
        isFalse,
      );
      expect(
        FuturesAutoTradingProvider.isLiveQuoteDeviationBlocked(
          signalPrice: 100.0,
          livePrice: 103.5,
        ),
        isTrue,
      );
      expect(
        FuturesAutoTradingProvider.isLiveQuoteDeviationBlocked(
          signalPrice: 0,
          livePrice: 105.0,
        ),
        isFalse,
      );
    });

    test('applyMacroRiskOffSizing handles ignore, reduceSize, blockEntries',
        () {
      expect(
        FuturesAutoTradingProvider.applyMacroRiskOffSizing(
          quantity: 4,
          policy: MacroRiskOffPolicy.ignore,
          reduction: 0.5,
          isRiskOff: true,
        ),
        equals(4),
      );
      expect(
        FuturesAutoTradingProvider.applyMacroRiskOffSizing(
          quantity: 4,
          policy: MacroRiskOffPolicy.reduceSize,
          reduction: 0.5,
          isRiskOff: true,
        ),
        equals(2),
      );
      expect(
        FuturesAutoTradingProvider.applyMacroRiskOffSizing(
          quantity: 4,
          policy: MacroRiskOffPolicy.blockEntries,
          reduction: 0.5,
          isRiskOff: true,
        ),
        equals(0),
      );
    });

    test('evaluateDynamicAtrExit triggers STOP_LOSS and TAKE_PROFIT', () {
      expect(
        FuturesAutoTradingProvider.evaluateDynamicAtrExit(
          quantity: 1,
          entryPrice: 3000,
          lastPrice: 2965,
          atrValue: 20,
          atrStopMultiplier: 1.5,
          atrProfitMultiplier: 3.0,
        ),
        equals('STOP_LOSS'),
      );
      expect(
        FuturesAutoTradingProvider.evaluateDynamicAtrExit(
          quantity: 1,
          entryPrice: 3000,
          lastPrice: 3065,
          atrValue: 20,
          atrStopMultiplier: 1.5,
          atrProfitMultiplier: 3.0,
        ),
        equals('TAKE_PROFIT'),
      );
      expect(
        FuturesAutoTradingProvider.evaluateDynamicAtrExit(
          quantity: 1,
          entryPrice: 3000,
          lastPrice: 3010,
          atrValue: 20,
          atrStopMultiplier: 1.5,
          atrProfitMultiplier: 3.0,
        ),
        isNull,
      );
    });

    test('gateDecisions stay isolated under futuresStorageKey', () async {
      final now = DateTime.utc(2026, 12, 30, 20, 0);
      await AutoTradeGateAuditService.recordBatch(
        [
          AutoTradeGateDecision(
            symbol: '/ESH27',
            timestamp: now,
            trigger: 'foreground',
            category: AutoTradeGateCategory.marketHours,
            passed: false,
            reason: 'Futures session closed or outside allowed hours',
            isPaperMode: true,
          ),
        ],
        key: AutoTradeGateAuditService.futuresStorageKey,
      );

      await provider.loadGateDecisions(force: true);
      expect(provider.gateDecisions.length, 1);
      expect(provider.gateDecisions.first.symbol, '/ESH27');
      expect(await AutoTradeGateAuditService.load(), isEmpty);

      await provider.clearGateDecisions();
      expect(provider.gateDecisions, isEmpty);
    });

    test('formatExitPrice includes dollar sign, commas, and guards non-finite',
        () {
      expect(FuturesAutoTradingProvider.formatExitPrice(3554.25), '\$3,554.25');
      expect(FuturesAutoTradingProvider.formatExitPrice(3560.28), '\$3,560.28');
      expect(
          FuturesAutoTradingProvider.formatExitPrice(21450.5), '\$21,450.50');
      expect(FuturesAutoTradingProvider.formatExitPrice(0), '\$0.00');
      expect(FuturesAutoTradingProvider.formatExitPrice(double.nan), '—');
      expect(FuturesAutoTradingProvider.formatExitPrice(double.infinity), '—');
      expect(
        FuturesAutoTradingProvider.formatExitPrice(double.negativeInfinity),
        '—',
      );
    });
  });
}
