import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/portfolio_look_through_models.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/portfolio_look_through_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_look_through_card.dart';

InstrumentPosition _makePosition({
  required String symbol,
  required double quantity,
  required double price,
  String account = 'https://api.robinhood.com/accounts/ACCT1111/',
  String type = 'stock',
}) {
  final pos = InstrumentPosition.fromJson({
    'url': 'https://api.robinhood.com/positions/$symbol/',
    'instrument': 'https://api.robinhood.com/instruments/$symbol/',
    'account': account,
    'account_number': account.split('/').where((s) => s.isNotEmpty).last,
    'average_buy_price': price.toString(),
    'quantity': quantity.toString(),
    'intraday_average_buy_price': '0',
    'intraday_quantity': '0',
    'shares_available_for_exercise': '0',
    'shares_held_for_buys': '0',
    'shares_held_for_options_collateral': '0',
    'shares_held_for_options_events': '0',
    'shares_held_for_sells': '0',
    'shares_held_for_stock_grants': '0',
    'shares_pending_from_options_events': '0',
    'shares_pending_from_options_creator': '0',
    'avg_cost_affected': false,
  });
  pos.instrumentObj = Instrument.fromJson({
    'id': symbol,
    'url': 'https://api.robinhood.com/instruments/$symbol/',
    'quote': 'https://api.robinhood.com/quotes/$symbol/',
    'fundamentals': 'https://api.robinhood.com/fundamentals/$symbol/',
    'splits': '',
    'state': 'active',
    'market': 'XNYS',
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
    'list_date': '2010-01-01',
    'min_tick_size': '0.01',
    'type': type,
    'tradeable_chain_id': '',
    'rhs_tradability': 'tradable',
    'fractional_tradability': 'tradable',
    'default_collar_fraction': '0.05',
  })
    ..quoteObj = Quote.fromJson({
      'ask_price': price.toString(),
      'ask_size': 1,
      'bid_price': price.toString(),
      'bid_size': 1,
      'last_trade_price': price.toString(),
      'previous_close': price.toString(),
      'adjusted_previous_close': price.toString(),
      'previous_close_date': '2026-12-29',
      'symbol': symbol,
      'trading_halted': false,
      'has_traded': true,
      'last_trade_price_source': 'consolidated',
      'updated_at': '2026-12-30T12:00:00Z',
      'instrument': 'https://api.robinhood.com/instruments/$symbol/',
      'instrument_id': symbol,
    });
  return pos;
}

OptionAggregatePosition _makeOptionPosition({
  required String symbol,
  required double quantity,
  required double underlyingPrice,
  double? delta = 0.5,
  String direction = 'debit',
  String account = 'https://api.robinhood.com/accounts/ACCT2222/',
}) {
  final opt = OptionAggregatePosition(
    'opt-$symbol',
    'chain-$symbol',
    account,
    symbol,
    direction == 'debit' ? 'long_call' : 'short_call',
    2.0,
    const [],
    quantity,
    0.0,
    0.0,
    direction,
    direction,
    100.0,
    DateTime.utc(2026, 12, 1),
    DateTime.utc(2026, 12, 30),
    'long_call',
  );
  opt.instrumentObj = _makePosition(
    symbol: symbol,
    quantity: 1,
    price: underlyingPrice,
    account: account,
  ).instrumentObj;
  if (delta != null) {
    opt.optionInstrument = OptionInstrument.fromJson({
      'chain_id': 'chain-$symbol',
      'chain_symbol': symbol,
      'expiration_date': '2027-01-15',
      'id': 'oi-$symbol',
      'issue_date': '2026-11-01',
      'min_ticks': {
        'above_tick': '0.05',
        'below_tick': '0.01',
        'cutoff_price': '3.00'
      },
      'rhs_tradability': 'position_closing_only',
      'state': 'active',
      'strike_price': underlyingPrice.toString(),
      'tradability': 'tradable',
      'type': 'call',
      'url': 'https://api.robinhood.com/options/instruments/oi-$symbol/',
      'sellout_datetime': '2027-01-15T20:00:00Z',
      'long_strategy_code': 'long_call',
      'short_strategy_code': 'short_call',
    })
      ..optionMarketData = OptionMarketData(
        2.5,
        2.6,
        1,
        2.4,
        1,
        underlyingPrice + 2.5,
        2.8,
        'https://api.robinhood.com/options/instruments/oi-$symbol/',
        'oi-$symbol',
        2.5,
        1,
        2.2,
        2.5,
        100,
        DateTime.utc(2026, 12, 29),
        2.3,
        10,
        symbol,
        symbol,
        0.4,
        0.6,
        delta,
        0.02,
        0.25,
        0.01,
        -0.05,
        0.1,
        2.5,
        2.5,
        2.5,
        2.5,
        DateTime.utc(2026, 12, 30),
      );
  }
  return opt;
}

void main() {
  group('PortfolioLookThroughService', () {
    test('decomposes direct stock, overlapping ETFs, and option delta', () {
      final report = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'AAPL', quantity: 10, price: 200), // $2,000
          _makePosition(
            symbol: 'SPY',
            quantity: 10,
            price: 500,
            account: 'https://api.robinhood.com/accounts/ACCT1111/',
          ), // $5,000
          _makePosition(
            symbol: 'QQQ',
            quantity: 10,
            price: 500,
            account: 'https://api.robinhood.com/accounts/ACCT2222/',
          ), // $5,000
        ],
        optionPositions: [
          _makeOptionPosition(
            symbol: 'AAPL',
            quantity: 1,
            underlyingPrice: 200,
            delta: 0.5,
          ), // +$10,000 delta-adjusted
        ],
        now: DateTime.utc(2026, 12, 30),
      );

      expect(report.isEmpty, isFalse);
      expect(report.includedAccountsCount, 2);
      expect(report.optionsIncludedCount, 1);
      expect(report.optionsSkippedCount, 0);
      expect(report.hasOptionExposure, isTrue);
      // Gross = 2,000 + 5,000 + 5,000 + 10,000 = 22,000
      expect(report.totalGrossExposure, closeTo(22000, 0.01));

      final aapl = report.underlyings.firstWhere((r) => r.symbol == 'AAPL');
      expect(aapl.directDollars, closeTo(2000, 0.01));
      // SPY 7.1% of 5000 = 355; QQQ 8.9% of 5000 = 445 -> 800
      expect(aapl.etfDollars, closeTo(800, 0.01));
      expect(aapl.optionDeltaDollars, closeTo(10000, 0.01));
      expect(aapl.totalDollarExposure, closeTo(12800, 0.01));
      expect(aapl.effectiveWeightPercent, closeTo(12800 / 22000 * 100, 0.05));
      expect(aapl.isOverlapping, isTrue);

      // Pairwise overlap between QQQ and SPY exists.
      expect(report.hasOverlap, isTrue);
      final pair = report.topOverlapPair!;
      expect(pair.leftSymbol, 'QQQ');
      expect(pair.rightSymbol, 'SPY');
      expect(pair.weightedOverlapPercent, greaterThan(20.0));
      expect(pair.sharedHoldings, contains('AAPL'));

      // Residual bucket accounts for unmapped ETF slice.
      final residual = report.underlyings.firstWhere((r) => r.isResidualBucket);
      expect(residual.etfDollars, greaterThan(0));
    });

    test('handles short stock signed exposure on gross basis', () {
      final report = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'MSFT', quantity: 10, price: 100), // +1,000
          _makePosition(symbol: 'TSLA', quantity: -5, price: 200), // -1,000
        ],
        now: DateTime.utc(2026, 12, 30),
      );

      expect(report.totalGrossExposure, closeTo(2000, 0.01));
      expect(report.totalNetExposure, closeTo(0, 0.01));
      final tsla = report.underlyings.firstWhere((r) => r.symbol == 'TSLA');
      expect(tsla.totalDollarExposure, closeTo(-1000, 0.01));
      expect(tsla.effectiveWeightPercent, closeTo(-50.0, 0.01));
    });

    test('falls back cleanly for unmapped ETF and skips options lacking delta',
        () {
      final report = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'IWM', quantity: 10, price: 200, type: 'etp'),
          _makePosition(symbol: 'XYZETF', quantity: 5, price: 100, type: 'etp'),
        ],
        optionPositions: [
          _makeOptionPosition(
            symbol: 'MSFT',
            quantity: 1,
            underlyingPrice: 400,
            delta: null,
          ),
        ],
        now: DateTime.utc(2026, 12, 30),
      );

      expect(report.unmappedEtfs, containsAll(['IWM', 'XYZETF']));
      expect(report.optionsIncludedCount, 0);
      expect(report.optionsSkippedCount, 1);
      expect(report.hasOptionExposure, isFalse);
      final iwm = report.underlyings.firstWhere((r) => r.symbol == 'IWM');
      expect(iwm.isUnmappedEtf, isTrue);
    });

    test('classifies snapshot staleness accurately', () {
      final staleNow = DateTime.utc(2027, 7, 1); // > 180 days after 2026-11-15
      final staleReport = PortfolioLookThroughService.analyze(
        positions: [_makePosition(symbol: 'SPY', quantity: 5, price: 500)],
        now: staleNow,
      );
      expect(staleReport.overallFreshness, SnapshotFreshness.stale);
      expect(staleReport.hasStaleData, isTrue);

      final freshReport = PortfolioLookThroughService.analyze(
        positions: [_makePosition(symbol: 'SPY', quantity: 5, price: 500)],
        now: DateTime.utc(2026, 12, 1),
      );
      expect(freshReport.overallFreshness, SnapshotFreshness.fresh);
      expect(freshReport.hasStaleData, isFalse);
    });

    test('returns empty report when no positions exist', () {
      final report = PortfolioLookThroughService.analyze(positions: const []);
      expect(report.isEmpty, isTrue);
      expect(report.underlyings, isEmpty);
      expect(report.overlapPairs, isEmpty);
    });

    test('backfills option spot price from holdings and reports skip reasons',
        () {
      final optWithoutQuote = _makeOptionPosition(
        symbol: 'AAPL',
        quantity: 1,
        underlyingPrice: 200,
        delta: 0.5,
      )..instrumentObj = null;

      final optMissingSpot = _makeOptionPosition(
        symbol: 'GOOG',
        quantity: 1,
        underlyingPrice: 180,
        delta: 0.4,
      )..instrumentObj = null;

      final optMissingDelta = _makeOptionPosition(
        symbol: 'MSFT',
        quantity: 1,
        underlyingPrice: 400,
        delta: null,
      );

      final report = PortfolioLookThroughService.analyze(
        positions: [_makePosition(symbol: 'AAPL', quantity: 5, price: 200)],
        optionPositions: [optWithoutQuote, optMissingSpot, optMissingDelta],
        accountLabels: {
          'https://api.robinhood.com/accounts/ACCT1111/': 'Robinhood ••1111',
          'https://api.robinhood.com/accounts/ACCT2222/': 'Schwab ••2222',
        },
        now: DateTime.utc(2026, 12, 30),
      );

      expect(report.optionsIncludedCount, 1);
      expect(report.optionsPriceBackfilledCount, 1);
      expect(report.optionsSkippedMissingDelta, 1);
      expect(report.optionsSkippedMissingSpot, 1);

      final aapl = report.underlyings.firstWhere((r) => r.symbol == 'AAPL');
      expect(
        aapl.sources.map((s) => s.accountLabel),
        containsAll(['Robinhood ••1111', 'Schwab ••2222']),
      );
    });

    test('supports Ex-Options and ETF option delta look-through modes', () {
      final positions = [
        _makePosition(symbol: 'AAPL', quantity: 10, price: 200),
      ];
      final options = [
        _makeOptionPosition(
          symbol: 'SPY',
          quantity: 1,
          underlyingPrice: 500,
          delta: 0.5,
        ), // $25,000 delta-adjusted
      ];

      final exOptions = PortfolioLookThroughService.analyze(
        positions: positions,
        optionPositions: options,
        includeOptionExposure: false,
        now: DateTime.utc(2026, 12, 30),
      );
      expect(exOptions.hasOptionExposure, isFalse);
      expect(exOptions.totalGrossExposure, closeTo(2000, 0.01));

      final lookThrough = PortfolioLookThroughService.analyze(
        positions: positions,
        optionPositions: options,
        lookThroughEtfOptions: true,
        now: DateTime.utc(2026, 12, 30),
      );
      expect(lookThrough.heldMappedEtfs, contains('SPY'));
      final aapl =
          lookThrough.underlyings.firstWhere((r) => r.symbol == 'AAPL');
      // Direct $2,000 + SPY OPT 7.1% of $25,000 ($1,775) = $3,775
      expect(aapl.optionDeltaDollars, closeTo(1775, 0.01));
      expect(aapl.totalDollarExposure, closeTo(3775, 0.01));
    });

    test('maps JEPQ and distributes SPY residual into real GICS sectors', () {
      final report = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'SPY', quantity: 10, price: 500),
          _makePosition(symbol: 'JEPQ', quantity: 20, price: 55, type: 'etp'),
        ],
        now: DateTime.utc(2026, 12, 30),
      );

      expect(report.heldMappedEtfs, containsAll(['SPY', 'JEPQ']));
      expect(report.unmappedEtfs, isNot(contains('JEPQ')));
      expect(
        report.sectors.map((s) => s.sector),
        isNot(contains('Broad Market')),
      );
      expect(
        report.sectors.map((s) => s.sector),
        containsAll(['Technology', 'Financials', 'Healthcare']),
      );
    });

    test(
        'supports remote JSON manifest overrides, spot overrides, and '
        'concentration threshold', () {
      final overrides = PortfolioLookThroughService.parseManifestJson('''
        {
          "CUSTOMETF": {
            "name": "Custom ETF",
            "sector": "Technology",
            "asOfDate": "2026-12-20",
            "source": "Remote v2026.12",
            "weights": { "NVDA": 0.5, "AAPL": 0.5 }
          }
        }
      ''');
      expect(overrides.containsKey('CUSTOMETF'), isTrue);
      expect(
          PortfolioLookThroughService.parseManifestJson('{bad json'), isEmpty);

      final merged =
          PortfolioLookThroughService.mergeManifestOverrides(overrides);
      expect(
        merged.keys,
        containsAll(['JEPI', 'VYM', 'TLT', 'GLD', 'VXUS', 'QQQM', 'CUSTOMETF']),
      );

      final unheldOpt = _makeOptionPosition(
        symbol: 'GOOG',
        quantity: 1,
        underlyingPrice: 180,
        delta: 0.5,
      )..instrumentObj = null;

      final missingReport = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'CUSTOMETF', quantity: 10, price: 100)
        ],
        optionPositions: [unheldOpt],
        manifest: merged,
        now: DateTime.utc(2026, 12, 30),
      );
      expect(missingReport.missingSpotSymbols, ['GOOG']);
      expect(missingReport.highConcentrationCount, greaterThanOrEqualTo(2));

      final resolvedReport = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'CUSTOMETF', quantity: 10, price: 100)
        ],
        optionPositions: [unheldOpt],
        manifest: merged,
        spotPriceOverrides: const {'GOOG': 180},
        now: DateTime.utc(2026, 12, 30),
      );
      expect(resolvedReport.missingSpotSymbols, isEmpty);
      expect(resolvedReport.optionsIncludedCount, 1);
      expect(resolvedReport.optionsPriceBackfilledCount, 1);
    });
  });

  group('PortfolioLookThroughCard widget', () {
    testWidgets('defaults showBalances to false (fail-closed)', (tester) async {
      final report = PortfolioLookThroughService.analyze(
        positions: [_makePosition(symbol: 'AAPL', quantity: 10, price: 200)],
        now: DateTime.utc(2026, 12, 30),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PortfolioLookThroughCard(report: report),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('\$2,000'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);
    });

    testWidgets('renders cleanly at 320px width and opens tabbed sheet',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final report = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'NVDA', quantity: 10, price: 140),
          _makePosition(symbol: 'SPY', quantity: 5, price: 500),
          _makePosition(symbol: 'VOO', quantity: 5, price: 500),
        ],
        now: DateTime.utc(2026, 12, 30),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioLookThroughCard(
                report: report,
                showBalances: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ETF Look-Through X-Ray'), findsOneWidget);
      expect(find.text('Fresh'), findsOneWidget);
      expect(find.textContaining('SPY ↔ VOO'), findsOneWidget);

      await tester.tap(find.text('ETF Look-Through X-Ray'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Portfolio Look-Through X-Ray'), findsOneWidget);
      expect(find.text('Underlyings'), findsOneWidget);
      expect(find.text('Sectors'), findsOneWidget);
      expect(find.text('Overlap'), findsOneWidget);
    });

    testWidgets(
        'masks dollar exposures and Semantics when showBalances is false',
        (tester) async {
      final report = PortfolioLookThroughService.analyze(
        positions: [
          _makePosition(symbol: 'AAPL', quantity: 10, price: 200),
          _makePosition(symbol: 'SPY', quantity: 4, price: 500),
        ],
        now: DateTime.utc(2026, 12, 30),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PortfolioLookThroughCard(
              report: report,
              showBalances: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('\$4,000'), findsNothing);
      expect(find.textContaining('••••'), findsWidgets);

      final semantics =
          tester.getSemantics(find.byType(PortfolioLookThroughCard));
      expect(semantics.label, contains('Dollar exposures hidden'));
      expect(semantics.label, isNot(contains('\$4,000')));
    });
  });
}
