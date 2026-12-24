import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/forex_holding_store.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/interest_store.dart';
import 'package:robinhood_options_mobile/model/option_historicals_store.dart';
import 'package:robinhood_options_mobile/model/option_instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_brokerage_service_factory.dart';
import 'package:robinhood_options_mobile/services/public_service.dart';
import 'package:robinhood_options_mobile/services/secure_token_storage.dart';

class _InMemorySecureStorage implements SecureTokenStorage {
  final Map<String, String> values = {};

  @override
  Future<void> delete({required String key}) async => values.remove(key);

  @override
  Future<String?> read({required String key}) async => values[key];

  @override
  Future<void> write({required String key, required String value}) async {
    values[key] = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (MethodCall methodCall) async => null,
    );
  });

  group('PublicService & BrokerageSource.public Tests', () {
    test(
        'AgenticTradingBrokerageServiceFactory resolves BrokerageSource.public',
        () {
      final service = AgenticTradingBrokerageServiceFactory.forSource(
          BrokerageSource.public);
      expect(service, isA<PublicService>());
    });

    test(
        'loginWithSecretKey exchanges secret for JWT, stores securely, and strips from Firestore JSON',
        () async {
      final mockClient = MockClient((request) async {
        expect(
          request.url.path,
          '/userapiauthservice/personal/access-tokens',
        );
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['secret'], 'pub_secret_123');
        expect(body['validityInMinutes'], 60);
        return http.Response(
          jsonEncode({'accessToken': 'jwt.token.abc'}),
          200,
        );
      });

      final storage = _InMemorySecureStorage();
      final service = PublicService(
        httpClient: mockClient,
        secureTokenStorage: storage,
      );
      final user = await service.loginWithSecretKey('pub_secret_123');
      expect(user.source, BrokerageSource.public);
      expect(user.credentials, isNotNull);
      expect(jsonDecode(user.credentials!)['accessToken'], 'jwt.token.abc');
      expect(storage.values[user.secureCredentialsKey], isNotNull);

      final firestoreJson = user.toFirestoreJson();
      expect(firestoreJson.containsKey('credentials'), isFalse);
      expect(firestoreJson.containsKey('secureCredentialsKey'), isFalse);

      // Roundtrip BrokerageUser.fromJson preserves BrokerageSource.public
      final roundtrip = BrokerageUser.fromJson(
        user.toJson(),
        secureTokenStorage: storage,
      );
      expect(roundtrip.source, BrokerageSource.public);
    });

    test('silently refreshes expired JWT before making portfolio requests',
        () async {
      int refreshCalls = 0;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/userapiauthservice/oauth2/token') {
          refreshCalls++;
          return http.Response(
            jsonEncode({
              'access_token': 'refreshed.jwt.xyz',
              'refresh_token': 'refresh.token.2',
              'expires_in': 3600,
            }),
            200,
          );
        }
        if (request.url.path == '/userapigateway/trading/account') {
          expect(
            request.headers['Authorization'],
            'Bearer refreshed.jwt.xyz',
          );
          return http.Response(
            jsonEncode({
              'accounts': [
                {
                  'accountId': 'pub-acc-1',
                  'accountType': 'BROKERAGE',
                  'optionsLevel': 'LEVEL_3',
                }
              ],
            }),
            200,
          );
        }
        if (request.url.path ==
            '/userapigateway/trading/pub-acc-1/portfolio/v2') {
          return http.Response(
            jsonEncode({
              'buyingPower': {
                'cashOnlyBuyingPower': '5000.00',
                'buyingPower': '10000.00',
                'optionsBuyingPower': '5000.00',
              },
              'equity': [
                {'type': 'CASH', 'value': '5000.00'},
                {'type': 'STOCK', 'value': '15000.00'},
              ],
              'positions': [
                {
                  'instrument': {'symbol': 'AAPL', 'type': 'EQUITY'},
                  'quantity': '10',
                  'currentValue': '2000.00',
                  'costBasis': {'unitCost': '180.00'},
                },
                {
                  'instrument': {
                    'symbol': 'SPX270115C06000000',
                    'type': 'OPTION',
                  },
                  'quantity': '1',
                  'currentValue': '1200.00',
                  'costBasis': {'unitCost': '10.00'},
                },
              ],
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final expiredCreds = jsonEncode({
        'authMode': 'partner_oauth',
        'accessToken': 'stale.jwt',
        'refreshToken': 'refresh.token.1',
        'expiresAtMs': DateTime.now()
            .subtract(const Duration(minutes: 5))
            .millisecondsSinceEpoch,
      });
      final storage = _InMemorySecureStorage();
      final user = BrokerageUser(
        BrokerageSource.public,
        'Public Trader',
        expiredCreds,
        null,
        secureTokenStorage: storage,
      );

      final service = PublicService(httpClient: mockClient);
      final accountStore = AccountStore();
      final portfolioStore = PortfolioStore();
      final optionStore = OptionPositionStore();
      final stockStore = InstrumentPositionStore();

      final accounts = await service.getAccounts(
        user,
        accountStore,
        portfolioStore,
        optionStore,
        instrumentPositionStore: stockStore,
      );

      expect(refreshCalls, 1);
      expect(accounts.length, 1);
      expect(accounts.first.accountNumber, 'pub-acc-1');
      expect(accounts.first.buyingPower, 10000.0);
      expect(portfolioStore.items.length, 1);
      expect(stockStore.items.length, 1);
      expect(optionStore.items.length, 1);
      expect(optionStore.items.first.symbol, 'SPX');
      expect(
        jsonDecode(user.credentials!)['accessToken'],
        'refreshed.jwt.xyz',
      );
    });

    test('fetches SPX index option expirations, chain, and Greeks', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/quotes')) {
          return http.Response(
            jsonEncode({
              'quotes': [
                {
                  'instrument': {'symbol': 'SPX', 'type': 'INDEX'},
                  'last': '6000.50',
                  'bid': '6000.00',
                  'ask': '6001.00',
                }
              ],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/option-expirations')) {
          return http.Response(
            jsonEncode({
              'expirations': ['2027-01-15']
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/option-chain')) {
          return http.Response(
            jsonEncode({
              'calls': [
                {
                  'instrument': {
                    'symbol': 'SPX270115C06000000',
                    'type': 'OPTION',
                  },
                  'strikePrice': '6000.00',
                }
              ],
              'puts': [],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/greeks')) {
          return http.Response(
            jsonEncode({
              'greeks': [
                {
                  'symbol': 'SPX270115C06000000',
                  'bid': '45.00',
                  'ask': '46.00',
                  'openInterest': 1250,
                  'greeks': {
                    'delta': 0.52,
                    'gamma': 0.012,
                    'theta': -1.45,
                    'vega': 4.80,
                    'rho': 0.21,
                    'impliedVolatility': 0.165,
                  },
                }
              ],
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final validCreds = jsonEncode({
        'authMode': 'personal_secret',
        'accessToken': 'valid.jwt',
        'expiresAtMs': DateTime.now()
            .add(const Duration(minutes: 30))
            .millisecondsSinceEpoch,
      });
      final user = BrokerageUser(
        BrokerageSource.public,
        'Public Trader',
        validCreds,
        null,
        accounts: [
          Account(
              '', 10000, 'pub-acc-1', 'BROKERAGE', 10000, 'LEVEL_3', 0, 0, 0),
        ],
      );

      final service = PublicService(httpClient: mockClient);
      final quote = await service.getQuote(user, QuoteStore(), 'SPX');
      expect(quote.symbol, 'SPX');
      expect(quote.lastTradePrice, 6000.50);

      final inst = await service.getInstrumentBySymbol(
        user,
        InstrumentStore(),
        'SPX',
      );
      expect(inst!.type, 'index');

      final options = await service
          .streamOptionInstruments(
            user,
            OptionInstrumentStore(),
            inst,
            '2027-01-15',
            'call',
            includeMarketData: true,
          )
          .first;
      expect(options.length, 1);
      expect(options.first.strikePrice, 6000.0);
      expect(options.first.optionMarketData?.delta, closeTo(0.52, 0.001));
      expect(
        options.first.optionMarketData?.impliedVolatility,
        closeTo(0.165, 0.001),
      );
    });

    test(
        'RiskGuard preflight blocks insufficient buying power and submits valid single/multi-leg orders',
        () async {
      bool orderSubmitted = false;
      final mockClient = MockClient((request) async {
        if (request.url.path.endsWith('/preflight/single-leg')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final qty = int.parse(body['quantity'] as String);
          return http.Response(
            jsonEncode({
              'estimatedCommission': 0.0,
              'regulatoryFees': {'secFee': 0.02, 'tafFee': 0.01},
              'estimatedCost': qty * 200.0,
              'buyingPowerRequirement': qty * 200.0,
              'warnings': [],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/preflight/multi-leg')) {
          return http.Response(
            jsonEncode({
              'estimatedCommission': 0.0,
              'regulatoryFees': {'orfFee': 0.05},
              'estimatedCost': 250.0,
              'buyingPowerRequirement': 250.0,
              'warnings': [],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/order')) {
          orderSubmitted = true;
          return http.Response(jsonEncode({'orderId': 'ord-pub-1'}), 200);
        }
        if (request.url.path.endsWith('/orders/ord-pub-1')) {
          if (request.method == 'DELETE') {
            return http.Response('', 204);
          }
          return http.Response(
            jsonEncode({'orderId': 'ord-pub-1', 'status': 'FILLED'}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final validCreds = jsonEncode({
        'authMode': 'personal_secret',
        'accessToken': 'valid.jwt',
        'expiresAtMs': DateTime.now()
            .add(const Duration(minutes: 30))
            .millisecondsSinceEpoch,
      });
      final account =
          Account('', 500, 'pub-acc-1', 'BROKERAGE', 500.0, 'LEVEL_3', 0, 0, 0);
      final user = BrokerageUser(
        BrokerageSource.public,
        'Public Trader',
        validCreds,
        null,
        accounts: [account],
      );
      final service = PublicService(httpClient: mockClient);
      final aapl = (await service.getInstrumentBySymbol(
        user,
        InstrumentStore(),
        'AAPL',
      ))!;

      // Quantity 5 * $200 = $1000 > $500 buyingPower -> blocked by RiskGuard preflight
      await expectLater(
        service.placeInstrumentOrder(
            user, account, aapl, 'AAPL', 'buy', 200.0, 5),
        throwsStateError,
      );
      expect(orderSubmitted, isFalse);

      // Quantity 2 * $200 = $400 <= $500 -> allowed
      final result = await service.placeInstrumentOrder(
        user,
        account,
        aapl,
        'AAPL',
        'buy',
        200.0,
        2,
      );
      expect(orderSubmitted, isTrue);
      expect(result['orderId'], 'ord-pub-1');

      // Multi-leg 2-leg order passes preflight/multi-leg
      final multiResult = await service.placeMultiLegOptionsOrder(
        user,
        account,
        [
          {
            'osiSymbol': 'AAPL270115C00200000',
            'side': 'BUY',
            'position_effect': 'OPEN',
            'ratio': 1,
          },
          {
            'osiSymbol': 'AAPL270115C00210000',
            'side': 'SELL',
            'position_effect': 'OPEN',
            'ratio': 1,
          },
        ],
        'debit',
        2.50,
        1,
      );
      expect(multiResult['orderId'], 'ord-pub-1');

      // Single-leg count (1 leg) rejected on multi-leg endpoint
      await expectLater(
        service.placeMultiLegOptionsOrder(
          user,
          account,
          [
            {'osiSymbol': 'AAPL270115C00200000', 'side': 'BUY'},
          ],
          'debit',
          2.50,
          1,
        ),
        throwsArgumentError,
      );

      final status = await service.getOrderStatus(user, account, 'ord-pub-1');
      expect(status['status'], 'FILLED');
      await service.cancelOrder(user, 'ord-pub-1');
    });

    test('getInstrumentHistoricals fetches and parses Public.com historicdata',
        () async {
      final mockClient = MockClient((request) async {
        expect(
          request.url.path,
          '/userapigateway/historicdata/EQUITY/GOOG/DAY',
        );
        expect(request.url.queryParameters['aggregation'], 'FIVE_MINUTES');
        expect(
          request.url.queryParameters['tradingSessionToggle'],
          'REGULAR_AND_EXTENDED_HOURS',
        );
        return http.Response(
          jsonEncode({
            'symbol': 'GOOG',
            'period': 'DAY',
            'previousClosePrice': '190.50',
            'preMarket': {
              'bars': [
                {
                  'timestamp': '2026-12-11T14:25:00Z',
                  'open': '191.00',
                  'close': '191.20',
                  'high': '191.30',
                  'low': '190.90',
                  'volume': '1200',
                },
              ],
            },
            'regularMarket': {
              'bars': [
                {
                  'timestamp': '2026-12-11T14:30:00Z',
                  'open': '191.20',
                  'close': '192.10',
                  'high': '192.50',
                  'low': '191.10',
                  'volume': '54000',
                },
              ],
            },
          }),
          200,
        );
      });

      final service = PublicService(
        httpClient: mockClient,
        secureTokenStorage: _InMemorySecureStorage(),
      );
      final user = BrokerageUser(
        BrokerageSource.public,
        'Public.com',
        jsonEncode({
          'authMode': 'personal_secret',
          'accessToken': 'valid.jwt.token',
          'expiresAtMs': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        }),
        null,
      );

      final store = InstrumentHistoricalsStore();
      final result = await service.getInstrumentHistoricals(
        user,
        store,
        'GOOG',
      );
      expect(result.symbol, 'GOOG');
      expect(result.span, 'day');
      expect(result.interval, '5minute');
      expect(result.previousClosePrice, 190.50);
      expect(result.historicals.length, 2);
      expect(result.historicals.first.session, 'pre');
      expect(result.historicals.last.session, 'reg');
      expect(result.historicals.last.closePrice, 192.10);
      expect(store.items.length, 1);
    });

    test(
        'getDividends, getInterests, getPortfolioHistoricals, getOptionHistoricals, and Crypto use Public.com APIs',
        () async {
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path == '/userapigateway/trading/pub-acc-1/history') {
          return http.Response(
            jsonEncode({
              'transactions': [
                {
                  'id': 'tx-div-1',
                  'type': 'DIVIDEND',
                  'symbol': 'AAPL',
                  'netAmount': '12.50',
                  'timestamp': '2026-12-10T12:00:00Z',
                  'state': 'PAID',
                },
                {
                  'id': 'tx-int-1',
                  'type': 'INTEREST',
                  'netAmount': '4.25',
                  'timestamp': '2026-12-11T12:00:00Z',
                  'description': 'High-Yield Cash Interest',
                },
              ],
            }),
            200,
          );
        }
        if (path == '/userapigateway/trading/pub-acc-1/portfolio/v2') {
          return http.Response(
            jsonEncode({
              'buyingPower': {'cashOnlyBuyingPower': '1000.00'},
              'equity': [
                {'value': '1500.00'},
              ],
              'positions': [
                {
                  'instrument': {'symbol': 'AAPL', 'type': 'EQUITY'},
                  'quantity': '2',
                },
                {
                  'instrument': {
                    'symbol': 'BTC-USD',
                    'type': 'CRYPTO',
                    'name': 'Bitcoin',
                  },
                  'quantity': '0.05',
                  'costBasis': {'totalCost': '3000.00'},
                  'lastPrice': {'lastPrice': '95000.00'},
                },
              ],
              'orders': [
                {
                  'orderId': 'crypto-ord-1',
                  'instrument': {'symbol': 'BTC-USD', 'type': 'CRYPTO'},
                  'side': 'BUY',
                  'type': 'LIMIT',
                  'status': 'OPEN',
                  'quantity': '0.01',
                  'limitPrice': '90000.00',
                },
              ],
            }),
            200,
          );
        }
        if (path == '/userapigateway/historicdata/EQUITY/AAPL/DAY') {
          return http.Response(
            jsonEncode({
              'regularMarket': {
                'bars': [
                  {
                    'timestamp': '2026-12-11T14:30:00Z',
                    'open': '248.00',
                    'close': '250.00',
                    'high': '251.00',
                    'low': '247.50',
                    'volume': '1000',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (path ==
            '/userapigateway/historicdata/OPTION/AAPL270115C00250000/DAY') {
          return http.Response(
            jsonEncode({
              'previousClosePrice': '5.10',
              'regularMarket': {
                'bars': [
                  {
                    'timestamp': '2026-12-11T14:30:00Z',
                    'open': '5.20',
                    'close': '5.45',
                    'high': '5.50',
                    'low': '5.15',
                    'volume': '200',
                  },
                ],
              },
            }),
            200,
          );
        }
        if (path == '/userapigateway/historicdata/CRYPTO/BTC-USD/DAY') {
          return http.Response(
            jsonEncode({
              'bars': [
                {
                  'timestamp': '2026-12-11T14:30:00Z',
                  'open': '94000.00',
                  'close': '95000.00',
                  'high': '95500.00',
                  'low': '93800.00',
                  'volume': '50',
                },
              ],
            }),
            200,
          );
        }
        if (path == '/userapigateway/marketdata/pub-acc-1/quotes') {
          return http.Response(
            jsonEncode({
              'quotes': [
                {
                  'instrument': {'symbol': 'BTC-USD', 'type': 'CRYPTO'},
                  'last': '95000.00',
                  'bid': '94990.00',
                  'ask': '95010.00',
                },
              ],
            }),
            200,
          );
        }
        if (path == '/userapigateway/trading/pub-acc-1/order') {
          return http.Response(
            jsonEncode({'orderId': 'crypto-placed-1'}),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final service = PublicService(
        httpClient: mockClient,
        secureTokenStorage: _InMemorySecureStorage(),
      );
      final user = BrokerageUser(
        BrokerageSource.public,
        'Public.com',
        jsonEncode({
          'authMode': 'personal_secret',
          'accessToken': 'valid.jwt.token',
          'expiresAtMs': DateTime.now()
              .add(const Duration(hours: 1))
              .millisecondsSinceEpoch,
        }),
        null,
        accounts: [
          Account(
              '', 1000, 'pub-acc-1', 'BROKERAGE', 1000.0, 'LEVEL_3', 0, 0, 0),
        ],
      );

      final dividends = await service.getDividends(
        user,
        DividendStore(),
        InstrumentStore(),
      );
      expect(dividends.length, 1);
      expect(dividends.first['amount'], '12.50');
      expect(dividends.first['symbol'], 'AAPL');

      final interests = await service.getInterests(user, InterestStore());
      expect(interests.length, 1);
      expect(interests.first['amount']['amount'], '4.25');

      final portfolioHist = await service.getPortfolioHistoricals(
        user,
        PortfolioHistoricalsStore(),
        'pub-acc-1',
        Bounds.trading,
        ChartDateSpan.day,
      );
      expect(portfolioHist.equityHistoricals.length, 1);
      expect(portfolioHist.equityHistoricals.first.closeEquity, 1500.0);

      final optionHist = await service.getOptionHistoricals(
        user,
        OptionHistoricalsStore(),
        ['AAPL270115C00250000'],
      );
      expect(optionHist.historicals.length, 1);
      expect(optionHist.previousClosePrice, 5.10);

      final cryptoHoldings = await service.getNummusHoldings(
        user,
        ForexHoldingStore(),
      );
      expect(cryptoHoldings.length, 1);
      expect(cryptoHoldings.first.currencyCode, 'BTC');

      final cryptoQuote = await service.getForexQuote(user, 'BTC-USD');
      expect(cryptoQuote.markPrice, 95000.0);

      final cryptoHist = await service.getForexHistoricals(user, 'BTC-USD');
      expect(cryptoHist.historicals.length, 1);

      final cryptoOrders = await service.getForexOrders(user);
      expect(cryptoOrders.length, 1);
      expect(cryptoOrders.first.currencyPairId, 'BTC-USD');

      final placed = await service.placeForexOrder(
        user,
        'BTC-USD',
        'BUY',
        90000.0,
        0.01,
      );
      expect(placed['orderId'], 'crypto-placed-1');
    });
  });
}
