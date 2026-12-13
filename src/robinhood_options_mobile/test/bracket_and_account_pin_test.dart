import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/services/public_service.dart';
import 'package:robinhood_options_mobile/services/schwab_service.dart';
import 'package:robinhood_options_mobile/services/secure_token_storage.dart';

class _MemoryStorage implements SecureTokenStorage {
  final Map<String, String> data = {};

  @override
  Future<void> delete({required String key}) async => data.remove(key);

  @override
  Future<String?> read({required String key}) async => data[key];

  @override
  Future<void> write({required String key, required String value}) async =>
      data[key] = value;
}

Instrument _dummyInstrument(String symbol) => Instrument(
      id: symbol,
      url: '',
      quote: '',
      fundamentals: '',
      splits: '',
      state: 'active',
      market: 'XNAS',
      simpleName: symbol,
      name: symbol,
      tradeable: true,
      tradability: 'tradable',
      symbol: symbol,
      bloombergUnique: '',
      marginInitialRatio: 0.5,
      maintenanceRatio: 0.25,
      country: 'US',
      dayTradeRatio: 0.25,
      listDate: null,
      minTickSize: null,
      type: 'stock',
      tradeableChainId: null,
      rhsTradability: 'tradable',
      fractionalTradability: 'tradable',
      defaultCollarFraction: 0.05,
      ipoAccessStatus: null,
      ipoAccessCobDeadline: null,
      ipoS1Url: null,
      ipoRoadshowUrl: null,
      isSpac: false,
      isTest: false,
      ipoAccessSupportsDsp: false,
      dateCreated: DateTime.now(),
    );

void main() {
  group('Authoritative Live Account Pinning & Public.com Support (#108)', () {
    test(
        'AgenticTradingConfig serializes liveAccountPin and PaperQuoteSource.public',
        () {
      final config = AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        paperTradingMode: false,
        paperQuoteSource: PaperQuoteSource.public,
        liveAccountPin: 'public:pub-acc-1',
      );
      final roundtrip = AgenticTradingConfig.fromJson(config.toJson());
      expect(roundtrip.paperQuoteSource, PaperQuoteSource.public);
      expect(roundtrip.liveAccountPin, 'public:pub-acc-1');

      final cleared = roundtrip.copyWith(clearLiveAccountPin: true);
      expect(cleared.liveAccountPin, isNull);
    });

    test(
        'resolveLiveExecutionUser enforces pinned Robinhood, Schwab, and Public.com accounts',
        () {
      final rhUser = BrokerageUser(
        BrokerageSource.robinhood,
        'rh_user',
        '{}',
        null,
        accounts: [
          Account('', 1000, 'rh-1', 'cash', 1000, '0', 0, 0, 0),
        ],
      );
      final pubUser = BrokerageUser(
        BrokerageSource.public,
        'Public.com',
        '{}',
        null,
        accounts: [
          Account('', 2000, 'pub-1', 'BROKERAGE', 2000, 'LEVEL_3', 0, 0, 0),
        ],
      );
      final store = BrokerageUserStore([rhUser, pubUser], 0);

      expect(
          AgenticTradingProvider.supportsAutoTradingBrokerage(
              BrokerageSource.public),
          isTrue);
      expect(
        AgenticTradingProvider.resolveLiveExecutionUser(
          userStore: store,
          liveAccountPin: 'public:pub-1',
        ),
        pubUser,
      );
      expect(
        AgenticTradingProvider.resolveLiveExecutionUser(
          userStore: store,
          liveAccountPin: 'schwab',
        ),
        isNull,
      );
      expect(
        AgenticTradingProvider.resolvePaperQuoteUser(
          userStore: store,
          source: PaperQuoteSource.public,
        ),
        pubUser,
      );
    });
  });

  group('Broker-Native OTOCO & OCO Orders (#108)', () {
    test('SchwabService builds native OCO exit payload', () {
      final schwab = SchwabService();
      final payload = schwab.buildOcoExitPayload(
        'AAPL',
        'sell',
        10,
        takeProfitPrice: 220.0,
        stopLossPrice: 185.0,
      );
      expect(payload['orderStrategyType'], 'OCO');
      final children = payload['childOrderStrategies'] as List<dynamic>;
      expect(children.length, 2);
      expect(children[0]['orderType'], 'LIMIT');
      expect(children[0]['price'], '220.00');
      expect(children[1]['orderType'], 'STOP');
      expect(children[1]['stopPrice'], '185.00');
    });

    test(
        'PublicService placeBracketOrder and placeOcoOrder run RiskGuard preflight and submit orders',
        () async {
      final postedPaths = <String>[];
      final mockClient = MockClient((request) async {
        postedPaths.add(request.url.path);
        if (request.url.path.contains('preflight/single-leg')) {
          return http.Response(
            jsonEncode({
              'estimatedCommission': 0.0,
              'regulatoryFees': 0.01,
              'estimatedCost': 1000.0,
              'buyingPowerRequirement': 1000.0,
              'remainingBuyingPower': 4000.0,
            }),
            200,
          );
        }
        if (request.url.path == '/userapigateway/trading/pub-1/order') {
          return http.Response(
            jsonEncode({'orderId': 'pub-ord-${postedPaths.length}'}),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final service = PublicService(
        httpClient: mockClient,
        secureTokenStorage: _MemoryStorage(),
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
          Account('', 5000, 'pub-1', 'BROKERAGE', 5000.0, 'LEVEL_3', 0, 0, 0),
        ],
      );
      final account = user.accounts.first;
      final inst = _dummyInstrument('AAPL');

      final bracket = await service.placeBracketOrder(
        user,
        account,
        inst,
        'AAPL',
        'buy',
        200.0,
        5,
        takeProfitPrice: 220.0,
        stopLossPrice: 190.0,
      );
      expect(bracket['mode'], 'public_entry_plus_stop');
      expect(bracket['takeProfitPrice'], 220.0);
      expect(bracket['stopLossPrice'], 190.0);

      final oco = await service.placeOcoOrder(
        user,
        account,
        inst,
        'AAPL',
        'sell',
        5,
        takeProfitPrice: 220.0,
        stopLossPrice: 190.0,
      );
      expect(oco['mode'], 'public_stop_exit');
    });
  });
}
