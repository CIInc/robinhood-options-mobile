import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_historicals.dart';
import 'package:robinhood_options_mobile/model/option_historicals_store.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_order_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_selection_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_window_attribution.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_window_attribution_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/portfolio_window_attribution_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

InstrumentPosition _equityPos(String symbol, double quantity) {
  final pos = InstrumentPosition(
    'https://example.com/positions/$symbol/',
    'https://example.com/instruments/$symbol/',
    'https://example.com/accounts/5DM12345/',
    '5DM12345',
    100.0,
    0,
    quantity,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    false,
    DateTime(2026, 1, 1),
    DateTime(2025, 1, 1),
  );
  pos.instrumentObj = Instrument.fromJson({
    'id': symbol,
    'url': 'https://example.com/instruments/$symbol/',
    'symbol': symbol,
    'simple_name': '$symbol Inc',
    'name': '$symbol Incorporated',
    'tradeable': true,
    'tradable_chain_id': null,
    'rhs_tradability': 'tradable',
    'state': 'active',
    'type': 'stock',
    'country': 'US',
    'bloomberg_unique': 'BBG-$symbol',
    'market': 'XNAS',
    'fundamentals': '',
    'quote': '',
  });
  return pos;
}

InstrumentHistorical _bar(DateTime ts, double open, double close) {
  return InstrumentHistorical(ts, open, close, close, open, 1000, '', false);
}

EquityHistorical _equityBar(DateTime ts, double open, double close) {
  return EquityHistorical(
    open,
    close,
    open,
    close,
    open,
    close,
    ts,
    0.0,
    'reg',
  );
}

OptionAggregatePosition _optionPos({
  required String id,
  required String symbol,
  required double quantity,
  required String direction,
  double strike = 150.0,
  String type = 'call',
}) {
  final pos = OptionAggregatePosition(
    'agg-$id',
    'chain-$symbol',
    'https://example.com/accounts/5DM12345/',
    symbol,
    direction == 'credit' ? 'short_$type' : 'long_$type',
    2.0,
    [],
    quantity,
    0.0,
    0.0,
    direction,
    direction,
    100.0,
    DateTime(2026, 1, 1),
    DateTime(2026, 1, 2),
    'test',
  );
  pos.optionInstrument = OptionInstrument(
    'chain-$symbol',
    symbol,
    DateTime(2026, 1, 1),
    DateTime(2027, 1, 15),
    id,
    DateTime(2026, 1, 1),
    MinTicks(0.05, 0.01, 3.0),
    'tradable',
    'active',
    strike,
    'tradable',
    type,
    DateTime(2026, 1, 2),
    'https://example.com/options/instruments/$id/',
    DateTime(2027, 1, 15),
    'long_$type',
    'short_$type',
  );
  return pos;
}

void main() {
  group('PortfolioWindowAttributionService', () {
    final t0 = DateTime.utc(2026, 6, 1, 14, 0);
    final t1 = DateTime.utc(2026, 6, 5, 20, 0);

    test('computes gainers, detractors, dividends, benchmark, and residual',
        () {
      final aapl = _equityPos('AAPL', 10); // +$100 (+10 -> +$10/sh)
      final tsla = _equityPos('TSLA', 2); // -$40 (-$20/sh)
      final spyBars = [
        _bar(t0, 500, 500),
        _bar(t1, 505, 510), // +2%
      ];
      final result = PortfolioWindowAttributionService.computeAttribution(
        startTime: t0,
        endTime: t1,
        startEquity: 10000,
        endEquity: 10100, // +$100 (+1%)
        equityPositions: [aapl, tsla],
        optionPositions: const [],
        symbolHistoricals: {
          'AAPL': [_bar(t0, 180, 180), _bar(t1, 188, 190)],
          'TSLA': [_bar(t0, 220, 220), _bar(t1, 202, 200)],
        },
        benchmarkBars: spyBars,
        dividends: [
          {
            'paid_at': '2026-06-03T12:00:00Z',
            'amount': '15.00',
            'state': 'paid',
            'symbol': 'AAPL',
          },
          {
            // Outside window
            'paid_at': '2026-05-01T12:00:00Z',
            'amount': '99.00',
            'state': 'paid',
            'symbol': 'AAPL',
          },
        ],
      );

      expect(result.portfolioDollarChange, closeTo(100.0, 0.001));
      expect(result.portfolioPercentChange, closeTo(0.01, 0.0001));
      expect(result.gainers.single.symbol, 'AAPL');
      expect(result.gainers.single.contributionDollar, closeTo(100.0, 0.001));
      expect(result.detractors.single.symbol, 'TSLA');
      expect(
          result.detractors.single.contributionDollar, closeTo(-40.0, 0.001));
      expect(result.totalAttributedPriceDollar, closeTo(60.0, 0.001));
      expect(result.dividendsTotal, closeTo(15.0, 0.001));
      // 100 - 60 - 15 = 25
      expect(result.residualDollar, closeTo(25.0, 0.001));
      expect(result.benchmarkPercentChange, closeTo(0.02, 0.0001));
      expect(result.excessReturnPercent, closeTo(-0.01, 0.0001));
    });

    test('handles short equity and 100x option multipliers', () {
      final shortStock = _equityPos('NVDA', -5); // drops $4 -> +$20
      final shortCall = _optionPos(
        id: 'opt-1',
        symbol: 'SPY',
        quantity: 2,
        direction: 'credit',
      ); // drops 0.50 -> +$100 (2 * 100 * 0.50)

      final result = PortfolioWindowAttributionService.computeAttribution(
        startTime: t0,
        endTime: t1,
        startEquity: 5000,
        endEquity: 5120,
        equityPositions: [shortStock],
        optionPositions: [shortCall],
        symbolHistoricals: {
          'NVDA': [_bar(t0, 120, 120), _bar(t1, 117, 116)],
        },
        optionHistoricals: {
          'opt-1': [_bar(t0, 2.50, 2.50), _bar(t1, 2.10, 2.00)],
        },
      );

      final optContrib = result.gainers.firstWhere(
        (c) => c.assetType == WindowContributorAssetType.option,
      );
      final stkContrib = result.gainers.firstWhere(
        (c) => c.assetType == WindowContributorAssetType.stock,
      );
      expect(optContrib.contributionDollar, closeTo(100.0, 0.001));
      expect(optContrib.isShort, isTrue);
      expect(stkContrib.contributionDollar, closeTo(20.0, 0.001));
      expect(stkContrib.isShort, isTrue);
      expect(result.residualDollar, closeTo(0.0, 0.001));
    });

    test('normalizes reversed start and end timestamps', () {
      final result = PortfolioWindowAttributionService.computeAttribution(
        startTime: t1,
        endTime: t0,
        startEquity: 10100,
        endEquity: 10000,
        equityPositions: [_equityPos('AAPL', 10)],
        optionPositions: const [],
        symbolHistoricals: {
          'AAPL': [_bar(t0, 100, 100), _bar(t1, 110, 110)],
        },
      );

      expect(result.startTime, t0);
      expect(result.endTime, t1);
      expect(result.portfolioDollarChange, closeTo(100.0, 0.001));
      expect(result.gainers.single.contributionDollar, closeTo(100.0, 0.001));
    });

    test('accounts for long and short futures with contract multipliers', () {
      final mesLong = {
        'contractId': 'fut-mes',
        'quantity': 2,
        'contract': {
          'rootSymbol': 'MES',
          'symbol': '/MESU26',
          'multiplier': '5',
        },
      }; // +10 pts * 2 * $5 = +$100
      final mnqShort = {
        'contractId': 'fut-mnq',
        'quantity': -1,
        'contract': {
          'rootSymbol': 'MNQ',
          'symbol': '/MNQU26',
          'multiplier': '2',
        },
      }; // -20 pts * -1 * $2 = +$40

      final result = PortfolioWindowAttributionService.computeAttribution(
        startTime: t0,
        endTime: t1,
        startEquity: 20000,
        endEquity: 20140,
        equityPositions: const [],
        optionPositions: const [],
        futuresPositions: [mesLong, mnqShort],
        symbolHistoricals: const {},
        futuresHistoricals: {
          'fut-mes': [_bar(t0, 6000, 6000), _bar(t1, 6005, 6010)],
          'fut-mnq': [_bar(t0, 21000, 21000), _bar(t1, 20990, 20980)],
        },
      );

      expect(result.gainers.length, 2);
      final mes = result.gainers.firstWhere((c) => c.symbol == 'MES');
      final mnq = result.gainers.firstWhere((c) => c.symbol == 'MNQ');
      expect(mes.assetType, WindowContributorAssetType.future);
      expect(mes.contributionDollar, closeTo(100.0, 0.001));
      expect(mes.isShort, isFalse);
      expect(mnq.assetType, WindowContributorAssetType.future);
      expect(mnq.contributionDollar, closeTo(40.0, 0.001));
      expect(mnq.isShort, isTrue);
      expect(result.residualDollar, closeTo(0.0, 0.001));
    });

    test(
        'accounts for crypto, interest, and intra-window buys/closed positions with zero residual',
        () {
      // Crypto: 0.5 BTC, $60k -> $62k = +$1,000
      final btc = ForexHolding(
        'fx-btc',
        'curr-btc',
        'BTC',
        'Bitcoin',
        0.5,
        30000.0,
        DateTime.utc(2025, 1, 1),
        DateTime.utc(2026, 6, 1),
      );

      // Interest: +$25 (plus one voided payment that must be ignored)
      final interests = [
        {
          'state': 'paid',
          'pay_date': '2026-06-03T12:00:00Z',
          'amount': {'amount': '25.00'},
        },
        {
          'state': 'voided',
          'pay_date': '2026-06-03T12:00:00Z',
          'amount': {'amount': '500.00'},
        },
      ];

      // AAPL: held 10 at $100 start, bought 5 more mid-window at $105, ends at $110 (currentQty = 15)
      // Exact P&L = 10*(110-100) + 5*(110-105) = +$125
      final aaplPos = _equityPos('AAPL', 15);
      final buyOrder = InstrumentOrder(
        'ord-buy',
        null,
        '',
        '',
        '',
        null,
        '',
        'AAPL',
        5.0,
        105.0,
        0.0,
        'filled',
        null,
        'market',
        'buy',
        'gfd',
        'immediate',
        105.0,
        null,
        5.0,
        null,
        DateTime.utc(2026, 6, 3, 15, 0),
        DateTime.utc(2026, 6, 3, 15, 0),
        null,
      )..instrumentObj = aaplPos.instrumentObj;

      // MSFT: completely closed mid-window! Held 10 at $400, sold 10 at $408 => +$80
      final msftInst = _equityPos('MSFT', 0).instrumentObj;
      final sellOrder = InstrumentOrder(
        'ord-sell',
        null,
        '',
        '',
        '',
        null,
        '',
        'MSFT',
        10.0,
        408.0,
        0.0,
        'filled',
        null,
        'market',
        'sell',
        'gfd',
        'immediate',
        408.0,
        null,
        10.0,
        null,
        DateTime.utc(2026, 6, 4, 15, 0),
        DateTime.utc(2026, 6, 4, 15, 0),
        null,
      )..instrumentObj = msftInst;

      // Total delta = 1000 (BTC) + 25 (interest) + 125 (AAPL) + 80 (MSFT) = +$1,230
      final result = PortfolioWindowAttributionService.computeAttribution(
        startTime: t0,
        endTime: t1,
        startEquity: 50000,
        endEquity: 51230,
        equityPositions: [aaplPos],
        optionPositions: const [],
        forexHoldings: [btc],
        symbolHistoricals: {
          'AAPL': [_bar(t0, 100, 100), _bar(t1, 109, 110)],
          'MSFT': [_bar(t0, 400, 400), _bar(t1, 412, 415)],
        },
        forexHistoricals: {
          'BTC': [_bar(t0, 60000, 60000), _bar(t1, 61500, 62000)],
        },
        interests: interests,
        instrumentOrders: [buyOrder, sellOrder],
      );

      final btcC = result.gainers.firstWhere((c) => c.symbol == 'BTC');
      final aaplC = result.gainers.firstWhere((c) => c.symbol == 'AAPL');
      final msftC = result.gainers.firstWhere((c) => c.symbol == 'MSFT');

      expect(btcC.assetType, WindowContributorAssetType.crypto);
      expect(btcC.contributionDollar, closeTo(1000.0, 0.001));
      expect(aaplC.contributionDollar, closeTo(125.0, 0.001));
      expect(msftC.contributionDollar, closeTo(80.0, 0.001));
      expect(result.interestTotal, closeTo(25.0, 0.001));
      expect(result.residualDollar, closeTo(0.0, 0.001));
    });

    test('converts Eastern wall-clock timestamps to exact UTC instants', () {
      // Dec 18 7:40 PM EST -> Dec 19 00:40 UTC
      final estUtc = PortfolioWindowAttributionService.easternWallClockToUtc(
        DateTime(2026, 12, 18, 19, 40),
      );
      expect(estUtc, DateTime.utc(2026, 12, 19, 0, 40));

      // Dec 18 8:42 PM EST -> Dec 19 01:42 UTC
      final estEndUtc = PortfolioWindowAttributionService.easternWallClockToUtc(
        DateTime(2026, 12, 18, 20, 42),
      );
      expect(estEndUtc, DateTime.utc(2026, 12, 19, 1, 42));

      // July 1 10:00 AM EDT -> July 1 14:00 UTC
      final edtUtc = PortfolioWindowAttributionService.easternWallClockToUtc(
        DateTime(2026, 7, 1, 10, 0),
      );
      expect(edtUtc, DateTime.utc(2026, 7, 1, 14, 0));
    });
  });

  group('PortfolioHistoricalsSelectionStore range state', () {
    test('supports drag range selection, normalizes order, and clears cleanly',
        () {
      final store = PortfolioHistoricalsSelectionStore();
      final p1 = _equityBar(DateTime.utc(2026, 6, 1, 10), 100, 101);
      final p2 = _equityBar(DateTime.utc(2026, 6, 2, 10), 105, 106);

      store.setRangeSelectionMode(true);
      expect(store.rangeSelectionMode, isTrue);
      expect(store.isRangeActive, isFalse);

      // Drag backwards from p2 to p1 to verify normalization
      store.beginDragRange(p2);
      expect(store.isRangeActive, isTrue);
      expect(store.normalizedRangeStart, p2);
      store.updateDragRange(p1);
      expect(store.normalizedRangeStart, p1);
      expect(store.normalizedRangeEnd, p2);

      store.clearRange(exitMode: true);
      expect(store.isRangeActive, isFalse);
      expect(store.rangeSelectionMode, isFalse);
    });
  });

  group('PortfolioWindowAttributionSheet widget', () {
    testWidgets('masks dollar values when showBalances is false and fits 320px',
        (tester) async {
      SharedPreferences.setMockInitialValues({'show_balances': true});
      final accountStore = AccountStore();
      accountStore.toggleShowBalances();
      await tester.pump();
      expect(accountStore.showBalances, isFalse);

      final user = BrokerageUser(
        BrokerageSource.demo,
        'demo_user',
        null,
        null,
      );

      final t0 = DateTime.utc(2026, 6, 1, 14, 0);
      final t1 = DateTime.utc(2026, 6, 5, 20, 0);
      final attribution = PortfolioWindowAttributionService.computeAttribution(
        startTime: t0,
        endTime: t1,
        startEquity: 10000,
        endEquity: 10500,
        equityPositions: [_equityPos('AAPL', 10)],
        optionPositions: const [],
        symbolHistoricals: {
          'AAPL': [_bar(t0, 200, 200), _bar(t1, 240, 250)],
        },
        benchmarkBars: [_bar(t0, 500, 500), _bar(t1, 505, 510)],
      );

      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountStore),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: PortfolioWindowAttributionSheet(
                brokerageUser: user,
                startTime: t0,
                endTime: t1,
                startEquity: 10000,
                endEquity: 10500,
                chartDateSpan: ChartDateSpan.week,
                bounds: Bounds.regular,
                initialAttribution: attribution,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Why it moved'), findsOneWidget);
      expect(find.text('AAPL'), findsOneWidget);
      expect(find.textContaining('••••••'), findsWidgets);
      expect(find.textContaining('\$500.00'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'loads attribution via passed service without IBrokerageService provider',
        (tester) async {
      SharedPreferences.setMockInitialValues({'show_balances': true});
      final accountStore = AccountStore();
      final eqStore = InstrumentPositionStore()..add(_equityPos('AAPL', 10));
      final user = BrokerageUser(
        BrokerageSource.demo,
        'demo_user',
        null,
        null,
      );
      final t0 = DateTime.utc(2026, 6, 1, 14, 0);
      final t1 = DateTime.utc(2026, 6, 5, 20, 0);

      final fakeService = _FakeHistoricalsService({
        'AAPL': [_bar(t0, 200, 200), _bar(t1, 210, 212)],
        'SPY': [_bar(t0, 500, 500), _bar(t1, 504, 505)],
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: accountStore),
            ChangeNotifierProvider(create: (_) => InstrumentHistoricalsStore()),
            ChangeNotifierProvider(create: (_) => OptionHistoricalsStore()),
            ChangeNotifierProvider.value(value: eqStore),
            ChangeNotifierProvider(create: (_) => OptionPositionStore()),
            ChangeNotifierProvider(create: (_) => DividendStore()),
            ChangeNotifierProvider(create: (_) => InstrumentOrderStore()),
            ChangeNotifierProvider(create: (_) => OptionOrderStore()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: PortfolioWindowAttributionSheet(
                brokerageUser: user,
                service: fakeService,
                startTime: t0,
                endTime: t1,
                startEquity: 10000,
                endEquity: 10120,
                chartDateSpan: ChartDateSpan.week,
                bounds: Bounds.regular,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Unable to load attribution data for this window.'),
          findsNothing);
      expect(find.text('AAPL'), findsOneWidget);
      expect(find.text('+\$120.00'), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeHistoricalsService extends Fake implements IBrokerageService {
  final Map<String, List<InstrumentHistorical>> _bars;
  _FakeHistoricalsService(this._bars);

  @override
  Future<InstrumentHistoricals> getInstrumentHistoricals(
    BrokerageUser user,
    InstrumentHistoricalsStore store,
    String symbolOrInstrumentId, {
    bool includeInactive = true,
    Bounds chartBoundsFilter = Bounds.trading,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
    String? chartInterval,
  }) async {
    final sym = symbolOrInstrumentId.toUpperCase();
    final hist = _bars[sym] ?? const [];
    return InstrumentHistoricals(
      'https://example.com/quotes/$sym/',
      sym,
      'day',
      'week',
      'regular',
      null,
      null,
      null,
      null,
      'https://example.com/instruments/$sym/',
      sym,
      hist,
    );
  }

  @override
  Future<OptionHistoricals> getOptionHistoricals(
    BrokerageUser user,
    OptionHistoricalsStore store,
    List<String> ids, {
    Bounds chartBoundsFilter = Bounds.regular,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
  }) async {
    return OptionHistoricals(
      'regular',
      'day',
      'week',
      const [],
      null,
      null,
      null,
      null,
      const [],
    );
  }
}
