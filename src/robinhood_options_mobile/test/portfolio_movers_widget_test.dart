import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/forex_quote.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_movers_widget.dart';

class _TestAccountStore extends AccountStore {
  final bool _visible;
  _TestAccountStore(this._visible);

  @override
  bool get showBalances => _visible;
}

InstrumentPosition _makeStock({
  required String symbol,
  required double qty,
  required double prevClose,
  required double lastPrice,
}) {
  final quote = Quote.fromJson({
    'ask_price': lastPrice.toString(),
    'ask_size': 1,
    'bid_price': lastPrice.toString(),
    'bid_size': 1,
    'last_trade_price': lastPrice.toString(),
    'last_extended_hours_trade_price': lastPrice.toString(),
    'previous_close': prevClose.toString(),
    'adjusted_previous_close': prevClose.toString(),
    'symbol': symbol,
    'trading_halted': false,
    'has_traded': true,
    'last_trade_price_source': 'test',
    'updated_at': '2026-12-26T00:00:00Z',
    'instrument': 'https://example.com/instruments/$symbol',
    'instrument_id': 'id-$symbol',
  });
  final instrument = Instrument.fromJson({
    'id': 'id-$symbol',
    'url': 'https://example.com/instruments/$symbol',
    'quote': 'https://example.com/quotes/$symbol',
    'fundamentals': 'https://example.com/fundamentals/$symbol',
    'splits': '',
    'state': 'active',
    'market': '',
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
    'min_tick_size': '0.01',
    'type': 'stock',
    'tradeable_chain_id': '',
    'rhs_tradability': 'tradable',
    'fractional_tradability': 'tradable',
    'default_collar_fraction': '0.05',
  })
    ..quoteObj = quote;
  return InstrumentPosition.fromJson({
    'url': 'https://example.com/positions/$symbol',
    'instrument': 'https://example.com/instruments/$symbol',
    'instrument_id': 'id-$symbol',
    'account': 'https://example.com/accounts/1',
    'account_number': '5DM12345',
    'average_buy_price': prevClose.toString(),
    'quantity': qty.toString(),
    'type': 'stock',
    'avg_cost_affected': false,
    'created_at': '2026-12-26T00:00:00Z',
    'updated_at': '2026-12-26T00:00:00Z',
  })
    ..instrumentObj = instrument;
}

OptionAggregatePosition _makeOption({
  required String symbol,
  required String direction,
  required double qty,
  required double prevClose,
  required double markPrice,
}) {
  final marketData = OptionMarketData.fromJson({
    'adjusted_mark_price': markPrice.toString(),
    'ask_price': markPrice.toString(),
    'ask_size': 1,
    'bid_price': markPrice.toString(),
    'bid_size': 1,
    'break_even_price': markPrice.toString(),
    'high_price': markPrice.toString(),
    'instrument': 'https://example.com/options/$symbol',
    'instrument_id': 'opt-$symbol',
    'last_trade_price': markPrice.toString(),
    'last_trade_size': 1,
    'low_price': markPrice.toString(),
    'mark_price': markPrice.toString(),
    'open_interest': 100,
    'previous_close_price': prevClose.toString(),
    'volume': 10,
    'symbol': symbol,
    'occ_symbol': '${symbol}270115C00200000',
    'chance_of_profit_long': '0.5',
    'chance_of_profit_short': '0.5',
    'delta': '0.5',
    'gamma': '0.1',
    'implied_volatility': '0.3',
    'rho': '0.01',
    'theta': '-0.05',
    'vega': '0.1',
    'high_fill_rate_buy_price': markPrice.toString(),
    'high_fill_rate_sell_price': markPrice.toString(),
    'low_fill_rate_buy_price': markPrice.toString(),
    'low_fill_rate_sell_price': markPrice.toString(),
  });
  final optionInstrument = OptionInstrument.fromJson({
    'chain_id': 'chain-$symbol',
    'chain_symbol': symbol,
    'expiration_date': '2027-01-15',
    'id': 'opt-$symbol',
    'min_ticks': {
      'above_tick': '0.05',
      'below_tick': '0.01',
      'cutoff_price': '3.00',
    },
    'rhs_tradability': 'tradable',
    'state': 'active',
    'strike_price': '200.0',
    'tradability': 'tradable',
    'type': 'call',
    'updated_at': '2026-12-26T00:00:00Z',
    'url': 'https://example.com/options/$symbol',
  })
    ..optionMarketData = marketData;
  return OptionAggregatePosition.fromJson({
    'id': 'agg-$symbol',
    'chain': 'https://example.com/chains/$symbol',
    'account': 'https://example.com/accounts/1',
    'symbol': symbol,
    'strategy': 'single',
    'strategy_code': 'single',
    'average_open_price': '100.0',
    'legs': const [],
    'quantity': qty.toString(),
    'intraday_average_open_price': '0.0',
    'intraday_quantity': '0.0',
    'direction': direction,
    'intraday_direction': direction,
    'trade_value_multiplier': '100.0',
    'created_at': '2026-12-26T00:00:00Z',
    'updated_at': '2026-12-26T00:00:00Z',
  })
    ..optionInstrument = optionInstrument;
}

ForexHolding _makeForex({
  required String code,
  required double qty,
  required double? openPrice,
  required double? markPrice,
  String type = 'cryptocurrency',
}) {
  final holding = ForexHolding.fromJson({
    'account_id': 'acct-1',
    'cost_bases': const [],
    'created_at': '2026-12-26T00:00:00Z',
    'currency': {
      'brand_color': '#F7931A',
      'code': code,
      'id': 'curr-$code',
      'increment': '0.00000001',
      'name': code,
      'type': type,
    },
    'currency_pair_id': 'pair-$code',
    'id': 'hold-$code',
    'quantity': qty.toString(),
    'quantity_available': qty.toString(),
    'quantity_held_for_buy': '0',
    'quantity_held_for_sell': '0',
    'updated_at': '2026-12-26T00:00:00Z',
  });
  if (markPrice != null || openPrice != null) {
    holding.quoteObj = ForexQuote.fromJson({
      'ask_price': (markPrice ?? 0).toString(),
      'bid_price': (markPrice ?? 0).toString(),
      'mark_price': markPrice?.toString(),
      'high_price': (markPrice ?? 0).toString(),
      'low_price': (markPrice ?? 0).toString(),
      'open_price': openPrice?.toString(),
      'symbol': '$code-USD',
      'id': 'pair-$code',
      'volume': '0',
    });
  }
  return holding;
}

void main() {
  Widget buildSubject({
    required List<InstrumentPosition> stocks,
    List<OptionAggregatePosition> options = const [],
    List<dynamic> futures = const [],
    List<ForexHolding> forexHoldings = const [],
    bool showBalances = true,
    void Function(PortfolioMover)? onMoverTap,
  }) {
    return ChangeNotifierProvider<AccountStore>.value(
      value: _TestAccountStore(showBalances),
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PortfolioMoversWidget(
              positions: stocks,
              optionPositions: options,
              futuresPositions: futures,
              forexHoldings: forexHoldings,
              onMoverTap: onMoverTap,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('includes short stocks, options, futures, and crypto with badges',
      (tester) async {
    PortfolioMover? tapped;
    final shortStock =
        _makeStock(symbol: 'TSLA', qty: -10, prevClose: 250, lastPrice: 240);
    final shortOption = _makeOption(
      symbol: 'NVDA',
      direction: 'credit',
      qty: 1,
      prevClose: 5.0,
      markPrice: 3.0,
    );
    final losingFuture = {
      'contractId': 'uuid-es',
      'contract': {'displaySymbol': 'ESZ26'},
      'quantity': 1,
      'previousClosePrice': 6000,
      'lastTradePrice': 5990,
      'multiplier': 50,
      'dayPnlCalc': -500,
    };
    final winningCrypto = _makeForex(
      code: 'BTC',
      qty: 0.1,
      openPrice: 90000,
      markPrice: 95000,
    );
    final unquotedCrypto = _makeForex(
      code: 'DOGE',
      qty: 100,
      openPrice: null,
      markPrice: null,
    );

    await tester.pumpWidget(
      buildSubject(
        stocks: [shortStock],
        options: [shortOption],
        futures: [losingFuture],
        forexHoldings: [winningCrypto, unquotedCrypto],
        onMoverTap: (mover) => tapped = mover,
      ),
    );

    expect(find.text('TSLA'), findsOneWidget);
    expect(find.text('NVDA'), findsOneWidget);
    expect(find.text('ESZ26'), findsOneWidget);
    expect(find.text('BTC'), findsOneWidget);
    expect(find.text('DOGE'), findsNothing);
    expect(find.text('OPT'), findsOneWidget);
    expect(find.text('FUT'), findsOneWidget);
    expect(find.text('CRYPTO'), findsOneWidget);

    await tester.tap(find.text('BTC'));
    expect(tapped?.assetType, PortfolioMoverAssetType.crypto);
    expect(tapped?.forexHolding?.currencyCode, 'BTC');

    await tester.tap(find.text('ESZ26'));
    expect(tapped?.assetType, PortfolioMoverAssetType.future);
    expect(tapped?.futurePosition?['contractId'], 'uuid-es');
  });

  testWidgets('masks dollar values when showBalances is false', (tester) async {
    await tester.pumpWidget(
      buildSubject(
        stocks: [
          _makeStock(symbol: 'AAPL', qty: 10, prevClose: 200, lastPrice: 205),
        ],
        options: [
          _makeOption(
            symbol: 'SPY',
            direction: 'debit',
            qty: 1,
            prevClose: 2.0,
            markPrice: 3.0,
          ),
        ],
        futures: [
          {
            'contract': {'displaySymbol': 'MESZ26'},
            'quantity': 1,
            'previousClosePrice': 6000,
            'lastTradePrice': 5980,
            'multiplier': 5,
          },
        ],
        showBalances: false,
      ),
    );

    expect(find.text(r'$••••'), findsNWidgets(3));
  });
}
