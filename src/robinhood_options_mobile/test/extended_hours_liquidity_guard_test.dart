import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/risk_circuit_breaker_config.dart';
import 'package:robinhood_options_mobile/services/extended_hours_liquidity_guard.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';
import 'package:robinhood_options_mobile/widgets/extended_hours_liquidity_badge.dart';

void main() {
  group('ExtendedHoursLiquidityGuard.computeSpreadPercent', () {
    test('computes relative spread against midpoint', () {
      final spread = ExtendedHoursLiquidityGuard.computeSpreadPercent(
        bidPrice: 99.0,
        askPrice: 101.0,
      );
      expect(spread, closeTo(2.0, 1e-6));
    });

    test('treats zero bid with positive ask as 200% wide spread', () {
      final spread = ExtendedHoursLiquidityGuard.computeSpreadPercent(
        bidPrice: 0.0,
        askPrice: 1.0,
      );
      expect(spread, closeTo(200.0, 1e-6));

      final assessment = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 0.0,
        askPrice: 1.0,
        session: TradingSession.regular,
        isOption: true,
        blockOnExceed: true,
      );
      expect(assessment.level, SpreadLiquidityLevel.wide);
      expect(assessment.exceedsMaxSpread, isTrue);
      expect(assessment.blocked, isTrue);
    });

    test('returns null for missing, zero/zero, negative, or inverted quotes',
        () {
      expect(
        ExtendedHoursLiquidityGuard.computeSpreadPercent(
          bidPrice: null,
          askPrice: 10.0,
        ),
        isNull,
      );
      expect(
        ExtendedHoursLiquidityGuard.computeSpreadPercent(
          bidPrice: 0.0,
          askPrice: 0.0,
        ),
        isNull,
      );
      expect(
        ExtendedHoursLiquidityGuard.computeSpreadPercent(
          bidPrice: -1.0,
          askPrice: 10.0,
        ),
        isNull,
      );
      expect(
        ExtendedHoursLiquidityGuard.computeSpreadPercent(
          bidPrice: 10.5,
          askPrice: 10.0,
        ),
        isNull,
      );
      expect(
        ExtendedHoursLiquidityGuard.computeSpreadPercent(
          bidPrice: double.nan,
          askPrice: 10.0,
        ),
        isNull,
      );
    });
  });

  group('ExtendedHoursLiquidityGuard.evaluateQuote', () {
    test('classifies tight regular-hours equity quote without banner', () {
      final result = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 100.00,
        askPrice: 100.10,
        session: TradingSession.regular,
      );
      expect(result.level, SpreadLiquidityLevel.tight);
      expect(result.exceedsMaxSpread, isFalse);
      expect(result.blocked, isFalse);
      expect(result.shouldShowBanner, isFalse);
      expect(result.badgeLabel, 'Spread 0.1%');
    });

    test('warns on caution equity spread during regular hours', () {
      final result = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 99.25,
        askPrice: 100.75,
        session: TradingSession.regular,
        maxSpreadPercent: 2.0,
      );
      expect(result.level, SpreadLiquidityLevel.caution);
      expect(result.exceedsMaxSpread, isFalse);
      expect(result.shouldShowBanner, isTrue);
    });

    test('flags wide spread and extended-hours gap risk in pre-market', () {
      final result = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 97.0,
        askPrice: 103.0,
        session: TradingSession.preMarket,
        maxSpreadPercent: 2.0,
        lastExtendedHoursPrice: 104.0,
        previousClose: 100.0,
      );
      expect(result.level, SpreadLiquidityLevel.wide);
      expect(result.isExtendedHours, isTrue);
      expect(result.exceedsMaxSpread, isTrue);
      expect(result.overnightGapPercent, closeTo(4.0, 1e-6));
      expect(result.badgeLabel, contains('Ext'));
      expect(result.warningMessage, contains('Extended-hours move: +4.0%'));
      expect(result.shouldShowBanner, isTrue);
    });

    test('uses wider default threshold for options than equities', () {
      final optionResult = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 1.90,
        askPrice: 2.00, // ~5.1% spread
        session: TradingSession.regular,
        isOption: true,
      );
      expect(optionResult.maxSpreadPercentThreshold, 10.0);
      expect(optionResult.level, SpreadLiquidityLevel.tight);
      expect(optionResult.exceedsMaxSpread, isFalse);

      final wideOption = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 1.70,
        askPrice: 2.00, // ~16.2% spread
        session: TradingSession.regular,
        isOption: true,
      );
      expect(wideOption.level, SpreadLiquidityLevel.wide);
      expect(wideOption.exceedsMaxSpread, isTrue);
    });

    test('ignores non-positive extended-hours price in gap calculation', () {
      final result = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 100.0,
        askPrice: 100.1,
        session: TradingSession.preMarket,
        lastExtendedHoursPrice: 0.0,
        previousClose: 100.0,
      );
      expect(result.overnightGapPercent, isNull);
    });

    test(
        'avoids comparing after-hours print to prior close without regularClosePrice',
        () {
      final withoutRegularClose = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 104.0,
        askPrice: 104.1,
        session: TradingSession.afterHours,
        lastExtendedHoursPrice: 104.0,
        previousClose: 100.0,
      );
      expect(withoutRegularClose.overnightGapPercent, isNull);

      final withRegularClose = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 104.0,
        askPrice: 104.1,
        session: TradingSession.afterHours,
        lastExtendedHoursPrice: 104.0,
        previousClose: 100.0,
        regularClosePrice: 102.0,
      );
      expect(
        withRegularClose.overnightGapPercent,
        closeTo(((104.0 - 102.0) / 102.0) * 100.0, 1e-6),
      );
    });

    test('blocks hard-guarded live order when quote is unavailable', () {
      final live = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: null,
        askPrice: null,
        session: TradingSession.regular,
        guardrailsEnabled: true,
        blockOnExceed: true,
      );
      expect(live.blocked, isTrue);
      expect(live.blockedForUnavailableQuote, isTrue);
      expect(live.shouldShowBanner, isTrue);
      expect(live.title, contains('Quote Unavailable'));

      final paper = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: null,
        askPrice: null,
        session: TradingSession.regular,
        guardrailsEnabled: true,
        blockOnExceed: true,
        isPaperTrade: true,
      );
      expect(paper.blocked, isFalse);
      expect(paper.isPaperBypass, isTrue);
    });

    test('snaps equity and option midpoints to valid ticks', () {
      expect(
        ExtendedHoursLiquidityGuard.snapOptionPrice(
          price: 1.075,
          aboveTick: 0.05,
          belowTick: 0.01,
          cutoffPrice: 3.0,
        ),
        closeTo(1.08, 1e-6),
      );
      expect(
        ExtendedHoursLiquidityGuard.snapOptionPrice(
          price: 1.075,
          aboveTick: 0.05,
          belowTick: 0.05,
          cutoffPrice: 3.0,
        ),
        closeTo(1.10, 1e-6),
      );
      expect(
        ExtendedHoursLiquidityGuard.formatPriceForTick(0.0025,
            tickSize: 0.0001),
        '0.0025',
      );
    });

    test('blocked message does not recommend limit order override', () {
      final live = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 96.0,
        askPrice: 104.0,
        session: TradingSession.afterHours,
        maxSpreadPercent: 2.0,
        blockOnExceed: true,
      );
      expect(live.warningMessage, contains('Wait for tighter liquidity'));
      expect(live.warningMessage, isNot(contains('Use a limit order')));
    });

    test('shows overnight gap risk banner when market is closed', () {
      final result = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 100.0,
        askPrice: 100.05,
        session: TradingSession.closed,
      );
      expect(result.isClosed, isTrue);
      expect(result.shouldShowBanner, isTrue);
      expect(result.title, contains('Overnight Gap Risk'));
    });
  });

  group('RiskCircuitBreakerService spread guardrails', () {
    test('config JSON round-trip preserves spread guardrail fields', () {
      final config = RiskCircuitBreakerConfig(
        enabled: true,
        maxBidAskSpreadPercent: 1.5,
        maxOptionBidAskSpreadPercent: 8.0,
        blockOrdersOnWideSpread: true,
      );
      final restored = RiskCircuitBreakerConfig.fromJson(config.toJson());
      expect(restored.maxBidAskSpreadPercent, 1.5);
      expect(restored.maxOptionBidAskSpreadPercent, 8.0);
      expect(restored.blockOrdersOnWideSpread, isTrue);
    });

    test('config fromJson defaults cleanly when legacy keys missing', () {
      final restored = RiskCircuitBreakerConfig.fromJson({'enabled': true});
      expect(restored.maxBidAskSpreadPercent, 2.0);
      expect(restored.maxOptionBidAskSpreadPercent, 10.0);
      expect(restored.blockOrdersOnWideSpread, isFalse);
    });

    test('blocks live orders when enabled and blockOrdersOnWideSpread is true',
        () {
      final service = RiskCircuitBreakerService(
        initialConfig: RiskCircuitBreakerConfig(
          enabled: true,
          maxBidAskSpreadPercent: 2.0,
          blockOrdersOnWideSpread: true,
        ),
      );
      final live = service.evaluateSpreadLiquidity(
        bidPrice: 97.0,
        askPrice: 103.0,
        session: TradingSession.afterHours,
        isPaperTrade: false,
        featureEnabled: true,
      );
      expect(live.exceedsMaxSpread, isTrue);
      expect(live.blocked, isTrue);
      expect(live.isPaperBypass, isFalse);
      expect(live.title, contains('Blocked'));

      final disabledFeature = service.evaluateSpreadLiquidity(
        bidPrice: 97.0,
        askPrice: 103.0,
        session: TradingSession.afterHours,
        isPaperTrade: false,
        featureEnabled: false,
      );
      expect(disabledFeature.blocked, isFalse);
      expect(disabledFeature.exceedsMaxSpread, isTrue);
    });

    test('bypasses blocking for Paper trades with clear bypass state', () {
      final service = RiskCircuitBreakerService(
        initialConfig: RiskCircuitBreakerConfig(
          enabled: true,
          maxBidAskSpreadPercent: 2.0,
          blockOrdersOnWideSpread: true,
        ),
      );
      final paper = service.evaluateSpreadLiquidity(
        bidPrice: 97.0,
        askPrice: 103.0,
        session: TradingSession.afterHours,
        isPaperTrade: true,
        featureEnabled: true,
      );
      expect(paper.exceedsMaxSpread, isTrue);
      expect(paper.blocked, isFalse);
      expect(paper.isPaperBypass, isTrue);
      expect(paper.title, contains('Paper Mode Bypass'));
    });
  });

  group('SpreadLiquidityBadge & ExtendedHoursLiquidityBanner widgets', () {
    testWidgets('renders badge and banner cleanly on 320px viewport',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final assessment = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 96.0,
        askPrice: 104.0,
        session: TradingSession.afterHours,
        maxSpreadPercent: 2.0,
        blockOnExceed: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SpreadLiquidityBadge(assessment: assessment),
                  ),
                  const SizedBox(height: 8),
                  ExtendedHoursLiquidityBanner(
                    assessment: assessment,
                    orderType: 'Market',
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Wide 8.0% • Ext'), findsOneWidget);
      expect(find.textContaining('Wide Spread Guard Blocked'), findsOneWidget);
      expect(
        find.textContaining('Wait for tighter liquidity'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    test('computes estimated half-spread cost for equities and options', () {
      final equity = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 99.0,
        askPrice: 101.0,
        session: TradingSession.regular,
        quantity: 10,
      );
      expect(equity.estimatedSpreadCost, closeTo(10.0, 1e-6));

      final option = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 1.80,
        askPrice: 2.20,
        session: TradingSession.regular,
        isOption: true,
        quantity: 2,
      );
      // Half spread = $0.20 * 2 contracts * 100 multiplier = $40.00
      expect(option.estimatedSpreadCost, closeTo(40.0, 1e-6));
    });

    testWidgets('shows Est. half-spread cost and fires Set Limit callback',
        (tester) async {
      bool tapped = false;
      final assessment = ExtendedHoursLiquidityGuard.evaluateQuote(
        bidPrice: 99.0,
        askPrice: 101.0,
        session: TradingSession.afterHours,
        quantity: 10,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ExtendedHoursLiquidityBanner(
              assessment: assessment,
              orderType: 'Market',
              onSwitchToLimit: () => tapped = true,
            ),
          ),
        ),
      );

      expect(
        find.textContaining('Est. half-spread cost: ~\$10.00'),
        findsOneWidget,
      );
      final btn = find.byKey(const ValueKey('liquidity-switch-to-limit-btn'));
      expect(btn, findsOneWidget);
      expect(find.text('Set Limit @ \$100.00'), findsOneWidget);
      await tester.tap(btn);
      await tester.pump();
      expect(tapped, isTrue);
    });
  });
}
