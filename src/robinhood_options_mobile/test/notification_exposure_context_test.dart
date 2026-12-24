import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/notification_exposure_context_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Quote _makeQuote(String symbol, double lastTradePrice) {
  return Quote(
    lastTradePrice: lastTradePrice,
    lastExtendedHoursTradePrice: null,
    previousClose: lastTradePrice,
    adjustedPreviousClose: lastTradePrice,
    previousCloseDate: DateTime(2026, 12, 22),
    symbol: symbol,
    tradingHalted: false,
    hasTraded: true,
    lastTradePriceSource: 'consolidated',
    updatedAt: DateTime(2026, 12, 23),
    askSize: 100,
    bidSize: 100,
    instrument: 'https://example.com/instruments/$symbol/',
    instrumentId: 'id_$symbol',
  );
}

InstrumentPosition _makeStockPosition({
  required String symbol,
  required String accountNumber,
  required double quantity,
  required double avgPrice,
  required double lastPrice,
}) {
  final pos = InstrumentPosition(
    'https://example.com/positions/$symbol/$accountNumber/',
    'https://example.com/instruments/$symbol/',
    'https://example.com/accounts/$accountNumber/',
    accountNumber,
    avgPrice,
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
    DateTime(2026, 12, 1),
    DateTime(2026, 1, 1),
  );
  pos.instrumentObj = Instrument.forSymbol(symbol)
    ..quoteObj = _makeQuote(symbol, lastPrice);
  return pos;
}

OptionAggregatePosition _makeOptionPosition({
  required String symbol,
  required String account,
  required double quantity,
}) {
  final leg = OptionLeg(
    'leg-$symbol',
    null,
    'long',
    'opt-1',
    'open',
    1,
    'buy',
    DateTime(2027, 1, 15),
    200,
    'call',
    [],
  );
  return OptionAggregatePosition(
    'opt_pos_$symbol',
    'chain_$symbol',
    account,
    symbol,
    'long_call',
    2.5,
    [leg],
    quantity,
    null,
    null,
    'debit',
    'debit',
    100.0,
    DateTime(2026, 12, 1),
    DateTime(2026, 12, 1),
    'long_call',
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('resolveNotificationExposureContext', () {
    test('handles guest mode and missing stores safely', () {
      final ctx = resolveNotificationExposureContext(symbol: 'aapl');
      expect(ctx.symbol, 'AAPL');
      expect(ctx.isGuest, true);
      expect(ctx.hasExposure, false);
      expect(ctx.scopeLabel, 'No Account Linked');
      expect(ctx.compactBadgeLabel, isEmpty);
      expect(ctx.semanticsLabel, contains('No brokerage account linked'));
    });

    test('computes unmasked equity and option exposure for selected account',
        () {
      final userStore = BrokerageUserStore([
        BrokerageUser(BrokerageSource.robinhood, 'rh_user', null, null),
      ], 0);
      final accountStore = AccountStore()..setSelectedAccountNumber('12345678');
      final instStore = InstrumentPositionStore()
        ..add(
          _makeStockPosition(
            symbol: 'AAPL',
            accountNumber: '12345678',
            quantity: 10,
            avgPrice: 100,
            lastPrice: 110,
          ),
        )
        ..add(
          _makeStockPosition(
            symbol: 'AAPL',
            accountNumber: '99999999',
            quantity: 50,
            avgPrice: 100,
            lastPrice: 110,
          ),
        );
      final optStore = OptionPositionStore()
        ..add(
          _makeOptionPosition(
            symbol: 'AAPL',
            account: 'https://example.com/accounts/12345678/',
            quantity: 2,
          ),
        );

      final ctx = resolveNotificationExposureContext(
        symbol: 'AAPL',
        userStore: userStore,
        accountStore: accountStore,
        instrumentPositionStore: instStore,
        optionPositionStore: optStore,
      );

      expect(ctx.isGuest, false);
      expect(ctx.scopeLabel, 'Robinhood ••5678');
      expect(ctx.matchingEquityPositions, 1);
      expect(ctx.equityQuantity, 10);
      expect(ctx.matchingOptionPositions, 1);
      expect(ctx.compactBadgeLabel, contains('10 sh'));
      expect(ctx.compactBadgeLabel, contains('1 opt'));
    });

    test('masks quantities and dollar values when showBalances is false', () {
      final userStore = BrokerageUserStore([
        BrokerageUser(BrokerageSource.schwab, 'schwab_user', null, null),
      ], 0);
      final accountStore = AccountStore()..toggleShowBalances();
      final instStore = InstrumentPositionStore()
        ..add(
          _makeStockPosition(
            symbol: 'NVDA',
            accountNumber: '11112222',
            quantity: 25,
            avgPrice: 100,
            lastPrice: 120,
          ),
        );

      final ctx = resolveNotificationExposureContext(
        symbol: 'NVDA',
        userStore: userStore,
        accountStore: accountStore,
        instrumentPositionStore: instStore,
      );

      expect(ctx.showBalances, false);
      expect(ctx.compactBadgeLabel, 'Held · +20.0%');
      expect(ctx.compactBadgeLabel, isNot(contains('25')));
      expect(ctx.compactBadgeLabel, isNot(contains('\$')));
      expect(ctx.semanticsLabel, contains('Balances hidden'));
    });

    test('preserves signed loss percentage for short equity positions', () {
      final userStore = BrokerageUserStore([
        BrokerageUser(BrokerageSource.robinhood, 'rh_user', null, null),
      ], 0);
      final instStore = InstrumentPositionStore()
        ..add(
          _makeStockPosition(
            symbol: 'TSLA',
            accountNumber: '1234',
            quantity: -10,
            avgPrice: 200,
            lastPrice: 220,
          ),
        );

      final ctx = resolveNotificationExposureContext(
        symbol: 'TSLA',
        userStore: userStore,
        instrumentPositionStore: instStore,
      );

      expect(ctx.isShortEquity, true);
      expect(ctx.equityGainLoss, closeTo(-200, 0.001));
      expect(ctx.totalReturnPercent, closeTo(-0.10, 0.001));
      expect(ctx.compactBadgeLabel, '-10 sh · -10.0%');
    });

    test('aggregates across all accounts when aggregateAllAccounts is true',
        () {
      final userStore = BrokerageUserStore([
        BrokerageUser(BrokerageSource.robinhood, 'rh_user', null, null),
        BrokerageUser(BrokerageSource.schwab, 'schwab_user', null, null),
      ], 0, aggregateAllAccounts: true);
      final accountStore = AccountStore()..setSelectedAccountNumber('12345678');
      final instStore = InstrumentPositionStore()
        ..add(
          _makeStockPosition(
            symbol: 'MSFT',
            accountNumber: '12345678',
            quantity: 5,
            avgPrice: 400,
            lastPrice: 400,
          ),
        )
        ..add(
          _makeStockPosition(
            symbol: 'MSFT',
            accountNumber: '99999999',
            quantity: 7,
            avgPrice: 400,
            lastPrice: 400,
          ),
        );

      final ctx = resolveNotificationExposureContext(
        symbol: 'MSFT',
        userStore: userStore,
        accountStore: accountStore,
        instrumentPositionStore: instStore,
      );

      expect(ctx.isAggregateView, true);
      expect(ctx.scopeLabel, 'All Accounts');
      expect(ctx.equityQuantity, 12);
    });
  });
}
