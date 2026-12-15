import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/earnings_blackout_service.dart';
import 'package:robinhood_options_mobile/services/earnings_move_analyzer.dart';
import 'package:robinhood_options_mobile/widgets/earnings_blackout_badge.dart';

class _FakeFirebaseAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

void main() {
  group('AgenticTradingConfig earnings blackout settings', () {
    test('serializes and deserializes blackout and harvester fields', () {
      final config = AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        earningsBlackoutEnabled: true,
        earningsBlackoutDays: 5,
        preEarningsIvHarvesterEnabled: true,
        preEarningsIvEntryMinDays: 10,
        preEarningsIvEntryMaxDays: 14,
        preEarningsIvExitHoursBefore: 24,
      );

      final json = config.toJson();
      expect(json['earningsBlackoutEnabled'], isTrue);
      expect(json['earningsBlackoutDays'], 5);
      expect(json['preEarningsIvHarvesterEnabled'], isTrue);

      final restored = AgenticTradingConfig.fromJson(json);
      expect(restored.earningsBlackoutEnabled, isTrue);
      expect(restored.earningsBlackoutDays, 5);
      expect(restored.preEarningsIvHarvesterEnabled, isTrue);
      expect(restored.preEarningsIvEntryMinDays, 10);
      expect(restored.preEarningsIvEntryMaxDays, 14);
      expect(restored.preEarningsIvExitHoursBefore, 24);
    });
  });

  group('EarningsBlackoutService', () {
    test('blocks entries inside configurable pre-earnings blackout window', () {
      final now = DateTime(2026, 10, 20, 10, 0);
      final reportDate = DateTime(2026, 10, 22);

      final blocked = EarningsBlackoutService.evaluateBlackout(
        enabled: true,
        blackoutDays: 3,
        nextEarningsDate: reportDate,
        timing: 'pm',
        now: now,
      );

      expect(blocked.isBlocked, isTrue);
      expect(blocked.rejectionReason, 'Earnings announcement in 2 days');
      expect(blocked.sessionLabel, 'After Close');
      expect(blocked.daysUntil, 2);

      final outside = EarningsBlackoutService.evaluateBlackout(
        enabled: true,
        blackoutDays: 1,
        nextEarningsDate: reportDate,
        timing: 'am',
        now: now,
      );
      expect(outside.isBlocked, isFalse);
      expect(outside.sessionLabel, 'Before Open');
    });

    test('fails closed when earnings date is missing and failClosed is true',
        () {
      final res = EarningsBlackoutService.evaluateBlackout(
        enabled: true,
        blackoutDays: 3,
        nextEarningsDate: null,
        failClosedOnMissingDate: true,
      );
      expect(res.isBlocked, isTrue);
      expect(res.rejectionReason, contains('fail-closed'));
    });

    test(
        'Pre-Earnings IV Expansion Harvester enters 10-14d prior and exits 24h prior',
        () {
      final reportDate = DateTime(2026, 10, 30);
      final analysis = EarningsMoveAnalyzer.analyze(
        symbol: 'AAPL',
        spotPrice: 200.0,
        nextEarningsDate: reportDate,
        currentIv: 0.45,
        simulatedNow: DateTime(2026, 10, 18),
      );

      final entry = EarningsBlackoutService.evaluatePreEarningsIvHarvester(
        symbol: 'AAPL',
        enabled: true,
        nextEarningsDate: reportDate,
        timing: 'pm',
        analysis: analysis,
        hasOpenHarvesterPosition: false,
        now: DateTime(2026, 10, 18, 12, 0),
      );
      expect(entry.shouldEnter, isTrue);
      expect(entry.action, PreEarningsHarvesterAction.enterCalendarSpread);
      expect(entry.daysUntil, 12);

      final exit = EarningsBlackoutService.evaluatePreEarningsIvHarvester(
        symbol: 'AAPL',
        enabled: true,
        nextEarningsDate: reportDate,
        timing: 'pm',
        analysis: analysis,
        hasOpenHarvesterPosition: true,
        now: DateTime(2026, 10, 29, 20, 0),
      );
      expect(exit.shouldExit, isTrue);
      expect(exit.action, PreEarningsHarvesterAction.exitBeforeAnnouncement);
    });
  });

  group('AgenticTradingProvider pre-trade earnings blackout gate', () {
    test('rejects BUY signal inside blackout window with rejectionReason',
        () async {
      final provider =
          AgenticTradingProvider(analytics: _FakeFirebaseAnalytics());
      addTearDown(provider.dispose);

      final fakeDb = FakeFirebaseFirestore();
      final userDocRef = fakeDb.collection('user').doc('u1');
      await userDocRef.set({'id': 'u1'});
      await provider.updateConfig(
        AgenticTradingConfig(
          strategyConfig: TradeStrategyConfig(
            enabledIndicators: {'rsi': true},
            minSignalStrength: 50,
          ),
          autoTradeEnabled: true,
          paperTradingMode: true,
          earningsBlackoutEnabled: true,
          earningsBlackoutDays: 3,
        ),
        userDocRef,
      );

      final upcoming = DateTime.now().add(const Duration(days: 2));
      final dateStr =
          '${upcoming.year.toString().padLeft(4, '0')}-${upcoming.month.toString().padLeft(2, '0')}-${upcoming.day.toString().padLeft(2, '0')}';

      provider.tradingSessionAllowedOverride = true;
      provider.earningsLookupOverride = (_) async => [
            {
              'report': {'date': dateStr, 'timing': 'pm'},
            },
          ];

      await provider.autoTrade(
        tradeSignals: [
          {
            'symbol': 'AAPL',
            'signal': 'BUY',
            'price': 200.0,
            'multiIndicatorResult': {
              'indicators': {
                'rsi': {'signal': 'BUY'},
              },
            },
          },
        ],
        portfolioState: {'buyingPower': 10000.0, 'equity': 50000.0},
        brokerageUser: BrokerageUser(BrokerageSource.demo, 'demo', null, null),
        account: null,
        brokerageService: DemoService(),
        instrumentStore: InstrumentStore(),
        tradeSignalsProvider: null,
        paperTradingStore: PaperTradingStore(firestore: fakeDb),
      );

      expect(provider.signalProcessingHistory, isNotEmpty);
      final processed = provider.signalProcessingHistory.first;
      expect(processed['processedStatus'], 'Rejected');
      expect(processed['earningsBlackoutActive'], isTrue);
      expect(processed['earningsSession'], 'After Close');
      expect(processed['rejectionReason'], 'Earnings announcement in 2 days');
    });
  });

  testWidgets('EarningsBlackoutBadge renders compact and expanded at 320px',
      (tester) async {
    final blackout = EarningsBlackoutResult(
      isBlocked: true,
      rejectionReason: 'Earnings announcement in 2 days',
      nextEarningsDate: DateTime(2026, 10, 22),
      timing: 'pm',
      sessionLabel: 'After Close',
      daysUntil: 2,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EarningsBlackoutBadge(blackout: blackout),
                const SizedBox(height: 12),
                EarningsBlackoutBadge(blackout: blackout, expanded: true),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('Earnings Blackout Active'), findsNWidgets(2));
    expect(find.textContaining('After Close'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
