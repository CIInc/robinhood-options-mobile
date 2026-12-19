import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/multi_leg_order_entry.dart';
import 'package:robinhood_options_mobile/model/spread_payoff_models.dart';
import 'package:robinhood_options_mobile/widgets/spread_payoff_chart_widget.dart';

void main() {
  group('SpreadPayoffCurve unit tests', () {
    test('computes bull call debit spread payoff, max profit/loss, breakeven',
        () {
      // Long 100C @ $4.00, Short 110C @ $1.50 -> Net debit $2.50 ($250)
      final curve = SpreadPayoffCurve.compute(
        spotPrice: 102,
        legs: const [
          SpreadPayoffLeg(
            isCall: true,
            isLong: true,
            strike: 100,
            quantity: 1,
            entryPrice: 4.0,
            dte: 30,
          ),
          SpreadPayoffLeg(
            isCall: true,
            isLong: false,
            strike: 110,
            quantity: 1,
            entryPrice: 1.5,
            dte: 30,
          ),
        ],
      );

      expect(curve.maxProfit, closeTo(750.0, 1.0));
      expect(curve.maxLoss, closeTo(250.0, 1.0));
      expect(curve.breakevens.length, 1);
      expect(curve.breakevens.first, closeTo(102.5, 0.25));
      // Bull call debit spreads are covered by the lower long call (no pin-cliff).
      expect(curve.pinCliffZones, isEmpty);

      expect(curve.interpolateAt(95).expirationPnl, closeTo(-250.0, 0.5));
      expect(curve.interpolateAt(115).expirationPnl, closeTo(750.0, 0.5));
    });

    test('computes bull put credit spread with pin-cliff zone', () {
      // Short 100P @ $3.00, Long 95P @ $1.00 -> Net credit $2.00 ($200)
      final curve = SpreadPayoffCurve.compute(
        spotPrice: 104,
        legs: const [
          SpreadPayoffLeg(
            isCall: false,
            isLong: false,
            strike: 100,
            quantity: 1,
            entryPrice: 3.0,
            dte: 14,
          ),
          SpreadPayoffLeg(
            isCall: false,
            isLong: true,
            strike: 95,
            quantity: 1,
            entryPrice: 1.0,
            dte: 14,
          ),
        ],
      );

      expect(curve.maxProfit, closeTo(200.0, 1.0));
      expect(curve.maxLoss, closeTo(300.0, 1.0));
      expect(curve.breakevens.length, 1);
      expect(curve.breakevens.first, closeTo(98.0, 0.25));
      expect(curve.pinCliffZones.length, 1);
      expect(curve.pinCliffZones.first.optionType, 'put');
      expect(curve.pinCliffZones.first.containsSpot(97), isTrue);
      expect(curve.pinCliffZones.first.containsSpot(104), isFalse);
    });

    test('computes iron condor with two breakevens and two pin-cliff zones',
        () {
      // Put spread: long 90P @ 0.5, short 95P @ 1.5
      // Call spread: short 105C @ 1.5, long 110C @ 0.5
      // Total credit: $2.00 ($200)
      final curve = SpreadPayoffCurve.compute(
        spotPrice: 100,
        legs: const [
          SpreadPayoffLeg(
              isCall: false,
              isLong: true,
              strike: 90,
              quantity: 1,
              entryPrice: 0.5,
              dte: 21),
          SpreadPayoffLeg(
              isCall: false,
              isLong: false,
              strike: 95,
              quantity: 1,
              entryPrice: 1.5,
              dte: 21),
          SpreadPayoffLeg(
              isCall: true,
              isLong: false,
              strike: 105,
              quantity: 1,
              entryPrice: 1.5,
              dte: 21),
          SpreadPayoffLeg(
              isCall: true,
              isLong: true,
              strike: 110,
              quantity: 1,
              entryPrice: 0.5,
              dte: 21),
        ],
      );

      expect(curve.maxProfit, closeTo(200.0, 1.0));
      expect(curve.maxLoss, closeTo(300.0, 1.0));
      expect(curve.breakevens.length, 2);
      expect(curve.breakevens.first, closeTo(93.0, 0.25));
      expect(curve.breakevens.last, closeTo(107.0, 0.25));
      expect(curve.pinCliffZones.length, 2);
    });

    test('converges T+0 Black-Scholes curve to expiration at 0 DTE', () {
      final curve = SpreadPayoffCurve.compute(
        spotPrice: 105,
        legs: const [
          SpreadPayoffLeg(
              isCall: true,
              isLong: true,
              strike: 100,
              quantity: 1,
              entryPrice: 3.0,
              dte: 0),
          SpreadPayoffLeg(
              isCall: true,
              isLong: false,
              strike: 110,
              quantity: 1,
              entryPrice: 1.0,
              dte: 0),
        ],
      );

      for (final p in curve.points) {
        expect(p.nowPnl, closeTo(p.expirationPnl, 0.01));
        expect(p.midPnl, closeTo(p.expirationPnl, 0.01));
      }
    });

    test('adapts MultiLegOrderEntry cleanly', () {
      final order = MultiLegOrderEntry.bullCallSpread(
        symbol: 'AAPL',
        spotPrice: 200,
      );
      final legs = SpreadPayoffLeg.fromMultiLegOrder(order);
      expect(legs.length, order.legs.length);
      expect(legs.every((l) => l.strike > 0), isTrue);
    });
  });

  group('SpreadPayoffChartWidget tests', () {
    SpreadPayoffCurve sampleCurve() {
      // Bull put credit spread: short 100P @ 3.0, long 95P @ 1.0
      return SpreadPayoffCurve.compute(
        spotPrice: 104,
        legs: const [
          SpreadPayoffLeg(
            isCall: false,
            isLong: false,
            strike: 100,
            quantity: 1,
            entryPrice: 3.0,
            dte: 20,
          ),
          SpreadPayoffLeg(
            isCall: false,
            isLong: true,
            strike: 95,
            quantity: 1,
            entryPrice: 1.0,
            dte: 20,
          ),
        ],
      );
    }

    testWidgets('renders legend, horizon toggle, and semantics label',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: SpreadPayoffChartWidget(
                curve: sampleCurve(),
                showBalances: true,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Expiration'), findsOneWidget);
      expect(find.text('Pin-Cliff'), findsOneWidget);
      expect(find.text('Now'), findsOneWidget);
      expect(find.text('Exp'), findsOneWidget);

      final semantics =
          tester.getSemantics(find.byType(SpreadPayoffChartWidget));
      expect(semantics.label, contains('Multi-leg payoff chart'));
      expect(semantics.label, contains('Max profit +\$200'));
      expect(semantics.label, contains('max loss -\$300'));

      // Toggle horizon to Exp and verify no errors
      await tester.tap(find.text('Exp'));
      await tester.pumpAndSettle();
      expect(find.text('Expiration'), findsOneWidget);
    });

    testWidgets('masks dollar values when showBalances is false',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpreadPayoffChartWidget(
              curve: sampleCurve(),
              showBalances: false,
            ),
          ),
        ),
      );

      final semantics =
          tester.getSemantics(find.byType(SpreadPayoffChartWidget));
      expect(semantics.label, contains('Max profit ••••'));
      expect(semantics.label, contains('max loss ••••'));
      expect(semantics.label, isNot(contains('+\$200')));
    });

    testWidgets('renders without overflow on narrow 320px viewport',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(12),
              child: SpreadPayoffChartWidget(
                curve: sampleCurve(),
                simulatedSpot: 105,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
