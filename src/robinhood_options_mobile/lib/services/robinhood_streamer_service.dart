import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/services/robinhood_service.dart';
import 'package:robinhood_options_mobile/utils/stream_throttle_transformer.dart';

/// Abstract socket wrapper so [RobinhoodStreamerService] can be unit tested
/// deterministically without real network connections.
abstract class RobinhoodStreamerSocket {
  Stream<dynamic> get stream;
  void add(dynamic data);
  Future<void> close([int? code, String? reason]);
}

class _IoRobinhoodStreamerSocket implements RobinhoodStreamerSocket {
  final WebSocket _ws;
  _IoRobinhoodStreamerSocket(this._ws);

  @override
  Stream<dynamic> get stream => _ws;

  @override
  void add(dynamic data) => _ws.add(data);

  @override
  Future<void> close([int? code, String? reason]) => _ws.close(code, reason);
}

enum RobinhoodStreamerState {
  disconnected,
  connecting,
  authenticating,
  connected,
  paused,
  reconnecting,
  error,
}

/// Parsed DXLink streaming token payload from
/// `GET /marketdata/token/v1/?session_id=<uuid>&session_type=blackwidow`.
class RobinhoodStreamingToken {
  final String token;
  final String wssUrl;
  final DateTime? expiration;
  final int? ttlMs;
  final String? dxfeedId;

  const RobinhoodStreamingToken({
    required this.token,
    required this.wssUrl,
    this.expiration,
    this.ttlMs,
    this.dxfeedId,
  });

  bool get isExpired {
    if (expiration == null) return false;
    return DateTime.now().toUtc().isAfter(
          expiration!.toUtc().subtract(const Duration(seconds: 30)),
        );
  }

  /// Unwraps Robinhood's double-nested `{status, data: {status, data: {...}}}`
  /// response shape without ever logging token contents.
  static RobinhoodStreamingToken? tryParse(dynamic response) {
    if (response is! Map) return null;
    dynamic cur = response;
    while (cur is Map && cur.containsKey('data') && cur['data'] is Map) {
      cur = cur['data'];
    }
    if (cur is! Map) return null;
    final token = (cur['token'] ??
            cur['streaming_token'] ??
            cur['access_token'] ??
            cur['jwt'])
        ?.toString();
    if (token == null || token.isEmpty) return null;

    final rawWss = cur['wss_url']?.toString();
    final wssUrl = (rawWss != null && rawWss.isNotEmpty)
        ? rawWss
        : RobinhoodStreamerService.defaultWssUrl;

    DateTime? expiration;
    final rawExp = cur['expiration'];
    if (rawExp is String) {
      expiration = DateTime.tryParse(rawExp);
    } else if (rawExp is num) {
      expiration = DateTime.fromMillisecondsSinceEpoch(
        rawExp.toInt(),
        isUtc: true,
      );
    }

    final ttlMs = cur['ttl_ms'] is num ? (cur['ttl_ms'] as num).toInt() : null;
    if (expiration == null && ttlMs != null && ttlMs > 0) {
      expiration = DateTime.now().toUtc().add(Duration(milliseconds: ttlMs));
    }

    return RobinhoodStreamingToken(
      token: token,
      wssUrl: wssUrl,
      expiration: expiration,
      ttlMs: ttlMs,
      dxfeedId: cur['dxfeed_id']?.toString(),
    );
  }
}

class RobinhoodEquityQuoteUpdate {
  final String symbol;
  final double? bidPrice;
  final double? askPrice;
  final double? lastPrice;
  final int? bidSize;
  final int? askSize;
  final double? volume;
  final bool isExtendedHours;
  final DateTime timestamp;

  const RobinhoodEquityQuoteUpdate({
    required this.symbol,
    this.bidPrice,
    this.askPrice,
    this.lastPrice,
    this.bidSize,
    this.askSize,
    this.volume,
    this.isExtendedHours = false,
    required this.timestamp,
  });
}

class RobinhoodOptionQuoteUpdate {
  final String symbol;
  final double? bidPrice;
  final double? askPrice;
  final double? lastPrice;
  final double? markPrice;
  final double? delta;
  final double? gamma;
  final double? theta;
  final double? vega;
  final double? rho;
  final double? impliedVolatility;
  final DateTime timestamp;

  const RobinhoodOptionQuoteUpdate({
    required this.symbol,
    this.bidPrice,
    this.askPrice,
    this.lastPrice,
    this.markPrice,
    this.delta,
    this.gamma,
    this.theta,
    this.vega,
    this.rho,
    this.impliedVolatility,
    required this.timestamp,
  });
}

class RobinhoodFuturesQuoteUpdate {
  final String symbol;
  final double? bidPrice;
  final double? askPrice;
  final double? lastPrice;
  final double? volume;
  final DateTime timestamp;

  const RobinhoodFuturesQuoteUpdate({
    required this.symbol,
    this.bidPrice,
    this.askPrice,
    this.lastPrice,
    this.volume,
    required this.timestamp,
  });
}

class RobinhoodCryptoQuoteUpdate {
  final String symbol;
  final double? bidPrice;
  final double? askPrice;
  final double? lastPrice;
  final double? volume;
  final DateTime timestamp;

  const RobinhoodCryptoQuoteUpdate({
    required this.symbol,
    this.bidPrice,
    this.askPrice,
    this.lastPrice,
    this.volume,
    required this.timestamp,
  });
}

class RobinhoodChartBarUpdate {
  final String symbol;
  final double? open;
  final double? high;
  final double? low;
  final double? close;
  final double? volume;
  final DateTime timestamp;

  const RobinhoodChartBarUpdate({
    required this.symbol,
    this.open,
    this.high,
    this.low,
    this.close,
    this.volume,
    required this.timestamp,
  });
}

/// Lightweight per-asset-class DXLink streaming activity snapshot.
class RobinhoodStreamFeedStats {
  final int ticks;
  final int trades;
  final String? lastSymbol;
  final DateTime? lastTickAt;
  final DateTime? lastTradeAt;

  const RobinhoodStreamFeedStats({
    this.ticks = 0,
    this.trades = 0,
    this.lastSymbol,
    this.lastTickAt,
    this.lastTradeAt,
  });

  RobinhoodStreamFeedStats record({
    required String symbol,
    required bool isTrade,
    required DateTime timestamp,
  }) {
    return RobinhoodStreamFeedStats(
      ticks: ticks + 1,
      trades: isTrade ? trades + 1 : trades,
      lastSymbol: symbol,
      lastTickAt: timestamp,
      lastTradeAt: isTrade ? timestamp : lastTradeAt,
    );
  }
}

/// Typedef for fetching the DXLink streaming token (injectable for tests).
typedef RobinhoodTokenFetcher = Future<RobinhoodStreamingToken?> Function(
  BrokerageUser user,
);

/// Typedef for opening the WebSocket connection (injectable for tests).
typedef RobinhoodSocketConnector = Future<RobinhoodStreamerSocket> Function(
  String wssUrl,
  Map<String, dynamic> headers,
);

/// Real-time foreground DXLink WebSocket streaming client for Robinhood Legend
/// (`wss://api.robinhood.com/marketdata/streaming/legend/v2/`).
///
/// Mirrors [SchwabStreamerService]'s architecture:
/// - Reuses [StreamThrottleTransformer] (250ms per-symbol leading/trailing).
/// - Registers in a static instance pool for [pauseAll] / [resumeAll] on app
///   lifecycle transitions (`AppLifecycleState.paused` / `resumed`).
/// - Never logs OAuth or DXLink tokens.
/// - Intended strictly for foreground live UX; background automated trading
///   remains on scheduled REST checks.
class RobinhoodStreamerService {
  static const String defaultWssUrl =
      'wss://api.robinhood.com/marketdata/streaming/legend/v2/';
  static const String dxLinkVersion = '0.1-DXF-JS/0.5.1';
  static const int feedChannelId = 1;
  static const int maxReconnectAttempts = 5;
  static const Duration keepaliveInterval = Duration(seconds: 30);
  static const Duration throttleWindow = Duration(milliseconds: 250);

  static final Set<RobinhoodStreamerService> _activeInstances = {};

  /// Returns the currently active foreground streamer instance, if any, so
  /// detail screens can share one WebSocket without opening duplicates.
  static RobinhoodStreamerService? get activeInstance =>
      _activeInstances.isEmpty ? null : _activeInstances.first;

  /// Formats an option contract into DXLink symbol notation
  /// (e.g. `.AAPL261218C250`).
  static String? formatOptionSymbol({
    required String chainSymbol,
    required DateTime? expirationDate,
    required double? strikePrice,
    required String type,
  }) {
    final root = chainSymbol.trim().toUpperCase();
    if (expirationDate == null || strikePrice == null || root.isEmpty) {
      return null;
    }
    final yy = (expirationDate.year % 100).toString().padLeft(2, '0');
    final mm = expirationDate.month.toString().padLeft(2, '0');
    final dd = expirationDate.day.toString().padLeft(2, '0');
    final cp = type.toLowerCase().startsWith('c') ? 'C' : 'P';
    final strikeStr = strikePrice % 1 == 0
        ? strikePrice.toInt().toString()
        : strikePrice.toString().replaceFirst(RegExp(r'\.?0+$'), '');
    return '.$root$yy$mm$dd$cp$strikeStr';
  }

  /// Pauses all active Robinhood Legend WebSocket streams when app enters
  /// background to conserve battery and avoid OS socket termination.
  static Future<void> pauseAll() async {
    for (final instance
        in List<RobinhoodStreamerService>.from(_activeInstances)) {
      await instance.pause();
    }
  }

  /// Resumes all paused Robinhood Legend WebSocket streams when app returns to
  /// foreground.
  static Future<void> resumeAll() async {
    for (final instance
        in List<RobinhoodStreamerService>.from(_activeInstances)) {
      await instance.resume();
    }
  }

  final RobinhoodTokenFetcher _tokenFetcher;
  final RobinhoodSocketConnector _socketConnector;

  RobinhoodStreamerSocket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  Timer? _keepaliveTimer;
  Timer? _reconnectTimer;
  BrokerageUser? _user;
  RobinhoodStreamingToken? _streamingToken;
  RobinhoodStreamerState _state = RobinhoodStreamerState.disconnected;
  int _reconnectAttempts = 0;
  int _connectGeneration = 0;
  bool _authRetryUsed = false;
  bool _disposed = false;
  bool _isPaused = false;
  bool _feedChannelOpen = false;
  bool _feedChannelRequested = false;
  String? _lastServerError;

  final Map<String, RobinhoodStreamFeedStats> _feedStats = {
    'equity': const RobinhoodStreamFeedStats(),
    'equityEth': const RobinhoodStreamFeedStats(),
    'option': const RobinhoodStreamFeedStats(),
    'futures': const RobinhoodStreamFeedStats(),
    'crypto': const RobinhoodStreamFeedStats(),
  };

  /// Unmodifiable snapshot of per-asset-class streaming counters.
  Map<String, RobinhoodStreamFeedStats> get feedStats =>
      Map.unmodifiable(_feedStats);

  /// Most recent server-reported DXLink error message, if any.
  String? get lastServerError => _lastServerError;

  void _recordFeedStat(
    String bucket,
    String symbol, {
    required bool isTrade,
    required DateTime timestamp,
  }) {
    final prev = _feedStats[bucket] ?? const RobinhoodStreamFeedStats();
    _feedStats[bucket] = prev.record(
      symbol: symbol,
      isTrade: isTrade,
      timestamp: timestamp,
    );
  }

  // Active subscriptions (cached across reconnects & pause/resume)
  final Set<String> _equitySymbols = {};
  final Set<String> _legacyEquitySymbols = {};
  final Map<String, int> _equityRefCounts = {};
  final Set<String> _optionSymbols = {};
  final Set<String> _futuresSymbols = {};
  final Set<String> _cryptoSymbols = {};
  final Set<String> _candleSymbols = {};

  // Cached compact event field ordering per DXLink event type
  final Map<String, List<String>> _eventFields = {
    'Quote': ['eventSymbol', 'bidPrice', 'askPrice', 'bidSize', 'askSize'],
    'Trade': ['eventSymbol', 'price', 'size', 'dayVolume'],
    'TradeETH': ['eventSymbol', 'price', 'size', 'dayVolume'],
    'Greeks': [
      'eventSymbol',
      'price',
      'volatility',
      'delta',
      'gamma',
      'theta',
      'rho',
      'vega',
    ],
    'Candle': [
      'eventSymbol',
      'time',
      'open',
      'high',
      'low',
      'close',
      'volume',
    ],
  };

  final _stateController = StreamController<RobinhoodStreamerState>.broadcast();
  final _equityQuoteController =
      StreamController<RobinhoodEquityQuoteUpdate>.broadcast();
  final _optionQuoteController =
      StreamController<RobinhoodOptionQuoteUpdate>.broadcast();
  final _futuresQuoteController =
      StreamController<RobinhoodFuturesQuoteUpdate>.broadcast();
  final _cryptoQuoteController =
      StreamController<RobinhoodCryptoQuoteUpdate>.broadcast();
  final _chartBarController =
      StreamController<RobinhoodChartBarUpdate>.broadcast();
  final _rawMessageController =
      StreamController<Map<String, dynamic>>.broadcast();

  RobinhoodStreamerService({
    RobinhoodTokenFetcher? tokenFetcher,
    RobinhoodSocketConnector? socketConnector,
  })  : _tokenFetcher = tokenFetcher ?? _defaultTokenFetcher,
        _socketConnector = socketConnector ?? _defaultSocketConnector {
    _activeInstances.add(this);
  }

  RobinhoodStreamerState get state => _state;
  bool get isConnected => _state == RobinhoodStreamerState.connected;
  bool get isPaused => _isPaused;
  Set<String> get subscribedEquitySymbols => Set.unmodifiable(_equitySymbols);
  Set<String> get subscribedOptionSymbols => Set.unmodifiable(_optionSymbols);
  Set<String> get subscribedFuturesSymbols => Set.unmodifiable(_futuresSymbols);
  Set<String> get subscribedCryptoSymbols => Set.unmodifiable(_cryptoSymbols);
  Set<String> get subscribedCandleSymbols => Set.unmodifiable(_candleSymbols);

  Stream<RobinhoodStreamerState> get stateChanges => _stateController.stream;
  Stream<RobinhoodEquityQuoteUpdate> get equityQuotes =>
      _equityQuoteController.stream;
  Stream<RobinhoodOptionQuoteUpdate> get optionQuotes =>
      _optionQuoteController.stream;
  Stream<RobinhoodFuturesQuoteUpdate> get futuresQuotes =>
      _futuresQuoteController.stream;
  Stream<RobinhoodCryptoQuoteUpdate> get cryptoQuotes =>
      _cryptoQuoteController.stream;
  Stream<RobinhoodChartBarUpdate> get chartBars => _chartBarController.stream;
  Stream<Map<String, dynamic>> get rawMessages => _rawMessageController.stream;

  /// Rate-limited equity quotes (250ms per symbol, leading + trailing).
  Stream<RobinhoodEquityQuoteUpdate> get throttledEquityQuotes =>
      equityQuotes.transform(
        StreamThrottleTransformer<RobinhoodEquityQuoteUpdate>(
          throttleWindow,
          keySelector: (u) =>
              '${u.symbol}:${u.isExtendedHours ? 'ETH' : 'RTH'}',
        ),
      );

  /// Rate-limited option quotes & Greeks (250ms per contract).
  Stream<RobinhoodOptionQuoteUpdate> get throttledOptionQuotes =>
      optionQuotes.transform(
        StreamThrottleTransformer<RobinhoodOptionQuoteUpdate>(
          throttleWindow,
          keySelector: (u) => u.symbol,
        ),
      );

  /// Rate-limited futures quotes (250ms per contract).
  Stream<RobinhoodFuturesQuoteUpdate> get throttledFuturesQuotes =>
      futuresQuotes.transform(
        StreamThrottleTransformer<RobinhoodFuturesQuoteUpdate>(
          throttleWindow,
          keySelector: (u) => u.symbol,
        ),
      );

  /// Rate-limited crypto quotes (250ms per pair).
  Stream<RobinhoodCryptoQuoteUpdate> get throttledCryptoQuotes =>
      cryptoQuotes.transform(
        StreamThrottleTransformer<RobinhoodCryptoQuoteUpdate>(
          throttleWindow,
          keySelector: (u) => u.symbol,
        ),
      );

  static Future<RobinhoodStreamingToken?> _defaultTokenFetcher(
    BrokerageUser user,
  ) async {
    final sessionId = const Uuid().v4();
    final url =
        'https://api.robinhood.com/marketdata/token/v1/?session_id=$sessionId&session_type=blackwidow';
    final res = await RobinhoodService.getJson(user, url);
    return RobinhoodStreamingToken.tryParse(res);
  }

  static Future<RobinhoodStreamerSocket> _defaultSocketConnector(
    String wssUrl,
    Map<String, dynamic> headers,
  ) async {
    final ws = await WebSocket.connect(wssUrl, headers: headers)
        .timeout(const Duration(seconds: 10));
    return _IoRobinhoodStreamerSocket(ws);
  }

  void _setState(RobinhoodStreamerState next) {
    if (_disposed || _state == next) return;
    _state = next;
    _stateController.add(next);
  }

  /// Connects and begins the verified DXLink handshake (`SETUP` → `AUTH` →
  /// `FEED` channel → active subscriptions).
  Future<void> connect(BrokerageUser user) async {
    if (_disposed) return;
    final previousUser = _user;
    if (previousUser != null && previousUser.userName != user.userName) {
      _streamingToken = null;
    }
    _user = user;
    _isPaused = false;
    _authRetryUsed = false;
    _activeInstances.add(this);
    _reconnectTimer?.cancel();
    final generation = ++_connectGeneration;
    _setState(RobinhoodStreamerState.connecting);

    try {
      user.ensureOAuth2Client();
      RobinhoodStreamingToken? dxToken = _streamingToken;
      if (dxToken == null || dxToken.isExpired) {
        dxToken = await _tokenFetcher(user);
      }
      if (_disposed || _isPaused || generation != _connectGeneration) return;
      _streamingToken = dxToken;

      if (dxToken == null) {
        throw StateError('Failed to obtain Robinhood streaming token.');
      }

      // Read OAuth token AFTER token fetch so refreshed credentials are used.
      final oauthToken = user.oauth2Client?.credentials.accessToken;
      if (oauthToken == null || oauthToken.isEmpty) {
        throw StateError('No active Robinhood OAuth session.');
      }

      final socket = await _socketConnector(
        dxToken.wssUrl,
        {
          'Origin': 'https://robinhood.com',
          'Authorization': 'Bearer $oauthToken',
        },
      );
      if (_disposed || _isPaused || generation != _connectGeneration) {
        await socket.close();
        return;
      }

      // Close any previous socket before installing the replacement.
      final previousSubscription = _socketSubscription;
      final previousSocket = _socket;
      await previousSubscription?.cancel();
      await previousSocket?.close();
      if (_disposed || _isPaused || generation != _connectGeneration) {
        await socket.close();
        return;
      }
      _socket = socket;
      _feedChannelOpen = false;

      _socketSubscription = socket.stream.listen(
        _handleMessage,
        onError: _handleSocketError,
        onDone: _handleSocketDone,
        cancelOnError: false,
      );

      _setState(RobinhoodStreamerState.authenticating);
      _sendFrame({
        'type': 'SETUP',
        'channel': 0,
        'version': dxLinkVersion,
        'keepaliveTimeout': 60,
        'acceptKeepaliveTimeout': 60,
      });
      _startKeepalive();
    } catch (e) {
      if (_disposed || _isPaused || generation != _connectGeneration) return;
      debugPrint(
        'RobinhoodStreamerService connect error: ${_sanitizeError(e)}',
      );
      _setState(RobinhoodStreamerState.error);
      _scheduleReconnect();
    }
  }

  void _startKeepalive() {
    _keepaliveTimer?.cancel();
    _keepaliveTimer = Timer.periodic(keepaliveInterval, (_) {
      if (_state == RobinhoodStreamerState.connected ||
          _state == RobinhoodStreamerState.authenticating) {
        _sendFrame({'type': 'KEEPALIVE', 'channel': 0});
      }
    });
  }

  void _sendFrame(Map<String, dynamic> frame) {
    final socket = _socket;
    if (socket == null || _disposed) return;
    socket.add(jsonEncode(frame));
  }

  void _handleMessage(dynamic raw) {
    if (_disposed || _isPaused) return;
    if (raw is! String) return;

    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      msg = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }

    _rawMessageController.add(msg);
    final type = msg['type']?.toString();

    switch (type) {
      case 'SETUP':
        final dxToken = _streamingToken;
        if (dxToken != null) {
          _sendFrame({
            'type': 'AUTH',
            'channel': 0,
            'token': dxToken.token,
          });
        }
        break;
      case 'AUTH_STATE':
        final authState = msg['state']?.toString();
        if (authState == 'AUTHORIZED') {
          if (!_feedChannelOpen && !_feedChannelRequested) {
            _feedChannelRequested = true;
            _openFeedChannel();
          }
        } else if (authState == 'UNAUTHORIZED') {
          // If server asks for auth before SETUP finishes, resend once if token ready
          final dxToken = _streamingToken;
          if (dxToken != null && !dxToken.isExpired && !_authRetryUsed) {
            _authRetryUsed = true;
            _sendFrame({
              'type': 'AUTH',
              'channel': 0,
              'token': dxToken.token,
            });
          } else {
            _streamingToken = null;
            _setState(RobinhoodStreamerState.error);
            _scheduleReconnect();
          }
        }
        break;
      case 'CHANNEL_OPENED':
        final channel = msg['channel'];
        if (channel == feedChannelId) {
          _feedChannelOpen = true;
          _feedChannelRequested = false;
          _reconnectAttempts = 0;
          _authRetryUsed = false;
          _lastServerError = null;
          _sendFeedSetup();
          _setState(RobinhoodStreamerState.connected);
          _resubscribeAll();
        }
        break;
      case 'FEED_CONFIG':
        final rawFields = msg['eventFields'];
        if (rawFields is Map) {
          for (final entry in rawFields.entries) {
            if (entry.value is List) {
              _eventFields[entry.key.toString()] =
                  (entry.value as List).map((e) => e.toString()).toList();
            }
          }
        }
        break;
      case 'FEED_DATA':
        _parseFeedData(msg['data']);
        break;
      case 'KEEPALIVE':
        break;
      case 'ERROR':
        _lastServerError = '${msg['error']}: ${msg['message']}';
        debugPrint(
          'RobinhoodStreamerService server error: ${msg['error']} ${msg['message']}',
        );
        break;
      default:
        break;
    }
  }

  void _openFeedChannel() {
    _sendFrame({
      'type': 'CHANNEL_REQUEST',
      'channel': feedChannelId,
      'service': 'FEED',
      'parameters': {'contract': 'AUTO'},
    });
  }

  void _sendFeedSetup() {
    _sendFrame({
      'type': 'FEED_SETUP',
      'channel': feedChannelId,
      'acceptAggregationPeriod': 0.25,
      'acceptDataFormat': 'COMPACT',
      'acceptEventFields': _eventFields,
    });
  }

  void _parseFeedData(dynamic data) {
    if (data is! List || data.isEmpty) return;

    // COMPACT format: [eventType, [field0, field1, ...], ...]
    if (data.first is String && data.length >= 2 && data[1] is List) {
      for (int i = 0; i + 1 < data.length; i += 2) {
        final eventType = data[i]?.toString();
        final values = data[i + 1];
        if (eventType == null || values is! List) continue;
        final fields = _eventFields[eventType];
        if (fields == null || fields.isEmpty) continue;

        final stride = fields.length;
        for (int offset = 0;
            offset + stride <= values.length;
            offset += stride) {
          final map = <String, dynamic>{'eventType': eventType};
          for (int j = 0; j < stride; j++) {
            map[fields[j]] = values[offset + j];
          }
          _emitEventMap(eventType, map);
        }
      }
      return;
    }

    // FULL format: [{eventType: 'Quote', eventSymbol: 'AAPL', ...}, ...]
    for (final item in data) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final eventType = map['eventType']?.toString();
      if (eventType != null) {
        _emitEventMap(eventType, map);
      }
    }
  }

  void _emitEventMap(String eventType, Map<String, dynamic> map) {
    final symbol = map['eventSymbol']?.toString().trim();
    if (symbol == null || symbol.isEmpty) return;
    final now = DateTime.now();

    final isOption = _isOptionSymbol(symbol);
    final isFuture = _isFuturesSymbol(symbol);
    final isCrypto = _isCryptoSymbol(symbol);

    switch (eventType) {
      case 'Quote':
        final bid = _toDouble(map['bidPrice']);
        final ask = _toDouble(map['askPrice']);
        final bidSize = _toInt(map['bidSize']);
        final askSize = _toInt(map['askSize']);
        if (isCrypto) {
          _recordFeedStat('crypto', symbol, isTrade: false, timestamp: now);
          _cryptoQuoteController.add(RobinhoodCryptoQuoteUpdate(
            symbol: symbol,
            bidPrice: bid,
            askPrice: ask,
            timestamp: now,
          ));
        } else if (isOption) {
          _recordFeedStat('option', symbol, isTrade: false, timestamp: now);
          final mark =
              (bid != null && ask != null) ? (bid + ask) / 2.0 : (bid ?? ask);
          _optionQuoteController.add(RobinhoodOptionQuoteUpdate(
            symbol: symbol,
            bidPrice: bid,
            askPrice: ask,
            markPrice: mark,
            timestamp: now,
          ));
        } else if (isFuture) {
          _recordFeedStat('futures', symbol, isTrade: false, timestamp: now);
          _futuresQuoteController.add(RobinhoodFuturesQuoteUpdate(
            symbol: symbol,
            bidPrice: bid,
            askPrice: ask,
            timestamp: now,
          ));
        } else {
          _recordFeedStat('equity', symbol, isTrade: false, timestamp: now);
          _equityQuoteController.add(RobinhoodEquityQuoteUpdate(
            symbol: symbol,
            bidPrice: bid,
            askPrice: ask,
            bidSize: bidSize,
            askSize: askSize,
            timestamp: now,
          ));
        }
        break;
      case 'Trade':
        final price = _toDouble(map['price']);
        final vol = _toDouble(map['dayVolume'] ?? map['volume']);
        if (isCrypto) {
          _recordFeedStat('crypto', symbol, isTrade: true, timestamp: now);
          _cryptoQuoteController.add(RobinhoodCryptoQuoteUpdate(
            symbol: symbol,
            lastPrice: price,
            volume: vol,
            timestamp: now,
          ));
        } else if (isOption) {
          _recordFeedStat('option', symbol, isTrade: true, timestamp: now);
          _optionQuoteController.add(RobinhoodOptionQuoteUpdate(
            symbol: symbol,
            lastPrice: price,
            timestamp: now,
          ));
        } else if (isFuture) {
          _recordFeedStat('futures', symbol, isTrade: true, timestamp: now);
          _futuresQuoteController.add(RobinhoodFuturesQuoteUpdate(
            symbol: symbol,
            lastPrice: price,
            volume: vol,
            timestamp: now,
          ));
        } else {
          _recordFeedStat('equity', symbol, isTrade: true, timestamp: now);
          _equityQuoteController.add(RobinhoodEquityQuoteUpdate(
            symbol: symbol,
            lastPrice: price,
            volume: vol,
            timestamp: now,
          ));
        }
        break;
      case 'TradeETH':
        if (!isCrypto && !isOption && !isFuture) {
          _recordFeedStat('equityEth', symbol, isTrade: true, timestamp: now);
          final price = _toDouble(map['price']);
          final vol = _toDouble(map['dayVolume'] ?? map['volume']);
          _equityQuoteController.add(RobinhoodEquityQuoteUpdate(
            symbol: symbol,
            lastPrice: price,
            volume: vol,
            isExtendedHours: true,
            timestamp: now,
          ));
        }
        break;
      case 'Greeks':
        _optionQuoteController.add(RobinhoodOptionQuoteUpdate(
          symbol: symbol,
          markPrice: _toDouble(map['price']),
          impliedVolatility: _toDouble(map['volatility']),
          delta: _toDouble(map['delta']),
          gamma: _toDouble(map['gamma']),
          theta: _toDouble(map['theta']),
          rho: _toDouble(map['rho']),
          vega: _toDouble(map['vega']),
          timestamp: now,
        ));
        break;
      case 'Candle':
        final timeMs = _toInt(map['time']);
        _chartBarController.add(RobinhoodChartBarUpdate(
          symbol: symbol,
          open: _toDouble(map['open']),
          high: _toDouble(map['high']),
          low: _toDouble(map['low']),
          close: _toDouble(map['close']),
          volume: _toDouble(map['volume']),
          timestamp: timeMs != null
              ? DateTime.fromMillisecondsSinceEpoch(timeMs, isUtc: true)
              : now,
        ));
        break;
      default:
        break;
    }
  }

  /// Subscribes to live equity `Quote`, `Trade`, and `TradeETH` updates.
  void subscribeEquities(Iterable<String> symbols) {
    final added = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim().toUpperCase();
      if (sym.isEmpty) continue;
      _legacyEquitySymbols.add(sym);
      if (_equitySymbols.add(sym)) {
        added.add(sym);
      }
    }
    if (added.isNotEmpty && _feedChannelOpen && !_isPaused) {
      _sendSubscriptionAdd([
        for (final s in added) {'type': 'Quote', 'symbol': s},
        for (final s in added) {'type': 'Trade', 'symbol': s},
        for (final s in added) {'type': 'TradeETH', 'symbol': s},
      ]);
    }
  }

  /// Subscribes to live option `Quote`, `Trade`, and `Greeks` updates.
  void subscribeOptions(Iterable<String> symbols) {
    final added = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim();
      if (sym.isNotEmpty && _optionSymbols.add(sym)) {
        added.add(sym);
      }
    }
    if (added.isNotEmpty && _feedChannelOpen && !_isPaused) {
      _sendSubscriptionAdd([
        for (final s in added) {'type': 'Quote', 'symbol': s},
        for (final s in added) {'type': 'Trade', 'symbol': s},
        for (final s in added) {'type': 'Greeks', 'symbol': s},
      ]);
    }
  }

  /// Subscribes to live futures `Quote` and `Trade` updates.
  void subscribeFutures(Iterable<String> symbols) {
    final added = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim().toUpperCase();
      if (sym.isNotEmpty && _futuresSymbols.add(sym)) {
        added.add(sym);
      }
    }
    if (added.isNotEmpty && _feedChannelOpen && !_isPaused) {
      _sendSubscriptionAdd([
        for (final s in added) {'type': 'Quote', 'symbol': s},
        for (final s in added) {'type': 'Trade', 'symbol': s},
      ]);
    }
  }

  /// Subscribes to live 24/7 crypto `Quote` and `Trade` updates
  /// (Robinhood Legend DXLink uses `<BASE>/USD:CXBITS`, e.g. `BTC/USD:CXBITS`).
  void subscribeCrypto(Iterable<String> symbols) {
    final added = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim().toUpperCase();
      if (sym.isNotEmpty && _cryptoSymbols.add(sym)) {
        added.add(sym);
      }
    }
    if (added.isNotEmpty && _feedChannelOpen && !_isPaused) {
      _sendSubscriptionAdd([
        for (final s in added) {'type': 'Quote', 'symbol': s},
        for (final s in added) {'type': 'Trade', 'symbol': s},
      ]);
    }
  }

  /// Subscribes to live DXLink `Candle` updates (e.g., `AAPL{=5m}`).
  void subscribeCandles(Iterable<String> symbols) {
    final added = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim();
      if (sym.isNotEmpty && _candleSymbols.add(sym)) {
        added.add(sym);
      }
    }
    if (added.isNotEmpty && _feedChannelOpen && !_isPaused) {
      _sendSubscriptionAdd([
        for (final s in added) {'type': 'Candle', 'symbol': s},
      ]);
    }
  }

  /// Retains an equity symbol subscription with shared ownership tracking so
  /// neither ref-counted tickets nor legacy [subscribeEquities] callers can
  /// drop a symbol still held by the other.
  void retainEquity(String rawSymbol) {
    final sym = rawSymbol.trim().toUpperCase();
    if (sym.isEmpty) return;
    _equityRefCounts[sym] = (_equityRefCounts[sym] ?? 0) + 1;
    if (_equitySymbols.add(sym) && _feedChannelOpen && !_isPaused) {
      _sendSubscriptionAdd([
        {'type': 'Quote', 'symbol': sym},
        {'type': 'Trade', 'symbol': sym},
        {'type': 'TradeETH', 'symbol': sym},
      ]);
    }
  }

  /// Releases a prior [retainEquity] call. Unsubscribes only when both the
  /// ref-count reaches zero AND no legacy [subscribeEquities] owner remains.
  void releaseEquity(String rawSymbol) {
    final sym = rawSymbol.trim().toUpperCase();
    if (sym.isEmpty) return;
    final prev = _equityRefCounts[sym];
    if (prev == null || prev <= 1) {
      _equityRefCounts.remove(sym);
      if (!_legacyEquitySymbols.contains(sym) && _equitySymbols.remove(sym)) {
        if (_feedChannelOpen) {
          _sendSubscriptionRemove([
            {'type': 'Quote', 'symbol': sym},
            {'type': 'Trade', 'symbol': sym},
            {'type': 'TradeETH', 'symbol': sym},
          ]);
        }
      }
    } else {
      _equityRefCounts[sym] = prev - 1;
    }
  }

  void unsubscribeEquities(Iterable<String> symbols) {
    final removed = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim().toUpperCase();
      if (sym.isEmpty) continue;
      _legacyEquitySymbols.remove(sym);
      if ((_equityRefCounts[sym] ?? 0) == 0 && _equitySymbols.remove(sym)) {
        removed.add(sym);
      }
    }
    if (removed.isNotEmpty && _feedChannelOpen) {
      _sendSubscriptionRemove([
        for (final s in removed) {'type': 'Quote', 'symbol': s},
        for (final s in removed) {'type': 'Trade', 'symbol': s},
        for (final s in removed) {'type': 'TradeETH', 'symbol': s},
      ]);
    }
  }

  void unsubscribeOptions(Iterable<String> symbols) {
    final removed = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim().toUpperCase();
      if (_optionSymbols.remove(sym)) {
        removed.add(sym);
      }
    }
    if (removed.isNotEmpty && _feedChannelOpen) {
      _sendSubscriptionRemove([
        for (final s in removed) {'type': 'Quote', 'symbol': s},
        for (final s in removed) {'type': 'Trade', 'symbol': s},
        for (final s in removed) {'type': 'Greeks', 'symbol': s},
      ]);
    }
  }

  void unsubscribeFutures(Iterable<String> symbols) {
    final removed = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim().toUpperCase();
      if (_futuresSymbols.remove(sym)) {
        removed.add(sym);
      }
    }
    if (removed.isNotEmpty && _feedChannelOpen) {
      _sendSubscriptionRemove([
        for (final s in removed) {'type': 'Quote', 'symbol': s},
        for (final s in removed) {'type': 'Trade', 'symbol': s},
        for (final s in removed) {'type': 'TradeETH', 'symbol': s},
      ]);
    }
  }

  void unsubscribeCandles(Iterable<String> symbols) {
    final removed = <String>[];
    for (final raw in symbols) {
      final sym = raw.trim();
      if (_candleSymbols.remove(sym)) {
        removed.add(sym);
      }
    }
    if (removed.isNotEmpty && _feedChannelOpen) {
      _sendSubscriptionRemove([
        for (final s in removed) {'type': 'Candle', 'symbol': s},
      ]);
    }
  }

  void _resubscribeAll() {
    final adds = <Map<String, dynamic>>[
      for (final s in _equitySymbols) {'type': 'Quote', 'symbol': s},
      for (final s in _equitySymbols) {'type': 'Trade', 'symbol': s},
      for (final s in _equitySymbols) {'type': 'TradeETH', 'symbol': s},
      for (final s in _optionSymbols) {'type': 'Quote', 'symbol': s},
      for (final s in _optionSymbols) {'type': 'Trade', 'symbol': s},
      for (final s in _optionSymbols) {'type': 'Greeks', 'symbol': s},
      for (final s in _futuresSymbols) {'type': 'Quote', 'symbol': s},
      for (final s in _futuresSymbols) {'type': 'Trade', 'symbol': s},
      for (final s in _cryptoSymbols) {'type': 'Quote', 'symbol': s},
      for (final s in _cryptoSymbols) {'type': 'Trade', 'symbol': s},
      for (final s in _candleSymbols) {'type': 'Candle', 'symbol': s},
    ];
    if (adds.isNotEmpty) {
      _sendSubscriptionAdd(adds);
    }
  }

  void _sendSubscriptionAdd(List<Map<String, dynamic>> entries) {
    _sendFrame({
      'type': 'FEED_SUBSCRIPTION',
      'channel': feedChannelId,
      'add': entries,
    });
  }

  void _sendSubscriptionRemove(List<Map<String, dynamic>> entries) {
    _sendFrame({
      'type': 'FEED_SUBSCRIPTION',
      'channel': feedChannelId,
      'remove': entries,
    });
  }

  /// Pauses active streaming subscriptions when the app is backgrounded.
  Future<void> pause() async {
    if (_disposed || _isPaused) return;
    _isPaused = true;
    _keepaliveTimer?.cancel();
    if (_feedChannelOpen) {
      final removes = <Map<String, dynamic>>[
        for (final s in _equitySymbols) {'type': 'Quote', 'symbol': s},
        for (final s in _equitySymbols) {'type': 'Trade', 'symbol': s},
        for (final s in _equitySymbols) {'type': 'TradeETH', 'symbol': s},
        for (final s in _optionSymbols) {'type': 'Quote', 'symbol': s},
        for (final s in _optionSymbols) {'type': 'Trade', 'symbol': s},
        for (final s in _optionSymbols) {'type': 'Greeks', 'symbol': s},
        for (final s in _futuresSymbols) {'type': 'Quote', 'symbol': s},
        for (final s in _futuresSymbols) {'type': 'Trade', 'symbol': s},
        for (final s in _cryptoSymbols) {'type': 'Quote', 'symbol': s},
        for (final s in _cryptoSymbols) {'type': 'Trade', 'symbol': s},
        for (final s in _candleSymbols) {'type': 'Candle', 'symbol': s},
      ];
      if (removes.isNotEmpty) {
        _sendSubscriptionRemove(removes);
      }
    }
    _setState(RobinhoodStreamerState.paused);
  }

  /// Resumes paused streaming subscriptions when the app returns to foreground.
  Future<void> resume() async {
    if (_disposed || !_isPaused) return;
    _isPaused = false;
    if (_feedChannelOpen && _socket != null) {
      _startKeepalive();
      _setState(RobinhoodStreamerState.connected);
      _resubscribeAll();
    } else if (_user != null) {
      await connect(_user!);
    }
  }

  void _handleSocketError(Object error) {
    debugPrint(
      'RobinhoodStreamerService socket error: ${_sanitizeError(error)}',
    );
    _feedChannelOpen = false;
    _feedChannelRequested = false;
    _setState(RobinhoodStreamerState.error);
    _scheduleReconnect();
  }

  void _handleSocketDone() {
    _feedChannelOpen = false;
    _feedChannelRequested = false;
    _keepaliveTimer?.cancel();
    if (_disposed || _isPaused) return;
    _setState(RobinhoodStreamerState.disconnected);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _isPaused || _user == null) return;
    if (_reconnectAttempts >= maxReconnectAttempts) return;
    _reconnectAttempts++;
    final delaySec = 1 << (_reconnectAttempts - 1); // 1s, 2s, 4s, 8s, 16s
    _setState(RobinhoodStreamerState.reconnecting);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (!_disposed && !_isPaused && _user != null) {
        connect(_user!);
      }
    });
  }

  Future<void> disconnect() async {
    _connectGeneration++;
    _keepaliveTimer?.cancel();
    _reconnectTimer?.cancel();
    _feedChannelOpen = false;
    _feedChannelRequested = false;
    _user = null;
    _streamingToken = null;
    _activeInstances.remove(this);
    await _socketSubscription?.cancel();
    _socketSubscription = null;
    await _socket?.close();
    _socket = null;
    _setState(RobinhoodStreamerState.disconnected);
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _activeInstances.remove(this);
    await disconnect();
    await _stateController.close();
    await _equityQuoteController.close();
    await _optionQuoteController.close();
    await _futuresQuoteController.close();
    await _cryptoQuoteController.close();
    await _chartBarController.close();
    await _rawMessageController.close();
  }

  static bool _isOptionSymbol(String symbol) {
    return symbol.startsWith('.') ||
        _optionSymbolsRegex.hasMatch(symbol.toUpperCase());
  }

  static final RegExp _optionSymbolsRegex = RegExp(r'^[A-Z]{1,6}\d{6}[CP]\d+$');

  static bool _isFuturesSymbol(String symbol) => symbol.startsWith('/');

  bool _isCryptoSymbol(String symbol) {
    final upper = symbol.toUpperCase();
    return _cryptoSymbols.contains(upper) ||
        upper.contains('/USD') ||
        upper.contains('-USD');
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) {
      final d = value.toDouble();
      return d.isNaN || d.isInfinite ? null : d;
    }
    final parsed = double.tryParse(value.toString());
    if (parsed == null || parsed.isNaN || parsed.isInfinite) return null;
    return parsed;
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static String _sanitizeError(Object error) {
    return error.toString().replaceAll(RegExp(r'Bearer\s+\S+'), 'Bearer ***');
  }
}
