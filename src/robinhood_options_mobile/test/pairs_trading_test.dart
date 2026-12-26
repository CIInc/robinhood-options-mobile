import 'dart:math' as math;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/services/pairs_trading_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_alert_service.dart';
import 'package:robinhood_options_mobile/services/smart_order_router_service.dart';
import 'package:robinhood_options_mobile/widgets/shared/pairs_cointegration_monitor_widget.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

class _FakeAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

void main() {
  PairsCointegrationResult buildCointegratedResult({
    double terminalSpread = -3.2,
  }) {
    final a = <double>[];
    final b = <double>[];
    var priceB = 100.0;
    for (var i = 0; i < 60; i++) {
      priceB += math.sin(i * 0.45) * 2.5 + math.cos(i * 0.17) * 1.2;
      var spread = math.sin(i * 1.3) * 0.8;
      if (i >= 58) spread = terminalSpread;
      b.add(priceB);
      a.add(10.0 + 1.5 * priceB + spread);
    }
    return PairsTradingService.computeCointegration(
      a,
      b,
      symbolA: 'nvda',
      symbolB: 'amd',
      windowSize: 60,
    )!;
  }

  group('PairsTradingService', () {
    test('detects cointegrated mean-reverting pair with accurate hedge ratio',
        () {
      final res = buildCointegratedResult(terminalSpread: -0.1);
      expect(res.symbolA, 'NVDA');
      expect(res.symbolB, 'AMD');
      expect(res.sampleSize, 60);
      expect(res.hedgeRatio, closeTo(1.5, 0.15));
      expect(res.adfTStat, lessThan(-3.34));
      expect(res.isCointegrated, isTrue);
      expect(res.adfPValueApprox, lessThanOrEqualTo(0.05));
      expect(res.correlation, greaterThan(0.9));
      expect(res.halfLifeDays, isNotNull);
      expect(res.halfLifeDays!, greaterThan(0));
      expect(res.zScoreSeries.length, 60);
    });

    test('rejects non-cointegrated diverging series', () {
      final a = <double>[];
      final b = <double>[];
      for (var i = 0; i < 60; i++) {
        b.add(100.0 + i * 0.5);
        a.add(100.0 + i * 0.5 + i * i * 0.25);
      }
      final res = PairsTradingService.computeCointegration(
        a,
        b,
        symbolA: 'SPY',
        symbolB: 'IWM',
      )!;
      expect(res.isCointegrated, isFalse);
      expect(res.adfPValueApprox, greaterThan(0.05));
    });

    test('returns null for insufficient or degenerate data', () {
      expect(
        PairsTradingService.computeCointegration([1, 2, 3], [1, 2, 3]),
        isNull,
      );
      final constant = List<double>.filled(60, 50.0);
      expect(
        PairsTradingService.computeCointegration(constant, constant),
        isNull,
      );
    });

    test('classifies Z-score signal thresholds and non-finite inputs', () {
      expect(PairsTradingService.classifySignal(-2.1), PairsSignal.longSpread);
      expect(PairsTradingService.classifySignal(2.4), PairsSignal.shortSpread);
      expect(
        PairsTradingService.classifySignal(0.1),
        PairsSignal.unwindMeanReversion,
      );
      expect(
        PairsTradingService.classifySignal(3.7),
        PairsSignal.stopLossDivergence,
      );
      expect(PairsTradingService.classifySignal(1.0), PairsSignal.neutral);
      expect(
        PairsTradingService.classifySignal(double.nan),
        PairsSignal.neutral,
      );
    });

    test('round-trips JSON serialization cleanly', () {
      final original = buildCointegratedResult(terminalSpread: -3.2);
      final decoded = PairsCointegrationResult.fromJson(original.toJson());
      expect(decoded.pairId, original.pairId);
      expect(decoded.hedgeRatio, closeTo(original.hedgeRatio, 1e-9));
      expect(decoded.signal, original.signal);
      expect(decoded.isCointegrated, original.isCointegrated);
    });

    test('validatePairsEntry enforces margin, borrow, fee, and paper isolation',
        () {
      final entry = buildCointegratedResult(terminalSpread: -1.6);
      expect(entry.signal, PairsSignal.longSpread);

      // Paper mode bypasses live margin/borrow restrictions
      final paper = PairsTradingService.validatePairsEntry(
        result: entry,
        isPaperMode: true,
        isMarginAccount: false,
        shortLegBorrowAvailable: false,
        borrowFeeAprPercent: 25.0,
      );
      expect(paper.allowed, isTrue);
      expect(paper.simulatedPaperMode, isTrue);

      // Live mode rejects non-margin account
      final noMargin = PairsTradingService.validatePairsEntry(
        result: entry,
        isPaperMode: false,
        isMarginAccount: false,
        shortLegBorrowAvailable: true,
        borrowFeeAprPercent: 0.5,
      );
      expect(noMargin.allowed, isFalse);

      // Live mode rejects unavailable short borrow
      final noBorrow = PairsTradingService.validatePairsEntry(
        result: entry,
        isPaperMode: false,
        isMarginAccount: true,
        shortLegBorrowAvailable: false,
        borrowFeeAprPercent: 0.5,
      );
      expect(noBorrow.allowed, isFalse);

      // Live mode rejects excessive borrow fee
      final highFee = PairsTradingService.validatePairsEntry(
        result: entry,
        isPaperMode: false,
        isMarginAccount: true,
        shortLegBorrowAvailable: true,
        borrowFeeAprPercent: 18.0,
      );
      expect(highFee.allowed, isFalse);

      // Live mode approves valid margin + borrow + fee
      final ok = PairsTradingService.validatePairsEntry(
        result: entry,
        isPaperMode: false,
        isMarginAccount: true,
        shortLegBorrowAvailable: true,
        borrowFeeAprPercent: 0.5,
      );
      expect(ok.allowed, isTrue);
      expect(ok.simulatedPaperMode, isFalse);

      // Custom entryZScore reflected in rejection message
      final neutral = buildCointegratedResult(terminalSpread: 0.0);
      final customMsg = PairsTradingService.validatePairsEntry(
        result: neutral,
        isPaperMode: false,
        isMarginAccount: true,
        shortLegBorrowAvailable: true,
        borrowFeeAprPercent: 0.5,
        entryZScore: 2.5,
      );
      expect(customMsg.allowed, isFalse);
      expect(customMsg.reason, contains('±2.5σ'));
    });

    test('computeHedgeLegBShares rounds cleanly and guards invalid inputs', () {
      expect(PairsTradingService.computeHedgeLegBShares(50, 0.89), 45);
      expect(PairsTradingService.computeHedgeLegBShares(100, -1.52), 152);
      expect(PairsTradingService.computeHedgeLegBShares(0, 1.5), 0);
      expect(PairsTradingService.computeHedgeLegBShares(10, double.nan), 0);
    });
  });

  group('AgenticTradingProvider.evaluateAndExecutePairsEntry', () {
    AgenticTradingConfig buildPaperConfig() => AgenticTradingConfig(
          paperTradingMode: true,
          strategyConfig: TradeStrategyConfig(
            tradeQuantity: 1,
            takeProfitPercent: 10.0,
            stopLossPercent: 5.0,
            maxPortfolioConcentration: 0.5,
            dailyTradeLimit: 5,
          ),
        );

    test('submits both legs atomically when guards pass', () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('users').doc('u1');
      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());
      await provider.updateConfig(buildPaperConfig(), userRef);
      final entry = buildCointegratedResult(terminalSpread: -1.6);
      var rolledBack = false;

      final outcome = await provider.evaluateAndExecutePairsEntry(
        cointegration: entry,
        isMarginAccount: false,
        shortLegBorrowAvailable: false,
        borrowFeeAprPercent: 0.5,
        submitLegA: () async => 'order-a-1',
        submitLegB: () async => 'order-b-1',
        rollbackLegA: (_) async => rolledBack = true,
      );

      expect(outcome.succeeded, isTrue);
      expect(outcome.legAOrderId, 'order-a-1');
      expect(outcome.legBOrderId, 'order-b-1');
      expect(rolledBack, isFalse);
    });

    test('rolls back Leg A if Leg B fails to prevent legging risk', () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('users').doc('u2');
      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());
      await provider.updateConfig(buildPaperConfig(), userRef);
      final entry = buildCointegratedResult(terminalSpread: -1.6);
      String? rolledBackId;

      final outcome = await provider.evaluateAndExecutePairsEntry(
        cointegration: entry,
        isMarginAccount: true,
        shortLegBorrowAvailable: true,
        borrowFeeAprPercent: 0.5,
        submitLegA: () async => 'order-a-2',
        submitLegB: () async => null,
        rollbackLegA: (id) async => rolledBackId = id,
      );

      expect(outcome.succeeded, isFalse);
      expect(outcome.rolledBackLegA, isTrue);
      expect(rolledBackId, 'order-a-2');
    });
  });

  group('PairsCointegrationMonitorWidget', () {
    testWidgets('renders cleanly at 320px width and masks notional balances',
        (tester) async {
      final accountStore = _MaskedAccountStore();

      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: ChangeNotifierProvider<AccountStore>.value(
            value: accountStore,
            child: const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(8),
                child: PairsCointegrationMonitorWidget(
                  legNotionalUsd: 2500,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pairs Monitor'), findsOneWidget);
      expect(find.text('NVDA/AMD'), findsOneWidget);
      expect(find.text('\$••••/leg'), findsOneWidget);
      expect(find.text('\$2500/leg'), findsNothing);
      expect(tester.takeException(), isNull);

      // Switch selected sector pair chip
      await tester.tap(find.text('XOM/CVX'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Short XOM / Long CVX'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Switch rolling window and hedge sizing chips
      await tester.tap(find.text('90d'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('100 sh'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Short 100 XOM'), findsOneWidget);
      expect(find.text('Long'), findsOneWidget);
      expect(find.text('Short'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('refreshes active pair via liveFetcher and switches to Live',
        (tester) async {
      final fetched = buildCointegratedResult(terminalSpread: -1.6);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: PairsCointegrationMonitorWidget(
                liveFetcher: (a, b, w) async => fetched,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Demo'), findsOneWidget);

      await tester.tap(find.byTooltip('Refresh Live Cointegration'));
      await tester.pumpAndSettle();
      expect(find.text('Live'), findsOneWidget);
      expect(
          find.textContaining('Updated NVDA/AMD (60d live)'), findsOneWidget);
    });

    testWidgets(
        'fails closed on balance masking, uses neutral Ratio on STOP-LOSS, '
        'and persists chart tap inspection', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(8),
              child: PairsCointegrationMonitorWidget(
                legNotionalUsd: 2500,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Fail-closed masking when AccountStore is absent from widget tree.
      expect(find.text('\$••••/leg'), findsOneWidget);
      expect(find.text('\$2500/leg'), findsNothing);

      // Select STOP-LOSS pair: sizing text should not say Long/Short entry.
      await tester.tap(find.text('JPM/BAC'));
      await tester.pumpAndSettle();
      expect(find.text('STOP-LOSS'), findsOneWidget);
      expect(find.textContaining('Ratio: 50 JPM'), findsOneWidget);
      expect(find.textContaining('Long 50 JPM'), findsNothing);

      // Tap chart to inspect a bar — stays visible until tapped again.
      final chartFinder = find.descendant(
        of: find.byType(LayoutBuilder),
        matching: find.byType(GestureDetector),
      );
      final center = tester.getCenter(chartFinder.first);
      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(find.textContaining('tap bar again to clear'), findsOneWidget);

      await tester.tapAt(center);
      await tester.pumpAndSettle();
      expect(find.textContaining('tap bar again to clear'), findsNothing);
    });

    test('prioritizes held symbols and finds best peer result', () {
      final results = PairsTradingService.evaluateDemoPairs(windowSize: 60);
      final prioritized = PairsTradingService.prioritizeForHoldings(
        results,
        {'JPM'},
      );
      expect(prioritized.first.pairId, 'JPM/BAC');

      final peer = PairsTradingService.findPeerResult('AMD', results);
      expect(peer, isNotNull);
      expect(peer!.pairId, 'NVDA/AMD');
    });

    test('runs deterministic rolling pairs backtest and demo backtest', () {
      final bt = PairsTradingService.runDemoBacktest('NVDA', 'AMD');
      expect(bt, isNotNull);
      expect(bt!.barsEvaluated, greaterThan(0));
      expect(bt.equityCurve.length, greaterThan(1));
      expect(bt.sharpeRatio.isFinite, isTrue);
      expect(bt.maxDrawdownPercent, greaterThanOrEqualTo(0.0));
    });

    test('generates pairs dislocation alerts prioritizing held symbols', () {
      final results = PairsTradingService.evaluateDemoPairs(windowSize: 60);
      final alerts = PortfolioAlertService.evaluatePairsDislocationAlerts(
        results: results,
        heldSymbols: {'JPM'},
      );
      expect(alerts, isNotEmpty);
      expect(alerts.first.title, contains('JPM/BAC'));
      expect(alerts.first.detail, contains('Matches your holdings'));
    });

    test('SmartOrderRouterService recommends lowest borrow fee short venue',
        () {
      final decision = SmartOrderRouterService.recommendShortLegBroker(
        symbol: 'AMD',
        notionalValue: 2500,
        brokers: const [
          BrokerRoutingProfile(
            brokerId: 'broker_a',
            brokerLabel: 'Broker A',
            availableCash: 10000,
            marginBuyingPower: 20000,
            borrowFeeAprPercent: 2.5,
          ),
          BrokerRoutingProfile(
            brokerId: 'broker_b',
            brokerLabel: 'Broker B',
            availableCash: 10000,
            marginBuyingPower: 20000,
            borrowFeeAprPercent: 0.35,
          ),
        ],
      );
      expect(decision.recommended, isNotNull);
      expect(decision.recommended!.profile.brokerId, 'broker_b');
    });

    testWidgets('opens Backtest summary and Stage Pair sheet', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(8),
              child: PairsCointegrationMonitorWidget(
                legNotionalUsd: 2500,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Backtest'));
      await tester.pumpAndSettle();
      expect(find.textContaining('StatArb Backtest'), findsOneWidget);
      expect(find.text('Sharpe'), findsOneWidget);

      await tester.tap(find.text('Stage Pair'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Stage Dual-Leg Pair'), findsOneWidget);
      expect(find.textContaining('\$••••/leg'), findsWidgets);
    });

    test('persists and restores custom pairs via SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      await PairsTradingService.saveCustomPairs(const [
        SectorPairPreset(
          symbolA: 'QQQ',
          symbolB: 'SPY',
          sectorLabel: 'Custom',
        ),
      ]);
      final loaded = await PairsTradingService.loadCustomPairs();
      expect(loaded.length, 1);
      expect(loaded.first.pairId, 'QQQ/SPY');
    });

    test('evaluates beta drift and emits rebalance alert above 15%', () {
      final drift = PairsTradingService.evaluateBetaDrift(
        pairId: 'NVDA/AMD',
        entryBeta: 1.0,
        currentBeta: 1.25,
        legAShares: 40,
      );
      expect(drift, isNotNull);
      expect(drift!.requiresRebalance, isTrue);
      expect(drift.rebalanceShareDelta, 10);

      final alert = PortfolioAlertService.evaluatePairsBetaDriftAlert(
        pairId: 'NVDA/AMD',
        entryBeta: 1.0,
        currentBeta: 1.25,
        legAShares: 40,
      );
      expect(alert, isNotNull);
      expect(alert!.title, contains('Hedge β Drift'));
      expect(alert.detail, contains('Add 10 Leg B shares'));
    });

    testWidgets('shows beta drift alert banner when entry beta drifts >= 15%',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(8),
              child: PairsCointegrationMonitorWidget(
                entryHedgeRatioByPair: {'NVDA/AMD': 0.5},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('β Drift Alert:'), findsOneWidget);
      expect(find.textContaining('Resize Leg B:'), findsOneWidget);
    });
  });
}
