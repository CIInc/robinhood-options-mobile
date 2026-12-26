import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/futures_margin_risk_service.dart';
import 'package:robinhood_options_mobile/widgets/futures_margin_risk_card.dart';

void main() {
  Map<String, dynamic> samplePosition({
    String contractId = 'ESZ26',
    String rootSymbol = 'ES',
    double quantity = 1,
    double multiplier = 50,
    double markPrice = 5000,
    double? marginRequirement,
    double? notionalValue,
    double openPnlCalc = 0,
    double? delta,
    double? gamma,
    double? vega,
    double? theta,
  }) {
    return {
      'contractId': contractId,
      'contract': {
        'symbol': contractId,
        'rootSymbol': rootSymbol,
        'multiplier': multiplier,
      },
      'quantity': quantity,
      'multiplier': multiplier,
      'markPrice': markPrice,
      if (notionalValue != null) 'notionalValue': notionalValue,
      if (marginRequirement != null) 'marginRequirement': marginRequirement,
      'openPnlCalc': openPnlCalc,
      if (delta != null) 'delta': delta,
      if (gamma != null) 'gamma': gamma,
      if (vega != null) 'vega': vega,
      if (theta != null) 'theta': theta,
    };
  }

  group('FuturesMarginRiskService', () {
    test('returns empty healthy snapshot for no positions', () {
      final result = FuturesMarginRiskService.calculatePortfolioRisk(const []);
      expect(result.isEmpty, isTrue);
      expect(result.totalInitialMargin, 0.0);
      expect(result.totalMaintenanceMargin, 0.0);
      expect(result.status, FuturesMarginHealthStatus.healthy);
      expect(result.alerts, isEmpty);
    });

    test('computes SPAN-style margin, maintenance, and linear Greeks', () {
      final result = FuturesMarginRiskService.calculatePortfolioRisk(
        [
          samplePosition(
            contractId: 'ESZ26',
            rootSymbol: 'ES',
            quantity: 2,
            multiplier: 50,
            markPrice: 5000,
          ),
        ],
        availableEquity: 100000,
      );

      // Notional = 2 * 5000 * 50 = 500,000
      // ES scan range = 5.5% -> 27,500 initial margin
      expect(result.totalNotional, closeTo(500000, 0.01));
      expect(result.totalInitialMargin, closeTo(27500, 0.01));
      expect(result.totalMaintenanceMargin, closeTo(24750, 0.01));
      expect(result.excessLiquidity, closeTo(75250, 0.01));
      expect(result.utilizationRatio, closeTo(0.275, 0.001));
      expect(result.effectiveLeverage, closeTo(5.0, 0.01));
      expect(result.portfolioVar95, greaterThan(0));
      expect(result.portfolioExpectedShortfall95,
          greaterThan(result.portfolioVar95));
      expect(result.positions.first.estimatedLiquidationPrice,
          closeTo(4972.5, 0.01));
      expect(result.positions.first.seasonality, isNotNull);
      expect(result.totalDelta, closeTo(100, 0.01));
      expect(result.totalGamma, 0.0);
      expect(result.totalVega, 0.0);
      expect(result.totalTheta, 0.0);
      expect(result.status, FuturesMarginHealthStatus.healthy);
      expect(result.alerts, isEmpty);
    });

    test('raises caution alert between 65% and 85% utilization', () {
      final result = FuturesMarginRiskService.calculatePortfolioRisk(
        [samplePosition(quantity: 1, multiplier: 50, markPrice: 5000)],
        // Initial = 13,750; equity = 18,000 -> ~76.4% utilization
        availableEquity: 18000,
      );

      expect(result.status, FuturesMarginHealthStatus.caution);
      expect(result.alerts, hasLength(1));
      expect(result.alerts.first.title, 'Elevated Margin Utilization');
    });

    test('raises margin call risk alert when maintenance breached', () {
      final result = FuturesMarginRiskService.calculatePortfolioRisk(
        [samplePosition(quantity: 1, multiplier: 50, markPrice: 5000)],
        availableEquity: 5000,
      );

      expect(result.status, FuturesMarginHealthStatus.marginCallRisk);
      expect(result.alerts, hasLength(1));
      expect(result.alerts.first.title, 'Maintenance Margin Breached');
    });

    test('aggregates multiple root symbols and handles short positions', () {
      final result = FuturesMarginRiskService.calculatePortfolioRisk(
        [
          samplePosition(
            contractId: 'ESZ26',
            rootSymbol: 'ES',
            quantity: 1,
            multiplier: 50,
            markPrice: 5000,
            marginRequirement: 12000,
          ),
          samplePosition(
            contractId: 'NQZ26',
            rootSymbol: 'NQ',
            quantity: -1,
            multiplier: 20,
            markPrice: 20000,
          ),
        ],
        availableEquity: 100000,
      );

      expect(result.positions, hasLength(2));
      expect(result.marginByRootSymbol.keys, containsAll(['ES', 'NQ']));
      // Net delta = +50 + (-20) = +30
      expect(result.totalDelta, closeTo(30, 0.01));
    });

    test('handles zero or non-finite values safely', () {
      final result = FuturesMarginRiskService.calculatePortfolioRisk(
        [
          {
            'contractId': 'BAD',
            'quantity': 'NaN',
            'multiplier': -1,
            'markPrice': double.infinity,
          },
        ],
        availableEquity: double.nan,
      );

      expect(result.totalInitialMargin.isFinite, isTrue);
      expect(result.utilizationRatio.isFinite, isTrue);
      expect(result.liquidationDistancePercent.isFinite, isTrue);
      expect(result.effectiveLeverage.isFinite, isTrue);
      expect(result.portfolioVar95.isFinite, isTrue);
      expect(result.portfolioExpectedShortfall95.isFinite, isTrue);
    });

    test('computes short liquidation price above mark and seasonality profile',
        () {
      final result = FuturesMarginRiskService.calculatePortfolioRisk(
        [
          samplePosition(
            contractId: 'ESZ26',
            rootSymbol: 'ES',
            quantity: -1,
            multiplier: 50,
            markPrice: 5000,
          ),
        ],
        availableEquity: 100000,
        asOfDate: DateTime(2026, 9, 15),
      );
      final pos = result.positions.single;
      expect(pos.estimatedLiquidationPrice, closeTo(5027.5, 0.01));
      expect(pos.seasonality?.bias, FuturesSeasonalityBias.bearish);
      expect(pos.seasonality?.volatilityTier, 'Elevated');
    });
  });

  group('FuturesMarginRiskCard', () {
    testWidgets('renders metrics, Greeks, and masks dollars when hidden',
        (tester) async {
      final risk = FuturesMarginRiskService.calculatePortfolioRisk(
        [samplePosition(quantity: 1, multiplier: 50, markPrice: 5000)],
        availableEquity: 18000,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 320,
                child: FuturesMarginRiskCard(
                  risk: risk,
                  showBalancesOverride: false,
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('SPAN Margin & Risk'), findsOneWidget);
      expect(find.text('Caution'), findsOneWidget);
      // Initial, Maint., Excess Liq., 95% VaR, 95% CVaR = 5 masked dollar pills
      expect(find.text(FuturesMarginRiskCard.maskedDollar), findsNWidgets(5));
      expect(find.text('Leverage'), findsOneWidget);
      expect(find.text('95% VaR'), findsOneWidget);
      expect(find.text('95% CVaR'), findsOneWidget);
      expect(find.text('Contracts & Seasonality'), findsOneWidget);
      expect(
        find.text('Est. Liq. ${FuturesMarginRiskCard.maskedDollar}'),
        findsOneWidget,
      );
      expect(find.text('Elevated Margin Utilization'), findsOneWidget);
      expect(find.text('Δ 50.0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
