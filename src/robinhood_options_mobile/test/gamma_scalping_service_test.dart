import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/gamma_scalping_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/gamma_scalp_ledger_card.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

void main() {
  group('GammaScalpingService', () {
    test('recommends selling shares when positive delta breaches threshold',
        () {
      final eval = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(
          deltaRebalanceThreshold: 25,
          targetNeutralBand: 5,
        ),
        symbol: 'SPY',
        currentNetDelta: 32.0,
        spotPrice: 550.0,
      );

      expect(eval.action, GammaScalpAction.sellShares);
      expect(eval.sharesToTrade, 27); // ceil(32 - 5)
      expect(eval.projectedNetDelta, closeTo(5.0, 0.01));
    });

    test('recommends buying shares when negative delta breaches threshold', () {
      final eval = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(
          deltaRebalanceThreshold: 25,
          targetNeutralBand: 5,
        ),
        symbol: 'QQQ',
        currentNetDelta: -30.5,
      );

      expect(eval.action, GammaScalpAction.buyShares);
      expect(eval.sharesToTrade, 26); // ceil(30.5 - 5)
      expect(eval.projectedNetDelta, closeTo(-4.5, 0.01));
    });

    test('holds neutral inside tolerance band', () {
      final eval = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(deltaRebalanceThreshold: 25),
        symbol: 'SPY',
        currentNetDelta: 12.0,
      );

      expect(eval.action, GammaScalpAction.hold);
      expect(eval.sharesToTrade, 0);
    });

    test('blocks live rebalance when circuit breaker or PDT limit active', () {
      final cbBlocked = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(isPaperMode: false),
        symbol: 'SPY',
        currentNetDelta: 40.0,
        isCircuitBreakerLocked: true,
      );
      expect(cbBlocked.action, GammaScalpAction.blocked);
      expect(cbBlocked.blockReason, contains('Circuit Breaker'));

      final paperBypass = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(isPaperMode: true),
        symbol: 'SPY',
        currentNetDelta: 40.0,
        isCircuitBreakerLocked: true,
      );
      expect(paperBypass.action, GammaScalpAction.sellShares);

      final pdtBlocked = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(
          isPaperMode: false,
          enforcePdtGuard: true,
        ),
        symbol: 'SPY',
        currentNetDelta: 40.0,
        rollingDayTrades5d: 3,
      );
      expect(pdtBlocked.action, GammaScalpAction.blocked);
      expect(pdtBlocked.blockReason, contains('PDT'));
    });

    test('aggregates cumulative scalp P&L vs theta decay and handles NaN', () {
      final ledger = [
        GammaScalpLedgerEntry(
          timestamp: DateTime(2026, 12, 25, 10, 0),
          symbol: 'SPY',
          side: GammaScalpAction.sellShares,
          shares: 20,
          fillPrice: 550,
          realizedScalpPnl: 180.0,
          thetaDecayOffset: 50.0,
        ),
        GammaScalpLedgerEntry(
          timestamp: DateTime(2026, 12, 25, 14, 0),
          symbol: 'SPY',
          side: GammaScalpAction.buyShares,
          shares: 20,
          fillPrice: 547,
          realizedScalpPnl: 60.0,
          thetaDecayOffset: 40.0,
        ),
      ];

      final eval = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(
          deltaRebalanceThreshold: double.nan,
          targetNeutralBand: double.infinity,
        ),
        symbol: 'SPY',
        currentNetDelta: 10.0,
        ledger: ledger,
        roundTripsToday: 1,
      );

      expect(eval.cumulativeScalpPnl, closeTo(240.0, 0.01));
      expect(eval.cumulativeThetaDecay, closeTo(90.0, 0.01));
      expect(eval.netVolatilityCarry, closeTo(150.0, 0.01));
      expect(eval.rebalanceThreshold, 25.0);
    });

    test('serializes ledger entries and counts today round trips', () {
      final now = DateTime.utc(2026, 12, 25, 16, 0);
      final entry = GammaScalpLedgerEntry(
        timestamp: now,
        symbol: 'SPY',
        side: GammaScalpAction.sellShares,
        shares: 25,
        fillPrice: 540.0,
        realizedScalpPnl: 95.0,
        thetaDecayOffset: 30.0,
      );
      final roundTrip = GammaScalpLedgerEntry.fromJson(entry.toJson());
      expect(roundTrip.symbol, 'SPY');
      expect(roundTrip.side, GammaScalpAction.sellShares);
      expect(roundTrip.shares, 25);
      expect(roundTrip.realizedScalpPnl, 95.0);

      final yesterday = GammaScalpLedgerEntry(
        timestamp: now.subtract(const Duration(days: 1)),
        symbol: 'SPY',
        side: GammaScalpAction.buyShares,
        shares: 25,
        fillPrice: 538.0,
        realizedScalpPnl: 50.0,
        thetaDecayOffset: 20.0,
      );
      expect(
        GammaScalpingService.countRoundTripsToday(
          [yesterday, roundTrip],
          now: now,
        ),
        1,
      );
    });
  });

  group('GammaScalpLedgerCard Widget', () {
    Widget wrap({
      required AccountStore store,
      required GammaScalpEvaluation evaluation,
    }) {
      return ChangeNotifierProvider<AccountStore>.value(
        value: store,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: GammaScalpLedgerCard(evaluation: evaluation),
            ),
          ),
        ),
      );
    }

    testWidgets('renders Scalp SELL state and ledger metrics', (tester) async {
      final eval = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(),
        symbol: 'SPY',
        currentNetDelta: 35.0,
        spotPrice: 550.0,
        ledger: [
          GammaScalpLedgerEntry(
            timestamp: DateTime(2026, 12, 25, 10, 0),
            symbol: 'SPY',
            side: GammaScalpAction.sellShares,
            shares: 30,
            fillPrice: 550,
            realizedScalpPnl: 120.0,
            thetaDecayOffset: 45.0,
          ),
        ],
      );

      await tester.pumpWidget(wrap(store: AccountStore(), evaluation: eval));
      await tester.pumpAndSettle();

      expect(find.text('Gamma Scalp Ledger'), findsOneWidget);
      expect(find.text('Scalp SELL'), findsOneWidget);
      expect(find.text('+\$120.00'), findsWidgets);
    });

    testWidgets('masks dollar values when AccountStore.showBalances is false',
        (tester) async {
      final eval = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(),
        symbol: 'SPY',
        currentNetDelta: 35.0,
        ledger: [
          GammaScalpLedgerEntry(
            timestamp: DateTime(2026, 12, 25, 10, 0),
            symbol: 'SPY',
            side: GammaScalpAction.sellShares,
            shares: 30,
            fillPrice: 550,
            realizedScalpPnl: 120.0,
            thetaDecayOffset: 45.0,
          ),
        ],
      );

      await tester.pumpWidget(
        wrap(store: _MaskedAccountStore(), evaluation: eval),
      );
      await tester.pumpAndSettle();

      expect(find.text(r'$••••'), findsWidgets);
      expect(find.text('+\$120.00'), findsNothing);
    });

    testWidgets('renders cleanly at 320px narrow viewport without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final eval = GammaScalpingService.evaluate(
        config: const GammaScalpConfig(),
        symbol: 'SPY',
        currentNetDelta: 35.0,
      );

      await tester.pumpWidget(wrap(store: AccountStore(), evaluation: eval));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
