import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/strategy_portfolio_blender_service.dart';
import 'package:robinhood_options_mobile/widgets/shared/strategy_portfolio_blender_card.dart';

void main() {
  StrategyEquitySeries buildSeries(
    String id,
    String label,
    List<double> equities, {
    int startOffsetDays = 0,
  }) {
    final base = DateTime.utc(2026, 1, 1);
    return StrategyEquitySeries(
      id: id,
      label: label,
      points: [
        for (var i = 0; i < equities.length; i++)
          StrategyEquityPoint(
            date: base.add(Duration(days: startOffsetDays + i)),
            equity: equities[i],
          ),
      ],
    );
  }

  group('StrategyPortfolioBlenderService', () {
    test('normalizes weights and falls back to equal weights when zero/invalid',
        () {
      final norm = StrategyPortfolioBlenderService.normalizeWeights(
        ['a', 'b'],
        {'a': 3.0, 'b': 1.0},
      );
      expect(norm['a'], closeTo(0.75, 1e-9));
      expect(norm['b'], closeTo(0.25, 1e-9));

      final fallback = StrategyPortfolioBlenderService.normalizeWeights(
        ['a', 'b'],
        {'a': -2.0, 'b': double.nan},
      );
      expect(fallback['a'], closeTo(0.5, 1e-9));
      expect(fallback['b'], closeTo(0.5, 1e-9));
    });

    test('aligns misaligned date windows using strict intersection', () {
      final s1 = buildSeries(
        's1',
        'Alpha',
        [100, 102, 104, 106, 108],
        startOffsetDays: 0,
      );
      final s2 = buildSeries(
        's2',
        'Beta',
        [50, 51, 52, 53, 54],
        startOffsetDays: 2,
      );

      final result = StrategyPortfolioBlenderService.blend(
        strategies: [s1, s2],
        rawWeights: {'s1': 1.0, 's2': 1.0},
      );

      expect(result, isNotNull);
      expect(result!.overlapDays, 3);
      expect(result.hasShortOverlapWarning, isTrue);
      expect(result.warnings, isNotEmpty);
    });

    test('handles zero-variance flat curves without NaN or Infinity', () {
      final flat1 = buildSeries('f1', 'Flat A', List.filled(40, 100.0));
      final flat2 = buildSeries('f2', 'Flat B', List.filled(40, 200.0));

      final result = StrategyPortfolioBlenderService.blend(
        strategies: [flat1, flat2],
        rawWeights: {'f1': 1.0, 'f2': 1.0},
      );

      expect(result, isNotNull);
      expect(result!.totalReturnPercent, 0.0);
      expect(result.annualizedVolatilityPercent, 0.0);
      expect(result.maxDrawdownPercent, 0.0);
      expect(result.sharpeRatio, 0.0);
      expect(result.sortinoRatio, 0.0);
      expect(result.correlationMatrix[0][1], 0.0);
    });

    test('flags high correlation warning for identical return streams', () {
      final curve = [
        for (var i = 0; i < 40; i++) 100.0 + i * 1.5 + (i.isEven ? 2.0 : -1.0),
      ];
      final s1 = buildSeries('a', 'Strat A', curve);
      final s2 = buildSeries(
        'b',
        'Strat B',
        curve.map((v) => v * 2.0).toList(),
      );

      final result = StrategyPortfolioBlenderService.blend(
        strategies: [s1, s2],
        rawWeights: {'a': 1.0, 'b': 1.0},
      );

      expect(result, isNotNull);
      expect(result!.correlationMatrix[0][1], closeTo(1.0, 1e-6));
      expect(result.hasHighCorrelationWarning, isTrue);
      expect(result.hasShortOverlapWarning, isFalse);
      expect(result.drawdownReductionPercent, closeTo(0.0, 1e-6));
      expect(result.sharpeDeltaVsBest, closeTo(0.0, 1e-6));
    });

    test(
        'computes diversification deltas when combining anti-correlated curves',
        () {
      final s1 = buildSeries(
        's1',
        'Wave A',
        [for (var i = 0; i < 40; i++) 100.0 + i * 0.5 + (i.isEven ? 4 : -4)],
      );
      final s2 = buildSeries(
        's2',
        'Wave B',
        [for (var i = 0; i < 40; i++) 100.0 + i * 0.5 + (i.isEven ? -4 : 4)],
      );
      final result = StrategyPortfolioBlenderService.blend(
        strategies: [s1, s2],
        rawWeights: {'s1': 1.0, 's2': 1.0},
      )!;
      expect(result.correlationMatrix[0][1], lessThan(0.0));
      expect(result.drawdownReductionPercent, greaterThan(0.0));
    });

    test('returns null with fewer than 2 strategies or insufficient overlap',
        () {
      final s1 = buildSeries('a', 'Only One', [100, 101, 102]);
      expect(
        StrategyPortfolioBlenderService.blend(
          strategies: [s1],
          rawWeights: {'a': 1.0},
        ),
        isNull,
      );

      final s2 =
          buildSeries('b', 'Disjoint', [100, 101, 102], startOffsetDays: 20);
      expect(
        StrategyPortfolioBlenderService.blend(
          strategies: [s1, s2],
          rawWeights: {'a': 1.0, 'b': 1.0},
        ),
        isNull,
      );
    });
  });

  group('StrategyPortfolioBlenderCard', () {
    testWidgets('renders cleanly at 320px width and resets equal weights',
        (tester) async {
      tester.view.physicalSize = const Size(320, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(8),
              child: StrategyPortfolioBlenderCard(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Strategy Blender'), findsOneWidget);
      expect(find.text('Demo'), findsOneWidget);
      expect(find.text('Return Correlation Matrix'), findsOneWidget);
      expect(find.text('33%'), findsNWidgets(3));
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Equal Weight'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'renders saved overlapping runs and toggles between Demo and Saved',
        (tester) async {
      final s1 = buildSeries(
        'r1',
        "SPY · Jan–Feb '26",
        [
          for (var i = 0; i < 40; i++) 100.0 + i * 0.4 + (i.isEven ? 1.5 : -0.5)
        ],
      );
      final s2 = buildSeries(
        'r2',
        "QQQ · Jan–Feb '26",
        [
          for (var i = 0; i < 40; i++) 100.0 + i * 0.6 + (i.isEven ? -1.0 : 2.0)
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: StrategyPortfolioBlenderCard(
                strategies: [s1, s2],
                isDemoData: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text("SPY · Jan–Feb '26"), findsWidgets);
      expect(find.text("QQQ · Jan–Feb '26"), findsWidgets);
      expect(find.text('Demo'), findsOneWidget);
      expect(find.text('40d'), findsOneWidget);

      // Toggle to Demo preview and back to Saved
      await tester.tap(find.text('Demo'));
      await tester.pumpAndSettle();
      expect(find.text('Back to Saved'), findsOneWidget);
      expect(find.text('Momentum Breakout'), findsWidgets);

      await tester.tap(find.text('Back to Saved'));
      await tester.pumpAndSettle();
      expect(find.text("SPY · Jan–Feb '26"), findsWidgets);
      expect(find.text('40d'), findsOneWidget);
    });

    testWidgets('filters out saved runs with fewer than 2 equity points',
        (tester) async {
      final emptyRun = StrategyEquitySeries(
        id: 'empty',
        label: 'SPY',
        points: const [],
      );
      final s1 = buildSeries(
        'r1',
        "GOOG · Jul '25–Jul '26",
        [for (var i = 0; i < 40; i++) 100.0 + i * 0.4],
      );
      final s2 = buildSeries(
        'r2',
        "SPY · Jul '25–Jul '26",
        [for (var i = 0; i < 40; i++) 100.0 + i * 0.3],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(8),
              child: StrategyPortfolioBlenderCard(
                strategies: [emptyRun, s1, s2],
                isDemoData: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Empty run excluded; valid overlapping runs blend immediately
      expect(find.text('SPY'), findsNothing);
      expect(find.text("GOOG · Jul '25–Jul '26"), findsWidgets);
      expect(find.text("SPY · Jul '25–Jul '26"), findsWidgets);
      expect(find.text('40d'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
