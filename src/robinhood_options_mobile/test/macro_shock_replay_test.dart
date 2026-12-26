import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/macro_shock_replay_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/macro_shock_replay_card.dart';

class _MaskedAccountStore extends AccountStore {
  @override
  bool get showBalances => false;
}

Quote _makeQuote(String symbol, double price) {
  return Quote.fromJson({
    'symbol': symbol,
    'last_trade_price': price.toString(),
    'ask_price': price.toString(),
    'bid_price': price.toString(),
    'ask_size': 100,
    'bid_size': 100,
    'trading_halted': 'false',
    'has_traded': 'true',
    'last_trade_price_source': 'consolidated',
    'instrument': 'https://api.robinhood.com/instruments/$symbol/',
    'instrument_id': symbol,
  });
}

InstrumentPosition _makeStockPosition({
  required String symbol,
  required double quantity,
  required double price,
}) {
  final pos = InstrumentPosition.fromJson({
    'url': 'https://api.robinhood.com/positions/$symbol/',
    'instrument': 'https://api.robinhood.com/instruments/$symbol/',
    'account': 'acc_1',
    'account_number': 'acc_1',
    'average_buy_price': price.toString(),
    'quantity': quantity.toString(),
    'avg_cost_affected': false,
  });
  pos.instrumentObj = Instrument.forSymbol(symbol)
    ..quoteObj = _makeQuote(symbol, price);
  return pos;
}

OptionAggregatePosition _makeOptionPosition({
  required String symbol,
  required String direction,
  required String optionType,
  required double strike,
  required double quantity,
  required double markPrice,
  double? delta,
  double? gamma,
  double? vega,
}) {
  final marketData = <String, dynamic>{
    'instrument': 'opt-$symbol',
    'instrument_id': 'opt-$symbol',
    'adjusted_mark_price': markPrice.toString(),
    'mark_price': markPrice.toString(),
    'bid_price': markPrice.toString(),
    'ask_price': markPrice.toString(),
    'last_trade_size': 1,
    'bid_size': 100,
    'ask_size': 100,
    'open_interest': 1000,
    'volume': 100,
    'symbol': symbol,
    'occ_symbol': '${symbol}270115C00000000',
    if (delta != null) 'delta': delta.toString(),
    if (gamma != null) 'gamma': gamma.toString(),
    if (vega != null) 'vega': vega.toString(),
  };

  final optionInstrument = OptionInstrument.fromJson({
    'id': 'opt-$symbol',
    'chain_id': 'c-$symbol',
    'symbol': symbol,
    'url': '',
    'expiration_date': '2027-01-15',
    'strike_price': strike.toString(),
    'type': optionType,
    'chain_symbol': symbol,
    'min_ticks': <String, dynamic>{},
    'rhs_tradability': 'tradable',
    'state': 'active',
    'tradability': 'tradable',
    'long_strategy_code': 'buy',
    'short_strategy_code': 'sell',
    'option_market_data': marketData,
  });

  final pos = OptionAggregatePosition(
    'pos-$symbol',
    'c-$symbol',
    'acc_1',
    symbol,
    'single',
    markPrice * 100,
    const [],
    quantity,
    null,
    null,
    direction,
    '',
    100.0,
    DateTime(2026, 1, 1),
    DateTime(2026, 1, 1),
    'single',
  );
  pos.optionInstrument = optionInstrument;
  return pos;
}

void main() {
  group('MacroShockReplayService', () {
    test('extractFuturesRoot normalizes CME contract codes', () {
      expect(MacroShockReplayService.extractFuturesRoot('/1OZJ27:XCEC'), '1OZ');
      expect(MacroShockReplayService.extractFuturesRoot('ESZ26'), 'ES');
      expect(MacroShockReplayService.extractFuturesRoot('/CLM27:XNYM'), 'CL');
      expect(MacroShockReplayService.extractFuturesRoot('ZB'), 'ZB');
    });

    test('aggregates long/short equities, options with Greeks, and futures',
        () {
      final scenario = MacroShockReplayService.builtInScenarios.first;
      final equities = [
        _makeStockPosition(symbol: 'NVDA', quantity: 100, price: 100), // +10k
        _makeStockPosition(symbol: 'SPY', quantity: -20, price: 500), // -10k
      ];
      final options = [
        _makeOptionPosition(
          symbol: 'AAPL',
          direction: 'debit',
          optionType: 'call',
          strike: 200,
          quantity: 1,
          markPrice: 10,
          delta: 0.50,
          gamma: 0.02,
          vega: 0.15,
        ),
      ];
      final futures = [
        {
          'symbol': '/1OZJ27:XCEC',
          'notionalValue': '3000',
          'marginRequirement': '300',
          'side': 'long',
        },
        {
          'symbol': 'ESZ26',
          'notionalValue': '10000',
          'marginRequirement': '1000',
          'side': 'long',
        },
      ];

      final result = MacroShockReplayService.replay(
        scenario: scenario,
        equityPositions: equities,
        optionPositions: options,
        futuresPositions: futures,
      );

      expect(result.hasPositions, isTrue);
      expect(result.equityCount, 2);
      expect(result.optionCount, 1);
      expect(result.futuresCount, 2);
      // NVDA (-20% * 1.35 = -27%) => -2700; short SPY (-20%) => +2000; net -700
      expect(result.equityPnl, closeTo(-700.0, 0.01));
      // 1OZ (-5%) => -150; ES (-22%) => -2200; net -2350
      expect(result.futuresPnl, closeTo(-2350.0, 0.01));
      // AAPL long call: dS = 200 * (-0.27) = -54; gamma clamped to +27 -> 100 * (-27 + 27 + 1.8) = +180
      expect(result.optionPnl, closeTo(180.0, 0.01));
      expect(result.marginImpact, greaterThan(0));
      // Gross exposure = 10k + 10k + 1k + 3k + 10k = 34k
      expect(result.baselineGrossExposure, closeTo(34000.0, 0.01));

      final worst = result.worstHit(limit: 3);
      expect(worst.length, 3);
      expect(worst.first.shockPnl, lessThanOrEqualTo(worst[1].shockPnl));
    });

    test(
        'avoids double-negation for negative-qty short options and futures fallback',
        () {
      final scenario = MacroShockReplayService.builtInScenarios.first;
      final shortCall = _makeOptionPosition(
        symbol: 'SPY',
        direction: 'credit',
        optionType: 'call',
        strike: 500,
        quantity: -1,
        markPrice: 10,
        delta: 0.50,
        gamma: 0.0,
        vega: 0.0,
      );
      final resShort = MacroShockReplayService.replay(
        scenario: scenario,
        equityPositions: const [],
        optionPositions: [shortCall],
        futuresPositions: const [
          {
            'symbol': 'ESZ26',
            'notionalValue': '0',
            'quantity': '-2',
            'side': 'short',
          },
        ],
      );
      // Short call on SPY (-20% * 500 = -100 dS): short profits +5000
      expect(resShort.optionPnl, closeTo(5000.0, 0.01));
      // Short ESZ26 fallback notional = -2000; -22% shock profits +440
      expect(resShort.futuresPnl, closeTo(440.0, 0.01));
      expect(resShort.marginImpact, greaterThan(0));
    });

    test('long option contributes zero marginImpact', () {
      final scenario = MacroShockReplayService.builtInScenarios.first;
      final longCall = _makeOptionPosition(
        symbol: 'AAPL',
        direction: 'debit',
        optionType: 'call',
        strike: 200,
        quantity: 1,
        markPrice: 10,
        delta: 0.50,
      );
      final res = MacroShockReplayService.replay(
        scenario: scenario,
        equityPositions: const [],
        optionPositions: [longCall],
      );
      expect(res.marginImpact, 0.0);
    });

    test('handles options without Greeks and empty portfolio cleanly', () {
      final scenario = MacroShockReplayService.builtInScenarios[1];
      final emptyResult = MacroShockReplayService.replay(
        scenario: scenario,
        equityPositions: const [],
      );
      expect(emptyResult.hasPositions, isFalse);
      expect(emptyResult.totalShockPnl, 0.0);
      expect(emptyResult.worstHit(), isEmpty);

      final fallbackOption = _makeOptionPosition(
        symbol: 'MSFT',
        direction: 'debit',
        optionType: 'put',
        strike: 400,
        quantity: 2,
        markPrice: 5,
      );
      final optResult = MacroShockReplayService.replay(
        scenario: scenario,
        equityPositions: const [],
        optionPositions: [fallbackOption],
      );
      expect(optResult.optionCount, 1);
      expect(
          optResult.positionImpacts.first.methodNote, 'Heuristic (no Greeks)');
    });
  });

  group('MacroShockReplayCard Widget', () {
    Widget wrapWithStore({
      required AccountStore accountStore,
      required List<InstrumentPosition> positions,
      List<OptionAggregatePosition> optionPositions = const [],
      List<dynamic> futuresPositions = const [],
    }) {
      return ChangeNotifierProvider<AccountStore>.value(
        value: accountStore,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: MacroShockReplayCard(
                positions: positions,
                optionPositions: optionPositions,
                futuresPositions: futuresPositions,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('renders empty state and provenance note', (tester) async {
      final store = AccountStore();
      await tester.pumpWidget(
        wrapWithStore(accountStore: store, positions: const []),
      );
      await tester.pumpAndSettle();

      expect(find.text('Macro Shock Replay'), findsOneWidget);
      expect(
        find.text(
          'Historical replay requires priced equity, option, or futures positions.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('not a forecast or investment advice'),
        findsOneWidget,
      );
    });

    testWidgets('switches scenarios and updates projected P&L', (tester) async {
      final store = AccountStore();
      final positions = [
        _makeStockPosition(symbol: 'SPY', quantity: 100, price: 500),
      ];
      await tester.pumpWidget(
        wrapWithStore(accountStore: store, positions: positions),
      );
      await tester.pumpAndSettle();

      expect(find.text('2022 Rate-Hike Shock · Jan–Oct 2022'), findsOneWidget);
      expect(find.text('-\$10,000.00'), findsWidgets);

      await tester.tap(find.text('2020 Crash'));
      await tester.pumpAndSettle();

      expect(find.text('2020 Liquidity Shock · Feb–Mar 2020'), findsOneWidget);
      expect(find.text('-\$15,000.00'), findsWidgets);
    });

    testWidgets('masks dollar values when AccountStore.showBalances is false',
        (tester) async {
      final store = _MaskedAccountStore();
      final positions = [
        _makeStockPosition(symbol: 'SPY', quantity: 100, price: 500),
      ];
      await tester.pumpWidget(
        wrapWithStore(accountStore: store, positions: positions),
      );
      await tester.pumpAndSettle();

      expect(find.text(r'$••••'), findsWidgets);
      expect(find.text('-\$10,000.00'), findsNothing);
      expect(find.text('-20.0%'), findsWidgets);
    });

    testWidgets('renders cleanly at 320px narrow viewport without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final store = AccountStore();
      await tester.pumpWidget(
        wrapWithStore(
          accountStore: store,
          positions: [
            _makeStockPosition(symbol: 'AAPL', quantity: 10, price: 200),
          ],
          futuresPositions: const [
            {
              'symbol': '/1OZJ27:XCEC',
              'notionalValue': '3000',
              'marginRequirement': '300',
              'side': 'long',
            },
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Macro Shock Replay'), findsOneWidget);
      expect(find.text('Worst-Hit Positions'), findsOneWidget);
    });
  });
}
