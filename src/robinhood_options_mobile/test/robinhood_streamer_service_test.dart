import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oauth2/oauth2.dart' as oauth2;
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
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
      expect(adds.length, 8); // 2 AAPL + 3 option + 2 futures + 1 candle
    });

    test(
        'parses COMPACT and FULL FEED_DATA for equity, option, futures, candle',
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
      final candles = <RobinhoodChartBarUpdate>[];

      service.equityQuotes.listen(equities.add);
      service.optionQuotes.listen(options.add);
      service.futuresQuotes.listen(futures.add);
      service.chartBars.listen(candles.add);

      await service.connect(_rhUser());

      // COMPACT Quote & Trade for equity + futures
      socket.pushJson({
        'type': 'FEED_DATA',
        'channel': 1,
        'data': [
          'Quote',
          ['AAPL', 225.10, 225.20, 100, 200, '/MESZ26', 6010.0, 6010.25, 5, 8],
          'Trade',
          ['AAPL', 225.15, 50, 1234567],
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

      // FULL Candle event
      socket.pushJson({
        'type': 'FEED_DATA',
        'channel': 1,
        'data': [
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
}
