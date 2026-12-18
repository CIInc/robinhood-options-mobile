import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/services/schwab_service.dart';

void main() {
  final service = SchwabService();
  final user = BrokerageUser(
    BrokerageSource.schwab,
    'schwab_test',
    null,
    null,
  );
  final account = Account.fromSchwabJson({
    'securitiesAccount': {
      'accountNumber': '12345678',
      'type': 'MARGIN',
      'currentBalances': {'cashBalance': 10000.0, 'buyingPower': 20000.0},
    },
  });

  group('SchwabService Parity', () {
    test('replaceEquityOrder sends PUT payload to Schwab orders endpoint',
        () async {
      late Uri capturedUri;
      late Map<String, dynamic> capturedBody;
      final client = MockClient((req) async {
        capturedUri = req.url;
        capturedBody = jsonDecode(req.body) as Map<String, dynamic>;
        expect(req.method, 'PUT');
        return http.Response('{"status":"replaced"}', 200);
      });

      final order = InstrumentOrder.fromJson({
        'id': 'ORD-100',
        'state': 'working',
        'type': 'limit',
        'side': 'buy',
        'time_in_force': 'gtc',
        'trigger': 'immediate',
        'price': '180.00',
        'quantity': '2',
        'cumulative_quantity': '0',
        'average_price': '180.00',
        'fees': '0',
        'executions': [],
        'symbol': 'AAPL',
      })
        ..instrumentObj = Instrument.forSymbol('AAPL');

      final res = await service.replaceEquityOrder(
        user,
        account,
        order,
        price: 185.5,
        quantity: 3,
        httpClient: client,
      );

      expect(
        capturedUri.path,
        '/trader/v1/accounts/12345678/orders/ORD-100',
      );
      expect(capturedBody['orderType'], 'LIMIT');
      expect(capturedBody['duration'], 'GOOD_TILL_CANCEL');
      expect(capturedBody['price'], '185.50');
      expect(capturedBody['orderLegCollection'][0]['quantity'], 3);
      expect(
        capturedBody['orderLegCollection'][0]['instrument']['symbol'],
        'AAPL',
      );
      expect(res['status'], 'replaced');
    });

    test('replaceOptionOrder sends OPTION PUT payload and handles 400 error',
        () async {
      final okClient = MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        expect(req.method, 'PUT');
        expect(
          body['orderLegCollection'][0]['instrument']['assetType'],
          'OPTION',
        );
        expect(
          body['orderLegCollection'][0]['instrument']['symbol'],
          'NVDA',
        );
        return http.Response('', 201);
      });

      final optOrder = OptionOrder.fromJson({
        'id': 'OPT-200',
        'ref_id': 'REF-1',
        'chain_id': 'CHAIN-1',
        'chain_symbol': 'NVDA',
        'direction': 'debit',
        'legs': [
          {
            'id': 'LEG-1',
            'option': 'OPT-URL',
            'side': 'buy',
            'position_effect': 'open',
            'option_type': 'call',
            'strike_price': '140.00',
            'expiration_date': '2027-01-15',
            'ratio_quantity': 1,
            'long_strategy_code': 'L1',
            'short_strategy_code': 'S1',
            'executions': [],
          }
        ],
        'type': 'limit',
        'price': '2.50',
        'quantity': '1',
        'processed_quantity': '0',
        'state': 'working',
        'time_in_force': 'gfd',
        'trigger': 'immediate',
        'strategy': 'long_call',
      });

      final res = await service.replaceOptionOrder(
        user,
        account,
        optOrder,
        price: 2.75,
        quantity: 2,
        httpClient: okClient,
      );
      expect(res['status'], 'success');

      final errClient =
          MockClient((_) async => http.Response('Bad order', 400));
      expect(
        () => service.replaceOptionOrder(
          user,
          account,
          optOrder,
          price: 2.75,
          quantity: 2,
          httpClient: errClient,
        ),
        throwsException,
      );
    });

    test('watchlist, option batch, and portfolio historicals do not throw',
        () async {
      expect(await service.getOptionInstrumentByIds(user, ['1']), isEmpty);
      expect(await service.getOptionMarketDataByIds(user, ['1']), isEmpty);
      expect(await service.getAggregateOptionPositions(user), isEmpty);

      final lists = await service
          .streamLists(user, InstrumentStore(), QuoteStore())
          .first;
      expect(lists, isEmpty);

      final wl = await service.getList('Tech', user);
      expect(wl.displayName, 'Tech');

      final store = PortfolioHistoricalsStore();
      final hist = await service.getPortfolioPerformance(
        user,
        store,
        '12345678',
      );
      expect(hist.span, 'day');
      expect(store.items, isNotEmpty);
    });
  });
}
