import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/rebalance_order_planner_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/rebalance_execution_sheet.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

void main() {
  group('RebalanceOrderPlannerService', () {
    test('plans sell-first orders with cash reserve and HIFO tax lots', () {
      final holdings = [
        RebalanceHoldingInput(
          accountId: 'tax_1',
          accountLabel: 'Individual Taxable',
          symbol: 'AAPL',
          currentQuantity: 20,
          price: 100, // $2000 (overweight)
          isTaxable: true,
          taxLots: [
            RebalanceTaxLot(
              lotId: 'lot_low',
              quantity: 10,
              costBasisPerShare: 50,
              acquiredAt: DateTime(2023, 1, 1),
            ),
            RebalanceTaxLot(
              lotId: 'lot_high',
              quantity: 10,
              costBasisPerShare: 95,
              acquiredAt: DateTime(2025, 1, 1),
            ),
          ],
        ),
        const RebalanceHoldingInput(
          accountId: 'tax_1',
          accountLabel: 'Individual Taxable',
          symbol: 'MSFT',
          currentQuantity: 5,
          price: 100, // $500 (underweight)
          isTaxable: true,
        ),
      ];

      final plan = RebalanceOrderPlannerService.plan(
        holdings: holdings,
        targetWeights: const {'AAPL': 0.5, 'MSFT': 0.5},
        availableCash:
            500, // total = $3000, 10% reserve = $300, investable = $2700 -> $1350 each
        constraints: const RebalanceConstraints(
          minTradeDollars: 25,
          minShares: 1,
          cashReservePercent: 0.10,
          taxAwareLots: true,
        ),
      );

      expect(plan.targetCashReserve, closeTo(300.0, 0.01));
      expect(plan.orders.first.side, RebalanceOrderSide.sell);
      expect(plan.orders.first.symbol, 'AAPL');
      expect(plan.orders.first.quantity, 6); // floor((2000-1350)/100) = 6
      expect(plan.orders.first.selectedLotIds, ['lot_high']);
      expect(plan.orders.first.taxLotNote, 'HIFO (1 lot)');

      expect(plan.orders.last.side, RebalanceOrderSide.buy);
      expect(plan.orders.last.symbol, 'MSFT');
      expect(plan.orders.last.quantity, 8); // floor((1350-500)/100) = 8
      // Ending cash = 500 + 600 - 800 = 300 == target reserve!
      expect(500 + plan.netCashDelta,
          greaterThanOrEqualTo(plan.targetCashReserve));
    });

    test('skips orders below minTradeDollars and minShares', () {
      const holdings = [
        RebalanceHoldingInput(
          accountId: 'acc_1',
          accountLabel: 'Main',
          symbol: 'SPY',
          currentQuantity: 10,
          price: 100,
        ),
        RebalanceHoldingInput(
          accountId: 'acc_1',
          accountLabel: 'Main',
          symbol: 'QQQ',
          currentQuantity: 9,
          price: 100,
        ),
      ];

      final plan = RebalanceOrderPlannerService.plan(
        holdings: holdings,
        targetWeights: const {'SPY': 0.5, 'QQQ': 0.5},
        availableCash: 0,
        constraints: const RebalanceConstraints(
          minTradeDollars: 200,
          minShares: 1,
          cashReservePercent: 0.0,
        ),
      );

      expect(plan.orders, isEmpty);
      expect(plan.skippedReasons, isNotEmpty);
    });

    test('executeSequential skips excluded orders and aborts on rejection',
        () async {
      const orders = [
        RebalanceOrderInstruction(
          id: 'o1',
          accountId: 'a1',
          accountLabel: 'Acc 1',
          symbol: 'AAPL',
          side: RebalanceOrderSide.sell,
          quantity: 2,
          limitPrice: 100,
          estimatedNotional: 200,
          estimatedFee: 0,
          isTaxable: true,
        ),
        RebalanceOrderInstruction(
          id: 'o2',
          accountId: 'a1',
          accountLabel: 'Acc 1',
          symbol: 'MSFT',
          side: RebalanceOrderSide.buy,
          quantity: 1,
          limitPrice: 100,
          estimatedNotional: 100,
          estimatedFee: 0,
          isTaxable: true,
        ),
        RebalanceOrderInstruction(
          id: 'o3',
          accountId: 'a2',
          accountLabel: 'Acc 2',
          symbol: 'NVDA',
          side: RebalanceOrderSide.buy,
          quantity: 1,
          limitPrice: 100,
          estimatedNotional: 100,
          estimatedFee: 0,
          isTaxable: true,
        ),
      ];

      final called = <String>[];
      final results = await RebalanceOrderPlannerService.executeSequential(
        orders: orders,
        includedOrderIds: {'o2', 'o3'},
        staggerDelay: Duration.zero,
        submitOrder: (order) async {
          called.add(order.id);
          return false; // reject o2
        },
      );

      expect(called, ['o2']); // o1 skipped, o3 aborted before submit
      expect(results[0].status, RebalanceOrderStatus.skipped);
      expect(results[1].status, RebalanceOrderStatus.failed);
      expect(results[2].status, RebalanceOrderStatus.aborted);
    });

    test('disambiguates duplicate (accountId, symbol) IDs and reserves fees',
        () {
      const holdings = [
        RebalanceHoldingInput(
          accountId: 'a1',
          accountLabel: 'Main',
          symbol: 'AAPL',
          currentQuantity: 10,
          price: 100,
        ),
        RebalanceHoldingInput(
          accountId: 'a1',
          accountLabel: 'Main',
          symbol: 'AAPL',
          currentQuantity: 10,
          price: 100,
        ),
        RebalanceHoldingInput(
          accountId: 'a1',
          accountLabel: 'Main',
          symbol: 'MSFT',
          currentQuantity: 5,
          price: 100,
        ),
      ];

      final plan = RebalanceOrderPlannerService.plan(
        holdings: holdings,
        targetWeights: const {'AAPL': 0.5, 'MSFT': 0.5},
        availableCash: 500,
        constraints: const RebalanceConstraints(
          cashReservePercent: 0.10,
          estimatedFeePerOrder: 5.0,
        ),
      );

      final ids = plan.orders.map((o) => o.id).toSet();
      expect(ids.length, plan.orders.length);
      expect(
        500 + plan.netCashDelta,
        greaterThanOrEqualTo(plan.targetCashReserve),
      );
    });
  });

  group('RebalanceExecutionSheet Widget', () {
    const sampleHoldings = [
      RebalanceHoldingInput(
        accountId: 'a1',
        accountLabel: 'Demo Account',
        symbol: 'AAPL',
        currentQuantity: 20,
        price: 100,
      ),
      RebalanceHoldingInput(
        accountId: 'a1',
        accountLabel: 'Demo Account',
        symbol: 'MSFT',
        currentQuantity: 5,
        price: 100,
      ),
    ];

    Widget wrap({
      required AccountStore store,
      bool disableNavigation = false,
      bool isCircuitBreakerLocked = false,
    }) {
      return ChangeNotifierProvider<AccountStore>.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: RebalanceExecutionSheet(
              holdings: sampleHoldings,
              targetWeights: const {'AAPL': 0.5, 'MSFT': 0.5},
              availableCash: 500,
              disableNavigation: disableNavigation,
              isCircuitBreakerLocked: isCircuitBreakerLocked,
              staggerDelay: Duration.zero,
            ),
          ),
        ),
      );
    }

    testWidgets('toggles order checkboxes and updates execute button count',
        (tester) async {
      await tester.pumpWidget(wrap(store: AccountStore()));
      await tester.pumpAndSettle();

      expect(find.text('Stage Rebalance Orders'), findsOneWidget);
      expect(find.text('Review & Execute 2 Orders'), findsOneWidget);

      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pumpAndSettle();

      expect(find.text('Review & Execute 1 Order'), findsOneWidget);
    });

    testWidgets('shows aggregate-view block banner when disableNavigation true',
        (tester) async {
      await tester.pumpWidget(
        wrap(store: AccountStore(), disableNavigation: true),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Order placement is disabled in Aggregate view'),
        findsOneWidget,
      );
    });

    testWidgets('masks dollar values when AccountStore.showBalances is false',
        (tester) async {
      await tester.pumpWidget(wrap(store: _MaskedAccountStore()));
      await tester.pumpAndSettle();

      expect(find.text(r'$••••'), findsWidgets);
    });

    testWidgets('renders cleanly at 320px narrow viewport without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(store: AccountStore()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Stage Rebalance Orders'), findsOneWidget);
    });
  });
}
