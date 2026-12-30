import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_flow_item.dart';
import 'package:robinhood_options_mobile/model/whale_watch.dart';
import 'package:robinhood_options_mobile/services/factor_alignment_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_alert_service.dart';
import 'package:robinhood_options_mobile/services/smart_money_convergence_service.dart';
import 'package:robinhood_options_mobile/widgets/smart_money_divergence_heatmap_widget.dart';

void main() {
  group('SmartMoneyConvergenceService', () {
    final now = DateTime(2026, 12, 17);

    test('computes multi-signal convergence when >=2 datasets align in 30d',
        () {
      final res = SmartMoneyConvergenceService.evaluateSymbol(
        SmartMoneySymbolInput(
          symbol: 'NVDA',
          retailNetFlow: -0.40,
          institutionalSignals: [
            SmartMoneySignalInput(
              source: SmartMoneySourceType.optionsSweep,
              normalizedScore: 0.80,
              transactionDate: now,
              filingDate: now,
            ),
            SmartMoneySignalInput(
              source: SmartMoneySourceType.secForm4,
              normalizedScore: 0.65,
              transactionDate: now.subtract(const Duration(days: 3)),
              filingDate: now.subtract(const Duration(days: 1)),
            ),
            // Stale >30d signal should be excluded
            SmartMoneySignalInput(
              source: SmartMoneySourceType.institutional13F,
              normalizedScore: -0.90,
              transactionDate: now.subtract(const Duration(days: 60)),
              filingDate: now.subtract(const Duration(days: 45)),
            ),
          ],
        ),
        now: now,
      );

      expect(res.hasMultiSignalConvergence, isTrue);
      expect(res.alignedDatasetCount, 2);
      expect(res.convergenceScore, greaterThan(50));
      expect(res.quadrant, PositioningQuadrant.smartMoneyAccumulation);
      expect(res.activeSignals.length, 2);
    });

    test('does not trigger convergence with only 1 dataset', () {
      final res = SmartMoneyConvergenceService.evaluateSymbol(
        SmartMoneySymbolInput(
          symbol: 'TSLA',
          retailNetFlow: 0.70,
          institutionalSignals: [
            SmartMoneySignalInput(
              source: SmartMoneySourceType.optionsSweep,
              normalizedScore: -0.60,
              transactionDate: now,
              filingDate: now,
            ),
          ],
        ),
        now: now,
      );

      expect(res.hasMultiSignalConvergence, isFalse);
      expect(res.convergenceScore, 0);
      expect(res.quadrant, PositioningQuadrant.retailExitDivergence);
    });

    test('integrates into FactorAlignmentService and PortfolioAlertService',
        () {
      final demo = SmartMoneyConvergenceService.demoDataset(now: now);
      final tsla = demo.firstWhere((e) => e.symbol == 'TSLA');

      final baseRating = FactorAlignmentService.computeLocalConviction(
        const FactorAlignmentInput(symbol: 'TSLA', direction: 'Bullish'),
      );
      final adjustedRating = FactorAlignmentService.computeLocalConviction(
        FactorAlignmentInput(
          symbol: 'TSLA',
          direction: 'Bullish',
          smartMoneyConvergence: tsla,
        ),
      );
      expect(
          adjustedRating.convictionScore, lessThan(baseRating.convictionScore));

      final pos = InstrumentPosition(
        'https://example.com/positions/TSLA/',
        'https://example.com/instruments/TSLA/',
        'https://example.com/accounts/5DM12345/',
        '5DM12345',
        200.0,
        0,
        10.0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        false,
        DateTime(2026, 1, 1),
        DateTime(2025, 1, 1),
      )..instrumentObj = Instrument(
          id: 'TSLA',
          url: 'https://example.com/instruments/TSLA/',
          quote: '',
          fundamentals: '',
          splits: '',
          state: 'active',
          market: '',
          name: 'Tesla',
          tradeable: true,
          tradability: 'tradable',
          symbol: 'TSLA',
          bloombergUnique: '',
          country: 'US',
          type: 'stock',
          rhsTradability: 'tradable',
          fractionalTradability: 'tradable',
          isSpac: false,
          isTest: false,
          ipoAccessSupportsDsp: false,
          dateCreated: DateTime(2025, 1, 1),
        );

      final alerts = PortfolioAlertService.buildAlerts(
        instrumentPositions: [pos],
        optionPositions: const [],
        smartMoneyDivergences: demo,
        now: now,
      );
      expect(
        alerts.any((a) => a.id == 'smart-money-exit-TSLA'),
        isTrue,
      );
    });

    test('fromWhaleWatchAggregate maps Form 4 & 13F signals and falls back',
        () {
      expect(
        SmartMoneyConvergenceService.fromWhaleWatchAggregate(null),
        isNotEmpty,
      );

      final agg = WhaleWatchAggregate(
        buyTotal: 2500000,
        sellTotal: 0,
        buyCount: 1,
        sellCount: 0,
        topAccumulatedSymbols: [TopAccumulatedSymbol(symbol: 'AMD', score: 78)],
        institutionalRankingMode: 'accumulation',
        recentLargeTransactions: [
          WhaleWatchTransaction(
            symbol: 'AMD',
            filerName: 'Lisa Su',
            filerRelation: 'CEO',
            transactionText: 'Open Market Purchase',
            shares: 10000,
            value: 1500000,
            date: now.subtract(const Duration(days: 2)),
            ownership: 'D',
            isBuy: true,
            isSale: false,
            isOptionExercise: false,
          ),
        ],
        timestamp: now,
      );
      final results = SmartMoneyConvergenceService.fromWhaleWatchAggregate(
        agg,
        now: now,
      );
      expect(results.length, 1);
      expect(results.first.symbol, 'AMD');
      expect(results.first.hasMultiSignalConvergence, isTrue);
      expect(results.first.alignedDatasetCount, 2);

      final retailFlows =
          SmartMoneyConvergenceService.deriveObservedRetailFlows(
        optionsFlowItems: [
          OptionFlowItem(
            symbol: 'AMD',
            lastTradeDate: now,
            strike: 150,
            expirationDate: now.add(const Duration(days: 14)),
            type: 'Call',
            spotPrice: 145,
            premium: 8500,
            volume: 120,
            openInterest: 40,
            impliedVolatility: 0.45,
            flowType: FlowType.sweep,
            sentiment: Sentiment.bearish,
            details: 'Bid Side',
            flags: const [],
            reasons: const [],
            isUnusual: true,
            score: 65,
          ),
        ],
      );
      expect(retailFlows['AMD'], lessThan(0));

      final withObserved = SmartMoneyConvergenceService.fromWhaleWatchAggregate(
        agg,
        observedRetailFlows: retailFlows,
        now: now,
      );
      expect(
          withObserved.first.retailScore, closeTo(retailFlows['AMD']!, 0.001));
      expect(
        withObserved.first.quadrant,
        PositioningQuadrant.smartMoneyAccumulation,
      );
    });
  });

  group('SmartMoneyDivergenceHeatmapWidget UI', () {
    testWidgets(
        'renders quadrants, scatter plot, My Holdings filter & navigation at 320px',
        (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? navigatedSymbol;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SmartMoneyDivergenceHeatmapWidget(
                results: SmartMoneyConvergenceService.demoDataset(),
                heldSymbols: const {'TSLA'},
                onNavigateSymbol: (sym) => navigatedSymbol = sym,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Smart Money Divergence'), findsOneWidget);
      expect(find.text('NVDA'), findsOneWidget);
      expect(find.text('TSLA'), findsOneWidget);
      expect(find.text('HELD'), findsOneWidget);
      expect(find.text('My Holdings'), findsOneWidget);
      expect(find.text('Sort: Conv'), findsOneWidget);
      expect(find.textContaining('T+0 Options Sweep'), findsWidgets);
      expect(find.textContaining('T+2 SEC Form 4'), findsWidgets);

      // Toggle sort mode
      await tester.ensureVisible(find.text('Sort: Conv'));
      await tester.tap(find.text('Sort: Conv'));
      await tester.pumpAndSettle();
      expect(find.text('Sort: Div'), findsOneWidget);

      // Select Consensus Bullish (no held symbols), then tap My Holdings:
      // widget should auto-reset quadrant so held symbol TSLA is shown.
      await tester.ensureVisible(find.text('Consensus Bullish').first);
      await tester.tap(find.text('Consensus Bullish').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('My Holdings'));
      await tester.tap(find.text('My Holdings'));
      await tester.pumpAndSettle();

      expect(find.text('TSLA'), findsOneWidget);
      expect(find.text('NVDA'), findsNothing);
      expect(find.text('All (1)'), findsOneWidget);

      // Tap TSLA card to open breakdown sheet & test View TSLA navigation
      await tester.tap(find.text('TSLA'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Tx '), findsWidgets);
      await tester.tap(find.text('View TSLA'));
      await tester.pumpAndSettle();

      expect(navigatedSymbol, 'TSLA');
      expect(tester.takeException(), isNull);
    });
  });
}
