import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/risk_circuit_breaker_config.dart';
import 'package:robinhood_options_mobile/model/schwab_strategy_chain.dart';
import 'package:robinhood_options_mobile/services/public_service.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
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

BrokerageUser _buildPublicUser({
  Account? account,
  SecureTokenStorage? storage,
  String accessToken = 'valid.jwt.token',
  Duration ttl = const Duration(minutes: 30),
}) {
  final acc = account ??
      Account(
        'https://api.public.com/userapigateway/trading/pub-acc-1',
        10000,
        'pub-acc-1',
        'BROKERAGE',
        10000,
        'LEVEL_3',
        0,
        0,
        0,
        totalValue: 25000,
      );
  final creds = jsonEncode({
    'authMode': 'personal_secret',
    'accessToken': accessToken,
    'expiresAtMs': DateTime.now().add(ttl).millisecondsSinceEpoch,
  });
  return BrokerageUser(
    BrokerageSource.public,
    'Public Parity User',
    creds,
    null,
    accounts: [acc],
    secureTokenStorage: storage,
  );
}

OptionInstrument _buildOptionInstrument({
  required String osi,
  required String underlying,
  required double strike,
  String type = 'call',
}) {
  return OptionInstrument(
    underlying,
    underlying,
    DateTime.now(),
    DateTime(2027, 1, 15),
    osi,
    null,
    const MinTicks(0.01, 0.05, 3.0),
    'tradable',
    'active',
    strike,
    'tradable',
    type,
    DateTime.now(),
    'https://api.public.com/userapigateway/marketdata/options/$osi',
    null,
    'long_$type',
    'short_$type',
  );
}

Instrument _buildEquityInstrument(String symbol) {
  return Instrument(
    id: symbol,
    url: 'https://api.public.com/userapigateway/marketdata/instruments/$symbol',
    quote: 'https://api.public.com/userapigateway/marketdata/quotes/$symbol',
    fundamentals: '',
    splits: '',
    state: 'active',
    market: '',
    simpleName: symbol,
    name: symbol,
    tradeable: true,
    tradability: 'tradable',
    symbol: symbol,
    bloombergUnique: '',
    country: 'US',
    type: 'equity',
    rhsTradability: 'tradable',
    fractionalTradability: 'tradable',
    isSpac: false,
    isTest: false,
    ipoAccessSupportsDsp: false,
    dateCreated: DateTime.now(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (MethodCall methodCall) async => null,
    );
  });

  group('PublicService Options Chain, Preview & Order-Replace Parity (#378)',
      () {
    test('getOptionInstrumentByIds parses OSI symbols and attaches Greeks',
        () async {
      final requestedOsis = <String>[];
      final mockClient = MockClient((request) async {
        expect(
            request.url.path, '/userapigateway/optiondetails/pub-acc-1/greeks');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        requestedOsis
            .addAll((body['osiSymbols'] as List).map((e) => e.toString()));
        return http.Response(
          jsonEncode({
            'greeks': [
              {
                'symbol': 'AAPL270115C00200000',
                'bid': '12.00',
                'ask': '12.40',
                'openInterest': 4200,
                'volume': 310,
                'greeks': {
                  'delta': 0.58,
                  'gamma': 0.025,
                  'theta': -0.14,
                  'vega': 0.31,
                  'rho': 0.09,
                  'impliedVolatility': 0.28,
                },
              },
              {
                'symbol': 'AAPL270115P00190000',
                'bid': '4.50',
                'ask': '4.70',
                'openInterest': 1950,
                'volume': 140,
                'greeks': {
                  'delta': -0.32,
                  'gamma': 0.021,
                  'theta': -0.10,
                  'vega': 0.27,
                  'rho': -0.06,
                  'impliedVolatility': 0.30,
                },
              },
            ],
          }),
          200,
        );
      });

      final service = PublicService(httpClient: mockClient);
      final user = _buildPublicUser();

      final results = await service.getOptionInstrumentByIds(user, [
        'AAPL270115C00200000',
        'INVALID_SYMBOL',
        'AAPL270115P00190000',
        'AAPL270115C00200000',
      ]);

      expect(requestedOsis, ['AAPL270115C00200000', 'AAPL270115P00190000']);
      expect(results.length, 2);
      expect(results[0].chainSymbol, 'AAPL');
      expect(results[0].strikePrice, 200.0);
      expect(results[0].type, 'call');
      expect(results[0].optionMarketData?.delta, closeTo(0.58, 0.001));
      expect(results[0].optionMarketData?.openInterest, 4200);
      expect(results[1].type, 'put');
      expect(results[1].strikePrice, 190.0);
      expect(results[1].optionMarketData?.delta, closeTo(-0.32, 0.001));
    });

    test(
        'refreshOptionMarketData updates Greeks for stored and OSI-synthesized positions',
        () async {
      final mockClient = MockClient((request) async {
        expect(
            request.url.path, '/userapigateway/optiondetails/pub-acc-1/greeks');
        return http.Response(
          jsonEncode({
            'greeks': [
              {
                'symbol': 'MSFT270115C00420000',
                'bid': '18.00',
                'ask': '18.50',
                'openInterest': 800,
                'volume': 95,
                'greeks': {
                  'delta': 0.61,
                  'gamma': 0.015,
                  'theta': -0.22,
                  'vega': 0.44,
                  'rho': 0.12,
                  'impliedVolatility': 0.24,
                },
              },
              {
                'symbol': 'SPY270115P00550000',
                'bid': '7.20',
                'ask': '7.40',
                'openInterest': 5100,
                'volume': 640,
                'greeks': {
                  'delta': -0.29,
                  'gamma': 0.011,
                  'theta': -0.18,
                  'vega': 0.52,
                  'rho': -0.08,
                  'impliedVolatility': 0.19,
                },
              },
            ],
          }),
          200,
        );
      });

      final service = PublicService(httpClient: mockClient);
      final user = _buildPublicUser();
      final posStore = OptionPositionStore();
      final instStore = OptionInstrumentStore();

      final posWithInstrument = OptionAggregatePosition(
        'url-1',
        'MSFT270115C00420000',
        user.accounts.first.url,
        'MSFT',
        'long_call',
        15.0,
        const [],
        1.0,
        15.0,
        1.0,
        'debit',
        'debit',
        100.0,
        DateTime.now(),
        DateTime.now(),
        'long_call',
      )..optionInstrument = _buildOptionInstrument(
          osi: 'MSFT270115C00420000',
          underlying: 'MSFT',
          strike: 420.0,
        );

      final posWithoutInstrument = OptionAggregatePosition(
        'url-2',
        'SPY270115P00550000',
        user.accounts.first.url,
        'SPY',
        'long_put',
        6.5,
        const [],
        2.0,
        6.5,
        2.0,
        'debit',
        'debit',
        100.0,
        DateTime.now(),
        DateTime.now(),
        'long_put',
      );

      posStore.addOrUpdate(posWithInstrument);
      posStore.addOrUpdate(posWithoutInstrument);

      final updated =
          await service.refreshOptionMarketData(user, posStore, instStore);
      expect(updated.length, 2);
      expect(
        updated[0].optionInstrument?.optionMarketData?.delta,
        closeTo(0.61, 0.001),
      );
      expect(
        updated[1].optionInstrument?.optionMarketData?.delta,
        closeTo(-0.29, 0.001),
      );
      expect(
        updated[1].optionInstrument?.optionMarketData?.impliedVolatility,
        closeTo(0.19, 0.001),
      );
      expect(instStore.items.length, 2);
    });

    test(
        'getStrategyOptionChain builds VERTICAL and STRADDLE SchwabStrategyChain packages',
        () async {
      final mockClient = MockClient((request) async {
        final path = request.url.path;
        if (path.endsWith('/quotes')) {
          return http.Response(
            jsonEncode({
              'quotes': [
                {
                  'instrument': {'symbol': 'SPX', 'type': 'INDEX'},
                  'last': '6000.00',
                  'bid': '5999.50',
                  'ask': '6000.50',
                },
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/option-expirations')) {
          return http.Response(
            jsonEncode({
              'expirations': ['2027-01-15'],
            }),
            200,
          );
        }
        if (path.endsWith('/option-chain')) {
          return http.Response(
            jsonEncode({
              'calls': [
                {
                  'instrument': {
                    'symbol': 'SPX270115C06000000',
                    'type': 'OPTION',
                  },
                  'strikePrice': '6000.00',
                },
                {
                  'instrument': {
                    'symbol': 'SPX270115C06010000',
                    'type': 'OPTION',
                  },
                  'strikePrice': '6010.00',
                },
              ],
              'puts': [
                {
                  'instrument': {
                    'symbol': 'SPX270115P06000000',
                    'type': 'OPTION',
                  },
                  'strikePrice': '6000.00',
                },
              ],
            }),
            200,
          );
        }
        if (path.endsWith('/greeks')) {
          return http.Response(
            jsonEncode({
              'greeks': [
                {
                  'symbol': 'SPX270115C06000000',
                  'bid': '45.00',
                  'ask': '46.00',
                  'openInterest': 1200,
                  'greeks': {
                    'delta': 0.52,
                    'gamma': 0.012,
                    'theta': -1.40,
                    'vega': 4.80,
                    'rho': 0.21,
                    'impliedVolatility': 0.16,
                  },
                },
                {
                  'symbol': 'SPX270115C06010000',
                  'bid': '39.00',
                  'ask': '40.00',
                  'openInterest': 950,
                  'greeks': {
                    'delta': 0.42,
                    'gamma': 0.011,
                    'theta': -1.30,
                    'vega': 4.50,
                    'rho': 0.18,
                    'impliedVolatility': 0.158,
                  },
                },
                {
                  'symbol': 'SPX270115P06000000',
                  'bid': '41.00',
                  'ask': '42.00',
                  'openInterest': 1100,
                  'greeks': {
                    'delta': -0.48,
                    'gamma': 0.012,
                    'theta': -1.35,
                    'vega': 4.70,
                    'rho': -0.19,
                    'impliedVolatility': 0.165,
                  },
                },
              ],
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final service = PublicService(httpClient: mockClient);
      final user = _buildPublicUser();

      final vertical = await service.getStrategyOptionChain(
        user,
        'SPX',
        strategy: 'VERTICAL',
        contractType: 'CALL',
        interval: 10.0,
      );
      expect(vertical, isA<SchwabStrategyChain>());
      expect(vertical.isIndex, isTrue);
      expect(vertical.strategyType, SchwabStrategyType.vertical);
      expect(vertical.underlyingPrice, 6000.0);
      expect(vertical.monthlyStrategies.length, 1);
      final vPkg = vertical.monthlyStrategies.first.packages.first;
      expect(vPkg.strategyStrike, '6000.00/6010.00');
      expect(vPkg.delta, closeTo(0.10, 0.001));
      expect(vPkg.primaryLeg?.symbol, 'SPX270115C06000000');
      expect(vPkg.secondaryLeg?.symbol, 'SPX270115C06010000');

      final straddle = await service.getStrategyOptionChain(
        user,
        'SPX',
        strategy: 'STRADDLE',
      );
      expect(straddle.strategyType, SchwabStrategyType.straddle);
      final sPkg = straddle.monthlyStrategies.first.packages.first;
      expect(sPkg.strategyStrike, '6000.00');
      expect(sPkg.delta, closeTo(0.04, 0.001));
      expect(sPkg.bid, closeTo(86.0, 0.001));
    });

    test(
        'previewSingleLegOptionsOrder and previewMultiLegOptionsOrder enforce endpoint routing and leg limits',
        () async {
      final hitPaths = <String>[];
      final mockClient = MockClient((request) async {
        hitPaths.add(request.url.path);
        if (request.url.path.endsWith('/preflight/single-leg')) {
          return http.Response(
            jsonEncode({
              'estimatedCommission': 0.0,
              'regulatoryFees': {'orfFee': 0.03, 'tafFee': 0.01},
              'estimatedCost': 520.0,
              'buyingPowerRequirement': 520.0,
              'buyingPower': 9480.0,
              'warnings': [],
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/preflight/multi-leg')) {
          return http.Response(
            jsonEncode({
              'estimatedCommission': 0.0,
              'regulatoryFees': {'orfFee': 0.06},
              'estimatedCost': 210.0,
              'buyingPowerRequirement': 500.0,
              'buyingPower': 9500.0,
              'warnings': ['Wide bid-ask spread'],
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final service = PublicService(httpClient: mockClient);
      final user = _buildPublicUser();
      final account = user.accounts.first;
      final callOpt = _buildOptionInstrument(
        osi: 'AAPL270115C00200000',
        underlying: 'AAPL',
        strike: 200.0,
      );

      final singlePreview = await service.previewSingleLegOptionsOrder(
        user,
        account,
        callOpt,
        'buy',
        'open',
        'debit',
        5.20,
        1,
      );
      expect(singlePreview.buyingPowerRequirement, 520.0);
      expect(singlePreview.totalFees, closeTo(0.04, 0.001));
      expect(singlePreview.hasBlockingWarnings, isFalse);

      final multiPreview = await service.previewMultiLegOptionsOrder(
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
        2.10,
        1,
      );
      expect(multiPreview.buyingPowerRequirement, 500.0);
      expect(multiPreview.totalFees, closeTo(0.06, 0.001));
      expect(multiPreview.warnings, ['Wide bid-ask spread']);
      expect(multiPreview.hasBlockingWarnings, isFalse);

      expect(hitPaths, [
        '/userapigateway/trading/pub-acc-1/preflight/single-leg',
        '/userapigateway/trading/pub-acc-1/preflight/multi-leg',
      ]);

      await expectLater(
        service.previewMultiLegOptionsOrder(
          user,
          account,
          [
            {'osiSymbol': 'AAPL270115C00200000', 'side': 'BUY'},
          ],
          'debit',
          2.10,
          1,
        ),
        throwsArgumentError,
      );
    });

    test(
        'replaceEquityOrder and replaceOptionOrder run preflight RiskGuard before PUT',
        () async {
      final calls = <String>[];
      bool forceBlockingWarning = false;
      final mockClient = MockClient((request) async {
        calls.add('${request.method} ${request.url.path}');
        if (request.url.path.endsWith('/preflight/single-leg') ||
            request.url.path.endsWith('/preflight/multi-leg')) {
          return http.Response(
            jsonEncode({
              'estimatedCommission': 0.0,
              'regulatoryFees': 0.02,
              'estimatedCost': 300.0,
              'buyingPowerRequirement': 300.0,
              'warnings': forceBlockingWarning
                  ? ['Insufficient buying power for order']
                  : [],
            }),
            200,
          );
        }
        if (request.method == 'PUT' && request.url.path.contains('/orders/')) {
          return http.Response(
            jsonEncode({'orderId': 'replaced-1', 'status': 'REPLACED'}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final service = PublicService(httpClient: mockClient);
      final user = _buildPublicUser();
      final account = user.accounts.first;

      final equityOrder = InstrumentOrder(
        'eq-ord-1',
        'eq-ord-1',
        '',
        account.accountNumber,
        '',
        '',
        '',
        'AAPL',
        0,
        195.0,
        0,
        'OPEN',
        null,
        'LIMIT',
        'BUY',
        'gtc',
        'immediate',
        195.0,
        null,
        2,
        null,
        DateTime.now(),
        DateTime.now(),
        null,
      )..instrumentObj = _buildEquityInstrument('AAPL');

      final eqReplaced = await service.replaceEquityOrder(
        user,
        account,
        equityOrder,
        price: 196.50,
        quantity: 3,
      );
      expect(eqReplaced['status'], 'REPLACED');

      final singleOptOrder = OptionOrder(
        'opt-ord-1',
        'AAPL',
        'AAPL',
        '',
        0,
        'debit',
        [
          OptionLeg(
            'leg-1',
            null,
            'long',
            'AAPL270115C00200000',
            'open',
            1,
            'buy',
            DateTime(2027, 1, 15),
            200.0,
            'call',
            const [],
          ),
        ],
        1,
        5.0,
        0,
        5.0,
        0,
        1,
        'opt-ord-1',
        'OPEN',
        'gtc',
        'immediate',
        'LIMIT',
        null,
        null,
        null,
        null,
        DateTime.now(),
        DateTime.now(),
      );
      final singleReplaced = await service.replaceOptionOrder(
        user,
        account,
        singleOptOrder,
        price: 5.25,
        quantity: 2,
      );
      expect(singleReplaced['status'], 'REPLACED');

      final multiOptOrder = OptionOrder(
        'opt-ord-2',
        'AAPL',
        'AAPL',
        '',
        0,
        'debit',
        [
          OptionLeg(
            'leg-1',
            null,
            'long',
            'AAPL270115C00200000',
            'open',
            1,
            'buy',
            DateTime(2027, 1, 15),
            200.0,
            'call',
            const [],
          ),
          OptionLeg(
            'leg-2',
            null,
            'short',
            'AAPL270115C00210000',
            'open',
            1,
            'sell',
            DateTime(2027, 1, 15),
            210.0,
            'call',
            const [],
          ),
        ],
        1,
        2.5,
        0,
        2.5,
        0,
        1,
        'opt-ord-2',
        'OPEN',
        'gtc',
        'immediate',
        'LIMIT',
        null,
        null,
        null,
        null,
        DateTime.now(),
        DateTime.now(),
      );
      final multiReplaced = await service.replaceOptionOrder(
        user,
        account,
        multiOptOrder,
        price: 2.75,
        quantity: 1,
      );
      expect(multiReplaced['status'], 'REPLACED');

      expect(calls, [
        'POST /userapigateway/trading/pub-acc-1/preflight/single-leg',
        'PUT /userapigateway/trading/pub-acc-1/orders/eq-ord-1',
        'POST /userapigateway/trading/pub-acc-1/preflight/single-leg',
        'PUT /userapigateway/trading/pub-acc-1/orders/opt-ord-1',
        'POST /userapigateway/trading/pub-acc-1/preflight/multi-leg',
        'PUT /userapigateway/trading/pub-acc-1/orders/opt-ord-2',
      ]);

      // Blocking warning must stop PUT before it is sent
      calls.clear();
      forceBlockingWarning = true;
      await expectLater(
        service.replaceEquityOrder(
          user,
          account,
          equityOrder,
          price: 199.0,
          quantity: 1,
        ),
        throwsStateError,
      );
      expect(calls, [
        'POST /userapigateway/trading/pub-acc-1/preflight/single-leg',
      ]);
    });

    test(
        'RiskCircuitBreakerService blocks order placement and replacement when tripped',
        () async {
      bool httpCalled = false;
      final mockClient = MockClient((request) async {
        httpCalled = true;
        return http.Response('{}', 200);
      });

      final circuitBreaker = RiskCircuitBreakerService(
        initialConfig: RiskCircuitBreakerConfig(
          enabled: true,
          isTripped: true,
          tripReason: 'Max daily loss reached.',
        ),
      );
      final service = PublicService(
        httpClient: mockClient,
        riskCircuitBreakerService: circuitBreaker,
      );
      final user = _buildPublicUser();
      final account = user.accounts.first;
      final aapl = _buildEquityInstrument('AAPL');
      final callOpt = _buildOptionInstrument(
        osi: 'AAPL270115C00200000',
        underlying: 'AAPL',
        strike: 200.0,
      );

      await expectLater(
        service.placeInstrumentOrder(
            user, account, aapl, 'AAPL', 'buy', 190, 1),
        throwsStateError,
      );
      await expectLater(
        service.placeOptionsOrder(
          user,
          account,
          callOpt,
          'buy',
          'open',
          'debit',
          5.0,
          1,
        ),
        throwsStateError,
      );
      await expectLater(
        service.placeMultiLegOptionsOrder(
          user,
          account,
          [
            {'osiSymbol': 'AAPL270115C00200000', 'side': 'BUY'},
            {'osiSymbol': 'AAPL270115C00210000', 'side': 'SELL'},
          ],
          'debit',
          2.0,
          1,
        ),
        throwsStateError,
      );
      await expectLater(
        service.replaceOrder(user, account, 'ord-1', {'quantity': '2'}),
        throwsStateError,
      );
      expect(httpCalled, isFalse);
    });

    test(
        'SecureTokenStorage isolates Public.com credentials and strips them from Firestore payloads',
        () async {
      final storage = _InMemorySecureStorage();
      final mockClient = MockClient((request) async {
        if (request.url.path == '/userapiauthservice/personal/access-tokens') {
          return http.Response(
            jsonEncode({'accessToken': 'jwt.initial.token'}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final service = PublicService(
        httpClient: mockClient,
        secureTokenStorage: storage,
      );
      final user = await service.loginWithSecretKey('pub_super_secret');

      final stored = await storage.read(key: user.secureCredentialsKey);
      expect(stored, isNotNull);
      expect(jsonDecode(stored!)['secretKey'], 'pub_super_secret');
      expect(jsonDecode(stored)['accessToken'], 'jwt.initial.token');

      final firestoreJson = user.toFirestoreJson();
      expect(firestoreJson.containsKey('credentials'), isFalse);
      expect(firestoreJson.containsKey('secureCredentialsKey'), isFalse);
      expect(jsonEncode(firestoreJson), isNot(contains('pub_super_secret')));
      expect(jsonEncode(firestoreJson), isNot(contains('jwt.initial.token')));
    });
  });
}
