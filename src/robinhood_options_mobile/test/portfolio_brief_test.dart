import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/portfolio_alert.dart';
import 'package:robinhood_options_mobile/model/portfolio_brief_models.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/portfolio_brief_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/portfolio_brief_card.dart';

InstrumentPosition _makePos({
  required String symbol,
  required double qty,
  required double lastPrice,
  required double prevClose,
  DateTime? updatedAt,
}) {
  final pos = InstrumentPosition.fromJson({
    'url': 'https://api.robinhood.com/positions/$symbol/',
    'instrument': 'https://api.robinhood.com/instruments/$symbol/',
    'account': 'https://api.robinhood.com/accounts/RH-SECRET-9988/',
    'account_number': 'RH-SECRET-9988',
    'average_buy_price': prevClose.toString(),
    'quantity': qty.toString(),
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
    'type': 'stock',
    'tradeable_chain_id': '',
    'rhs_tradability': 'tradable',
    'fractional_tradability': 'tradable',
    'default_collar_fraction': '0.05',
  })
    ..quoteObj = Quote.fromJson({
      'ask_price': lastPrice.toString(),
      'ask_size': 1,
      'bid_price': lastPrice.toString(),
      'bid_size': 1,
      'last_trade_price': lastPrice.toString(),
      'previous_close': prevClose.toString(),
      'adjusted_previous_close': prevClose.toString(),
      'previous_close_date': '2026-12-29',
      'symbol': symbol,
      'trading_halted': false,
      'has_traded': true,
      'last_trade_price_source': 'consolidated',
      'updated_at':
          (updatedAt ?? DateTime.utc(2026, 12, 30, 15)).toIso8601String(),
      'instrument': 'https://api.robinhood.com/instruments/$symbol/',
      'instrument_id': symbol,
    });
  return pos;
}

void main() {
  final now = DateTime.utc(2026, 12, 30, 16);

  group('PortfolioBriefService', () {
    test('returns empty report when no holdings or signals exist', () {
      final report = PortfolioBriefService.build(
        cadence: PortfolioBriefCadence.morning,
        positions: const [],
        now: now,
      );
      expect(report.isEmpty, isTrue);
      expect(report.totalHighlights, 0);
    });

    test('scopes filings and alerts strictly to held + watched symbols', () {
      final report = PortfolioBriefService.build(
        cadence: PortfolioBriefCadence.morning,
        positions: [
          _makePos(symbol: 'AAPL', qty: 10, lastPrice: 210, prevClose: 200),
        ],
        watchedSymbols: const {'NVDA'},
        filings: [
          BriefFilingItem(
            symbol: 'AAPL',
            source: 'Form 4',
            summary: 'Insider buy',
            filedAt: now.subtract(const Duration(hours: 6)),
          ),
          BriefFilingItem(
            symbol: 'NVDA',
            source: '8-K',
            summary: 'Material event',
            filedAt: now.subtract(const Duration(hours: 12)),
          ),
          BriefFilingItem(
            symbol: 'UNRELATED',
            source: '8-K',
            summary: 'Should be excluded',
            filedAt: now.subtract(const Duration(hours: 2)),
          ),
          BriefFilingItem(
            symbol: 'AAPL',
            source: 'Congress',
            summary: 'Too old for morning cadence',
            filedAt: now.subtract(const Duration(days: 5)),
          ),
        ],
        alerts: const [
          PortfolioAlert(
            id: 'a1',
            title: 'AAPL Alert',
            detail: 'Scoped alert',
            icon: Icons.warning_amber_rounded,
            symbol: 'AAPL',
            severity: PortfolioAlertSeverity.warning,
            target: PortfolioAlertTarget.instrument,
          ),
          PortfolioAlert(
            id: 'a2',
            title: 'ZZZ Alert',
            detail: 'Excluded alert',
            icon: Icons.error_outline,
            symbol: 'ZZZ',
            severity: PortfolioAlertSeverity.critical,
            target: PortfolioAlertTarget.instrument,
          ),
        ],
        now: now,
      );

      expect(report.filings.map((f) => f.symbol).toList(), ['AAPL', 'NVDA']);
      expect(report.alerts.map((a) => a.id).toList(), ['a1']);

      final weekly = PortfolioBriefService.build(
        cadence: PortfolioBriefCadence.weekly,
        positions: [
          _makePos(symbol: 'AAPL', qty: 10, lastPrice: 210, prevClose: 200),
        ],
        watchedSymbols: const {'NVDA'},
        filings: [
          BriefFilingItem(
            symbol: 'AAPL',
            source: 'Congress',
            summary: 'Included in 7d weekly window',
            filedAt: now.subtract(const Duration(days: 5)),
          ),
        ],
        now: now,
      );
      expect(weekly.filings.length, 1);
    });

    test('marks stale data clearly and sanitizes anonymized Gemini prompt', () {
      final report = PortfolioBriefService.build(
        cadence: PortfolioBriefCadence.morning,
        positions: [
          _makePos(
            symbol: 'MSFT',
            qty: 123,
            lastPrice: 440,
            prevClose: 400,
            updatedAt: now.subtract(const Duration(days: 5)),
          ),
        ],
        now: now,
      );

      expect(report.moversMeta.freshness, BriefDataFreshness.stale);
      expect(report.overallFreshness, BriefDataFreshness.stale);

      final prompt = PortfolioBriefService.buildAnonymizedPrompt(report);
      expect(prompt, contains('MSFT +10.0%'));
      expect(prompt, isNot(contains('\$')));
      expect(prompt, isNot(contains('RH-SECRET-9988')));
      expect(prompt, isNot(contains('123')));
      expect(prompt.toLowerCase(), isNot(contains('robinhood')));
    });
  });

  group('PortfolioBriefCard widget', () {
    testWidgets('renders cleanly at 320px, switches cadence, and masks dollars',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final morning = PortfolioBriefService.build(
        cadence: PortfolioBriefCadence.morning,
        positions: [
          _makePos(symbol: 'AAPL', qty: 10, lastPrice: 210, prevClose: 200),
        ],
        now: now,
      );
      final weekly = PortfolioBriefService.build(
        cadence: PortfolioBriefCadence.weekly,
        positions: [
          _makePos(symbol: 'AAPL', qty: 10, lastPrice: 210, prevClose: 200),
        ],
        now: now,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PortfolioBriefCard(
                morningReport: morning,
                weeklyReport: weekly,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Intelligence Brief'), findsOneWidget);
      expect(find.text('Morning'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);

      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Intelligence Brief'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Weekly Intelligence Brief'), findsOneWidget);
      expect(find.textContaining('••••'), findsWidgets);
      expect(find.textContaining('\$100'), findsNothing);
    });
  });
}
