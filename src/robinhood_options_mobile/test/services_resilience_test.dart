import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robinhood_options_mobile/services/congress_trading_service.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart';

class _FakeHttpsCallable extends Fake implements HttpsCallable {
  final Future<HttpsCallableResult<dynamic>> Function(dynamic parameters)
      _onCall;

  _FakeHttpsCallable(this._onCall);

  @override
  Future<HttpsCallableResult<T>> call<T>([dynamic parameters]) async {
    final result = await _onCall(parameters);
    return result as HttpsCallableResult<T>;
  }
}

class _FakeHttpsCallableResult<T> extends Fake
    implements HttpsCallableResult<T> {
  @override
  final T data;

  _FakeHttpsCallableResult(this.data);
}

class _FakeFirebaseFunctions extends Fake implements FirebaseFunctions {
  final Future<HttpsCallableResult<dynamic>> Function(dynamic parameters)
      onCall;

  _FakeFirebaseFunctions(this.onCall);

  @override
  HttpsCallable httpsCallable(String name, {HttpsCallableOptions? options}) {
    return _FakeHttpsCallable(onCall);
  }
}

void main() {
  group('YahooService 401 resilience', () {
    test('does not retry on feature-blocked 401 response', () async {
      int crumbCalls = 0;
      int apiCalls = 0;

      final client = MockClient((request) async {
        final uri = request.url.toString();
        if (uri.startsWith('https://fc.yahoo.com')) {
          crumbCalls++;
          return http.Response('', 200,
              headers: {'set-cookie': 'A1=abc; Path=/'});
        }
        if (uri.contains('getcrumb')) {
          return http.Response('test-crumb', 200);
        }
        apiCalls++;
        return http.Response(
          '{"finance":{"result":null,"error":{"code":"Unauthorized",'
          '"description":"User is unable to access this feature"}}}',
          401,
        );
      });

      final service = YahooService(httpClient: client);
      await expectLater(
        service.getJson(
            'https://query2.finance.yahoo.com/v10/finance/quoteSummary/AAPL'),
        throwsException,
      );

      expect(crumbCalls, 1);
      expect(apiCalls, 1);
    });

    test('deduplicates concurrent crumb fetches', () async {
      int cookieCalls = 0;
      final cookieCompleter = Completer<void>();

      final client = MockClient((request) async {
        final uri = request.url.toString();
        if (uri.startsWith('https://fc.yahoo.com')) {
          cookieCalls++;
          await cookieCompleter.future;
          return http.Response('', 200,
              headers: {'set-cookie': 'A1=abc; Path=/'});
        }
        if (uri.contains('getcrumb')) {
          return http.Response('test-crumb', 200);
        }
        return http.Response('{"ok":true}', 200);
      });

      final service = YahooService(httpClient: client);
      final f1 = service.getJson('https://query2.finance.yahoo.com/v1/a');
      final f2 = service.getJson('https://query2.finance.yahoo.com/v1/b');
      await Future<void>.delayed(Duration.zero);
      cookieCompleter.complete();

      final results = await Future.wait([f1, f2]);
      expect(cookieCalls, 1);
      expect(results[0]['ok'], isTrue);
      expect(results[1]['ok'], isTrue);
    });
  });

  group('CongressTradingService caching and cooldown', () {
    test('enters cooldown after failure and returns fallback without spamming',
        () async {
      int callCount = 0;
      final functions = _FakeFirebaseFunctions((_) async {
        callCount++;
        throw FirebaseFunctionsException(
          code: 'unavailable',
          message: 'UNAVAILABLE',
        );
      });

      final service = CongressTradingService(functions: functions);
      final first = await service.getTrades(userPortfolioSymbols: ['NVDA']);
      final second = await service.getTrades(userPortfolioSymbols: ['NVDA']);

      expect(callCount, 1);
      expect(first.trades, isNotEmpty);
      expect(second.trades, isNotEmpty);
    });

    test('caches successful response for identical filters', () async {
      int callCount = 0;
      final functions = _FakeFirebaseFunctions((_) async {
        callCount++;
        return _FakeHttpsCallableResult<dynamic>({
          'trades': <dynamic>[],
          'portfolioOverlap': false,
          'overlappingSymbols': <String>[],
          'totalTrades': 0,
          'totalPurchases': 0,
          'totalSales': 0,
          'netPurchases': 0,
          'updatedAt': DateTime.now().toIso8601String(),
        });
      });

      final service = CongressTradingService(functions: functions);
      await service.getTrades(symbol: 'AAPL');
      await service.getTrades(symbol: 'aapl');

      expect(callCount, 1);
    });
  });
}
