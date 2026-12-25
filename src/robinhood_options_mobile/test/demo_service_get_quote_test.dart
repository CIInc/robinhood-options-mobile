import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';

void main() {
  group('DemoService.getQuote', () {
    late DemoService service;
    late BrokerageUser user;
    late QuoteStore store;

    setUp(() {
      service = DemoService();
      user = BrokerageUser(
        BrokerageSource.demo,
        'demo-user',
        null,
        null,
      );
      store = QuoteStore();
    });

    test('returns matching fixture quote for uncached fixture symbol',
        () async {
      final quote = await service.getQuote(user, store, 'aapl');

      expect(quote.symbol, 'AAPL');
      expect(quote.lastTradePrice, isNot(closeTo(22.775, 0.01)));
      expect(quote.lastTradePrice, closeTo(234.98, 0.01));
      expect(store.items.where((q) => q.symbol == 'AAPL').length, 1);
      expect(store.items.where((q) => q.symbol == 'INTC'), isEmpty);
    });

    test('returns cached quote case-insensitively without duplicating store',
        () async {
      final cached = Quote(
        symbol: 'GNRC',
        askPrice: 212.0,
        askSize: 100,
        bidPrice: 211.0,
        bidSize: 100,
        lastTradePrice: 211.5,
        previousClose: 210.0,
        adjustedPreviousClose: 210.0,
        previousCloseDate: null,
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'test',
        updatedAt: DateTime(2026, 12, 25),
        instrument: 'https://api.robinhood.com/instruments/GNRC/',
        instrumentId: 'GNRC',
      );
      store.add(cached);

      final quote = await service.getQuote(user, store, 'gnrc');

      expect(quote.symbol, 'GNRC');
      expect(quote.lastTradePrice, 211.5);
      expect(store.items.length, 1);
    });

    test('does not fall back to INTC quote for unknown symbols', () async {
      await expectLater(
        service.getQuote(user, store, 'ZZZZ_NOT_REAL_SYM'),
        throwsA(isA<StateError>()),
      );
      expect(store.items.where((q) => q.symbol == 'INTC'), isEmpty);
    });
  });
}
