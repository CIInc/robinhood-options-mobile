import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/services/options_yield_harvesting_service.dart';
import 'package:robinhood_options_mobile/widgets/agentic_trading_performance_widget.dart';

OptionInstrument _makeOption({
  required String symbol,
  required String type,
  required double strike,
  required DateTime exp,
  required double delta,
  required double bid,
}) {
  final opt = OptionInstrument.fromJson({
    'chain_id': 'C1',
    'chain_symbol': symbol,
    'id': '$symbol-$type-$strike',
    'issue_date': '2026-01-01',
    'min_ticks': {'above_tick': 0.05, 'below_tick': 0.01, 'cutoff_price': 3.0},
    'rhs_tradability': 'tradable',
    'state': 'active',
    'strike_price': strike.toStringAsFixed(2),
    'tradability': 'tradable',
    'type': type,
    'url': 'https://api.robinhood.com/options/instruments/$symbol-$strike/',
    'expiration_date': exp.toIso8601String().split('T').first,
    'long_strategy_code': 'L',
    'short_strategy_code': 'S',
  });
  opt.optionMarketData = OptionMarketData.fromJson({
    'adjusted_mark_price': bid.toStringAsFixed(2),
    'ask_price': (bid + 0.05).toStringAsFixed(2),
    'ask_size': 10,
    'bid_price': bid.toStringAsFixed(2),
    'bid_size': 10,
    'break_even_price': strike.toStringAsFixed(2),
    'instrument': opt.url,
    'instrument_id': opt.id,
    'mark_price': bid.toStringAsFixed(2),
    'open_interest': 500,
    'volume': 120,
    'symbol': symbol,
    'occ_symbol': '$symbol  270115C00100000',
    'delta': delta.toStringAsFixed(3),
    'gamma': '0.02',
    'implied_volatility': '0.32',
    'theta': '-0.04',
    'vega': '0.12',
  });
  return opt;
}

InstrumentPosition _makeEquityPos(String symbol, double qty) {
  return InstrumentPosition.fromJson({
    'url': 'https://api.robinhood.com/positions/1/',
    'instrument': 'https://api.robinhood.com/instruments/1/',
    'account': 'https://api.robinhood.com/accounts/1/',
    'account_number': '123456',
    'average_buy_price': '100.00',
    'pending_average_buy_price': '100.00',
    'quantity': qty.toString(),
    'intraday_average_buy_price': '100.00',
    'intraday_quantity': '0',
    'shares_available_for_exercise': qty.toString(),
    'shares_held_for_buys': '0',
    'shares_held_for_sells': '0',
    'shares_held_for_stock_grants': '0',
    'shares_held_for_options_collateral': '0',
    'shares_held_for_options_events': '0',
    'shares_pending_from_options_events': '0',
    'shares_available_for_closing_short_position': '0',
    'avg_cost_affected': false,
  })
    ..instrumentObj = Instrument.forSymbol(symbol);
}

OptionAggregatePosition _makeShortOptionPos(
  String symbol,
  OptionInstrument inst,
  double contracts,
) {
  return OptionAggregatePosition.fromJson({
    'id': 'AGG-$symbol',
    'chain': 'CHAIN-$symbol',
    'account': 'https://api.robinhood.com/accounts/1/',
    'symbol': symbol,
    'strategy': 'short_${inst.type}',
    'strategy_code': 'STRAT-$symbol',
    'average_open_price': '2.00',
    'legs': [
      {
        'id': 'LEG-1',
        'option': inst.url,
        'position': '1',
        'position_type': 'short',
        'ratio_quantity': 1,
        'option_type': inst.type,
        'strike_price': (inst.strikePrice ?? 0).toStringAsFixed(2),
        'expiration_date':
            inst.expirationDate?.toIso8601String().split('T').first,
      }
    ],
    'quantity': contracts.toString(),
    'intraday_quantity': '0',
    'direction': 'credit',
    'intraday_direction': 'credit',
    'trade_value_multiplier': '100',
  })
    ..optionInstrument = inst;
}

void main() {
  final now = DateTime(2026, 12, 17);

  group('OptionsYieldHarvestingService', () {
    test('blocks naked calls & double-encumbered shares; flags ex-div risk',
        () {
      final pos100 = _makeEquityPos('AAPL', 100);
      final exp30 = now.add(const Duration(days: 30));
      final existingCall = _makeShortOptionPos(
        'AAPL',
        _makeOption(
          symbol: 'AAPL',
          type: 'call',
          strike: 250,
          exp: exp30,
          delta: 0.25,
          bid: 2.5,
        ),
        1,
      );

      // 0 shares -> blocked
      final naked = OptionsYieldHarvestingService.validateYieldOrder(
        symbol: 'AAPL',
        strategy: YieldStrategyType.coveredCall,
        contracts: 1,
        strike: 250,
        equityPositions: const [],
        existingOptionPositions: const [],
        availableCash: 50000,
        now: now,
      );
      expect(naked.approved, isFalse);
      expect(naked.reason, contains('Naked call blocked'));

      // 100 shares already encumbered by 1 short call -> blocked
      final doubleCall = OptionsYieldHarvestingService.validateYieldOrder(
        symbol: 'AAPL',
        strategy: YieldStrategyType.coveredCall,
        contracts: 1,
        strike: 255,
        equityPositions: [pos100],
        existingOptionPositions: [existingCall],
        availableCash: 50000,
        now: now,
      );
      expect(doubleCall.approved, isFalse);

      // 100 uncovered shares + ex-dividend risk -> approved with flag
      final validExDiv = OptionsYieldHarvestingService.validateYieldOrder(
        symbol: 'AAPL',
        strategy: YieldStrategyType.coveredCall,
        contracts: 1,
        strike: 250,
        equityPositions: [pos100],
        existingOptionPositions: const [],
        availableCash: 50000,
        expirationDate: exp30,
        exDividendDate: now.add(const Duration(days: 10)),
        upcomingDividendAmount: 1.0,
        optionExtrinsicValue: 0.80,
        now: now,
      );
      expect(validExDiv.approved, isTrue);
      expect(validExDiv.hasExDividendRisk, isTrue);
    });

    test('enforces 100% cash collateral for Cash-Secured Puts', () {
      final lowCash = OptionsYieldHarvestingService.validateYieldOrder(
        symbol: 'NVDA',
        strategy: YieldStrategyType.cashSecuredPut,
        contracts: 1,
        strike: 130,
        equityPositions: const [],
        existingOptionPositions: const [],
        availableCash: 10000,
        now: now,
      );
      expect(lowCash.approved, isFalse);
      expect(lowCash.requiredCash, 13000);

      final fullCash = OptionsYieldHarvestingService.validateYieldOrder(
        symbol: 'NVDA',
        strategy: YieldStrategyType.cashSecuredPut,
        contracts: 1,
        strike: 130,
        equityPositions: const [],
        existingOptionPositions: const [],
        availableCash: 13500,
        now: now,
      );
      expect(fullCash.approved, isTrue);
    });

    test('scans Covered Calls (overbought) and CSPs (support/pivot)', () {
      final exp30 = now.add(const Duration(days: 30));
      final call25 = _makeOption(
        symbol: 'AAPL',
        type: 'call',
        strike: 220,
        exp: exp30,
        delta: 0.25,
        bid: 3.20,
      );
      final callHighDelta = _makeOption(
        symbol: 'AAPL',
        type: 'call',
        strike: 205,
        exp: exp30,
        delta: 0.52,
        bid: 7.00,
      );

      // Not overbought -> empty
      expect(
        OptionsYieldHarvestingService.scanCoveredCallCandidates(
          symbol: 'AAPL',
          spotPrice: 200,
          optionChain: [call25, callHighDelta],
          equityPositions: [_makeEquityPos('AAPL', 200)],
          existingOptionPositions: const [],
          rsi: 55,
          now: now,
        ),
        isEmpty,
      );

      // RSI > 70 -> picks Δ0.25 30DTE call, ignores Δ0.52
      final cc = OptionsYieldHarvestingService.scanCoveredCallCandidates(
        symbol: 'AAPL',
        spotPrice: 200,
        optionChain: [call25, callHighDelta],
        equityPositions: [_makeEquityPos('AAPL', 200)],
        existingOptionPositions: const [],
        rsi: 74,
        now: now,
      );
      expect(cc.length, 1);
      expect(cc.first.contracts, 2);
      expect(cc.first.strike, 220);
      expect(cc.first.annualizedYieldPercent, greaterThan(12.0));

      // CSP at support level $185
      final putSupport = _makeOption(
        symbol: 'AAPL',
        type: 'put',
        strike: 185,
        exp: exp30,
        delta: -0.24,
        bid: 2.80,
      );
      final csp = OptionsYieldHarvestingService.scanCashSecuredPutCandidates(
        symbol: 'AAPL',
        spotPrice: 200,
        supportOrPivotPrice: 186,
        availableCash: 25000,
        optionChain: [putSupport],
        now: now,
      );
      expect(csp.length, 1);
      expect(csp.first.strategy, YieldStrategyType.cashSecuredPut);
      expect(csp.first.strike, 185);
    });

    test('triggers defensive roll when |delta| >= 0.50 or DTE <= 7', () {
      final testedCall = _makeShortOptionPos(
        'NVDA',
        _makeOption(
          symbol: 'NVDA',
          type: 'call',
          strike: 140,
          exp: now.add(const Duration(days: 5)),
          delta: 0.56,
          bid: 4.5,
        ),
        1,
      );
      final triggers =
          OptionsYieldHarvestingService.evaluateDefensiveRollTriggers(
        optionPositions: [testedCall],
        now: now,
      );
      expect(triggers.length, 1);
      expect(triggers.first.requiresRoll, isTrue);
      expect(triggers.first.reason, contains('|Δ|'));
      expect(triggers.first.reason, contains('DTE'));
    });

    test('AgenticTradingConfig serializes yield harvesting fields', () {
      final cfg = AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        coveredCallHarvestingEnabled: true,
        cashSecuredPutHarvestingEnabled: true,
        yieldTargetDeltaMin: 0.18,
        yieldTargetDeltaMax: 0.28,
        yieldMinDte: 21,
        yieldMaxDte: 45,
        yieldMinAnnualizedPercent: 15.0,
        yieldAutoRollEnabled: true,
      );
      final roundTrip = AgenticTradingConfig.fromJson(cfg.toJson());
      expect(roundTrip.coveredCallHarvestingEnabled, isTrue);
      expect(roundTrip.cashSecuredPutHarvestingEnabled, isTrue);
      expect(roundTrip.yieldTargetDeltaMin, 0.18);
      expect(roundTrip.yieldTargetDeltaMax, 0.28);
      expect(roundTrip.yieldMinAnnualizedPercent, 15.0);
    });

    test('AgenticTradingProvider caches yield candidates and roll triggers',
        () async {
      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('users').doc('u1').set({});
      await provider.updateConfig(
        provider.config.copyWith(
          coveredCallHarvestingEnabled: true,
          cashSecuredPutHarvestingEnabled: true,
          yieldMinAnnualizedPercent: 12.0,
        ),
        firestore.collection('users').doc('u1'),
      );
      final exp30 = now.add(const Duration(days: 30));
      final call25 = _makeOption(
        symbol: 'AAPL',
        type: 'call',
        strike: 220,
        exp: exp30,
        delta: 0.25,
        bid: 3.20,
      );
      final testedCall = _makeShortOptionPos(
        'NVDA',
        _makeOption(
          symbol: 'NVDA',
          type: 'call',
          strike: 140,
          exp: now.add(const Duration(days: 5)),
          delta: 0.56,
          bid: 4.5,
        ),
        1,
      );

      final result = await provider.evaluateYieldHarvestingOpportunities(
        equityPositions: [_makeEquityPos('AAPL', 100)],
        optionPositions: [testedCall],
        availableCash: 50000,
        optionChainsBySymbol: {
          'AAPL': [call25],
        },
        spotPricesBySymbol: {'AAPL': 200},
        rsiBySymbol: {'AAPL': 74},
        now: now,
      );

      expect(result.candidates.length, 1);
      expect(provider.yieldCandidates.length, 1);
      expect(provider.yieldCandidates.first.symbol, 'AAPL');
      expect(provider.yieldDefenseTriggers.length, 1);
      expect(provider.yieldDefenseTriggers.first.requiresRoll, isTrue);
      expect(provider.lastYieldEvaluationAt, now);
    });
  });

  group('AgenticTradingPerformanceWidget Yield Card', () {
    testWidgets('renders Options Yield Harvesting status card', (tester) async {
      final posStore = InstrumentPositionStore()
        ..addOrUpdate(_makeEquityPos('NVDA', 100));
      final optStore = OptionPositionStore();
      final accountStore = AccountStore();
      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountStore),
            ChangeNotifierProvider.value(value: posStore),
            ChangeNotifierProvider.value(value: optStore),
            ChangeNotifierProvider.value(value: provider),
          ],
          child: const MaterialApp(
            home: AgenticTradingPerformanceWidget(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Options Yield Harvesting'), findsOneWidget);
      expect(find.textContaining('Covered Calls:'), findsOneWidget);
      expect(find.textContaining('100+ Share Lots: NVDA'), findsOneWidget);
      expect(find.text('Scan Yield'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'supports Paper Mode inventory, Scan Yield sheet, and Roll Playbook',
        (tester) async {
      final posStore = InstrumentPositionStore();
      final optStore = OptionPositionStore();
      final accountStore = AccountStore();
      final testedCall = _makeShortOptionPos(
        'AAPL',
        _makeOption(
          symbol: 'AAPL',
          type: 'call',
          strike: 225,
          exp: DateTime.now().add(const Duration(days: 4)),
          delta: 0.62,
          bid: 5.0,
        ),
        1,
      );
      final paperStore = _FakePaperTradingStore(
        positions: [_makeEquityPos('AAPL', 100)],
        optionPositions: [testedCall],
        cashBalance: 25000,
      );
      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());
      final firestore = FakeFirebaseFirestore();
      await firestore.collection('users').doc('u1').set({});
      await provider.updateConfig(
        provider.config.copyWith(
          paperTradingMode: true,
          coveredCallHarvestingEnabled: true,
        ),
        firestore.collection('users').doc('u1'),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountStore),
            ChangeNotifierProvider.value(value: posStore),
            ChangeNotifierProvider.value(value: optStore),
            ChangeNotifierProvider<PaperTradingStore>.value(value: paperStore),
            ChangeNotifierProvider.value(value: provider),
          ],
          child: const MaterialApp(
            home: AgenticTradingPerformanceWidget(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paper Mode'), findsOneWidget);
      expect(find.textContaining('100+ Share Lots: AAPL'), findsOneWidget);
      expect(find.textContaining('1 roll alert'), findsOneWidget);

      await tester.tap(find.text('Scan Yield'));
      await tester.pumpAndSettle();
      expect(find.text('Yield Harvesting Scan'), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('AAPL · |Δ|'));
      await tester.pumpAndSettle();
      expect(find.text('AAPL Defensive Roll Playbook'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeAnalytics extends Fake implements FirebaseAnalytics {
  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
    List<AnalyticsEventItem>? items,
    AnalyticsCallOptions? callOptions,
  }) async {}
}

class _FakePaperTradingStore extends Fake
    with ChangeNotifier
    implements PaperTradingStore {
  @override
  final List<InstrumentPosition> positions;
  @override
  final List<OptionAggregatePosition> optionPositions;
  @override
  final double cashBalance;

  _FakePaperTradingStore({
    required this.positions,
    required this.optionPositions,
    required this.cashBalance,
  });
}
