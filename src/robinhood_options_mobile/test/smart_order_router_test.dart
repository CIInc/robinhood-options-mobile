import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/smart_order_router_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/smart_order_router_card.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

void main() {
  group('SmartOrderRouterService', () {
    const rh = BrokerRoutingProfile(
      brokerId: 'robinhood',
      brokerLabel: 'Robinhood',
      availableCash: 5000,
      marginBuyingPower: 25000,
      marginAprPercent: 5.75,
      cashYieldAprPercent: 4.00,
      borrowFeeAprPercent: 1.50,
    );
    const schwab = BrokerRoutingProfile(
      brokerId: 'schwab',
      brokerLabel: 'Schwab',
      availableCash: 5000,
      marginBuyingPower: 25000,
      marginAprPercent: 10.50,
      cashYieldAprPercent: 0.45,
      borrowFeeAprPercent: 0.75,
    );

    test('selects lowest margin APR venue for leveraged BUY', () {
      final decision = SmartOrderRouterService.route(
        request: const SorOrderRequest(
          symbol: 'SPY',
          side: SorOrderSide.buy,
          notionalValue: 15000,
          holdingDays: 30,
          requiresMargin: true,
        ),
        brokers: const [schwab, rh],
      );

      expect(decision.recommended?.profile.brokerId, 'robinhood');
      expect(decision.isPinnedOverride, isFalse);
      expect(decision.annualizedSavingsDollars, greaterThan(0));
    });

    test('selects lowest borrow fee venue for SHORT sell', () {
      final decision = SmartOrderRouterService.route(
        request: const SorOrderRequest(
          symbol: 'TSLA',
          side: SorOrderSide.shortSell,
          notionalValue: 10000,
          holdingDays: 30,
        ),
        brokers: const [rh, schwab],
      );

      expect(decision.recommended?.profile.brokerId, 'schwab');
      expect(decision.holdingPeriodSavingsDollars, greaterThan(0));
    });

    test('honors authoritative liveAccountPin override', () {
      final decision = SmartOrderRouterService.route(
        request: const SorOrderRequest(
          symbol: 'SPY',
          side: SorOrderSide.buy,
          notionalValue: 15000,
          holdingDays: 30,
          requiresMargin: true,
          pinnedBrokerId: 'schwab',
        ),
        brokers: const [rh, schwab],
      );

      expect(decision.recommended?.profile.brokerId, 'schwab');
      expect(decision.isPinnedOverride, isTrue);
      expect(decision.rationale, contains('liveAccountPin'));
    });

    test('disqualifies unauthenticated and low-buying-power brokers', () {
      const unauth = BrokerRoutingProfile(
        brokerId: 'pub',
        brokerLabel: 'Public',
        availableCash: 50000,
        marginBuyingPower: 50000,
        isAuthenticated: false,
      );
      const lowBp = BrokerRoutingProfile(
        brokerId: 'small',
        brokerLabel: 'Small Broker',
        availableCash: 100,
        marginBuyingPower: 100,
      );

      final decision = SmartOrderRouterService.route(
        request: const SorOrderRequest(
          symbol: 'AAPL',
          side: SorOrderSide.buy,
          notionalValue: 10000,
        ),
        brokers: const [unauth, lowBp, rh],
      );

      expect(decision.recommended?.profile.brokerId, 'robinhood');
      expect(
        decision.rankedScores
            .where((s) => !s.isEligible)
            .map((s) => s.profile.brokerId),
        containsAll(['pub', 'small']),
      );
    });

    test('handles NaN/Infinity rates safely', () {
      const bad = BrokerRoutingProfile(
        brokerId: 'bad',
        brokerLabel: 'Bad',
        availableCash: double.nan,
        marginBuyingPower: 10000,
        marginAprPercent: double.infinity,
        cashYieldAprPercent: double.nan,
      );

      final decision = SmartOrderRouterService.route(
        request: const SorOrderRequest(
          symbol: 'SPY',
          side: SorOrderSide.buy,
          notionalValue: 5000,
        ),
        brokers: const [bad],
      );

      expect(decision.recommended?.holdingPeriodNetCost.isFinite, isTrue);
    });
  });

  group('SmartOrderRouterCard Widget', () {
    Widget wrap(AccountStore store, SorRoutingDecision decision) {
      return ChangeNotifierProvider<AccountStore>.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SmartOrderRouterCard(decision: decision),
            ),
          ),
        ),
      );
    }

    final sampleDecision = SmartOrderRouterService.route(
      request: const SorOrderRequest(
        symbol: 'SPY',
        side: SorOrderSide.buy,
        notionalValue: 15000,
        requiresMargin: true,
      ),
      brokers: const [
        BrokerRoutingProfile(
          brokerId: 'robinhood',
          brokerLabel: 'Robinhood',
          availableCash: 5000,
          marginBuyingPower: 25000,
          marginAprPercent: 5.75,
          cashYieldAprPercent: 4.00,
        ),
        BrokerRoutingProfile(
          brokerId: 'schwab',
          brokerLabel: 'Schwab',
          availableCash: 5000,
          marginBuyingPower: 25000,
          marginAprPercent: 10.50,
          cashYieldAprPercent: 0.45,
        ),
      ],
    );

    testWidgets('renders recommended venue and info button', (tester) async {
      await tester.pumpWidget(wrap(AccountStore(), sampleDecision));
      await tester.pumpAndSettle();

      expect(find.text('Smart Order Router'), findsOneWidget);
      expect(find.text('Best: Robinhood'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
    });

    testWidgets('masks dollar values when AccountStore.showBalances is false',
        (tester) async {
      await tester.pumpWidget(wrap(_MaskedAccountStore(), sampleDecision));
      await tester.pumpAndSettle();

      expect(find.textContaining(r'$••••'), findsWidgets);
    });

    testWidgets('renders cleanly at 320px narrow viewport without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(AccountStore(), sampleDecision));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
