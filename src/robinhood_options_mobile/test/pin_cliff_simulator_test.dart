import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/pin_cliff_simulator_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_alert_service.dart';
import 'package:robinhood_options_mobile/widgets/option_defense_playbook_widget.dart';

OptionLeg _leg({
  required String id,
  required String optionType,
  required String positionType,
  required double strike,
  required DateTime exp,
}) {
  return OptionLeg(
    id,
    null,
    positionType,
    'https://api.robinhood.com/options/instruments/$id/',
    null,
    1,
    positionType == 'short' ? 'sell' : 'buy',
    exp,
    strike,
    optionType,
    const [],
  );
}

OptionAggregatePosition _spread({
  required String symbol,
  required String strategy,
  required List<OptionLeg> legs,
  double qty = 2,
}) {
  return OptionAggregatePosition(
    'pos-$symbol',
    'chain-1',
    'acct-1',
    symbol,
    strategy,
    1.25,
    legs,
    qty,
    1.25,
    qty,
    'credit',
    'credit',
    100.0,
    DateTime(2026, 12, 1),
    DateTime(2026, 12, 17),
    strategy,
  );
}

Instrument _makeInstrument(String symbol, double price) {
  final inst = Instrument.fromJson({
    'id': 'inst-$symbol',
    'url': 'https://api.robinhood.com/instruments/$symbol/',
    'quote': 'https://api.robinhood.com/quotes/$symbol/',
    'fundamentals': 'https://api.robinhood.com/fundamentals/$symbol/',
    'splits': '',
    'state': 'active',
    'market': 'XNAS',
    'simple_name': symbol,
    'name': symbol,
    'tradeable': true,
    'tradability': 'tradable',
    'symbol': symbol,
    'bloomberg_unique': '',
    'margin_initial_ratio': '0.5',
    'maintenance_ratio': '0.25',
    'country': 'US',
    'day_trade_ratio': '0.25',
    'list_date': '2020-01-01',
    'min_tick_size': null,
    'type': 'stock',
    'tradable_chain_id': 'chain-1',
    'rhs_tradability': 'tradable',
    'fractional_tradability': 'tradable',
    'default_collar_fraction': '0.05',
  });
  inst.quoteObj = Quote(
    lastTradePrice: price,
    adjustedPreviousClose: price,
    previousClose: price,
    askSize: 10,
    bidSize: 10,
    lastTradePriceSource: 'consolidated',
    symbol: symbol,
    tradingHalted: false,
    hasTraded: true,
    lastExtendedHoursTradePrice: price,
    previousCloseDate: DateTime(2026, 12, 16),
    updatedAt: DateTime(2026, 12, 17),
    instrument: inst.url,
    instrumentId: inst.id,
  );
  return inst;
}

OptionInstrument _makeOptionInst(String symbol, double strike, DateTime exp) {
  return OptionInstrument.fromJson({
    'chain_id': 'chain-1',
    'chain_symbol': symbol,
    'id': '$symbol-$strike',
    'issue_date': '2026-01-01',
    'min_ticks': {'above_tick': 0.05, 'below_tick': 0.01, 'cutoff_price': 3.0},
    'rhs_tradability': 'tradable',
    'state': 'active',
    'strike_price': strike.toStringAsFixed(2),
    'tradability': 'tradable',
    'type': 'put',
    'url': 'https://api.robinhood.com/options/instruments/$symbol/',
    'expiration_date': exp.toIso8601String().split('T').first,
  });
}

void main() {
  final now = DateTime(2026, 12, 17, 14, 0);
  final exp2d = now.add(const Duration(days: 2));

  group('PinCliffSimulatorService', () {
    test('detects put credit spread pin-cliff zone & Reg-T margin jump', () {
      final pos = _spread(
        symbol: 'SPY',
        strategy: 'short_put_vertical',
        legs: [
          _leg(
            id: 'l1',
            optionType: 'put',
            positionType: 'short',
            strike: 600,
            exp: exp2d,
          ),
          _leg(
            id: 'l2',
            optionType: 'put',
            positionType: 'long',
            strike: 595,
            exp: exp2d,
          ),
        ],
        qty: 2,
      );

      final sim = PinCliffSimulatorService.analyzePosition(
        position: pos,
        spotPrice: 598.0,
        availableBuyingPower: 15000.0,
        atr: 4.0,
        now: now,
      );

      expect(sim, isNotNull);
      expect(sim!.isSpotInPinCliff, isTrue);
      expect(sim.distanceToPinPct, 0.0);
      expect(sim.currentScenario.projectedUnhedgedShares, 200);
      expect(sim.currentScenario.projectedShareNotional, 120000.0);
      // 25% of $120,000 = $30,000 Reg-T vs $1,000 spread max loss -> +$29,000 jump
      expect(sim.currentScenario.regTMaintenanceMargin, 30000.0);
      expect(sim.currentScenario.marginJump, 29000.0);
      expect(sim.currentScenario.buyingPowerDeficit, 15000.0);
    });

    test('detects both zones on Iron Condor and picks nearest zone', () {
      final ic = _spread(
        symbol: 'QQQ',
        strategy: 'iron_condor',
        legs: [
          _leg(
              id: 'p1',
              optionType: 'put',
              positionType: 'short',
              strike: 500,
              exp: exp2d),
          _leg(
              id: 'p2',
              optionType: 'put',
              positionType: 'long',
              strike: 495,
              exp: exp2d),
          _leg(
              id: 'c1',
              optionType: 'call',
              positionType: 'short',
              strike: 520,
              exp: exp2d),
          _leg(
              id: 'c2',
              optionType: 'call',
              positionType: 'long',
              strike: 525,
              exp: exp2d),
        ],
        qty: 1,
      );

      final sim = PinCliffSimulatorService.analyzePosition(
        position: ic,
        spotPrice: 522.0,
        atr: 5.0,
        now: now,
      );
      expect(sim, isNotNull);
      expect(sim!.zones.length, 2);
      expect(sim.isSpotInPinCliff, isTrue);
      expect(sim.primaryZone.optionType, 'call');
      expect(sim.currentScenario.projectedUnhedgedShares, -100);
    });

    test('PortfolioAlertService emits masked multi-leg Pin-Cliff alert', () {
      final pos = _spread(
        symbol: 'AAPL',
        strategy: 'short_put_vertical',
        legs: [
          _leg(
              id: 's1',
              optionType: 'put',
              positionType: 'short',
              strike: 230,
              exp: exp2d),
          _leg(
              id: 's2',
              optionType: 'put',
              positionType: 'long',
              strike: 225,
              exp: exp2d),
        ],
        qty: 1,
      );

      final maskedAlert = PortfolioAlertService.evaluateMultiLegPinCliffAlert(
        pos,
        now,
        spotPriceOverride: 228.0,
        showBalances: false,
      );
      expect(maskedAlert, isNotNull);
      expect(maskedAlert!.title, contains('AAPL Multi-Leg Pin-Cliff'));
      expect(maskedAlert.detail, contains('••••'));
    });

    test('supports calendar/diagonal residual wings & 0DTE 5:30 PM ET cutoff',
        () {
      final expToday = DateTime(2026, 12, 17, 16, 0);
      final expNextWeek = now.add(const Duration(days: 7));
      final cal = _spread(
        symbol: 'SPY',
        strategy: 'calendar_call_spread',
        legs: [
          _leg(
              id: 's1',
              optionType: 'call',
              positionType: 'short',
              strike: 600,
              exp: expToday),
          _leg(
              id: 'l1',
              optionType: 'call',
              positionType: 'long',
              strike: 600,
              exp: expNextWeek),
        ],
        qty: 1,
      );

      final sim = PinCliffSimulatorService.analyzePosition(
        position: cal,
        spotPrice: 599.0,
        now: now,
      );
      expect(sim, isNotNull);
      expect(sim!.dte, 0);
      expect(sim.primaryZone.isCalendarOrDiagonal, isTrue);
      expect(sim.primaryZone.residualWingDte, 6);
      final cutoff = sim.timeUntilExerciseCutoff(
        now: DateTime.utc(2026, 12, 17, 20, 30),
      );
      expect(cutoff, const Duration(hours: 2));
    });
  });

  group('OptionDefensePlaybookWidget Pin-Cliff Simulator UI', () {
    testWidgets(
        'renders Pin-Cliff card, masks balances, blocks aggregate view, fits 320px',
        (tester) async {
      final upcomingExp = DateTime.now().add(const Duration(days: 2));
      final pos = _spread(
        symbol: 'SPY',
        strategy: 'short_put_vertical',
        legs: [
          _leg(
              id: 'l1',
              optionType: 'put',
              positionType: 'short',
              strike: 600,
              exp: upcomingExp),
          _leg(
              id: 'l2',
              optionType: 'put',
              positionType: 'long',
              strike: 595,
              exp: upcomingExp),
        ],
        qty: 1,
      );
      final inst = _makeInstrument('SPY', 598.0);
      final optInst = _makeOptionInst('SPY', 600.0, upcomingExp);
      final accountStore = AccountStore()..toggleShowBalances();
      final analytics = _FakeAnalytics();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountStore),
          ],
          child: MaterialApp(
            home: SizedBox(
              width: 320,
              child: OptionDefensePlaybookWidget(
                user: BrokerageUser(
                  BrokerageSource.demo,
                  'demo',
                  null,
                  null,
                ),
                service: _FakeService(),
                instrument: inst,
                optionPosition: pos,
                optionInstrument: optInst,
                analytics: analytics,
                observer: _FakeObserver(analytics: analytics),
                generativeService: _FakeGenerativeService(),
                appUser: null,
                userDocRef: null,
                availableBuyingPower: 5000.0,
                disableNavigation: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pin-Cliff & Weekend Margin Simulator'), findsOneWidget);
      expect(find.textContaining('••••'), findsWidgets);

      await tester.ensureVisible(find.text('Close Spread'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Close Spread'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('disabled in aggregate multi-account view'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logScreenView({
    String? screenClass,
    String? screenName,
    Map<String, Object>? parameters,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class _FakeObserver extends Fake implements FirebaseAnalyticsObserver {
  @override
  final FirebaseAnalytics analytics;
  _FakeObserver({required this.analytics});
}

class _FakeService extends Fake implements IBrokerageService {}

class _FakeGenerativeService extends Fake implements GenerativeService {}
