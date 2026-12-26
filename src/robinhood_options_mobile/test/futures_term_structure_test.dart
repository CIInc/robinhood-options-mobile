import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/futures_term_structure_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/futures_term_structure_card.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

void main() {
  group('FuturesTermStructureService', () {
    final now = DateTime.utc(2026, 12, 25);

    test('detects contango and negative long annualized roll yield', () {
      final plan = FuturesTermStructureService.analyzeCurve(
        root: '1OZ',
        now: now,
        contracts: [
          FuturesContractPoint(
            symbol: '1OZG27',
            root: '1OZ',
            expirationDate: DateTime.utc(2027, 2, 24),
            firstNoticeDate: DateTime.utc(2027, 1, 29),
            price: 2700.0,
          ),
          FuturesContractPoint(
            symbol: '1OZJ27',
            root: '1OZ',
            expirationDate: DateTime.utc(2027, 4, 28),
            price: 2754.0,
          ),
        ],
      );

      expect(plan.regime, FuturesCurveRegime.contango);
      expect(plan.spreadDollars, closeTo(54.0, 0.01));
      expect(plan.spreadPercent, closeTo(2.0, 0.01));
      expect(plan.annualizedRollYieldPercent, lessThan(0));
      expect(plan.rollAction, 'Sell 1OZG27 / Buy 1OZJ27');
      expect(plan.urgency, FuturesRollUrgency.normal);
    });

    test('detects backwardation and positive long annualized roll yield', () {
      final plan = FuturesTermStructureService.analyzeCurve(
        root: 'CL',
        now: now,
        isShortPosition: true,
        contracts: [
          FuturesContractPoint(
            symbol: 'CLF27',
            root: 'CL',
            expirationDate: DateTime.utc(2026, 12, 30),
            price: 75.0,
          ),
          FuturesContractPoint(
            symbol: 'CLG27',
            root: 'CL',
            expirationDate: DateTime.utc(2027, 1, 30),
            price: 72.0,
          ),
        ],
      );

      expect(plan.regime, FuturesCurveRegime.backwardation);
      expect(plan.annualizedRollYieldPercent, greaterThan(0));
      expect(plan.urgency, FuturesRollUrgency.critical); // 5 days <= 7d
      expect(plan.rollAction, 'Buy CLF27 / Sell CLG27');
    });

    test('handles single contract and non-finite prices safely', () {
      final plan = FuturesTermStructureService.analyzeCurve(
        root: 'ES',
        now: now,
        contracts: [
          FuturesContractPoint(
            symbol: 'ESBAD',
            root: 'ES',
            expirationDate: DateTime.utc(2027, 1, 15),
            price: double.nan,
          ),
          FuturesContractPoint(
            symbol: 'ESH27',
            root: 'ES',
            expirationDate: DateTime.utc(2027, 3, 19),
            price: 6000.0,
          ),
        ],
      );

      expect(plan.hasCurve, isFalse);
      expect(plan.sortedContracts.length, 1);
    });
  });

  group('FuturesTermStructureCard Widget', () {
    final samplePlan = FuturesTermStructureService.analyzeCurve(
      root: '1OZ',
      now: DateTime.utc(2026, 12, 25),
      contracts: [
        FuturesContractPoint(
          symbol: '1OZG27',
          root: '1OZ',
          expirationDate: DateTime.utc(2027, 2, 24),
          firstNoticeDate: DateTime.utc(2027, 1, 10),
          price: 2700.0,
        ),
        FuturesContractPoint(
          symbol: '1OZJ27',
          root: '1OZ',
          expirationDate: DateTime.utc(2027, 4, 28),
          price: 2740.0,
        ),
        FuturesContractPoint(
          symbol: '1OZM27',
          root: '1OZ',
          expirationDate: DateTime.utc(2027, 6, 28),
          price: 2780.0,
        ),
      ],
    );

    Widget wrap(AccountStore store) {
      return ChangeNotifierProvider<AccountStore>.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FuturesTermStructureCard(plan: samplePlan),
            ),
          ),
        ),
      );
    }

    testWidgets('renders contango badge, roll yield, and info button',
        (tester) async {
      await tester.pumpWidget(wrap(AccountStore()));
      await tester.pumpAndSettle();

      expect(find.text('Futures Roll (1OZ)'), findsOneWidget);
      expect(find.text('Contango'), findsOneWidget);
      expect(find.text('Sell 1OZG27 / Buy 1OZJ27'), findsOneWidget);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
    });

    testWidgets('masks dollar values when AccountStore.showBalances is false',
        (tester) async {
      await tester.pumpWidget(wrap(_MaskedAccountStore()));
      await tester.pumpAndSettle();

      expect(find.text(r'$••••'), findsOneWidget);
    });

    testWidgets('renders cleanly at 320px narrow viewport without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(wrap(AccountStore()));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
