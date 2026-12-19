import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart' hide UserInfo;
import 'package:flutter/foundation.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/dividend_store.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';
import 'package:robinhood_options_mobile/model/forex_historicals.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/forex_holding_store.dart';
import 'package:robinhood_options_mobile/model/forex_order.dart';
import 'package:robinhood_options_mobile/model/forex_quote.dart';
import 'package:robinhood_options_mobile/model/fundamentals.dart';
import 'package:robinhood_options_mobile/model/future_historicals.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/interest_store.dart';
import 'package:robinhood_options_mobile/model/midlands_movers_item.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_chain.dart';
import 'package:robinhood_options_mobile/model/option_event.dart';
import 'package:robinhood_options_mobile/model/option_event_store.dart';
import 'package:robinhood_options_mobile/model/option_historicals.dart';
import 'package:robinhood_options_mobile/model/option_historicals_store.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';
import 'package:robinhood_options_mobile/model/option_order_store.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';
import 'package:robinhood_options_mobile/model/portfolio.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/schwab_strategy_chain.dart';
import 'package:robinhood_options_mobile/model/tax_lot.dart';
import 'package:robinhood_options_mobile/model/user_info.dart';
import 'package:robinhood_options_mobile/model/watchlist.dart';
import 'package:robinhood_options_mobile/model/watchlist_item.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/paper_service.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
import 'package:robinhood_options_mobile/services/secure_token_storage.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart';
import 'package:uuid/uuid.dart';

/// Structured preflight cost, fee, and buying-power check returned by Public.com
/// `preflight/single-leg` and `preflight/multi-leg` endpoints for `RiskGuard`.
class PublicPreflightResult {
  final double estimatedCommission;
  final double regulatoryFees;
  final double estimatedCost;
  final double buyingPowerRequirement;
  final double? remainingBuyingPower;
  final List<String> warnings;
  final Map<String, dynamic> raw;

  const PublicPreflightResult({
    required this.estimatedCommission,
    required this.regulatoryFees,
    required this.estimatedCost,
    required this.buyingPowerRequirement,
    this.remainingBuyingPower,
    this.warnings = const [],
    this.raw = const {},
  });

  double get totalFees => estimatedCommission + regulatoryFees;

  bool get hasBlockingWarnings => warnings.any(
        (w) =>
            w.toLowerCase().contains('insufficient') ||
            w.toLowerCase().contains('rejected') ||
            w.toLowerCase().contains('prohibited'),
      );

  factory PublicPreflightResult.fromJson(Map<String, dynamic> json) {
    double parseNum(dynamic value) {
      if (value is num) return value.toDouble();
      if (value is String) return double.tryParse(value) ?? 0.0;
      return 0.0;
    }

    final reg = json['regulatoryFees'];
    double regTotal = 0.0;
    if (reg is Map) {
      for (final v in reg.values) {
        regTotal += parseNum(v);
      }
    } else {
      regTotal = parseNum(reg);
    }

    final rawWarnings = json['warnings'] ?? json['orderWarnings'];
    final warnings = rawWarnings is List
        ? rawWarnings.map((e) => e.toString()).toList()
        : const <String>[];

    final bpReq = parseNum(
      json['buyingPowerRequirement'] ??
          json['marginRequirement'] ??
          json['estimatedCost'],
    );
    final cost = parseNum(json['estimatedCost'] ?? json['estimatedProceeds']);

    return PublicPreflightResult(
      estimatedCommission: parseNum(json['estimatedCommission']),
      regulatoryFees: regTotal,
      estimatedCost: cost,
      buyingPowerRequirement: bpReq,
      remainingBuyingPower:
          json['buyingPower'] != null ? parseNum(json['buyingPower']) : null,
      warnings: warnings,
      raw: json,
    );
  }
}

/// Public.com Trading API (`https://api.public.com`) implementation of
/// [IBrokerageService].
///
/// Supports Partner OAuth (with personal developer secret-key-to-JWT exchange
/// fallback via `POST /userapiauthservice/personal/access-tokens`), silent JWT
/// refresh, multi-asset portfolio sync, real-time quotes, 2–6 leg & index
/// (`SPX`) options with Greeks, and preflight buying-power/fee checks.
class PublicService extends IBrokerageService {
  static const int maxMultiLegCount = 6;
  static const int minMultiLegCount = 2;
  static const Set<String> indexOptionSymbols = {
    'SPX',
    'NDX',
    'RUT',
    'VIX',
    'XSP',
  };

  final http.Client _httpClient;
  final YahooService _yahooService;
  final Uuid _uuid;
  final SecureTokenStorage? _secureTokenStorage;
  final RiskCircuitBreakerService? _riskCircuitBreakerService;

  PublicService({
    http.Client? httpClient,
    YahooService? yahooService,
    Uuid? uuid,
    SecureTokenStorage? secureTokenStorage,
    RiskCircuitBreakerService? riskCircuitBreakerService,
  })  : _httpClient = httpClient ?? http.Client(),
        _yahooService = yahooService ?? YahooService(),
        _uuid = uuid ?? const Uuid(),
        _secureTokenStorage = secureTokenStorage,
        _riskCircuitBreakerService = riskCircuitBreakerService {
    name = 'Public';
    endpoint = Uri.parse('https://api.public.com');
    authEndpoint =
        Uri.parse('https://api.public.com/userapiauthservice/oauth2/authorize');
    tokenEndpoint =
        Uri.parse('https://api.public.com/userapiauthservice/oauth2/token');
    clientId = 'realizealpha_public_client';
    redirectUrl = 'https://realizealpha.web.app/public-callback';
  }

  // ---------------------------------------------------------------------------
  // Authentication & Token Lifecycle
  // ---------------------------------------------------------------------------

  /// Exchanges a Public.com personal developer [secretKey] for a short-lived
  /// JWT access token via `POST /userapiauthservice/personal/access-tokens`.
  ///
  /// The returned [BrokerageUser] stores credentials in JSON for persistence
  /// exclusively through [BrokerageUser.persistCredentials] (`SecureTokenStorage`).
  Future<BrokerageUser> loginWithSecretKey(
    String secretKey, {
    int validityInMinutes = 60,
    String displayName = 'Public.com',
  }) async {
    final trimmed = secretKey.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Public.com secret key cannot be empty.');
    }

    final tokenPayload = await _exchangeSecretForJwt(
      trimmed,
      validityInMinutes: validityInMinutes,
    );

    final credsJson = jsonEncode({
      'authMode': 'personal_secret',
      'secretKey': trimmed,
      'accessToken': tokenPayload['accessToken'],
      'expiresAtMs': tokenPayload['expiresAtMs'],
      'validityInMinutes': validityInMinutes,
    });

    final user = BrokerageUser(
      BrokerageSource.public,
      displayName,
      credsJson,
      null,
      secureTokenStorage: _secureTokenStorage,
    );
    await user.persistCredentials();
    return user;
  }

  /// Launches Partner OAuth authorization flow via [FlutterWebAuth2] with
  /// PKCE (S256) and exchanges the authorization code for OAuth tokens.
  Future<BrokerageUser?> loginWithPartnerOAuth({
    String displayName = 'Public.com',
  }) async {
    final random = Random.secure();
    final verifierBytes = List<int>.generate(32, (_) => random.nextInt(256));
    final codeVerifier = base64UrlEncode(verifierBytes).replaceAll('=', '');
    final challengeBytes = sha256.convert(utf8.encode(codeVerifier)).bytes;
    final codeChallenge = base64UrlEncode(challengeBytes).replaceAll('=', '');
    final state = _uuid.v4();

    final authUri = authEndpoint.replace(queryParameters: {
      'response_type': 'code',
      'client_id': clientId,
      'redirect_uri': redirectUrl,
      'scope': 'openid offline_access trading.read trading.write marketdata',
      'state': state,
      'code_challenge': codeChallenge,
      'code_challenge_method': 'S256',
    });

    final callbackUrl = await FlutterWebAuth2.authenticate(
      url: authUri.toString(),
      callbackUrlScheme: 'realizealpha',
    );
    final callbackUri = Uri.parse(callbackUrl);
    if (callbackUri.queryParameters['state'] != state) {
      throw StateError('Public.com OAuth state mismatch.');
    }
    final code = callbackUri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      return null;
    }

    final response = await _httpClient.post(
      tokenEndpoint,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {
        'grant_type': 'authorization_code',
        'client_id': clientId,
        'code': code,
        'redirect_uri': redirectUrl,
        'code_verifier': codeVerifier,
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Public.com OAuth token exchange failed (${response.statusCode}).',
      );
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final expiresInSec = (decoded['expires_in'] as num?)?.toInt() ?? 3600;
    final expiresAtMs = DateTime.now()
        .add(Duration(seconds: expiresInSec))
        .millisecondsSinceEpoch;

    final credsJson = jsonEncode({
      'authMode': 'partner_oauth',
      'accessToken': decoded['access_token'],
      'refreshToken': decoded['refresh_token'],
      'expiresAtMs': expiresAtMs,
    });

    final user = BrokerageUser(
      BrokerageSource.public,
      displayName,
      credsJson,
      null,
      secureTokenStorage: _secureTokenStorage,
    );
    await user.persistCredentials();
    return user;
  }

  Future<Map<String, dynamic>> _exchangeSecretForJwt(
    String secretKey, {
    int validityInMinutes = 60,
  }) async {
    final uri =
        Uri.parse('$endpoint/userapiauthservice/personal/access-tokens');
    final response = await _httpClient.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'secret': secretKey,
        'validityInMinutes': validityInMinutes,
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Public.com JWT exchange failed (${response.statusCode}).',
      );
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final token = body['accessToken'] as String?;
    if (token == null || token.isEmpty) {
      throw StateError('Public.com response missing accessToken.');
    }
    final expiresAtMs = DateTime.now()
        .add(Duration(minutes: validityInMinutes))
        .millisecondsSinceEpoch;
    return {
      'accessToken': token,
      'expiresAtMs': expiresAtMs,
    };
  }

  Future<String> _ensureValidAccessToken(BrokerageUser user) async {
    final raw = user.credentials;
    if (raw == null || raw.isEmpty) {
      throw StateError('Public.com credentials are missing.');
    }
    final creds = Map<String, dynamic>.from(jsonDecode(raw) as Map);

    final accessToken = creds['accessToken'] as String?;
    final expiresAtMs = (creds['expiresAtMs'] as num?)?.toInt() ?? 0;
    final refreshBufferMs = const Duration(minutes: 2).inMilliseconds;
    final needsRefresh = accessToken == null ||
        accessToken.isEmpty ||
        DateTime.now().millisecondsSinceEpoch >= expiresAtMs - refreshBufferMs;

    if (!needsRefresh) {
      return accessToken;
    }

    final authMode = creds['authMode'] as String?;
    if (authMode == 'partner_oauth' &&
        creds['refreshToken'] is String &&
        (creds['refreshToken'] as String).isNotEmpty) {
      final response = await _httpClient.post(
        tokenEndpoint,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'grant_type': 'refresh_token',
          'client_id': clientId,
          'refresh_token': creds['refreshToken'],
        }),
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final expiresInSec = (decoded['expires_in'] as num?)?.toInt() ?? 3600;
        creds['accessToken'] = decoded['access_token'];
        if (decoded['refresh_token'] != null) {
          creds['refreshToken'] = decoded['refresh_token'];
        }
        creds['expiresAtMs'] = DateTime.now()
            .add(Duration(seconds: expiresInSec))
            .millisecondsSinceEpoch;
        user.credentials = jsonEncode(creds);
        await user.persistCredentials();
        return creds['accessToken'] as String;
      }
    }

    final secretKey = creds['secretKey'] as String?;
    if (secretKey != null && secretKey.isNotEmpty) {
      final validity = (creds['validityInMinutes'] as num?)?.toInt() ?? 60;
      final refreshed =
          await _exchangeSecretForJwt(secretKey, validityInMinutes: validity);
      creds['accessToken'] = refreshed['accessToken'];
      creds['expiresAtMs'] = refreshed['expiresAtMs'];
      user.credentials = jsonEncode(creds);
      await user.persistCredentials();
      return creds['accessToken'] as String;
    }

    if (accessToken != null && accessToken.isNotEmpty) {
      return accessToken;
    }
    throw StateError('Unable to refresh Public.com access token.');
  }

  Future<Map<String, dynamic>> _authorizedRequest(
    BrokerageUser user,
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    final token = await _ensureValidAccessToken(user);
    final uri = Uri.parse('$endpoint$path');
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    late http.Response response;
    switch (method.toUpperCase()) {
      case 'GET':
        response = await _httpClient.get(uri, headers: headers);
      case 'POST':
        response = await _httpClient.post(
          uri,
          headers: headers,
          body: body != null ? jsonEncode(body) : null,
        );
      case 'PUT':
        response = await _httpClient.put(
          uri,
          headers: headers,
          body: body != null ? jsonEncode(body) : null,
        );
      case 'DELETE':
        response = await _httpClient.delete(uri, headers: headers);
      default:
        throw ArgumentError('Unsupported HTTP method: $method');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Public.com API $method $path failed (${response.statusCode}): ${response.body}',
      );
    }
    if (response.body.isEmpty) {
      return const {};
    }
    final decoded = jsonDecode(response.body);
    return decoded is Map<String, dynamic> ? decoded : {'data': decoded};
  }

  String _resolveAccountId(BrokerageUser user, {Account? account}) {
    if (account != null && account.accountNumber.isNotEmpty) {
      return account.accountNumber;
    }
    if (user.accounts.isNotEmpty) {
      return user.accounts.first.accountNumber;
    }
    throw StateError('No Public.com account linked.');
  }

  Future<Map<String, dynamic>> _fetchPortfolioV2(
    BrokerageUser user,
    String accountId,
  ) =>
      _authorizedRequest(
        user,
        'GET',
        '/userapigateway/trading/$accountId/portfolio/v2',
      );

  static double _parseDouble(dynamic value, [double fallback = 0.0]) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  // ---------------------------------------------------------------------------
  // User, Accounts & Portfolio Sync
  // ---------------------------------------------------------------------------

  @override
  Future<UserInfo?> getUser(BrokerageUser user) async {
    final name = user.userName ?? 'Public.com';
    return UserInfo(
      url: '$endpoint/userapigateway/trading/account',
      id: name,
      idInfo: name,
      username: name,
    );
  }

  Portfolio _buildPortfolio(
    String accountId,
    double marketValue,
    double totalEquity,
    double cashBalance,
  ) {
    return Portfolio(
      '$endpoint/userapigateway/trading/$accountId/portfolio/v2',
      '$endpoint/userapigateway/trading/$accountId',
      null,
      marketValue,
      totalEquity,
      marketValue,
      totalEquity,
      totalEquity,
      marketValue,
      totalEquity,
      totalEquity,
      0.0,
      0.0,
      0.0,
      0.0,
      totalEquity,
      totalEquity,
      totalEquity,
      totalEquity,
      cashBalance,
      0.0,
      0.0,
      DateTime.now(),
    );
  }

  @override
  Future<List<Account>> getAccounts(
    BrokerageUser user,
    AccountStore store,
    PortfolioStore? portfolioStore,
    OptionPositionStore? optionPositionStore, {
    InstrumentPositionStore? instrumentPositionStore,
    DocumentReference? userDoc,
  }) async {
    final data = await _authorizedRequest(
        user, 'GET', '/userapigateway/trading/account');
    final rawAccounts = (data['accounts'] as List<dynamic>?) ?? const [];

    final accounts = <Account>[];

    for (final item in rawAccounts) {
      if (item is! Map) continue;
      final accMap = Map<String, dynamic>.from(item);
      final accountId = (accMap['accountId'] as String?) ?? '';
      if (accountId.isEmpty) continue;

      final portfolioJson = await _authorizedRequest(
        user,
        'GET',
        '/userapigateway/trading/$accountId/portfolio/v2',
      );

      final bpMap = portfolioJson['buyingPower'] is Map
          ? Map<String, dynamic>.from(portfolioJson['buyingPower'] as Map)
          : const <String, dynamic>{};
      final cashOnlyBp = _parseDouble(bpMap['cashOnlyBuyingPower']);
      final marginBp = _parseDouble(bpMap['buyingPower'], cashOnlyBp);
      final optionsBp = _parseDouble(bpMap['optionsBuyingPower'], marginBp);

      final equityList =
          (portfolioJson['equity'] as List<dynamic>?) ?? const [];
      double totalEquity = 0.0;
      double cashBalance = cashOnlyBp;
      for (final eq in equityList) {
        if (eq is Map) {
          final type = (eq['type'] as String?)?.toUpperCase();
          final val = _parseDouble(eq['value']);
          totalEquity += val;
          if (type == 'CASH') {
            cashBalance = val;
          }
        }
      }

      final accountType = (accMap['accountType'] as String?) ?? 'BROKERAGE';
      final optionsLevel = (accMap['optionsLevel'] as String?) ?? 'LEVEL_1';

      final account = Account(
        '$endpoint/userapigateway/trading/$accountId',
        cashBalance,
        accountId,
        accountType,
        marginBp > 0 ? marginBp : optionsBp,
        optionsLevel,
        0.0,
        0.0,
        0.0,
        brokerageAccountType: accountType,
        totalValue: totalEquity,
      );
      accounts.add(account);
      store.addOrUpdate(account);

      final marketValue = totalEquity - cashBalance;
      final portfolio =
          _buildPortfolio(accountId, marketValue, totalEquity, cashBalance);
      portfolioStore?.addOrUpdate(portfolio);

      _syncPositionsFromPortfolio(
        portfolioJson,
        account,
        instrumentPositionStore: instrumentPositionStore,
        optionPositionStore: optionPositionStore,
      );
    }

    user.accounts = accounts;
    return accounts;
  }

  Instrument _buildInstrumentModel(
    String symbol, {
    String? displayName,
    String type = 'equity',
  }) {
    final upper = symbol.toUpperCase();
    final title = displayName ?? upper;
    return Instrument(
      id: upper,
      url: '$endpoint/userapigateway/marketdata/instruments/$upper',
      quote: '$endpoint/userapigateway/marketdata/quotes/$upper',
      fundamentals: '',
      splits: '',
      state: 'active',
      market: '',
      simpleName: title,
      name: title,
      tradeable: true,
      tradability: 'tradable',
      symbol: upper,
      bloombergUnique: '',
      country: 'US',
      type: type,
      rhsTradability: 'tradable',
      fractionalTradability: 'tradable',
      isSpac: false,
      isTest: false,
      ipoAccessSupportsDsp: false,
      dateCreated: DateTime.now(),
    );
  }

  void _syncPositionsFromPortfolio(
    Map<String, dynamic> portfolioJson,
    Account account, {
    InstrumentPositionStore? instrumentPositionStore,
    OptionPositionStore? optionPositionStore,
  }) {
    final rawPositions =
        (portfolioJson['positions'] as List<dynamic>?) ?? const [];
    for (final rawPos in rawPositions) {
      if (rawPos is! Map) continue;
      final pos = Map<String, dynamic>.from(rawPos);
      final instMap = pos['instrument'] is Map
          ? Map<String, dynamic>.from(pos['instrument'] as Map)
          : const <String, dynamic>{};
      final type = (instMap['type'] as String?)?.toUpperCase() ?? 'EQUITY';
      final symbol = (instMap['symbol'] as String?) ?? '';
      if (symbol.isEmpty) continue;

      final quantity = _parseDouble(pos['quantity']);
      final lastPriceRaw = pos['lastPrice'] is Map
          ? (pos['lastPrice'] as Map)['lastPrice']
          : null;
      final currentPrice = lastPriceRaw != null
          ? _parseDouble(lastPriceRaw)
          : (pos['currentValue'] != null && quantity > 0
              ? _parseDouble(pos['currentValue']) / quantity
              : 0.0);
      final costBasis = pos['costBasis'] is Map
          ? _parseDouble((pos['costBasis'] as Map)['unitCost'], currentPrice)
          : currentPrice;

      if (type == 'OPTION' ||
          type == 'OPTIONS' ||
          type == 'EQUITY_OPTION' ||
          type == 'INDEX_OPTION') {
        final parsed = _parseOsiSymbol(symbol);
        final optionType = parsed?.type ?? 'call';
        final strike = parsed?.strike ?? 0.0;
        final exp = parsed?.expiration ?? DateTime.now();
        final underlying = parsed?.underlying ?? symbol;
        final currentValue = _parseDouble(pos['currentValue']);
        final markPerShare = lastPriceRaw != null
            ? _parseDouble(lastPriceRaw)
            : (currentValue != 0 && quantity.abs() > 0
                ? currentValue.abs() / (quantity.abs() * 100.0)
                : 0.0);
        final costBasisMap = pos['costBasis'] is Map
            ? Map<String, dynamic>.from(pos['costBasis'] as Map)
            : const <String, dynamic>{};
        final totalCostRaw = costBasisMap['totalCost'] != null
            ? _parseDouble(costBasisMap['totalCost'])
            : 0.0;
        final avgContractCost = totalCostRaw.abs() > 0 && quantity.abs() > 0
            ? totalCostRaw.abs() / quantity.abs()
            : costBasis * 100.0;
        final dailyGainMap = pos['positionDailyGain'] is Map
            ? Map<String, dynamic>.from(pos['positionDailyGain'] as Map)
            : const <String, dynamic>{};
        final dailyGainVal = dailyGainMap['gainValue'] != null
            ? _parseDouble(dailyGainMap['gainValue'])
            : 0.0;
        final prevClosePerShare = (markPerShare > 0 &&
                quantity.abs() > 0 &&
                dailyGainMap.containsKey('gainValue'))
            ? (markPerShare - (dailyGainVal / (quantity.abs() * 100.0)))
            : markPerShare;

        final optPos = OptionAggregatePosition(
          '$endpoint/userapigateway/trading/${account.accountNumber}/positions/$symbol',
          symbol,
          account.url,
          underlying,
          'long_$optionType',
          avgContractCost,
          const [],
          quantity,
          avgContractCost,
          quantity,
          'debit',
          'debit',
          100.0,
          DateTime.now(),
          DateTime.now(),
          'long_$optionType',
        );
        optPos.optionInstrument = OptionInstrument(
          underlying,
          underlying,
          DateTime.now(),
          exp,
          symbol,
          null,
          const MinTicks(0.01, 0.05, 3.0),
          'tradable',
          'active',
          strike,
          'tradable',
          optionType,
          DateTime.now(),
          '$endpoint/userapigateway/marketdata/options/$symbol',
          null,
          'long_$optionType',
          'short_$optionType',
        )..optionMarketData = OptionMarketData(
            markPerShare,
            markPerShare,
            0,
            markPerShare,
            0,
            strike,
            markPerShare,
            '$endpoint/userapigateway/marketdata/options/$symbol',
            symbol,
            markPerShare,
            0,
            markPerShare,
            markPerShare,
            0,
            null,
            prevClosePerShare,
            0,
            underlying,
            symbol,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
            null,
          );
        optionPositionStore?.addOrUpdate(optPos);
      } else if (type == 'EQUITY' || type == 'ETF' || type == 'CRYPTO') {
        final instPos = InstrumentPosition(
          '$endpoint/userapigateway/trading/${account.accountNumber}/positions/$symbol',
          '$endpoint/userapigateway/marketdata/instruments/$symbol',
          account.url,
          account.accountNumber,
          costBasis,
          costBasis,
          quantity,
          costBasis,
          quantity,
          quantity,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          0.0,
          false,
          DateTime.now(),
          DateTime.now(),
        );
        instPos.instrumentObj = _buildInstrumentModel(
          symbol,
          displayName: (instMap['name'] as String?) ?? symbol,
          type: type.toLowerCase(),
        );
        instrumentPositionStore?.addOrUpdate(instPos);
      }
    }
  }

  @override
  Future<List<Portfolio>> getPortfolios(
    BrokerageUser user,
    PortfolioStore store,
  ) async {
    final accountId = _resolveAccountId(user);
    final portfolioJson = await _authorizedRequest(
      user,
      'GET',
      '/userapigateway/trading/$accountId/portfolio/v2',
    );
    final bpMap = portfolioJson['buyingPower'] is Map
        ? Map<String, dynamic>.from(portfolioJson['buyingPower'] as Map)
        : const <String, dynamic>{};
    final cashBalance = _parseDouble(bpMap['cashOnlyBuyingPower']);
    final equityList = (portfolioJson['equity'] as List<dynamic>?) ?? const [];
    double totalEquity = 0.0;
    for (final eq in equityList) {
      if (eq is Map) {
        totalEquity += _parseDouble(eq['value']);
      }
    }
    final marketValue = totalEquity - cashBalance;
    final portfolio =
        _buildPortfolio(accountId, marketValue, totalEquity, cashBalance);
    store.addOrUpdate(portfolio);
    return [portfolio];
  }

  @override
  Future<InstrumentPositionStore> getStockPositionStore(
    BrokerageUser user,
    InstrumentPositionStore store,
    InstrumentStore instrumentStore,
    QuoteStore quoteStore, {
    bool nonzero = true,
    DocumentReference? userDoc,
  }) async {
    if (user.accounts.isEmpty) {
      return store;
    }
    for (final account in user.accounts) {
      try {
        final portfolioJson = await _authorizedRequest(
          user,
          'GET',
          '/userapigateway/trading/${account.accountNumber}/portfolio/v2',
        );
        _syncPositionsFromPortfolio(
          portfolioJson,
          account,
          instrumentPositionStore: store,
        );
      } catch (e) {
        debugPrint(
          'PublicService.getStockPositionStore skipped ${account.accountNumber}: $e',
        );
      }
    }
    return store;
  }

  @override
  Future<OptionPositionStore> getOptionPositionStore(
    BrokerageUser user,
    OptionPositionStore store,
    InstrumentStore instrumentStore, {
    bool nonzero = true,
    DocumentReference? userDoc,
  }) async {
    for (final account in user.accounts) {
      try {
        final portfolioJson = await _authorizedRequest(
          user,
          'GET',
          '/userapigateway/trading/${account.accountNumber}/portfolio/v2',
        );
        _syncPositionsFromPortfolio(
          portfolioJson,
          account,
          optionPositionStore: store,
        );
      } catch (e) {
        debugPrint(
          'PublicService.getOptionPositionStore skipped ${account.accountNumber}: $e',
        );
      }
    }
    return store;
  }

  @override
  Future<List<OptionAggregatePosition>> getAggregateOptionPositions(
    BrokerageUser user, {
    bool nonzero = true,
  }) async {
    final store = OptionPositionStore();
    await getOptionPositionStore(user, store, InstrumentStore(),
        nonzero: nonzero);
    return store.items;
  }

  // ---------------------------------------------------------------------------
  // Market Data, Option Chains (OSI) & Greeks
  // ---------------------------------------------------------------------------

  String _instrumentTypeForSymbol(String symbol) {
    final upper = symbol.toUpperCase();
    if (indexOptionSymbols.contains(upper)) return 'INDEX';
    if (upper.endsWith('-USD') || upper == 'BTC' || upper == 'ETH') {
      return 'CRYPTO';
    }
    return 'EQUITY';
  }

  @override
  Future<Quote> getQuote(
    BrokerageUser user,
    QuoteStore store,
    String symbol,
  ) async {
    final quotes = await getQuoteByIds(user, store, [symbol]);
    if (quotes.isEmpty) {
      throw StateError('No Public.com quote returned for $symbol.');
    }
    return quotes.first;
  }

  @override
  Future<List<Quote>> getQuoteByIds(
    BrokerageUser user,
    QuoteStore store,
    List<String> symbols, {
    bool fromCache = true,
  }) async {
    if (symbols.isEmpty) return const [];
    final accountId = _resolveAccountId(user);
    final payload = {
      'instruments': symbols
          .map((sym) => {
                'symbol': sym.toUpperCase(),
                'type': _instrumentTypeForSymbol(sym),
              })
          .toList(),
    };
    final data = await _authorizedRequest(
      user,
      'POST',
      '/userapigateway/marketdata/$accountId/quotes',
      body: payload,
    );
    final rawQuotes = (data['quotes'] as List<dynamic>?) ?? const [];
    final results = rawQuotes.whereType<Map>().map((raw) {
      final q = Map<String, dynamic>.from(raw);
      final inst = q['instrument'] is Map
          ? Map<String, dynamic>.from(q['instrument'] as Map)
          : const <String, dynamic>{};
      final sym = (inst['symbol'] as String?) ?? '';
      final last = q['last'] != null ? _parseDouble(q['last']) : null;
      final bid = q['bid'] != null ? _parseDouble(q['bid']) : null;
      final ask = q['ask'] != null ? _parseDouble(q['ask']) : null;
      final prevClose = q['previousClose'] != null
          ? _parseDouble(q['previousClose'])
          : (q['previousClosePrice'] != null
              ? _parseDouble(q['previousClosePrice'])
              : null);
      final extHours = q['extendedHoursPrice'] != null
          ? _parseDouble(q['extendedHoursPrice'])
          : null;
      final quote = Quote(
        askPrice: ask,
        askSize: (q['askSize'] as num?)?.toInt() ?? 0,
        bidPrice: bid,
        bidSize: (q['bidSize'] as num?)?.toInt() ?? 0,
        lastTradePrice: last,
        lastExtendedHoursTradePrice: extHours,
        previousClose: prevClose,
        adjustedPreviousClose: prevClose,
        symbol: sym,
        tradingHalted: false,
        hasTraded: true,
        lastTradePriceSource: 'public',
        updatedAt: DateTime.now(),
        instrument: '$endpoint/userapigateway/marketdata/instruments/$sym',
        instrumentId: sym,
      );
      store.addOrUpdate(quote);
      return quote;
    }).toList();
    return results;
  }

  @override
  Future<Quote> refreshQuote(
    BrokerageUser user,
    QuoteStore store,
    String symbol,
  ) =>
      getQuote(user, store, symbol);

  @override
  Future<List<InstrumentPosition>> refreshPositionQuote(
    BrokerageUser user,
    InstrumentPositionStore store,
    QuoteStore quoteStore,
  ) async {
    final symbols = store.items
        .map((p) => p.instrumentObj?.symbol)
        .whereType<String>()
        .toSet()
        .toList();
    if (symbols.isNotEmpty) {
      await getQuoteByIds(user, quoteStore, symbols);
    }
    return store.items;
  }

  @override
  Future<OptionChain> getOptionChains(BrokerageUser user, String id) async {
    final accountId = _resolveAccountId(user);
    final symbol = id.toUpperCase();
    final data = await _authorizedRequest(
      user,
      'POST',
      '/userapigateway/marketdata/$accountId/option-expirations',
      body: {
        'instrument': {
          'symbol': symbol,
          'type': _instrumentTypeForSymbol(symbol),
        },
      },
    );
    final expirations = ((data['expirations'] as List<dynamic>?) ?? const [])
        .map((e) => DateTime.tryParse(e.toString()))
        .whereType<DateTime>()
        .toList();
    return OptionChain(
      symbol,
      symbol,
      true,
      null,
      expirations,
      100.0,
      const MinTicks(0.01, 0.05, 3.0),
    );
  }

  @override
  Future<List<OptionChain>> getOptionChainsByIds(
    BrokerageUser user,
    List<String> ids,
  ) async {
    final results = <OptionChain>[];
    for (final id in ids) {
      results.add(await getOptionChains(user, id));
    }
    return results;
  }

  @override
  Stream<List<OptionInstrument>> streamOptionInstruments(
    BrokerageUser user,
    OptionInstrumentStore store,
    Instrument instrument,
    String? expirationDates,
    String? type, {
    String? state = 'active',
    bool includeMarketData = false,
  }) async* {
    final accountId = _resolveAccountId(user);
    final symbol = instrument.symbol.toUpperCase();
    final expDate = expirationDates ??
        (await getOptionChains(user, symbol))
            .expirationDates
            .firstOrNull
            ?.toIso8601String()
            .split('T')
            .first;
    if (expDate == null) {
      yield const [];
      return;
    }

    final chainJson = await _authorizedRequest(
      user,
      'POST',
      '/userapigateway/marketdata/$accountId/option-chain',
      body: {
        'instrument': {
          'symbol': symbol,
          'type': _instrumentTypeForSymbol(symbol),
        },
        'expirationDate': expDate,
      },
    );

    final options = <OptionInstrument>[];
    void parseContracts(dynamic rawList, String optionType) {
      if (rawList is! List) return;
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final c = Map<String, dynamic>.from(raw);
        final inst = c['instrument'] is Map
            ? Map<String, dynamic>.from(c['instrument'] as Map)
            : const <String, dynamic>{};
        final osi = (inst['symbol'] as String?) ?? '';
        if (osi.isEmpty) continue;
        final parsed = _parseOsiSymbol(osi);
        final strike = _parseDouble(c['strikePrice'], parsed?.strike ?? 0.0);
        final opt = OptionInstrument(
          symbol,
          symbol,
          DateTime.now(),
          DateTime.tryParse(expDate),
          osi,
          null,
          const MinTicks(0.01, 0.05, 3.0),
          'tradable',
          state ?? 'active',
          strike,
          'tradable',
          optionType,
          DateTime.now(),
          '$endpoint/userapigateway/marketdata/options/$osi',
          null,
          'long_$optionType',
          'short_$optionType',
        );
        options.add(opt);
        store.addOrUpdate(opt);
      }
    }

    if (type == null || type.toLowerCase() == 'call') {
      parseContracts(chainJson['calls'], 'call');
    }
    if (type == null || type.toLowerCase() == 'put') {
      parseContracts(chainJson['puts'], 'put');
    }

    if (includeMarketData && options.isNotEmpty) {
      final osis = options.map((o) => o.id).where((s) => s.isNotEmpty).toList();
      final mdList = await getOptionMarketDataByIds(user, osis);
      final bySymbol = {for (final md in mdList) md.occSymbol: md};
      for (final opt in options) {
        opt.optionMarketData = bySymbol[opt.id];
      }
    }

    yield options;
  }

  @override
  Future<OptionMarketData?> getOptionMarketData(
    BrokerageUser user,
    OptionInstrument optionInstrument,
  ) async {
    final osi = optionInstrument.id.isNotEmpty
        ? optionInstrument.id
        : optionInstrument.chainSymbol;
    final list = await getOptionMarketDataByIds(user, [osi]);
    return list.firstOrNull;
  }

  @override
  Future<List<OptionMarketData>> getOptionMarketDataByIds(
    BrokerageUser user,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return const [];
    final accountId = _resolveAccountId(user);
    final data = await _authorizedRequest(
      user,
      'POST',
      '/userapigateway/optiondetails/$accountId/greeks',
      body: {'osiSymbols': ids},
    );
    final rawGreeks = (data['greeks'] as List<dynamic>?) ?? const [];
    return rawGreeks.whereType<Map>().map((raw) {
      final item = Map<String, dynamic>.from(raw);
      final osi = (item['symbol'] as String?) ?? '';
      final parsed = _parseOsiSymbol(osi);
      final g = item['greeks'] is Map
          ? Map<String, dynamic>.from(item['greeks'] as Map)
          : item;
      final bid = _parseDouble(item['bid']);
      final ask = _parseDouble(item['ask']);
      final mark =
          (bid > 0 && ask > 0) ? (bid + ask) / 2.0 : _parseDouble(item['last']);
      return OptionMarketData(
        mark,
        ask,
        (item['askSize'] as num?)?.toInt() ?? 0,
        bid,
        (item['bidSize'] as num?)?.toInt() ?? 0,
        0.0,
        mark,
        '$endpoint/userapigateway/marketdata/options/$osi',
        osi,
        mark,
        0,
        mark,
        mark,
        (item['openInterest'] as num?)?.toInt() ?? 0,
        null,
        mark,
        (item['volume'] as num?)?.toInt() ?? 0,
        parsed?.underlying ?? osi,
        osi,
        null,
        null,
        _parseDouble(g['delta']),
        _parseDouble(g['gamma']),
        _parseDouble(g['impliedVolatility']),
        _parseDouble(g['rho']),
        _parseDouble(g['theta']),
        _parseDouble(g['vega']),
        null,
        null,
        null,
        null,
        DateTime.now(),
      );
    }).toList();
  }

  // ---------------------------------------------------------------------------
  // Preflight (RiskGuard) & Order Placement / Lifecycle
  // ---------------------------------------------------------------------------

  /// Calls `POST /userapigateway/trading/{accountId}/preflight/single-leg`
  /// to compute estimated fees, commission, and buying-power impact before
  /// submitting an order.
  Future<PublicPreflightResult> preflightSingleLeg(
    BrokerageUser user,
    Account account,
    Map<String, dynamic> orderPayload,
  ) async {
    final accountId = _resolveAccountId(user, account: account);
    final data = await _authorizedRequest(
      user,
      'POST',
      '/userapigateway/trading/$accountId/preflight/single-leg',
      body: orderPayload,
    );
    return PublicPreflightResult.fromJson(data);
  }

  /// Calls `POST /userapigateway/trading/{accountId}/preflight/multi-leg`
  /// for 2–6 leg options strategies.
  Future<PublicPreflightResult> preflightMultiLeg(
    BrokerageUser user,
    Account account,
    Map<String, dynamic> orderPayload,
  ) async {
    final legs = orderPayload['legs'];
    if (legs is List &&
        (legs.length < minMultiLegCount || legs.length > maxMultiLegCount)) {
      throw ArgumentError(
        'Public.com multi-leg orders require $minMultiLegCount–$maxMultiLegCount legs.',
      );
    }
    final accountId = _resolveAccountId(user, account: account);
    final data = await _authorizedRequest(
      user,
      'POST',
      '/userapigateway/trading/$accountId/preflight/multi-leg',
      body: orderPayload,
    );
    return PublicPreflightResult.fromJson(data);
  }

  void _enforceRiskCircuitBreaker(Account account) {
    final service = _riskCircuitBreakerService;
    if (service == null) return;
    final equity = account.totalValue ?? account.portfolioCash ?? 0.0;
    final evaluation = service.evaluateRisk(
      equity: equity,
      dayPnL: 0.0,
      dayPnLPercent: 0.0,
    );
    if (!evaluation.allowed) {
      throw StateError(
        'RiskCircuitBreaker blocked order: ${evaluation.reason ?? evaluation.triggerType ?? "locked"}',
      );
    }
  }

  void _enforcePreflightRiskGuard(
    PublicPreflightResult preflight,
    Account account,
  ) {
    if (preflight.hasBlockingWarnings) {
      throw StateError(
        'RiskGuard preflight blocked order: ${preflight.warnings.join('; ')}',
      );
    }
    final availableBp = account.buyingPower;
    if (availableBp != null &&
        preflight.buyingPowerRequirement > 0 &&
        preflight.buyingPowerRequirement > availableBp) {
      throw StateError(
        'Insufficient buying power: required \$${preflight.buyingPowerRequirement.toStringAsFixed(2)}, '
        'available \$${availableBp.toStringAsFixed(2)}.',
      );
    }
  }

  Map<String, dynamic> _buildSingleLegOptionOrderPayload(
    String osiSymbol,
    String side,
    String positionEffect,
    double price,
    int quantity, {
    String type = 'limit',
    double? stopPrice,
    String timeInForce = 'gtc',
    String? orderId,
  }) {
    return <String, dynamic>{
      'orderId': orderId ?? _uuid.v4(),
      'instrument': {'symbol': osiSymbol, 'type': 'OPTION'},
      'orderSide': side.toUpperCase(),
      'orderType': type.toUpperCase(),
      'expiration': {'timeInForce': timeInForce.toUpperCase()},
      'quantity': quantity.toString(),
      if (type.toLowerCase() != 'market')
        'limitPrice': price.toStringAsFixed(2),
      if (stopPrice != null) 'stopPrice': stopPrice.toStringAsFixed(2),
      'openCloseIndicator': positionEffect.toUpperCase(),
    };
  }

  Map<String, dynamic> _buildMultiLegOptionOrderPayload(
    List<Map<String, dynamic>> legs,
    double price,
    int quantity, {
    String type = 'limit',
    String timeInForce = 'gtc',
    String? orderId,
  }) {
    if (legs.length < minMultiLegCount || legs.length > maxMultiLegCount) {
      throw ArgumentError(
        'Public.com multi-leg orders require $minMultiLegCount–$maxMultiLegCount legs.',
      );
    }
    final mappedLegs = legs.map((leg) {
      final optionSymbol =
          (leg['osiSymbol'] ?? leg['symbol'] ?? leg['option'] ?? '').toString();
      return {
        'instrument': {'symbol': optionSymbol, 'type': 'OPTION'},
        'side': (leg['side'] ?? 'BUY').toString().toUpperCase(),
        'openCloseIndicator':
            (leg['position_effect'] ?? leg['openCloseIndicator'] ?? 'OPEN')
                .toString()
                .toUpperCase(),
        'ratioQuantity': (leg['ratio_quantity'] ?? leg['ratio'] ?? 1),
      };
    }).toList();

    return <String, dynamic>{
      'orderId': orderId ?? _uuid.v4(),
      'orderType': type.toUpperCase(),
      'expiration': {'timeInForce': timeInForce.toUpperCase()},
      'quantity': quantity.toString(),
      if (type.toLowerCase() != 'market')
        'limitPrice': price.toStringAsFixed(2),
      'legs': mappedLegs,
    };
  }

  @override
  Future<PublicPreflightResult> previewOrder(
    BrokerageUser user,
    Account account,
    Map<String, dynamic> orderPayload,
  ) async {
    final legs = orderPayload['legs'];
    if (legs is List && legs.length >= minMultiLegCount) {
      return preflightMultiLeg(user, account, orderPayload);
    }
    return preflightSingleLeg(user, account, orderPayload);
  }

  /// Previews a single-leg option order via `preflight/single-leg`.
  Future<PublicPreflightResult> previewSingleLegOptionsOrder(
    BrokerageUser user,
    Account account,
    OptionInstrument optionInstrument,
    String side,
    String positionEffect,
    String creditOrDebit,
    double price,
    int quantity, {
    String type = 'limit',
    String trigger = 'immediate',
    double? stopPrice,
    String timeInForce = 'gtc',
  }) async {
    final osi = optionInstrument.id.isNotEmpty
        ? optionInstrument.id
        : optionInstrument.chainSymbol;
    final payload = _buildSingleLegOptionOrderPayload(
      osi,
      side,
      positionEffect,
      price,
      quantity,
      type: type,
      stopPrice: stopPrice,
      timeInForce: timeInForce,
    );
    return preflightSingleLeg(user, account, payload);
  }

  /// Previews a 2–6 leg option order via `preflight/multi-leg`.
  Future<PublicPreflightResult> previewMultiLegOptionsOrder(
    BrokerageUser user,
    Account account,
    List<Map<String, dynamic>> legs,
    String creditOrDebit,
    double price,
    int quantity, {
    String type = 'limit',
    String timeInForce = 'gtc',
  }) async {
    final payload = _buildMultiLegOptionOrderPayload(
      legs,
      price,
      quantity,
      type: type,
      timeInForce: timeInForce,
    );
    return preflightMultiLeg(user, account, payload);
  }

  @override
  Future<dynamic> placeInstrumentOrder(
    BrokerageUser user,
    Account account,
    Instrument instrument,
    String symbol,
    String side,
    double? price,
    int quantity, {
    String type = 'limit',
    String trigger = 'immediate',
    double? stopPrice,
    String timeInForce = 'gtc',
    Map<String, dynamic>? trailingPeg,
    String? taxLotSelectionType,
    List<Map<String, dynamic>>? taxLots,
  }) async {
    _enforceRiskCircuitBreaker(account);
    final accountId = _resolveAccountId(user, account: account);
    final orderId = _uuid.v4();
    final payload = <String, dynamic>{
      'orderId': orderId,
      'instrument': {
        'symbol': symbol.toUpperCase(),
        'type': _instrumentTypeForSymbol(symbol),
      },
      'orderSide': side.toUpperCase(),
      'orderType': type.toUpperCase(),
      'expiration': {'timeInForce': timeInForce.toUpperCase()},
      'quantity': quantity.toString(),
      if (price != null && type.toLowerCase() != 'market')
        'limitPrice': price.toStringAsFixed(2),
      if (stopPrice != null) 'stopPrice': stopPrice.toStringAsFixed(2),
    };

    final preflight = await preflightSingleLeg(user, account, payload);
    _enforcePreflightRiskGuard(preflight, account);

    return _authorizedRequest(
      user,
      'POST',
      '/userapigateway/trading/$accountId/order',
      body: payload,
    );
  }

  @override
  Future<dynamic> placeBracketOrder(
    BrokerageUser user,
    Account account,
    Instrument instrument,
    String symbol,
    String side,
    double? entryPrice,
    int quantity, {
    required double takeProfitPrice,
    required double stopLossPrice,
    String entryType = 'limit',
    String timeInForce = 'gtc',
  }) async {
    final entryOrder = await placeInstrumentOrder(
      user,
      account,
      instrument,
      symbol,
      side,
      entryPrice,
      quantity,
      type: entryType,
      timeInForce: timeInForce,
    );
    final exitSide = side.toLowerCase() == 'buy' ? 'sell' : 'buy';
    final stopOrder = await placeInstrumentOrder(
      user,
      account,
      instrument,
      symbol,
      exitSide,
      null,
      quantity,
      type: 'stop',
      stopPrice: stopLossPrice,
      timeInForce: timeInForce,
    );
    return {
      'mode': 'public_entry_plus_stop',
      'entryOrder': entryOrder,
      'stopOrder': stopOrder,
      'takeProfitPrice': takeProfitPrice,
      'stopLossPrice': stopLossPrice,
    };
  }

  @override
  Future<dynamic> placeOcoOrder(
    BrokerageUser user,
    Account account,
    Instrument instrument,
    String symbol,
    String side,
    int quantity, {
    required double takeProfitPrice,
    required double stopLossPrice,
    String timeInForce = 'gtc',
  }) async {
    final stopOrder = await placeInstrumentOrder(
      user,
      account,
      instrument,
      symbol,
      side,
      null,
      quantity,
      type: 'stop',
      stopPrice: stopLossPrice,
      timeInForce: timeInForce,
    );
    return {
      'mode': 'public_stop_exit',
      'stopOrder': stopOrder,
      'takeProfitPrice': takeProfitPrice,
      'stopLossPrice': stopLossPrice,
    };
  }

  @override
  Future<dynamic> placeOptionsOrder(
    BrokerageUser user,
    Account account,
    OptionInstrument optionInstrument,
    String side,
    String positionEffect,
    String creditOrDebit,
    double price,
    int quantity, {
    String type = 'limit',
    String trigger = 'immediate',
    double? stopPrice,
    String timeInForce = 'gtc',
    Map<String, dynamic>? trailingPeg,
  }) async {
    _enforceRiskCircuitBreaker(account);
    final accountId = _resolveAccountId(user, account: account);
    final osi = optionInstrument.id.isNotEmpty
        ? optionInstrument.id
        : optionInstrument.chainSymbol;
    final payload = _buildSingleLegOptionOrderPayload(
      osi,
      side,
      positionEffect,
      price,
      quantity,
      type: type,
      stopPrice: stopPrice,
      timeInForce: timeInForce,
    );

    final preflight = await preflightSingleLeg(user, account, payload);
    _enforcePreflightRiskGuard(preflight, account);

    return _authorizedRequest(
      user,
      'POST',
      '/userapigateway/trading/$accountId/order',
      body: payload,
    );
  }

  @override
  Future<dynamic> placeMultiLegOptionsOrder(
    BrokerageUser user,
    Account account,
    List<Map<String, dynamic>> legs,
    String creditOrDebit,
    double price,
    int quantity, {
    String type = 'limit',
    String trigger = 'immediate',
    String timeInForce = 'gtc',
  }) async {
    _enforceRiskCircuitBreaker(account);
    final accountId = _resolveAccountId(user, account: account);
    final payload = _buildMultiLegOptionOrderPayload(
      legs,
      price,
      quantity,
      type: type,
      timeInForce: timeInForce,
    );

    final preflight = await preflightMultiLeg(user, account, payload);
    _enforcePreflightRiskGuard(preflight, account);

    return _authorizedRequest(
      user,
      'POST',
      '/userapigateway/trading/$accountId/order',
      body: payload,
    );
  }

  Future<Map<String, dynamic>> getOrderStatus(
    BrokerageUser user,
    Account account,
    String orderId,
  ) async {
    final accountId = _resolveAccountId(user, account: account);
    return _authorizedRequest(
      user,
      'GET',
      '/userapigateway/trading/$accountId/orders/$orderId',
    );
  }

  Future<Map<String, dynamic>> replaceOrder(
    BrokerageUser user,
    Account account,
    String orderId,
    Map<String, dynamic> updatedPayload,
  ) async {
    _enforceRiskCircuitBreaker(account);
    final preflight = await previewOrder(user, account, updatedPayload);
    _enforcePreflightRiskGuard(preflight, account);

    final accountId = _resolveAccountId(user, account: account);
    return _authorizedRequest(
      user,
      'PUT',
      '/userapigateway/trading/$accountId/orders/$orderId',
      body: updatedPayload,
    );
  }

  /// Replaces an open Public.com equity [order] with updated [price] and [quantity].
  Future<Map<String, dynamic>> replaceEquityOrder(
    BrokerageUser user,
    Account account,
    InstrumentOrder order, {
    required double price,
    required int quantity,
  }) {
    final symbol = (order.instrumentObj?.symbol.isNotEmpty == true
            ? order.instrumentObj!.symbol
            : order.instrumentId)
        .toUpperCase();
    final rawType = order.type.toUpperCase();
    final orderType = rawType.contains('LIMIT') ? 'LIMIT' : rawType;
    final payload = <String, dynamic>{
      'orderId': order.id,
      'instrument': {
        'symbol': symbol,
        'type': _instrumentTypeForSymbol(symbol),
      },
      'orderSide': order.side.toUpperCase() == 'SELL' ? 'SELL' : 'BUY',
      'orderType': orderType,
      'expiration': {'timeInForce': order.timeInForce.toUpperCase()},
      'quantity': quantity.toString(),
      if (orderType != 'MARKET') 'limitPrice': price.toStringAsFixed(2),
      if (order.stopPrice != null)
        'stopPrice': order.stopPrice!.toStringAsFixed(2),
    };
    return replaceOrder(user, account, order.id, payload);
  }

  /// Replaces an open Public.com option [order] (single- or multi-leg) with updated [price] and [quantity].
  Future<Map<String, dynamic>> replaceOptionOrder(
    BrokerageUser user,
    Account account,
    OptionOrder order, {
    required double price,
    required int quantity,
  }) {
    final rawType = order.type.toUpperCase();
    final orderType = rawType.contains('LIMIT') ? 'LIMIT' : rawType;
    final Map<String, dynamic> payload;
    if (order.legs.length >= minMultiLegCount) {
      final legsPayload = order.legs
          .map((leg) => <String, dynamic>{
                'osiSymbol': leg.option.isNotEmpty ? leg.option : leg.id,
                'side': (leg.side ?? 'BUY').toUpperCase(),
                'position_effect': (leg.positionEffect ?? 'OPEN').toUpperCase(),
                'ratio_quantity': leg.ratioQuantity,
              })
          .toList();
      payload = _buildMultiLegOptionOrderPayload(
        legsPayload,
        price,
        quantity,
        type: orderType,
        timeInForce: order.timeInForce,
        orderId: order.id,
      );
    } else {
      final leg = order.legs.isNotEmpty ? order.legs.first : null;
      final osi = (leg != null && leg.option.isNotEmpty)
          ? leg.option
          : (leg != null && leg.id.isNotEmpty ? leg.id : order.chainSymbol);
      final side = (leg?.side ?? 'BUY').toUpperCase();
      final effect = (leg?.positionEffect ?? 'OPEN').toUpperCase();
      payload = _buildSingleLegOptionOrderPayload(
        osi,
        side,
        effect,
        price,
        quantity,
        type: orderType,
        stopPrice: order.stopPrice,
        timeInForce: order.timeInForce,
        orderId: order.id,
      );
    }
    return replaceOrder(user, account, order.id, payload);
  }

  @override
  Future<dynamic> cancelOrder(BrokerageUser user, String cancel) async {
    final accountId = _resolveAccountId(user);
    final path = cancel.startsWith('/')
        ? cancel
        : '/userapigateway/trading/$accountId/orders/$cancel';
    return _authorizedRequest(user, 'DELETE', path);
  }

  @override
  Future<List<InstrumentOrder>> getInstrumentOrders(
    BrokerageUser user,
    InstrumentOrderStore store,
    List<String> instrumentUrls,
  ) async {
    final accountId = _resolveAccountId(user);
    final portfolioJson = await _authorizedRequest(
      user,
      'GET',
      '/userapigateway/trading/$accountId/portfolio/v2',
    );
    final rawOrders = (portfolioJson['orders'] as List<dynamic>?) ?? const [];
    final orders = <InstrumentOrder>[];
    for (final raw in rawOrders) {
      if (raw is! Map) continue;
      final o = Map<String, dynamic>.from(raw);
      final inst = o['instrument'] is Map
          ? Map<String, dynamic>.from(o['instrument'] as Map)
          : const <String, dynamic>{};
      if ((inst['type'] as String?)?.toUpperCase() == 'OPTION') continue;
      final orderId = (o['orderId'] as String?) ?? '';
      final sym = (inst['symbol'] as String?) ?? '';
      final qty = _parseDouble(o['quantity']);
      final order = InstrumentOrder(
        orderId,
        orderId,
        '$endpoint/userapigateway/trading/$accountId/orders/$orderId',
        accountId,
        '',
        '$endpoint/userapigateway/trading/$accountId/orders/$orderId',
        '$endpoint/userapigateway/marketdata/instruments/$sym',
        sym,
        0.0,
        _parseDouble(o['limitPrice']),
        0.0,
        (o['status'] as String?) ?? 'OPEN',
        null,
        (o['type'] as String?) ?? 'LIMIT',
        (o['side'] as String?) ?? 'BUY',
        'gtc',
        'immediate',
        _parseDouble(o['limitPrice']),
        null,
        qty,
        null,
        DateTime.now(),
        DateTime.now(),
        null,
      );
      orders.add(order);
      store.addOrUpdate(order);
    }
    return orders;
  }

  @override
  Future<List<OptionOrder>> getOptionOrders(
    BrokerageUser user,
    OptionOrderStore store,
    String chainId,
  ) async {
    final accountId = _resolveAccountId(user);
    final portfolioJson = await _authorizedRequest(
      user,
      'GET',
      '/userapigateway/trading/$accountId/portfolio/v2',
    );
    final rawOrders = (portfolioJson['orders'] as List<dynamic>?) ?? const [];
    final orders = <OptionOrder>[];
    for (final raw in rawOrders) {
      if (raw is! Map) continue;
      final o = Map<String, dynamic>.from(raw);
      final inst = o['instrument'] is Map
          ? Map<String, dynamic>.from(o['instrument'] as Map)
          : const <String, dynamic>{};
      if ((inst['type'] as String?)?.toUpperCase() != 'OPTION') continue;
      final orderId = (o['orderId'] as String?) ?? '';
      final osi = (inst['symbol'] as String?) ?? '';
      final parsed = _parseOsiSymbol(osi);
      final qty = _parseDouble(o['quantity']);
      final price = _parseDouble(o['limitPrice']);
      final order = OptionOrder(
        orderId,
        chainId.isNotEmpty ? chainId : (parsed?.underlying ?? osi),
        parsed?.underlying ?? osi,
        '$endpoint/userapigateway/trading/$accountId/orders/$orderId',
        0.0,
        'debit',
        const [],
        qty,
        price,
        0.0,
        price,
        0.0,
        qty,
        orderId,
        (o['status'] as String?) ?? 'OPEN',
        'gtc',
        'immediate',
        (o['type'] as String?) ?? 'LIMIT',
        null,
        null,
        null,
        null,
        DateTime.now(),
        DateTime.now(),
        account: accountId,
      );
      orders.add(order);
      store.addOrUpdate(order);
    }
    return orders;
  }

  @override
  Future<List<TaxLot>> getEquityTaxLots(
    BrokerageUser user,
    Account account,
    String symbol,
  ) async =>
      const [];

  // ---------------------------------------------------------------------------
  // Delegated / Unsupported IBrokerageService Methods
  // ---------------------------------------------------------------------------

  static ({String underlying, DateTime expiration, String type, double strike})?
      _parseOsiSymbol(String osi) {
    final match = RegExp(r'^([A-Z]+)(\d{6})([CP])(\d{8})$').firstMatch(osi);
    if (match == null) return null;
    final underlying = match.group(1)!;
    final yymmdd = match.group(2)!;
    final yy = int.parse(yymmdd.substring(0, 2)) + 2000;
    final mm = int.parse(yymmdd.substring(2, 4));
    final dd = int.parse(yymmdd.substring(4, 6));
    final type = match.group(3) == 'C' ? 'call' : 'put';
    final strike = int.parse(match.group(4)!) / 1000.0;
    return (
      underlying: underlying,
      expiration: DateTime(yy, mm, dd),
      type: type,
      strike: strike,
    );
  }

  @override
  Future<Instrument> getInstrument(
    BrokerageUser user,
    InstrumentStore store,
    String instrumentUrl,
  ) async {
    final symbol = instrumentUrl.split('/').where((s) => s.isNotEmpty).last;
    final inst = await getInstrumentBySymbol(user, store, symbol);
    if (inst != null) return inst;
    throw StateError('Instrument not found for $instrumentUrl');
  }

  @override
  Future<Instrument?> getInstrumentBySymbol(
    BrokerageUser user,
    InstrumentStore store,
    String symbol,
  ) async {
    final upper = symbol.toUpperCase();
    final inst = _buildInstrumentModel(
      upper,
      type: _instrumentTypeForSymbol(upper).toLowerCase(),
    );
    store.addOrUpdate(inst);
    return inst;
  }

  @override
  Future<List<Instrument>> getInstrumentsByIds(
    BrokerageUser user,
    InstrumentStore store,
    List<String> ids,
  ) async {
    final list = <Instrument>[];
    for (final id in ids) {
      final inst = await getInstrumentBySymbol(user, store, id);
      if (inst != null) list.add(inst);
    }
    return list;
  }

  @override
  Future<InstrumentHistoricals> getInstrumentHistoricals(
    BrokerageUser user,
    InstrumentHistoricalsStore store,
    String symbolOrInstrumentId, {
    bool includeInactive = true,
    Bounds chartBoundsFilter = Bounds.trading,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
    String? chartInterval,
  }) async {
    final symbol =
        symbolOrInstrumentId.split('/').where((s) => s.isNotEmpty).last;
    final parameters = PaperService.chartDataParameters(
      chartDateSpanFilter,
      chartInterval: chartInterval,
    );
    final span = convertChartSpanFilter(chartDateSpanFilter);
    final bounds = convertChartBoundsFilter(chartBoundsFilter);

    try {
      final publicHistoricals = await _fetchPublicHistoricBars(
        user,
        symbol,
        appInterval: parameters.appInterval,
        span: span,
        bounds: bounds,
        chartBoundsFilter: chartBoundsFilter,
        chartDateSpanFilter: chartDateSpanFilter,
        chartInterval: chartInterval,
      );
      if (publicHistoricals != null &&
          publicHistoricals.historicals.isNotEmpty) {
        store.addOrUpdate(publicHistoricals);
        return publicHistoricals;
      }
    } catch (e) {
      debugPrint('Error fetching Public.com historicdata for $symbol: $e');
    }

    final historicals = await _yahooService.getHistoricals(
      symbol,
      parameters.range,
      parameters.interval,
    );
    final result = InstrumentHistoricals(
      '',
      symbol,
      parameters.appInterval,
      span,
      bounds,
      null,
      null,
      historicals.isNotEmpty ? historicals.first.openPrice : null,
      historicals.isNotEmpty ? historicals.first.beginsAt : null,
      '',
      symbol,
      historicals,
    );
    store.addOrUpdate(result);
    return result;
  }

  Future<InstrumentHistoricals?> _fetchPublicHistoricBars(
    BrokerageUser user,
    String symbol, {
    String securityType = 'EQUITY',
    required String appInterval,
    required String span,
    required String bounds,
    required Bounds chartBoundsFilter,
    required ChartDateSpan chartDateSpanFilter,
    String? chartInterval,
  }) async {
    final period = switch (chartDateSpanFilter) {
      ChartDateSpan.hour || ChartDateSpan.day => 'DAY',
      ChartDateSpan.week => 'WEEK',
      ChartDateSpan.month || ChartDateSpan.rolling_30 => 'MONTH',
      ChartDateSpan.month_3 ||
      ChartDateSpan.rolling_60 ||
      ChartDateSpan.rolling_90 =>
        'QUARTER',
      ChartDateSpan.ytd || ChartDateSpan.year => 'YEAR',
      ChartDateSpan.year_2 ||
      ChartDateSpan.year_3 ||
      ChartDateSpan.year_5 =>
        'TEN_YEARS',
      ChartDateSpan.all => 'ALL',
    };

    final aggregation = switch (chartInterval) {
      '15second' => 'ONE_MINUTE',
      '5minute' => 'FIVE_MINUTES',
      '10minute' => 'FIFTEEN_MINUTES',
      'hour' => 'ONE_HOUR',
      'day' => 'ONE_DAY',
      'week' => 'ONE_WEEK',
      _ => switch (chartDateSpanFilter) {
          ChartDateSpan.hour || ChartDateSpan.day => 'FIVE_MINUTES',
          ChartDateSpan.week => 'THIRTY_MINUTES',
          ChartDateSpan.month || ChartDateSpan.rolling_30 => 'ONE_HOUR',
          ChartDateSpan.month_3 ||
          ChartDateSpan.rolling_60 ||
          ChartDateSpan.rolling_90 ||
          ChartDateSpan.ytd ||
          ChartDateSpan.year =>
            'ONE_DAY',
          ChartDateSpan.year_2 ||
          ChartDateSpan.year_3 ||
          ChartDateSpan.year_5 =>
            'ONE_WEEK',
          ChartDateSpan.all => 'ONE_MONTH',
        },
    };

    final tradingSessionToggle = switch (chartBoundsFilter) {
      Bounds.regular => 'REGULAR_HOURS',
      Bounds.t24_7 => 'ALL_SESSIONS',
      Bounds.trading => 'REGULAR_AND_EXTENDED_HOURS',
    };

    final path =
        '/userapigateway/historicdata/$securityType/${Uri.encodeComponent(symbol)}/$period'
        '?aggregation=$aggregation&tradingSessionToggle=$tradingSessionToggle';

    final decoded = await _authorizedRequest(user, 'GET', path);
    final bars = <InstrumentHistorical>[];

    void addBars(dynamic rawBars, String session) {
      if (rawBars is! List) return;
      for (final item in rawBars) {
        if (item is! Map) continue;
        final tsRaw = item['timestamp'] as String?;
        final beginsAt = tsRaw != null ? DateTime.tryParse(tsRaw) : null;
        final closeRaw = item['close'] ?? item['value'];
        final closePrice =
            closeRaw != null ? _parseDouble(closeRaw, double.nan) : double.nan;
        if (beginsAt == null || closePrice.isNaN) continue;
        final openPrice = item['open'] != null
            ? _parseDouble(item['open'], closePrice)
            : closePrice;
        final highPrice = item['high'] != null
            ? _parseDouble(item['high'], closePrice)
            : closePrice;
        final lowPrice = item['low'] != null
            ? _parseDouble(item['low'], closePrice)
            : closePrice;
        final vol =
            item['volume'] != null ? _parseDouble(item['volume']).round() : 0;
        bars.add(InstrumentHistorical(
          beginsAt,
          openPrice,
          closePrice,
          highPrice,
          lowPrice,
          vol,
          session,
          false,
        ));
      }
    }

    if (decoded['preMarket'] is Map) {
      addBars((decoded['preMarket'] as Map)['bars'], 'pre');
    }
    if (decoded['regularMarket'] is Map) {
      addBars((decoded['regularMarket'] as Map)['bars'], 'reg');
    }
    if (decoded['postMarket'] is Map) {
      addBars((decoded['postMarket'] as Map)['bars'], 'post');
    }
    if (decoded['overnight'] is Map) {
      addBars((decoded['overnight'] as Map)['bars'], 'overnight');
    }
    if (bars.isEmpty) {
      addBars(decoded['bars'] ?? decoded['candles'], 'reg');
    }

    bars.sort((a, b) => a.beginsAt!.compareTo(b.beginsAt!));
    if (bars.isEmpty) return null;

    final prevClose = decoded['previousClosePrice'] != null
        ? _parseDouble(decoded['previousClosePrice'], double.nan)
        : double.nan;

    return InstrumentHistoricals(
      '',
      symbol,
      appInterval,
      span,
      bounds,
      prevClose.isNaN ? null : prevClose,
      null,
      bars.first.openPrice,
      bars.first.beginsAt,
      '',
      symbol,
      bars,
    );
  }

  @override
  Future<Fundamentals> getFundamentals(
    BrokerageUser user,
    Instrument instrumentObj,
  ) async {
    final list = await _yahooService.getFundamentals([instrumentObj.symbol]);
    if (list.isNotEmpty) return list.first;
    throw StateError('No fundamentals found for ${instrumentObj.symbol}');
  }

  @override
  Future<List<Fundamentals>> getFundamentalsById(
    BrokerageUser user,
    List<String> instruments,
    InstrumentStore store,
  ) =>
      _yahooService.getFundamentals(instruments);

  @override
  Future<List<dynamic>> getNews(BrokerageUser user, String symbol) async =>
      <dynamic>[];

  @override
  Future<List<dynamic>> getEarnings(
    BrokerageUser user,
    String instrumentId,
  ) async =>
      <dynamic>[];

  @override
  Future<dynamic> search(BrokerageUser user, String query) =>
      _yahooService.search(query);

  @override
  Future<List<MidlandMoversItem>> getMovers(
    BrokerageUser user, {
    String direction = 'up',
  }) async {
    try {
      final movers = await _yahooService.getMovers(direction: direction);
      return movers.map((q) {
        final sym = q['symbol'] as String? ?? '';
        return MidlandMoversItem(
          sym,
          sym,
          DateTime.now(),
          (q['changePercent'] as num?)?.toDouble(),
          (q['price'] as num?)?.toDouble(),
          q['description'] as String? ?? '',
        );
      }).toList();
    } catch (e) {
      debugPrint('Error fetching Yahoo movers for PublicService: $e');
      return <MidlandMoversItem>[];
    }
  }

  Future<List<Instrument>> _screenerInstruments(
    BrokerageUser user,
    InstrumentStore store,
    String scrIds,
  ) async {
    try {
      final resp =
          await _yahooService.getStockScreener(scrIds: scrIds, count: 10);
      final records = resp['finance']?['result']?[0]?['records'] ?? const [];
      final symbols = <String>[];
      for (final r in records) {
        if (r is Map && r['ticker'] != null) {
          symbols.add(r['ticker'].toString().toUpperCase());
        }
      }
      if (symbols.isEmpty) return <Instrument>[];

      Map<String, Quote> quoteMap = {};
      try {
        final publicQuotes = await getQuoteByIds(user, QuoteStore(), symbols);
        quoteMap = {for (final q in publicQuotes) q.symbol.toUpperCase(): q};
      } catch (_) {
        final yahooQuotes = await _yahooService.getQuotesByIds(symbols);
        quoteMap = {for (final q in yahooQuotes) q.symbol.toUpperCase(): q};
      }

      final instruments = <Instrument>[];
      for (final symbol in symbols) {
        final inst = await getInstrumentBySymbol(user, store, symbol);
        if (inst != null) {
          inst.quoteObj = quoteMap[symbol];
          instruments.add(inst);
        }
      }
      return instruments;
    } catch (e) {
      debugPrint('Error fetching screener ($scrIds) for PublicService: $e');
      return <Instrument>[];
    }
  }

  @override
  Future<List<Instrument>> getTopMovers(
    BrokerageUser user,
    InstrumentStore store,
  ) =>
      _screenerInstruments(user, store, 'day_gainers');

  @override
  Future<List<Instrument>> getListMostPopular(
    BrokerageUser user,
    InstrumentStore store,
  ) =>
      _screenerInstruments(user, store, 'most_actives');

  @override
  Future<List<ForexHolding>> getNummusHoldings(
    BrokerageUser user,
    ForexHoldingStore store, {
    bool nonzero = true,
    DocumentReference? userDoc,
  }) async {
    final accountId = _resolveAccountId(user);
    final portfolioJson = await _fetchPortfolioV2(user, accountId);
    final rawPositions =
        (portfolioJson['positions'] as List<dynamic>?) ?? const [];
    final holdings = <ForexHolding>[];
    for (final raw in rawPositions) {
      if (raw is! Map) continue;
      final inst = (raw['instrument'] as Map?) ?? const {};
      final type = (inst['type'] as String? ?? '').toUpperCase();
      if (type != 'CRYPTO') continue;
      final qty = _parseDouble(raw['quantity']);
      if (nonzero && qty <= 0) continue;
      final symbol = (inst['symbol'] as String? ?? '').toUpperCase();
      final code = symbol.split('-').first;
      final name = inst['name'] as String? ?? code;
      final costBasisMap = raw['costBasis'] as Map?;
      final directCost = costBasisMap != null
          ? _parseDouble(costBasisMap['totalCost'] ?? costBasisMap['unitCost'])
          : 0.0;
      final holding = ForexHolding(
        symbol,
        symbol,
        code,
        name,
        qty,
        directCost,
        null,
        DateTime.now(),
      );
      final lastPrice = _parseDouble((raw['lastPrice'] as Map?)?['lastPrice']);
      if (lastPrice > 0) {
        holding.quoteObj = ForexQuote(
          lastPrice,
          lastPrice,
          lastPrice,
          null,
          null,
          null,
          symbol,
          symbol,
          null,
          DateTime.now(),
        );
      }
      store.addOrUpdate(holding);
      holdings.add(holding);
    }
    return holdings;
  }

  @override
  Future<List<ForexHolding>> refreshNummusHoldings(
    BrokerageUser user,
    ForexHoldingStore store,
  ) =>
      getNummusHoldings(user, store);

  @override
  Future<ForexQuote> getForexQuote(BrokerageUser user, String id) async {
    final quotes = await getForexQuoteByIds(user, [id]);
    if (quotes.isNotEmpty) return quotes.first;
    throw StateError('No Public.com crypto quote returned for $id');
  }

  @override
  Future<List<ForexQuote>> getForexQuoteByIds(
    BrokerageUser user,
    List<String> ids,
  ) async {
    if (ids.isEmpty) return <ForexQuote>[];
    final accountId = _resolveAccountId(user);
    final instruments = ids
        .map((id) => {
              'symbol': id.trim().toUpperCase(),
              'type': 'CRYPTO',
            })
        .toList();
    final data = await _authorizedRequest(
      user,
      'POST',
      '/userapigateway/marketdata/$accountId/quotes',
      body: {'instruments': instruments},
    );
    final rawQuotes = (data['quotes'] as List<dynamic>?) ?? const [];
    return rawQuotes.map((raw) {
      final q = raw as Map<String, dynamic>;
      final inst = (q['instrument'] as Map?) ?? const {};
      final sym = (inst['symbol'] as String? ?? q['symbol'] as String? ?? '')
          .toUpperCase();
      final last = _parseDouble(q['last']);
      final bid = _parseDouble(q['bid'], last);
      final ask = _parseDouble(q['ask'], last);
      return ForexQuote(
        ask,
        bid,
        last > 0 ? last : (bid + ask) / 2,
        null,
        null,
        null,
        sym,
        sym,
        _parseDouble(q['volume']),
        DateTime.tryParse(q['lastTimestamp'] as String? ?? ''),
      );
    }).toList();
  }

  @override
  Future<List<OptionInstrument>> getOptionInstrumentByIds(
    BrokerageUser user,
    List<String> ids,
  ) async {
    final normalizedIds = ids
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    if (normalizedIds.isEmpty) return const [];

    final instruments = <OptionInstrument>[];
    for (final osi in normalizedIds) {
      final parsed = _parseOsiSymbol(osi);
      if (parsed == null) continue;
      instruments.add(
        OptionInstrument(
          parsed.underlying,
          parsed.underlying,
          DateTime.now(),
          parsed.expiration,
          osi,
          null,
          const MinTicks(0.01, 0.05, 3.0),
          'tradable',
          'active',
          parsed.strike,
          'tradable',
          parsed.type,
          DateTime.now(),
          '$endpoint/userapigateway/marketdata/options/$osi',
          null,
          'long_${parsed.type}',
          'short_${parsed.type}',
        ),
      );
    }

    if (instruments.isNotEmpty) {
      final osis = instruments.map((i) => i.id).toList();
      final marketDataList = await getOptionMarketDataByIds(user, osis);
      final bySymbol = {for (final md in marketDataList) md.occSymbol: md};
      for (final inst in instruments) {
        inst.optionMarketData = bySymbol[inst.id];
      }
    }
    return instruments;
  }

  @override
  Future<List<OptionAggregatePosition>> refreshOptionMarketData(
    BrokerageUser user,
    OptionPositionStore optionPositionStore,
    OptionInstrumentStore optionInstrumentStore,
  ) async {
    if (optionPositionStore.items.isEmpty) return optionPositionStore.items;

    final osiToPositions = <String, List<OptionAggregatePosition>>{};
    for (final position in optionPositionStore.items) {
      var inst = position.optionInstrument;
      if (inst == null && optionInstrumentStore.items.isNotEmpty) {
        inst = optionInstrumentStore.items.firstWhereOrNull(
          (item) => item.id == position.id || item.id == position.chain,
        );
        if (inst != null) {
          position.optionInstrument = inst;
        }
      }
      if (inst == null) {
        final candidate = _parseOsiSymbol(position.chain) != null
            ? position.chain
            : (_parseOsiSymbol(position.id) != null ? position.id : '');
        final parsed = candidate.isNotEmpty ? _parseOsiSymbol(candidate) : null;
        if (parsed != null) {
          inst = OptionInstrument(
            parsed.underlying,
            parsed.underlying,
            DateTime.now(),
            parsed.expiration,
            candidate,
            null,
            const MinTicks(0.01, 0.05, 3.0),
            'tradable',
            'active',
            parsed.strike,
            'tradable',
            parsed.type,
            DateTime.now(),
            '$endpoint/userapigateway/marketdata/options/$candidate',
            null,
            'long_${parsed.type}',
            'short_${parsed.type}',
          );
          position.optionInstrument = inst;
        }
      }
      final osi = inst?.id ??
          (_parseOsiSymbol(position.chain) != null
              ? position.chain
              : position.id);
      if (osi.isNotEmpty) {
        osiToPositions.putIfAbsent(osi, () => []).add(position);
      }
    }

    if (osiToPositions.isEmpty) return optionPositionStore.items;

    final mdList =
        await getOptionMarketDataByIds(user, osiToPositions.keys.toList());
    final bySymbol = {for (final md in mdList) md.occSymbol: md};

    for (final entry in osiToPositions.entries) {
      final md = bySymbol[entry.key];
      if (md == null) continue;
      for (final position in entry.value) {
        final inst = position.optionInstrument;
        if (inst != null) {
          inst.optionMarketData = md;
          optionInstrumentStore.addOrUpdate(inst);
        }
        optionPositionStore.update(position);
      }
    }

    return optionPositionStore.items;
  }

  @override
  Future<List<OptionEvent>> getOptionEventsByInstrumentUrl(
    BrokerageUser user,
    String instrumentUrl,
  ) async =>
      const [];

  @override
  Stream<List<OptionEvent>> streamOptionEvents(
    BrokerageUser user,
    OptionEventStore store, {
    int pageSize = 20,
    DocumentReference? userDoc,
  }) =>
      Stream.value(<OptionEvent>[]);

  static String _monthAbbrev(int month) {
    const names = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    return names[(month - 1).clamp(0, 11)];
  }

  SchwabStrategyLeg _toStrategyLeg(
    OptionInstrument opt, {
    required bool isIndex,
    required double? underlyingPrice,
  }) {
    final md = opt.optionMarketData;
    final exp = opt.expirationDate;
    final dte = exp?.difference(DateTime.now()).inDays;
    final strike = opt.strikePrice ?? 0.0;
    final isCall = opt.type.toLowerCase() == 'call';
    final itm = underlyingPrice != null &&
        ((isCall && strike < underlyingPrice) ||
            (!isCall && strike > underlyingPrice));
    return SchwabStrategyLeg(
      symbol: opt.id,
      putCall: isCall ? 'CALL' : 'PUT',
      description:
          '${opt.chainSymbol} ${strike.toStringAsFixed(2)} ${opt.type.toUpperCase()}',
      bid: md?.bidPrice,
      ask: md?.askPrice,
      mark: md?.adjustedMarkPrice ?? md?.markPrice,
      last: md?.lastTradePrice,
      bidSize: md?.bidSize,
      askSize: md?.askSize,
      totalVolume: md?.volume,
      openInterest: md?.openInterest,
      volatility: md?.impliedVolatility,
      delta: md?.delta,
      gamma: md?.gamma,
      theta: md?.theta,
      vega: md?.vega,
      rho: md?.rho,
      strikePrice: opt.strikePrice,
      expirationDate: exp,
      daysToExpiration: dte,
      multiplier: 100.0,
      isIndexOption: isIndex,
      inTheMoney: itm,
    );
  }

  @override
  Future<SchwabStrategyChain> getStrategyOptionChain(
    BrokerageUser user,
    String symbol, {
    String strategy = 'SINGLE',
    String contractType = 'ALL',
    double? strike,
    double? interval,
    int? strikeCount,
    String? range,
    DateTime? fromDate,
    DateTime? toDate,
    double? volatility,
    double? underlyingPrice,
    double? interestRate,
    int? daysToExpiration,
    String? expMonth,
    String? optionType,
    String? entitlement,
    bool includeUnderlyingQuote = true,
  }) async {
    final upperSymbol = symbol.toUpperCase();
    final isIndex = indexOptionSymbols.contains(upperSymbol);
    final normalizedStrategy = strategy.trim().toUpperCase();
    final normalizedContractType = contractType.trim().toUpperCase();

    SchwabStrategyUnderlying? underlyingModel;
    double? spotPrice = underlyingPrice;
    if (includeUnderlyingQuote) {
      try {
        final quote = await getQuote(user, QuoteStore(), upperSymbol);
        spotPrice ??= quote.lastTradePrice;
        underlyingModel = SchwabStrategyUnderlying(
          symbol: quote.symbol,
          bid: quote.bidPrice,
          ask: quote.askPrice,
          last: quote.lastTradePrice,
          mark: quote.lastTradePrice,
          close: quote.previousClose,
          bidSize: quote.bidSize,
          askSize: quote.askSize,
          quoteTime: quote.updatedAt,
        );
      } catch (e) {
        debugPrint(
            'PublicService.getStrategyOptionChain quote lookup failed for $upperSymbol: $e');
      }
    }

    final chain = await getOptionChains(user, upperSymbol);
    var expirations = chain.expirationDates.toList();
    if (fromDate != null) {
      expirations = expirations.where((d) => !d.isBefore(fromDate)).toList();
    }
    if (toDate != null) {
      expirations = expirations.where((d) => !d.isAfter(toDate)).toList();
    }
    if (daysToExpiration != null && daysToExpiration >= 0) {
      final now = DateTime.now();
      expirations = expirations
          .where((d) => d.difference(now).inDays <= daysToExpiration)
          .toList();
    }
    if (expMonth != null && expMonth.trim().isNotEmpty) {
      final targetMonth = expMonth.trim().toUpperCase();
      if (targetMonth != 'ALL') {
        expirations = expirations
            .where((d) => _monthAbbrev(d.month) == targetMonth.substring(0, 3))
            .toList();
      }
    }
    // Bound requests to keep API calls predictable when caller omits date range
    if (fromDate == null && toDate == null && expirations.length > 4) {
      expirations = expirations.take(4).toList();
    }

    final inst = _buildInstrumentModel(
      upperSymbol,
      type: _instrumentTypeForSymbol(upperSymbol).toLowerCase(),
    );
    final optStore = OptionInstrumentStore();
    final filterType = switch (normalizedContractType) {
      'CALL' => 'call',
      'PUT' => 'put',
      _ => null,
    };

    final monthlyStrategies = <SchwabMonthlyStrategy>[];
    final now = DateTime.now();

    for (final expDate in expirations) {
      final expStr = expDate.toIso8601String().split('T').first;
      final contracts = await streamOptionInstruments(
        user,
        optStore,
        inst,
        expStr,
        filterType,
        includeMarketData: true,
      ).first;

      var filtered = contracts.where((c) => c.strikePrice != null).toList();
      if (strike != null) {
        filtered = filtered
            .where((c) => (c.strikePrice! - strike).abs() < 0.001)
            .toList();
      }
      if (strikeCount != null && strikeCount > 0 && spotPrice != null) {
        final targetSpot = spotPrice;
        filtered.sort((a, b) => (a.strikePrice! - targetSpot)
            .abs()
            .compareTo((b.strikePrice! - targetSpot).abs()));
        final selectedStrikes = filtered
            .map((c) => c.strikePrice!)
            .toSet()
            .take(strikeCount)
            .toSet();
        filtered = filtered
            .where((c) => selectedStrikes.contains(c.strikePrice))
            .toList();
      }

      filtered.sort((a, b) => a.strikePrice!.compareTo(b.strikePrice!));
      final calls =
          filtered.where((c) => c.type.toLowerCase() == 'call').toList();
      final puts =
          filtered.where((c) => c.type.toLowerCase() == 'put').toList();

      final packages = <SchwabStrategyPackage>[];
      SchwabStrategyPackage pairPackage(
        OptionInstrument primary,
        OptionInstrument secondary,
        String label,
      ) {
        final pLeg = _toStrategyLeg(
          primary,
          isIndex: isIndex,
          underlyingPrice: spotPrice,
        );
        final sLeg = _toStrategyLeg(
          secondary,
          isIndex: isIndex,
          underlyingPrice: spotPrice,
        );
        final bid = (pLeg.bid ?? 0.0) - (sLeg.ask ?? 0.0);
        final ask = (pLeg.ask ?? 0.0) - (sLeg.bid ?? 0.0);
        final mark = (pLeg.mark ?? 0.0) - (sLeg.mark ?? 0.0);
        return SchwabStrategyPackage(
          strategyStrike: label,
          strategyBid: bid,
          strategyAsk: ask,
          strategyMark: mark,
          bid: bid,
          ask: ask,
          mark: mark,
          delta: (pLeg.delta ?? 0.0) - (sLeg.delta ?? 0.0),
          gamma: (pLeg.gamma ?? 0.0) - (sLeg.gamma ?? 0.0),
          theta: (pLeg.theta ?? 0.0) - (sLeg.theta ?? 0.0),
          vega: (pLeg.vega ?? 0.0) - (sLeg.vega ?? 0.0),
          rho: (pLeg.rho ?? 0.0) - (sLeg.rho ?? 0.0),
          primaryLeg: pLeg,
          secondaryLeg: sLeg,
        );
      }

      if (normalizedStrategy == 'VERTICAL') {
        for (final sideList in [calls, puts]) {
          for (var i = 0; i < sideList.length - 1; i++) {
            final longLeg = sideList[i];
            OptionInstrument? shortLeg;
            if (interval != null && interval > 0) {
              shortLeg = sideList.skip(i + 1).firstWhereOrNull(
                    (c) =>
                        ((c.strikePrice! - longLeg.strikePrice!) - interval)
                            .abs() <
                        0.01,
                  );
            } else {
              shortLeg = sideList[i + 1];
            }
            if (shortLeg != null) {
              packages.add(pairPackage(
                longLeg,
                shortLeg,
                '${longLeg.strikePrice!.toStringAsFixed(2)}/${shortLeg.strikePrice!.toStringAsFixed(2)}',
              ));
            }
          }
        }
      } else if (normalizedStrategy == 'STRADDLE') {
        final putByStrike = {for (final p in puts) p.strikePrice!: p};
        for (final c in calls) {
          final p = putByStrike[c.strikePrice];
          if (p == null) continue;
          final cLeg = _toStrategyLeg(
            c,
            isIndex: isIndex,
            underlyingPrice: spotPrice,
          );
          final pLeg = _toStrategyLeg(
            p,
            isIndex: isIndex,
            underlyingPrice: spotPrice,
          );
          final bid = (cLeg.bid ?? 0.0) + (pLeg.bid ?? 0.0);
          final ask = (cLeg.ask ?? 0.0) + (pLeg.ask ?? 0.0);
          final mark = (cLeg.mark ?? 0.0) + (pLeg.mark ?? 0.0);
          packages.add(SchwabStrategyPackage(
            strategyStrike: c.strikePrice!.toStringAsFixed(2),
            strategyBid: bid,
            strategyAsk: ask,
            strategyMark: mark,
            bid: bid,
            ask: ask,
            mark: mark,
            delta: (cLeg.delta ?? 0.0) + (pLeg.delta ?? 0.0),
            gamma: (cLeg.gamma ?? 0.0) + (pLeg.gamma ?? 0.0),
            theta: (cLeg.theta ?? 0.0) + (pLeg.theta ?? 0.0),
            vega: (cLeg.vega ?? 0.0) + (pLeg.vega ?? 0.0),
            rho: (cLeg.rho ?? 0.0) + (pLeg.rho ?? 0.0),
            primaryLeg: cLeg,
            secondaryLeg: pLeg,
          ));
        }
      } else {
        for (final opt in filtered) {
          final leg = _toStrategyLeg(
            opt,
            isIndex: isIndex,
            underlyingPrice: spotPrice,
          );
          packages.add(SchwabStrategyPackage(
            strategyStrike: opt.strikePrice?.toStringAsFixed(2),
            strategyBid: leg.bid,
            strategyAsk: leg.ask,
            strategyMark: leg.mark,
            bid: leg.bid,
            ask: leg.ask,
            mark: leg.mark,
            delta: leg.delta,
            gamma: leg.gamma,
            theta: leg.theta,
            vega: leg.vega,
            rho: leg.rho,
            primaryLeg: leg,
          ));
        }
      }

      if (packages.isNotEmpty) {
        monthlyStrategies.add(SchwabMonthlyStrategy(
          month: _monthAbbrev(expDate.month),
          year: expDate.year,
          day: expDate.day,
          daysToExpiration: expDate.difference(now).inDays,
          packages: packages,
        ));
      }
    }

    return SchwabStrategyChain(
      symbol: upperSymbol,
      status: 'SUCCESS',
      strategy: normalizedStrategy,
      strategyType: SchwabStrategyType.fromString(normalizedStrategy),
      interval: interval,
      isIndex: isIndex,
      interestRate: interestRate,
      underlyingPrice: spotPrice,
      volatility: volatility,
      daysToExpiration: daysToExpiration?.toDouble(),
      underlying: underlyingModel,
      monthlyStrategies: monthlyStrategies,
    );
  }

  @override
  Future<PortfolioHistoricals> getPortfolioHistoricals(
    BrokerageUser user,
    PortfolioHistoricalsStore store,
    String account,
    Bounds chartBoundsFilter,
    ChartDateSpan chartDateSpanFilter,
  ) async {
    final accountId = account.isNotEmpty ? account : _resolveAccountId(user);
    final portfolioJson = await _fetchPortfolioV2(user, accountId);
    final bpMap = (portfolioJson['buyingPower'] as Map?) ?? const {};
    final cashBalance = _parseDouble(bpMap['cashOnlyBuyingPower']);
    final equityList = (portfolioJson['equity'] as List<dynamic>?) ?? const [];
    double totalEquity = cashBalance;
    if (equityList.isNotEmpty) {
      double summed = 0.0;
      for (final eq in equityList) {
        summed += _parseDouble((eq as Map?)?['value']);
      }
      if (summed > 0) totalEquity = summed;
    }

    final rawPositions =
        (portfolioJson['positions'] as List<dynamic>?) ?? const [];
    final equityHoldings = <String, double>{};
    final optionHoldings = <String, double>{};
    for (final pos in rawPositions) {
      if (pos is! Map) continue;
      final inst = (pos['instrument'] as Map?) ?? const {};
      final type = (inst['type'] as String? ?? 'EQUITY').toUpperCase();
      final symbol = inst['symbol'] as String? ?? '';
      final qty = _parseDouble(pos['quantity']);
      if (symbol.isEmpty || qty == 0) continue;
      if (type == 'EQUITY' || type == 'ETF') {
        equityHoldings[symbol] = (equityHoldings[symbol] ?? 0.0) + qty;
      } else if (type == 'OPTION' ||
          type == 'OPTIONS' ||
          type == 'EQUITY_OPTION' ||
          type == 'INDEX_OPTION') {
        optionHoldings[symbol] = (optionHoldings[symbol] ?? 0.0) + qty;
      }
    }

    final span = convertChartSpanFilter(chartDateSpanFilter);
    final bounds = convertChartBoundsFilter(chartBoundsFilter);
    final parameters = PaperService.chartDataParameters(chartDateSpanFilter);
    final equityHistoricals = <EquityHistorical>[];

    if (equityHoldings.isNotEmpty || optionHoldings.isNotEmpty) {
      final histStore = InstrumentHistoricalsStore();
      final optHistStore = OptionHistoricalsStore();
      final seriesBySymbol = <String, List<InstrumentHistorical>>{};
      final multiplierBySymbol = <String, double>{};
      for (final entry in equityHoldings.entries.take(15)) {
        try {
          final ih = await getInstrumentHistoricals(
            user,
            histStore,
            entry.key,
            chartBoundsFilter: chartBoundsFilter,
            chartDateSpanFilter: chartDateSpanFilter,
          );
          if (ih.historicals.isNotEmpty) {
            seriesBySymbol[entry.key] = ih.historicals;
            multiplierBySymbol[entry.key] = entry.value;
          }
        } catch (e) {
          debugPrint('Error fetching Public portfolio leg ${entry.key}: $e');
        }
      }
      for (final entry in optionHoldings.entries.take(15)) {
        try {
          final oh = await getOptionHistoricals(
            user,
            optHistStore,
            [entry.key],
            chartBoundsFilter: chartBoundsFilter,
            chartDateSpanFilter: chartDateSpanFilter,
          );
          if (oh.historicals.isNotEmpty) {
            seriesBySymbol[entry.key] = oh.historicals;
            multiplierBySymbol[entry.key] = entry.value * 100.0;
          }
        } catch (e) {
          debugPrint(
              'Error fetching Public portfolio option leg ${entry.key}: $e');
        }
      }

      if (seriesBySymbol.isNotEmpty) {
        final primary = seriesBySymbol.values.reduce(
          (a, b) => a.length >= b.length ? a : b,
        );
        final barEndOffset = switch (chartDateSpanFilter) {
          ChartDateSpan.day => const Duration(minutes: 5),
          ChartDateSpan.hour => const Duration(minutes: 5),
          _ => Duration.zero,
        };
        for (int i = 0; i < primary.length; i++) {
          final rawTs = primary[i].beginsAt;
          if (rawTs == null) continue;
          final ts = rawTs.add(barEndOffset);
          double positionsVal = 0.0;
          for (final entry in multiplierBySymbol.entries) {
            final bars = seriesBySymbol[entry.key];
            if (bars == null || bars.isEmpty) continue;
            final idx = i < bars.length ? i : bars.length - 1;
            final price = bars[idx].closePrice ?? bars[idx].openPrice ?? 0.0;
            positionsVal += price * entry.value;
          }
          final pointEquity = cashBalance + positionsVal;
          equityHistoricals.add(EquityHistorical(
            pointEquity,
            pointEquity,
            pointEquity,
            pointEquity,
            positionsVal,
            positionsVal,
            ts,
            0.0,
            primary[i].session ?? 'reg',
          ));
        }
        // Anchor final point to live portfolio/v2 equity so chart matches
        // the account balance (avoids last 5-min bar close vs. mark drift).
        if (equityHistoricals.isNotEmpty && totalEquity > 0) {
          final last = equityHistoricals.last;
          final livePositionsVal = totalEquity - cashBalance;
          equityHistoricals[equityHistoricals.length - 1] = EquityHistorical(
            totalEquity,
            totalEquity,
            totalEquity,
            totalEquity,
            livePositionsVal,
            livePositionsVal,
            last.beginsAt,
            last.netReturn,
            last.session,
          );
        }
      }
    }

    final now = DateTime.now();
    if (equityHistoricals.isEmpty) {
      final startTime = switch (chartDateSpanFilter) {
        ChartDateSpan.hour => now.subtract(const Duration(hours: 1)),
        ChartDateSpan.day => DateTime(now.year, now.month, now.day, 9, 30),
        ChartDateSpan.week => now.subtract(const Duration(days: 7)),
        ChartDateSpan.month ||
        ChartDateSpan.rolling_30 =>
          now.subtract(const Duration(days: 30)),
        ChartDateSpan.month_3 ||
        ChartDateSpan.rolling_60 ||
        ChartDateSpan.rolling_90 =>
          now.subtract(const Duration(days: 90)),
        ChartDateSpan.ytd => DateTime(now.year, 1, 1),
        ChartDateSpan.year => now.subtract(const Duration(days: 365)),
        ChartDateSpan.year_2 => now.subtract(const Duration(days: 730)),
        ChartDateSpan.year_3 => now.subtract(const Duration(days: 1095)),
        ChartDateSpan.year_5 ||
        ChartDateSpan.all =>
          now.subtract(const Duration(days: 1825)),
      };
      equityHistoricals.add(EquityHistorical(
        totalEquity,
        totalEquity,
        totalEquity,
        totalEquity,
        totalEquity - cashBalance,
        totalEquity - cashBalance,
        startTime,
        0.0,
        'reg',
      ));
      equityHistoricals.add(EquityHistorical(
        totalEquity,
        totalEquity,
        totalEquity,
        totalEquity,
        totalEquity - cashBalance,
        totalEquity - cashBalance,
        now,
        0.0,
        'reg',
      ));
    }

    final firstPoint = equityHistoricals.first;
    final openEquity =
        firstPoint.adjustedOpenEquity ?? firstPoint.openEquity ?? totalEquity;
    final historicals = PortfolioHistoricals(
      openEquity,
      openEquity,
      openEquity,
      openEquity,
      null,
      parameters.appInterval,
      span,
      bounds,
      totalEquity - openEquity,
      equityHistoricals,
      false,
    );
    store.add(historicals);
    return historicals;
  }

  @override
  Future<PortfolioHistoricals> getPortfolioPerformance(
    BrokerageUser user,
    PortfolioHistoricalsStore store,
    String account, {
    Bounds chartBoundsFilter = Bounds.t24_7,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
  }) =>
      getPortfolioHistoricals(
        user,
        store,
        account,
        chartBoundsFilter,
        chartDateSpanFilter,
      );

  @override
  Future<OptionHistoricals> getOptionHistoricals(
    BrokerageUser user,
    OptionHistoricalsStore store,
    List<String> ids, {
    Bounds chartBoundsFilter = Bounds.regular,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
  }) async {
    final span = convertChartSpanFilter(chartDateSpanFilter);
    final bounds = convertChartBoundsFilter(chartBoundsFilter);
    final parameters = PaperService.chartDataParameters(chartDateSpanFilter);
    if (ids.isNotEmpty) {
      try {
        final ih = await _fetchPublicHistoricBars(
          user,
          ids.first,
          securityType: 'OPTION',
          appInterval: parameters.appInterval,
          span: span,
          bounds: bounds,
          chartBoundsFilter: chartBoundsFilter,
          chartDateSpanFilter: chartDateSpanFilter,
        );
        if (ih != null && ih.historicals.isNotEmpty) {
          final result = OptionHistoricals(
            bounds,
            parameters.appInterval,
            span,
            const [],
            ih.previousClosePrice,
            ih.previousCloseTime,
            ih.openPrice,
            ih.openTime,
            ih.historicals,
          );
          store.add(result);
          return result;
        }
      } catch (e) {
        debugPrint('Error fetching Public.com option historicals: $e');
      }
    }
    return OptionHistoricals(
      bounds,
      parameters.appInterval,
      span,
      const [],
      null,
      null,
      null,
      null,
      <InstrumentHistorical>[],
    );
  }

  @override
  Future<ForexHistoricals> getForexHistoricals(
    BrokerageUser user,
    String id, {
    Bounds chartBoundsFilter = Bounds.t24_7,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
  }) async {
    final span = convertChartSpanFilter(chartDateSpanFilter);
    final bounds = convertChartBoundsFilter(chartBoundsFilter);
    final parameters = PaperService.chartDataParameters(chartDateSpanFilter);
    try {
      final ih = await _fetchPublicHistoricBars(
        user,
        id,
        securityType: 'CRYPTO',
        appInterval: parameters.appInterval,
        span: span,
        bounds: bounds,
        chartBoundsFilter: chartBoundsFilter,
        chartDateSpanFilter: chartDateSpanFilter,
      );
      if (ih != null && ih.historicals.isNotEmpty) {
        return ForexHistoricals(
          bounds,
          parameters.appInterval,
          span,
          id,
          id,
          ih.previousClosePrice,
          ih.previousCloseTime,
          ih.openPrice,
          ih.openTime,
          ih.historicals,
        );
      }
    } catch (e) {
      debugPrint('Error fetching Public.com crypto historicals: $e');
    }
    return _yahooService.getForexHistoricals(
      id,
      chartBoundsFilter: chartBoundsFilter,
      chartDateSpanFilter: chartDateSpanFilter,
    );
  }

  @override
  Future<FutureHistoricals?> getFuturesHistoricals(
    BrokerageUser user,
    String id, {
    Bounds chartBoundsFilter = Bounds.regular,
    ChartDateSpan chartDateSpanFilter = ChartDateSpan.day,
  }) async =>
      null;

  Future<List<Map<String, dynamic>>> _fetchAccountHistory(
    BrokerageUser user,
  ) async {
    try {
      final accountId = _resolveAccountId(user);
      final decoded = await _authorizedRequest(
        user,
        'GET',
        '/userapigateway/trading/$accountId/history',
      );
      final raw = decoded['transactions'] ??
          decoded['history'] ??
          decoded['items'] ??
          const [];
      if (raw is! List) return <Map<String, dynamic>>[];
      return raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (e) {
      debugPrint('Error fetching Public.com account history: $e');
      return <Map<String, dynamic>>[];
    }
  }

  @override
  Stream<List<dynamic>> streamDividends(
    BrokerageUser user,
    InstrumentStore instrumentStore, {
    DocumentReference? userDoc,
  }) async* {
    yield await getDividends(user, DividendStore(), instrumentStore);
  }

  @override
  Future<List<dynamic>> getDividends(
    BrokerageUser user,
    DividendStore dividendStore,
    InstrumentStore instrumentStore, {
    String? instrumentId,
  }) async {
    final history = await _fetchAccountHistory(user);
    final dividends = <dynamic>[];
    for (final tx in history) {
      final typeStr =
          '${tx['type'] ?? ''} ${tx['subType'] ?? ''} ${tx['description'] ?? ''}'
              .toUpperCase();
      if (!typeStr.contains('DIVIDEND')) continue;
      final symbol = (tx['symbol'] as String?) ??
          ((tx['instrument'] as Map?)?['symbol'] as String?) ??
          '';
      if (instrumentId != null &&
          instrumentId.isNotEmpty &&
          symbol.isNotEmpty &&
          symbol.toUpperCase() != instrumentId.toUpperCase()) {
        continue;
      }
      final dateStr = (tx['timestamp'] as String?) ??
          (tx['settledAt'] as String?) ??
          (tx['createdAt'] as String?) ??
          DateTime.now().toIso8601String();
      final amount = _parseDouble(tx['netAmount'] ?? tx['amount']);
      dividends.add({
        'id': tx['id']?.toString() ?? _uuid.v4(),
        'payable_date': dateStr,
        'record_date': dateStr,
        'amount': amount.toStringAsFixed(2),
        'rate': _parseDouble(tx['rate']).toString(),
        'position': _parseDouble(tx['quantity']).toString(),
        'withholding': _parseDouble(tx['withholding']).toStringAsFixed(2),
        'state': (tx['state'] as String? ?? 'paid').toLowerCase(),
        'instrument': symbol,
        'symbol': symbol,
        'url': '',
      });
    }
    return dividends;
  }

  @override
  Stream<List<dynamic>> streamInterests(
    BrokerageUser user,
    InstrumentStore instrumentStore, {
    DocumentReference? userDoc,
  }) async* {
    yield await getInterests(user, InterestStore());
  }

  @override
  Future<List<dynamic>> getInterests(
    BrokerageUser user,
    InterestStore dividendStore, {
    String? instrumentId,
  }) async {
    final history = await _fetchAccountHistory(user);
    final interests = <dynamic>[];
    for (final tx in history) {
      final typeStr =
          '${tx['type'] ?? ''} ${tx['subType'] ?? ''} ${tx['description'] ?? ''}'
              .toUpperCase();
      if (!typeStr.contains('INTEREST')) continue;
      final dateStr = (tx['timestamp'] as String?) ??
          (tx['settledAt'] as String?) ??
          (tx['createdAt'] as String?) ??
          DateTime.now().toIso8601String();
      final amount = _parseDouble(tx['netAmount'] ?? tx['amount']);
      interests.add({
        'id': tx['id']?.toString() ?? _uuid.v4(),
        'pay_date': dateStr,
        'amount': {'amount': amount.toStringAsFixed(2), 'currency_code': 'USD'},
        'rate': _parseDouble(tx['rate']).toString(),
        'state': (tx['state'] as String? ?? 'paid').toLowerCase(),
        'description': tx['description'] ?? 'Interest',
      });
    }
    return interests;
  }

  @override
  Future<dynamic> getRatings(BrokerageUser user, String instrumentId) async =>
      null;

  @override
  Future<dynamic> getRatingsOverview(
    BrokerageUser user,
    String instrumentId,
  ) async =>
      null;

  @override
  Future<List<dynamic>> getSimilar(
    BrokerageUser user,
    String instrumentId,
  ) async =>
      <dynamic>[];

  @override
  Future<List<dynamic>> getSplits(
    BrokerageUser user,
    Instrument instrumentObj,
  ) async =>
      <dynamic>[];

  CollectionReference<Map<String, dynamic>>? _watchlistCollection() {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || uid.isEmpty) return null;
      return FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('public_watchlists');
    } catch (_) {
      return null;
    }
  }

  Watchlist _watchlistFromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc, {
    InstrumentStore? instrumentStore,
    QuoteStore? quoteStore,
  }) {
    final data = doc.data() ?? const <String, dynamic>{};
    final createdRaw = data['createdAt'];
    final updatedRaw = data['updatedAt'];
    final wl = Watchlist(
      doc.id,
      data['displayName'] as String? ?? doc.id,
      data['ownerType'] as String? ?? 'custom',
      data['iconEmoji'] as String?,
      null,
      createdRaw is Timestamp ? createdRaw.toDate() : null,
      updatedRaw is Timestamp ? updatedRaw.toDate() : null,
    );
    final rawSymbols = (data['symbols'] as List<dynamic>?) ?? const [];
    wl.items = rawSymbols.map((s) {
      final sym = s.toString().toUpperCase();
      final item = WatchlistItem(
        sym,
        'instrument',
        sym,
        sym,
        wl.createdAt,
        doc.id,
        '',
        name: sym,
      );
      if (instrumentStore != null) {
        final inst = instrumentStore.items.firstWhereOrNull(
          (e) => e.symbol.toUpperCase() == sym,
        );
        if (inst != null) item.instrumentObj = inst;
      }
      return item;
    }).toList();
    return wl;
  }

  @override
  Stream<List<Watchlist>> streamLists(
    BrokerageUser user,
    InstrumentStore instrumentStore,
    QuoteStore quoteStore,
  ) {
    final col = _watchlistCollection();
    if (col == null) return Stream.value(<Watchlist>[]);
    return col.snapshots().map((snap) => snap.docs
        .map((doc) => _watchlistFromDoc(
              doc,
              instrumentStore: instrumentStore,
              quoteStore: quoteStore,
            ))
        .toList());
  }

  @override
  Future<List<dynamic>> getLists(
    BrokerageUser user,
    String instrumentId,
  ) async {
    final all = await getAllLists(user);
    final target = instrumentId.toUpperCase();
    return all
        .where((wl) => wl.items.any((i) =>
            i.objectId.toUpperCase() == target ||
            i.instrument.toUpperCase() == target))
        .toList();
  }

  @override
  Stream<Watchlist> streamList(
    BrokerageUser user,
    InstrumentStore instrumentStore,
    QuoteStore quoteStore,
    String key, {
    String ownerType = 'custom',
  }) {
    final col = _watchlistCollection();
    if (col == null) return const Stream.empty();
    return col
        .doc(key)
        .snapshots()
        .where((d) => d.exists)
        .map((doc) => _watchlistFromDoc(
              doc,
              instrumentStore: instrumentStore,
              quoteStore: quoteStore,
            ));
  }

  @override
  Future<Watchlist> getList(
    String key,
    BrokerageUser user, {
    String ownerType = 'custom',
  }) async {
    final col = _watchlistCollection();
    if (col == null) {
      return Watchlist(key, key, ownerType, null, null, null, null);
    }
    final doc = await col.doc(key).get();
    if (!doc.exists) {
      return Watchlist(key, key, ownerType, null, null, null, null);
    }
    return _watchlistFromDoc(doc);
  }

  @override
  Future<List<Watchlist>> getAllLists(BrokerageUser user) async {
    final col = _watchlistCollection();
    if (col == null) return <Watchlist>[];
    final snap = await col.get();
    return snap.docs.map((doc) => _watchlistFromDoc(doc)).toList();
  }

  @override
  Future<void> addToList(
    BrokerageUser user,
    String listId,
    String instrumentId,
  ) async {
    final col = _watchlistCollection();
    if (col == null) return;
    final symbol =
        instrumentId.split('/').where((s) => s.isNotEmpty).last.toUpperCase();
    await col.doc(listId).set({
      'symbols': FieldValue.arrayUnion([symbol]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> removeFromList(
    BrokerageUser user,
    String listId,
    String instrumentId,
  ) async {
    final col = _watchlistCollection();
    if (col == null) return;
    final symbol =
        instrumentId.split('/').where((s) => s.isNotEmpty).last.toUpperCase();
    await col.doc(listId).set({
      'symbols': FieldValue.arrayRemove([symbol]),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> createList(
    BrokerageUser user,
    String name, {
    String? emoji,
  }) async {
    final col = _watchlistCollection();
    if (col == null) return;
    final id = _uuid.v4();
    await col.doc(id).set({
      'displayName': name,
      'ownerType': 'custom',
      'iconEmoji': emoji,
      'symbols': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> deleteList(BrokerageUser user, String listId) async {
    final col = _watchlistCollection();
    if (col == null) return;
    await col.doc(listId).delete();
  }

  @override
  Stream<List<InstrumentOrder>> streamPositionOrders(
    BrokerageUser user,
    InstrumentOrderStore store,
    InstrumentStore instrumentStore, {
    DocumentReference? userDoc,
  }) async* {
    yield await getInstrumentOrders(user, store, const []);
  }

  @override
  Stream<List<OptionOrder>> streamOptionOrders(
    BrokerageUser user,
    OptionOrderStore store, {
    DocumentReference? userDoc,
  }) async* {
    yield await getOptionOrders(user, store, '');
  }

  @override
  Future<List<dynamic>> getFuturesOrders(
    BrokerageUser user,
    String account,
  ) async =>
      const [];

  @override
  Future<List<dynamic>> getFuturesContractsByIds(
    BrokerageUser user,
    List<String> ids,
  ) async =>
      const [];

  @override
  Future<dynamic> getFuturesContractBySymbol(
    BrokerageUser user,
    String symbol,
  ) async =>
      null;

  @override
  Future<List<dynamic>> getFuturesContractsBySymbols(
    BrokerageUser user,
    List<String> symbols,
  ) async =>
      const [];

  @override
  Future<List<dynamic>> getFuturesClosesByIds(
    BrokerageUser user,
    List<String> ids,
  ) async =>
      const [];

  @override
  Future<double?> getFuturesQuote(
    BrokerageUser user,
    String contractId,
  ) async =>
      null;

  @override
  Future<dynamic> placeFuturesOrder(
    BrokerageUser user,
    String accountId,
    String contractId,
    String side,
    int quantity, {
    String orderType = 'MARKET',
    String timeInForce = 'GTC',
    double? limitPrice,
    double? stopPrice,
    String positionEffect = 'OPENING',
    String? orderTrigger,
  }) =>
      throw UnimplementedError('Futures not supported on PublicService');

  @override
  Future<List<ForexOrder>> getForexOrders(BrokerageUser user) async {
    final accountId = _resolveAccountId(user);
    final portfolioJson = await _fetchPortfolioV2(user, accountId);
    final rawOrders = (portfolioJson['orders'] as List<dynamic>?) ?? const [];
    final list = <ForexOrder>[];
    for (final raw in rawOrders) {
      if (raw is! Map) continue;
      final inst = (raw['instrument'] as Map?) ?? const {};
      if ((inst['type'] as String? ?? '').toUpperCase() != 'CRYPTO') continue;
      list.add(ForexOrder(
        id: raw['orderId']?.toString() ?? '',
        accountId: accountId,
        currencyPairId: inst['symbol'] as String?,
        side: (raw['side'] as String? ?? 'BUY').toLowerCase(),
        type: (raw['type'] as String? ?? 'MARKET').toLowerCase(),
        timeInForce: (raw['timeInForce'] as String? ?? 'GTC').toLowerCase(),
        state: (raw['status'] as String? ?? 'queued').toLowerCase(),
        price:
            raw['limitPrice'] != null ? _parseDouble(raw['limitPrice']) : null,
        quantity: _parseDouble(raw['quantity']),
        createdAt: DateTime.tryParse(raw['createdAt'] as String? ?? ''),
        updatedAt: DateTime.tryParse(raw['updatedAt'] as String? ?? ''),
        averagePrice: raw['averagePrice'] != null
            ? _parseDouble(raw['averagePrice'])
            : null,
        cumulativeQuantity: raw['filledQuantity'] != null
            ? _parseDouble(raw['filledQuantity'])
            : null,
      ));
    }
    return list;
  }

  @override
  Future<dynamic> placeForexOrder(
    BrokerageUser user,
    String pairId,
    String side,
    double? price,
    double quantity, {
    String type = 'limit',
    String timeInForce = 'gtc',
    double? stopPrice,
  }) async {
    final accountId = _resolveAccountId(user);
    final normalizedType = type.toUpperCase();
    final payload = <String, dynamic>{
      'orderId': _uuid.v4(),
      'instrument': {'symbol': pairId.trim().toUpperCase(), 'type': 'CRYPTO'},
      'orderSide': side.toUpperCase(),
      'orderType': normalizedType,
      'expiration': {'timeInForce': timeInForce.toUpperCase()},
      'quantity': quantity.toString(),
      if (price != null &&
          (normalizedType == 'LIMIT' || normalizedType == 'STOP_LIMIT'))
        'limitPrice': price.toStringAsFixed(2),
      if (stopPrice != null) 'stopPrice': stopPrice.toStringAsFixed(2),
    };
    return _authorizedRequest(
      user,
      'POST',
      '/userapigateway/trading/$accountId/order',
      body: payload,
    );
  }
}
