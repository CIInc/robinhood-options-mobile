import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/entry_quote_evaluator.dart';

void main() {
  group('EntryQuoteEvaluator', () {
    test('isQuoteFresh rejects stale, future, null, and non-positive quotes',
        () {
      final now = DateTime.utc(2026, 12, 28, 15, 0);
      expect(
        EntryQuoteEvaluator.isQuoteFresh(
          updatedAt: now.subtract(const Duration(minutes: 2)),
          price: 150.0,
          now: now,
        ),
        isTrue,
      );
      expect(
        EntryQuoteEvaluator.isQuoteFresh(
          updatedAt: now.subtract(const Duration(minutes: 6)),
          price: 150.0,
          now: now,
        ),
        isFalse,
      );
      expect(
        EntryQuoteEvaluator.isQuoteFresh(
          updatedAt: now.add(const Duration(seconds: 5)),
          price: 150.0,
          now: now,
        ),
        isFalse,
      );
      expect(
        EntryQuoteEvaluator.isQuoteFresh(
          updatedAt: now,
          price: 0.0,
          now: now,
        ),
        isFalse,
      );
      expect(
        EntryQuoteEvaluator.isQuoteFresh(
          updatedAt: now,
          price: double.nan,
          now: now,
        ),
        isFalse,
      );
    });

    test('executablePriceFromQuote prefers side price with fallbacks', () {
      const quote = Quote(
        askPrice: 101.25,
        askSize: 100,
        bidPrice: 100.75,
        bidSize: 100,
        lastTradePrice: 101.0,
        lastExtendedHoursTradePrice: 101.5,
        symbol: 'AAPL',
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'consolidated',
        instrument: 'https://api.robinhood.com/instruments/aapl/',
        instrumentId: 'aapl-id',
      );
      expect(
        EntryQuoteEvaluator.executablePriceFromQuote(quote: quote, isBuy: true),
        101.25,
      );
      expect(
        EntryQuoteEvaluator.executablePriceFromQuote(
          quote: quote,
          isBuy: false,
        ),
        100.75,
      );
    });

    test('extractFillPrice parses numeric and string prices with fallback', () {
      expect(
        EntryQuoteEvaluator.extractFillPrice('{"average_price":"123.45"}', 99),
        123.45,
      );
      expect(
        EntryQuoteEvaluator.extractFillPrice('{"averagePrice":200.5}', 99),
        200.5,
      );
      expect(
        EntryQuoteEvaluator.extractFillPrice('{"price":0}', 99),
        99,
      );
      expect(
        EntryQuoteEvaluator.extractFillPrice('not-json', 99),
        99,
      );
    });
  });
}
