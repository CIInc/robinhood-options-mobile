import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/trade_signals_provider.dart';
import 'firebase_mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(setupFirebaseMocks);

  group('TradeSignalsProvider.waitForTradeSignalsReady', () {
    test('completes when loading finishes', () async {
      final provider = TradeSignalsProvider();
      addTearDown(provider.dispose);
      provider.setLoadingForTesting(true);

      final ready = provider.waitForTradeSignalsReady(
        timeout: const Duration(seconds: 1),
      );
      provider.setLoadingForTesting(false);

      await expectLater(ready, completes);
    });

    test('times out when loading never finishes', () async {
      final provider = TradeSignalsProvider();
      addTearDown(provider.dispose);
      provider.setLoadingForTesting(true);

      await expectLater(
        provider.waitForTradeSignalsReady(
          timeout: const Duration(milliseconds: 10),
        ),
        throwsA(isA<TimeoutException>()),
      );

      expect(provider.isLoading, isTrue);
      provider.setLoadingForTesting(false);
    });
  });
}
