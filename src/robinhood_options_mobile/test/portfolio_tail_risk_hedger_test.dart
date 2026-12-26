import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/portfolio_tail_risk_hedger_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/tail_risk_armor_status_card.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

void main() {
  group('PortfolioTailRiskHedgerService', () {
    test('sizes defined-risk SPY put debit spread within budget cap', () {
      const config = TailRiskArmorConfig(
        enabled: true,
        maxHedgingBudgetPercent: 1.5, // $1,500 on $100k
        targetDeltaCoverage: 0.50, // offset 100 of 200 SPY delta
        hasOptionsSpreadApproval: true,
      );

      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: config,
        portfolioEquity: 100000,
        netDeltaSpy: 200,
        regime: TailRiskRegime.bearHighVol,
        dealerGex: -1000,
        spreadDebitEstimate: 250, // max 6 contracts within $1,500
        spreadDeltaPerContract: -15, // 7 desired -> capped to 6
      );

      expect(proposal.state, TailRiskProtectionState.hedgeRecommended);
      expect(proposal.vehicle, TailRiskHedgeVehicle.putDebitSpread);
      expect(proposal.symbol, 'SPY');
      expect(proposal.suggestedQuantity, 6);
      expect(proposal.estimatedCostDollars, 1500.0);
      expect(proposal.estimatedCostDollars,
          lessThanOrEqualTo(proposal.maxBudgetDollars));
      expect(proposal.isDefinedRisk, isTrue);
      expect(proposal.postHedgeDeltaSpy, closeTo(110.0, 0.01));
    });

    test('falls back to inverse ETF (SH) without Level 3 spread approval', () {
      const config = TailRiskArmorConfig(
        enabled: true,
        maxHedgingBudgetPercent: 2.0, // $2,000 cap
        targetDeltaCoverage: 0.50,
        hasOptionsSpreadApproval: false,
      );

      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: config,
        portfolioEquity: 100000,
        netDeltaSpy: 200,
        regime: TailRiskRegime.bearHighVol,
        inverseEtfPrice: 40,
        benchmarkSpot: 550,
      );

      expect(proposal.state, TailRiskProtectionState.inverseFallback);
      expect(proposal.vehicle, TailRiskHedgeVehicle.inverseEtf);
      expect(proposal.symbol, 'SH');
      expect(proposal.suggestedQuantity, 50); // capped by $2,000 / $40
      expect(proposal.estimatedCostDollars, 2000.0);
      expect(proposal.isDefinedRisk, isTrue);
    });

    test(
        'triggers unwind when regime normalizes to Bull Low-Vol + non-negative GEX',
        () {
      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: const TailRiskArmorConfig(enabled: true),
        portfolioEquity: 100000,
        netDeltaSpy: 150,
        regime: TailRiskRegime.bullLowVol,
        dealerGex: 500,
        hasActiveHedge: true,
      );

      expect(proposal.state, TailRiskProtectionState.unwindReady);
      expect(proposal.shouldUnwind, isTrue);
    });

    test('enforces hysteresis cooldown against whipsaw churn', () {
      final now = DateTime(2026, 12, 25, 12, 0);
      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: const TailRiskArmorConfig(
          enabled: true,
          hysteresisCooldownMinutes: 60,
        ),
        portfolioEquity: 100000,
        netDeltaSpy: 200,
        regime: TailRiskRegime.bearHighVol,
        lastActionAt: now.subtract(const Duration(minutes: 20)),
        now: now,
      );

      expect(proposal.state, TailRiskProtectionState.cooldown);
      expect(proposal.suggestedQuantity, 0);
    });

    test(
        'RiskGuard validateHedgeOrder blocks naked shorts and over-budget orders',
        () {
      final naked = PortfolioTailRiskHedgerService.validateHedgeOrder(
        vehicle: TailRiskHedgeVehicle.putDebitSpread,
        isNakedShort: true,
        estimatedCostDollars: 250,
        maxBudgetDollars: 1500,
      );
      expect(naked.isAllowed, isFalse);
      expect(naked.rejectionReason, contains('naked short'));

      final overBudget = PortfolioTailRiskHedgerService.validateHedgeOrder(
        vehicle: TailRiskHedgeVehicle.putDebitSpread,
        isNakedShort: false,
        estimatedCostDollars: 2000,
        maxBudgetDollars: 1500,
      );
      expect(overBudget.isAllowed, isFalse);

      final allowed = PortfolioTailRiskHedgerService.validateHedgeOrder(
        vehicle: TailRiskHedgeVehicle.putDebitSpread,
        isNakedShort: false,
        estimatedCostDollars: 1000,
        maxBudgetDollars: 1500,
      );
      expect(allowed.isAllowed, isTrue);
    });

    test('handles NaN/Infinity config safely and triggers on negative GEX', () {
      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: const TailRiskArmorConfig(
          enabled: true,
          maxHedgingBudgetPercent: double.nan,
          targetDeltaCoverage: double.infinity,
          hasOptionsSpreadApproval: true,
        ),
        portfolioEquity: 100000,
        netDeltaSpy: 120,
        regime: TailRiskRegime.neutral,
        dealerGex: -500,
      );

      expect(proposal.state, TailRiskProtectionState.hedgeRecommended);
      expect(proposal.maxBudgetDollars.isFinite, isTrue);
      expect(proposal.estimatedCostDollars,
          lessThanOrEqualTo(proposal.maxBudgetDollars));
    });
  });

  group('TailRiskArmorStatusCard Widget', () {
    Widget wrap({
      required AccountStore store,
      required TailRiskHedgeProposal proposal,
    }) {
      return ChangeNotifierProvider<AccountStore>.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: TailRiskArmorStatusCard(proposal: proposal),
            ),
          ),
        ),
      );
    }

    testWidgets('renders Hedge Recommended state with metrics', (tester) async {
      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: const TailRiskArmorConfig(hasOptionsSpreadApproval: true),
        portfolioEquity: 100000,
        netDeltaSpy: 200,
        regime: TailRiskRegime.bearHighVol,
      );

      await tester.pumpWidget(wrap(store: AccountStore(), proposal: proposal));
      await tester.pumpAndSettle();

      expect(find.text('Tail-Risk Armor'), findsOneWidget);
      expect(find.text('Hedge Recommended'), findsOneWidget);
      expect(find.text('\$1,500.00'), findsWidgets);
    });

    testWidgets('masks dollar values when AccountStore.showBalances is false',
        (tester) async {
      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: const TailRiskArmorConfig(hasOptionsSpreadApproval: true),
        portfolioEquity: 100000,
        netDeltaSpy: 200,
        regime: TailRiskRegime.bearHighVol,
      );

      await tester.pumpWidget(
        wrap(store: _MaskedAccountStore(), proposal: proposal),
      );
      await tester.pumpAndSettle();

      expect(find.text(r'$••••'), findsWidgets);
      expect(find.text('\$1,500.00'), findsNothing);
    });

    testWidgets('renders cleanly at 320px narrow viewport without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final proposal = PortfolioTailRiskHedgerService.evaluate(
        config: const TailRiskArmorConfig(hasOptionsSpreadApproval: true),
        portfolioEquity: 100000,
        netDeltaSpy: 200,
        regime: TailRiskRegime.bearHighVol,
      );

      await tester.pumpWidget(wrap(store: AccountStore(), proposal: proposal));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
