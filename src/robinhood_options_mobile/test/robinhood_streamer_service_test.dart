import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oauth2/oauth2.dart' as oauth2;
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_store.dart';
import 'package:robinhood_options_mobile/services/robinhood_streamer_service.dart';

class _FakeSocket implements RobinhoodStreamerSocket {
  final controller = StreamController<dynamic>.broadcast();
  final List<Map<String, dynamic>> sent = [];
  bool closed = false;

  @override
  Stream<dynamic> get stream => controller.stream;

  @override
  void add(dynamic data) {
    if (data is String) {
      sent.add(Map<String, dynamic>.from(jsonDecode(data) as Map));
    }
  }

  void pushJson(Map<String, dynamic> frame) {
    controller.add(jsonEncode(frame));
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    closed = true;
    await controller.close();
  }
}

BrokerageUser _rhUser({String accessToken = 'oauth-secret-token'}) {
  final creds = oauth2.Credentials(
    accessToken,
    tokenEndpoint: Uri.parse('https://api.robinhood.com/oauth2/token/'),
  );
  final user = BrokerageUser(
    BrokerageSource.robinhood,
    'test_rh_user',
    creds.toJson(),
    oauth2.Client(creds),
  );
  return user;
}

void main() {
  group('RobinhoodStreamingToken', () {
    test('unwraps double-nested status/data response and reads ttl_ms', () {
      final parsed = RobinhoodStreamingToken.tryParse({
        'status': 'SUCCESS',
        'data': {
          'status': 'SUCCESS',
          'data': {
            'token': 'dx-tok-123',
            'wss_url':
                'wss://api.robinhood.com/marketdata/streaming/legend/v2/',
            'ttl_ms': 600000,
            'dxfeed_id': 'df-1',
          },
        },
      });

      expect(parsed, isNotNull);
      expect(parsed!.token, 'dx-tok-123');
      expect(
        parsed.wssUrl,
        'wss://api.robinhood.com/marketdata/streaming/legend/v2/',
      );
      expect(parsed.ttlMs, 600000);
      expect(parsed.dxfeedId, 'df-1');
      expect(parsed.isExpired, isFalse);
    });

    test('returns null for malformed responses', () {
      expect(RobinhoodStreamingToken.tryParse({'status': 'ERROR'}), isNull);
      expect(RobinhoodStreamingToken.tryParse(null), isNull);
    });
  });

  group('RobinhoodStreamerService DXLink protocol', () {
    test('completes SETUP -> AUTH -> FEED handshake with correct tokens',
        () async {
      final socket = _FakeSocket();
      Map<String, dynamic>? capturedHeaders;
      String? capturedUrl;

      final service = RobinhoodStreamerService(
        tokenFetcher: (_) async => const RobinhoodStreamingToken(
          token: 'dx-stream-token',
          wssUrl: 'wss://api.robinhood.com/marketdata/streaming/legend/v2/',
        ),
        socketConnector: (url, headers) async {
          capturedUrl = url;
          capturedHeaders = headers;
          return socket;
        },
      );
      addTearDown(service.dispose);

      service.subscribeEquities(['AAPL']);
      service.subscribeOptions(['.AAPL261218C250']);
      service.subscribeFutures(['/MESZ26']);
      service.subscribeCrypto(['BTC/USD']);
      service.subscribeCandles(['AAPL{=5m}']);

      await service.connect(_rhUser(accessToken: 'rh-oauth-token'));

      // Upgrade MUST use the Robinhood OAuth bearer token (not the DXLink token)
      expect(
        capturedUrl,
        'wss://api.robinhood.com/marketdata/streaming/legend/v2/',
      );
      expect(capturedHeaders?['Origin'], 'https://robinhood.com');
      expect(capturedHeaders?['Authorization'], 'Bearer rh-oauth-token');
      expect(socket.sent.first['type'], 'SETUP');

      // Server replies SETUP -> client sends AUTH with DXLink token
      socket.pushJson({'type': 'SETUP', 'channel': 0});
      await Future<void>.delayed(Duration.zero);
      expect(socket.sent[1]['type'], 'AUTH');
      expect(socket.sent[1]['token'], 'dx-stream-token');

      // Server replies AUTH_STATE: AUTHORIZED -> client opens FEED channel
      socket.pushJson({
        'type': 'AUTH_STATE',
        'channel': 0,
        'state': 'AUTHORIZED',
      });
      await Future<void>.delayed(Duration.zero);
      expect(socket.sent[2]['type'], 'CHANNEL_REQUEST');
      expect(socket.sent[2]['service'], 'FEED');

      // Server replies CHANNEL_OPENED -> client sends FEED_SETUP + subscriptions
      socket.pushJson({
        'type': 'CHANNEL_OPENED',
        'channel': RobinhoodStreamerService.feedChannelId,
      });
      await Future<void>.delayed(Duration.zero);
      expect(service.isConnected, isTrue);
      expect(socket.sent[3]['type'], 'FEED_SETUP');
      expect(socket.sent[4]['type'], 'FEED_SUBSCRIPTION');
      final adds = socket.sent[4]['add'] as List<dynamic>;
      expect(adds.length,
          11); // 3 AAPL (Quote/Trade/TradeETH) + 3 option + 2 futures + 2 crypto + 1 candle
    });

    test(
        'parses COMPACT and FULL FEED_DATA for equity, option, futures, crypto, candle',
        () async {
      final socket = _FakeSocket();
      final service = RobinhoodStreamerService(
        tokenFetcher: (_) async => const RobinhoodStreamingToken(
          token: 'dx-tok',
          wssUrl: 'wss://example.com/ws',
        ),
        socketConnector: (_, __) async => socket,
      );
      addTearDown(service.dispose);

      final equities = <RobinhoodEquityQuoteUpdate>[];
      final options = <RobinhoodOptionQuoteUpdate>[];
      final futures = <RobinhoodFuturesQuoteUpdate>[];
      final cryptos = <RobinhoodCryptoQuoteUpdate>[];
      final candles = <RobinhoodChartBarUpdate>[];

      service.equityQuotes.listen(equities.add);
      service.optionQuotes.listen(options.add);
      service.futuresQuotes.listen(futures.add);
      service.cryptoQuotes.listen(cryptos.add);
      service.chartBars.listen(candles.add);

      service.subscribeCrypto(['BTC/USD']);
      await service.connect(_rhUser());

      // COMPACT Quote & Trade for equity + futures + crypto
      socket.pushJson({
        'type': 'FEED_DATA',
        'channel': 1,
        'data': [
          'Quote',
          [
            'AAPL',
            225.10,
            225.20,
            100,
            200,
            '/MESZ26',
            6010.0,
            6010.25,
            5,
            8,
            'BTC/USD',
            95000.0,
            95010.0,
            1,
            2,
          ],
          'Trade',
          ['AAPL', 225.15, 50, 1234567, 'BTC/USD', 95005.0, 0.25, 1234568],
        ],
      });

      // COMPACT Greeks for option
      socket.pushJson({
        'type': 'FEED_DATA',
        'channel': 1,
        'data': [
          'Greeks',
          ['.AAPL261218C250', 4.50, 0.28, 0.45, 0.03, -0.12, 0.08, 0.15],
        ],
      });

      // FULL crypto Trade & Candle events
      socket.pushJson({
        'type': 'FEED_DATA',
        'channel': 1,
        'data': [
          {
            'eventType': 'Trade',
            'eventSymbol': 'ETH-USD',
            'price': 3400.5,
            'dayVolume': 12.5,
          },
          {
            'eventType': 'Candle',
            'eventSymbol': 'AAPL{=5m}',
            'time': 1766102400000,
            'open': 224.5,
            'high': 225.5,
            'low': 224.2,
            'close': 225.15,
            'volume': 9800,
          },
        ],
      });

      await Future<void>.delayed(Duration.zero);

      expect(equities.length, 2);
      expect(equities.first.symbol, 'AAPL');
      expect(equities.first.bidPrice, 225.10);
      expect(equities.last.lastPrice, 225.15);

      expect(futures.single.symbol, '/MESZ26');
      expect(futures.single.askPrice, 6010.25);

      expect(cryptos.length, 3);
      expect(cryptos[0].symbol, 'BTC/USD');
      expect(cryptos[0].bidPrice, 95000.0);
      expect(cryptos[0].askPrice, 95010.0);
      expect(cryptos[1].symbol, 'BTC/USD');
      expect(cryptos[1].lastPrice, 95005.0);
      expect(cryptos[2].symbol, 'ETH-USD');
      expect(cryptos[2].lastPrice, 3400.5);

      expect(options.single.symbol, '.AAPL261218C250');
      expect(options.single.delta, 0.45);
      expect(options.single.impliedVolatility, 0.28);

      expect(candles.single.symbol, 'AAPL{=5m}');
      expect(candles.single.close, 225.15);
    });

    test('pauseAll and resumeAll unsubscribe and restore active feeds',
        () async {
      final socket = _FakeSocket();
      final service = RobinhoodStreamerService(
        tokenFetcher: (_) async => const RobinhoodStreamingToken(
          token: 'dx-tok',
          wssUrl: 'wss://example.com/ws',
        ),
        socketConnector: (_, __) async => socket,
      );
      addTearDown(service.dispose);

      service.subscribeEquities(['NVDA']);
      await service.connect(_rhUser());
      socket.pushJson({
        'type': 'CHANNEL_OPENED',
        'channel': RobinhoodStreamerService.feedChannelId,
      });
      await Future<void>.delayed(Duration.zero);

      await RobinhoodStreamerService.pauseAll();
      expect(service.isPaused, isTrue);
      expect(service.state, RobinhoodStreamerState.paused);
      expect(socket.sent.last['type'], 'FEED_SUBSCRIPTION');
      expect(socket.sent.last['remove'], isNotEmpty);

      await RobinhoodStreamerService.resumeAll();
      expect(service.isPaused, isFalse);
      expect(service.state, RobinhoodStreamerState.connected);
      expect(socket.sent.last['type'], 'FEED_SUBSCRIPTION');
      expect(socket.sent.last['add'], isNotEmpty);
    });
  });

  group('PortfolioHistoricalsStore.setLiveEquityValue', () {
    test('idempotently updates latest point without cumulative drift', () {
      final store = PortfolioHistoricalsStore();
      final now = DateTime.now().toUtc();
      final p0 = EquityHistorical(
        1000,
        1000,
        1000,
        1000,
        800,
        800,
        now.subtract(const Duration(minutes: 30)),
        0,
        'reg',
      );
      final p1 = EquityHistorical(
        1000,
        1010,
        1000,
        1010,
        800,
        810,
        now,
        10,
        'reg',
      );
      store.add(PortfolioHistoricals(
        1000,
        1000,
        1000,
        1000,
        null,
        '5minute',
        'day',
        '24_7',
        10,
        [p0, p1],
        false,
      ));

      int notifications = 0;
      store.addListener(() => notifications++);

      final beforeRef = store.items.first;
      store.setLiveEquityValue(1022.50);
      expect(notifications, 1);
      expect(identical(beforeRef, store.items.first), isFalse);
      final updated = store.items.first.equityHistoricals.last;
      expect(updated.adjustedOpenEquity, closeTo(1022.50, 0.001));
      expect(updated.adjustedCloseEquity, closeTo(1022.50, 0.001));
      expect(updated.closeEquity, closeTo(1022.50, 0.001));
      expect(updated.closeMarketValue, closeTo(822.50, 0.001));
      expect(updated.netReturn, closeTo(22.50, 0.001));

      // Calling again with same value (idempotent) does not notify or drift
      store.setLiveEquityValue(1022.50);
      expect(notifications, 1);

      // Sub-penny noise does not notify
      store.setLiveEquityValue(1022.501);
      expect(notifications, 1);
    });
  });

  group('RobinhoodStreamerService helpers', () {
    test('formatOptionSymbol formats whole and fractional strikes for DXLink',
        () {
      expect(
        RobinhoodStreamerService.formatOptionSymbol(
          chainSymbol: 'aapl',
          expirationDate: DateTime.utc(2026, 12, 18),
          strikePrice: 250.0,
          type: 'call',
        ),
        '.AAPL261218C250',
      );
      expect(
        RobinhoodStreamerService.formatOptionSymbol(
          chainSymbol: 'SPY',
          expirationDate: DateTime.utc(2026, 1, 9),
          strikePrice: 582.5,
          type: 'put',
        ),
        '.SPY260109P582.5',
      );
      expect(
        RobinhoodStreamerService.formatOptionSymbol(
          chainSymbol: '',
          expirationDate: DateTime.utc(2026, 1, 9),
          strikePrice: 100.0,
          type: 'call',
        ),
        isNull,
      );
    });

    test('subscribes to and parses COMPACT TradeETH for overnight equities',
        () async {
      final socket = _FakeSocket();
      final service = RobinhoodStreamerService(
        tokenFetcher: (_) async => const RobinhoodStreamingToken(
          token: 'dx-tok',
          wssUrl: 'wss://example.com/ws',
        ),
        socketConnector: (_, __) async => socket,
      );
      addTearDown(service.dispose);

      final equities = <RobinhoodEquityQuoteUpdate>[];
      service.equityQuotes.listen(equities.add);

      service.subscribeEquities(['META']);
      await service.connect(_rhUser());
      socket.pushJson({
        'type': 'CHANNEL_OPENED',
        'channel': RobinhoodStreamerService.feedChannelId,
      });
      await Future<void>.delayed(Duration.zero);

      // Verify TradeETH is requested alongside Quote and Trade
      final subFrame = socket.sent.firstWhere(
        (m) => m['type'] == 'FEED_SUBSCRIPTION',
        orElse: () => <String, dynamic>{},
      );
      final adds = (subFrame['add'] as List?) ?? const [];
      expect(
        adds.any((e) =>
            e is Map && e['type'] == 'TradeETH' && e['symbol'] == 'META'),
        isTrue,
      );

      // Push both stale RTH Trade and live TradeETH
      socket.pushJson({
        'type': 'FEED_DATA',
        'channel': 1,
        'data': [
          'Trade',
          ['META', 712.69, 10, 500000],
          'TradeETH',
          ['META', 728.41, 2, 1200],
        ],
      });
      await Future<void>.delayed(Duration.zero);

      expect(equities, hasLength(2));
      expect(equities[0].symbol, 'META');
      expect(equities[0].lastPrice, 712.69);
      expect(equities[0].isExtendedHours, isFalse);

      expect(equities[1].symbol, 'META');
      expect(equities[1].lastPrice, 728.41);
      expect(equities[1].isExtendedHours, isTrue);

      // Verify per-asset-class feedStats recorded both RTH and ETH trades
      expect(service.feedStats['equity']?.trades, 1);
      expect(service.feedStats['equity']?.lastSymbol, 'META');
      expect(service.feedStats['equityEth']?.trades, 1);
      expect(service.feedStats['equityEth']?.lastSymbol, 'META');
    });

    test('deduplicates repeated AUTH_STATE AUTHORIZED CHANNEL_REQUEST frames',
        () async {
      final socket = _FakeSocket();
      final service = RobinhoodStreamerService(
        tokenFetcher: (_) async => const RobinhoodStreamingToken(
          token: 'dx-tok',
          wssUrl: 'wss://example.com/ws',
        ),
        socketConnector: (_, __) async => socket,
      );
      addTearDown(service.dispose);

      await service.connect(_rhUser());
      socket.pushJson({
        'type': 'AUTH_STATE',
        'channel': 0,
        'state': 'AUTHORIZED',
      });
      socket.pushJson({
        'type': 'AUTH_STATE',
        'channel': 0,
        'state': 'AUTHORIZED',
      });
      await Future<void>.delayed(Duration.zero);

      final channelRequests =
          socket.sent.where((m) => m['type'] == 'CHANNEL_REQUEST').toList();
      expect(channelRequests, hasLength(1));
    });
  });
}
