import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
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

  group('TradeSignalsProvider.fetchSignals', () {
    test('paginates through the requested result limit', () async {
      final firestore = FakeFirebaseFirestore();
      final provider = TradeSignalsProvider(firestore: firestore);
      addTearDown(provider.dispose);

      final batch = firestore.batch();
      for (var index = 0; index < 251; index++) {
        final timestamp =
            DateTime.utc(2026, 1, 1).millisecondsSinceEpoch + index;
        batch.set(firestore.collection('signals').doc('signal-$index'), {
          'symbol': 'SYM$index',
          'interval': '1d',
          'date': timestamp,
          'timestamp': timestamp,
          'multiIndicatorResult': {'signalStrength': index % 100},
        });
      }
      await batch.commit();

      final cappedSignals = await provider.fetchSignals(
        interval: '1d',
        limit: 250,
      );
      expect(cappedSignals, hasLength(250));
      expect(provider.lastFetchSignalsHasMore, isTrue);

      final allSignals = await provider.fetchSignals(
        interval: '1d',
        limit: 251,
      );
      expect(allSignals, hasLength(251));
      expect(provider.lastFetchSignalsHasMore, isFalse);
    });

    test('rejects limits outside the supported range', () async {
      final provider = TradeSignalsProvider(
        firestore: FakeFirebaseFirestore(),
      );
      addTearDown(provider.dispose);

      await expectLater(
        provider.fetchSignals(interval: '1d', limit: 0),
        throwsRangeError,
      );
      await expectLater(
        provider.fetchSignals(
          interval: '1d',
          limit: TradeSignalsProvider.maxSignalQueryResults + 1,
        ),
        throwsRangeError,
      );
    });
  });

  group('TradeSignalsProvider.proposalFailureMessage', () {
    test('returns an error message only for failed proposals', () {
      expect(
        TradeSignalsProvider.proposalFailureMessage({
          'status': 'error',
          'message': 'Market data unavailable',
        }),
        'Market data unavailable',
      );
      expect(
        TradeSignalsProvider.proposalFailureMessage({'status': 'approved'}),
        isNull,
      );
      expect(
        TradeSignalsProvider.proposalFailureMessage({'status': 'rejected'}),
        isNull,
      );
    });

    test('provides a fallback message when a failure has no message', () {
      expect(
        TradeSignalsProvider.proposalFailureMessage({'status': 'error'}),
        'Trade proposal could not be generated.',
      );
    });
  });
}
