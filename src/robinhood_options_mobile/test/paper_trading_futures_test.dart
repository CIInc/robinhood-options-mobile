import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/services/futures_entry_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ThrowingWriteBatch extends Fake implements WriteBatch {
  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) {}

  @override
  Future<void> commit() async {
    throw FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
      message: 'Simulated batch commit failure',
    );
  }
}

class _FailingBatchFirestore extends FakeFirebaseFirestore {
  bool failNextBatch = false;

  @override
  WriteBatch batch() {
    if (failNextBatch) {
      failNextBatch = false;
      return _ThrowingWriteBatch();
    }
    return super.batch();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFirebaseFirestore firestore;
  late PaperTradingStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    firestore = FakeFirebaseFirestore();
    store = PaperTradingStore(
      firestore: firestore,
      isMarketOpen: () => true,
    );
  });

  group('FuturesEntryGuard.contractSpec', () {
    test('resolves canonical specs for dated and root futures symbols', () {
      final mes = FuturesEntryGuard.contractSpec('/MESH27:XCME');
      expect(mes, isNotNull);
      expect(mes!.multiplier, 5.0);
      expect(mes.tickSize, 0.25);
      expect(mes.initialMargin, 1600.0);
      expect(mes.maintenanceMargin, 1440.0);

      final cl = FuturesEntryGuard.contractSpec('CLM27');
      expect(cl, isNotNull);
      expect(cl!.multiplier, 1000.0);
      expect(cl.tickSize, 0.01);

      expect(FuturesEntryGuard.contractSpec('UNKNOWNZZ'), isNull);
    });
  });

  group('PaperTradingStore futures execution ledger', () {
    test('applies multiplier math, tick rounding, slippage, and commission',
        () async {
      final userRef = firestore.collection('user').doc('u1');
      final open = await store.submitFuturesOrder(
        contractId: 'c-mes',
        symbol: 'MESH27',
        side: 'buy',
        quantity: 2,
        price: 5800.10,
        slippage: 0.20,
        commission: 1.50,
        userDocRef: userRef,
      );

      expect(open.state, 'filled');
      expect(store.futuresPositions.length, 1);
      final pos = store.futuresPositions.first;
      // 5800.10 + 0.20 = 5800.30 -> snaps to 5800.25 (0.25 tick)
      expect(pos.avgPrice, closeTo(5800.25, 1e-6));
      expect(pos.multiplier, 5.0);
      expect(pos.quantity, 2.0);
      expect(pos.tickSize, 0.25);
      expect(store.futuresInitialMarginReserved, 3200.0);
      expect(store.futuresMaintenanceMarginReserved, 2880.0);
      // 100000 - (2 * 1.50) commission = 99997
      expect(store.cashBalance, closeTo(99997.0, 1e-6));
      expect(store.availableBuyingPower, closeTo(96797.0, 1e-6));

      // Close 2 contracts: 5810.40 - 0.20 = 5810.20 -> snaps to 5810.25
      final close = await store.executeFuturesOrder(
        contractId: 'c-mes',
        symbol: 'MESH27',
        side: 'sell',
        quantity: 2,
        price: 5810.40,
        slippage: 0.20,
        commission: 1.50,
        reduceOnly: true,
        userDocRef: userRef,
      );

      expect(close, isTrue);
      expect(store.futuresPositions, isEmpty);
      expect(store.futuresInitialMarginReserved, 0.0);
      // Realized PnL: (5810.25 - 5800.25) * 2 * 5 = +100.00, minus $3 close fee
      expect(store.cashBalance, closeTo(100094.0, 1e-6));
      expect(store.history.first['profitLoss'], closeTo(97.0, 1e-6));
    });

    test('handles long-to-short flips and preserves correct reversed avgPrice',
        () async {
      final userRef = firestore.collection('user').doc('u2');
      await store.executeFuturesOrder(
        contractId: 'c-mnq',
        symbol: 'MNQH27',
        side: 'buy',
        quantity: 1,
        price: 20000.0,
        commission: 0.0,
        userDocRef: userRef,
      );

      final flipped = await store.executeFuturesOrder(
        contractId: 'c-mnq',
        symbol: 'MNQH27',
        side: 'sell',
        quantity: 3,
        price: 20050.0,
        commission: 0.0,
        userDocRef: userRef,
      );

      expect(flipped, isTrue);
      expect(store.futuresPositions.length, 1);
      final pos = store.futuresPositions.first;
      expect(pos.quantity, -2.0);
      expect(pos.avgPrice, closeTo(20050.0, 1e-6));
      // Closed 1 long MNQ (+50 pts * $2/pt = +$100)
      expect(store.cashBalance, closeTo(100100.0, 1e-6));
      expect(store.futuresInitialMarginReserved, 4400.0);
    });

    test('rejects entries exceeding available margin while allowing exits',
        () async {
      final userRef = firestore.collection('user').doc('u3');
      // 1 ES contract requires $16,000 initial margin; 7 requires $112,000 > $100,000
      String? rejected;
      final ok = await store.executeFuturesOrder(
        contractId: 'c-es',
        symbol: 'ESH27',
        side: 'buy',
        quantity: 7,
        price: 5800.0,
        userDocRef: userRef,
        onRejected: (reason) => rejected = reason,
      );
      expect(ok, isFalse);
      expect(rejected, contains('Insufficient paper margin'));
      expect(store.futuresPositions, isEmpty);

      // Open 6 ES ($96,000 margin used, $4,000 remaining)
      expect(
        await store.executeFuturesOrder(
          contractId: 'c-es',
          symbol: 'ESH27',
          side: 'buy',
          quantity: 6,
          price: 5800.0,
          userDocRef: userRef,
        ),
        isTrue,
      );
      expect(store.availableBuyingPower, closeTo(4000.0, 1e-6));

      // Adding 1 more ES ($16,000) is rejected
      await expectLater(
        store.submitFuturesOrder(
          contractId: 'c-es',
          symbol: 'ESH27',
          side: 'buy',
          quantity: 1,
          price: 5800.0,
          userDocRef: userRef,
        ),
        throwsStateError,
      );

      // Reduce-only close succeeds even under tight margin
      expect(
        await store.executeFuturesOrder(
          contractId: 'c-es',
          symbol: 'ESH27',
          side: 'sell',
          quantity: 6,
          price: 5800.0,
          reduceOnly: true,
          userDocRef: userRef,
        ),
        isTrue,
      );
      expect(store.futuresPositions, isEmpty);
    });

    test('serializes concurrent futures fills without losing state', () async {
      final userRef = firestore.collection('user').doc('u4');
      final results = await Future.wait([
        store.executeFuturesOrder(
          contractId: 'c-mes',
          symbol: 'MESH27',
          side: 'buy',
          quantity: 1,
          price: 5800.0,
          commission: 1.0,
          userDocRef: userRef,
        ),
        store.executeFuturesOrder(
          contractId: 'c-mes',
          symbol: 'MESH27',
          side: 'buy',
          quantity: 1,
          price: 5802.0,
          commission: 1.0,
          userDocRef: userRef,
        ),
        store.executeFuturesOrder(
          contractId: 'c-mes',
          symbol: 'MESH27',
          side: 'buy',
          quantity: 1,
          price: 5804.0,
          commission: 1.0,
          userDocRef: userRef,
        ),
      ]);

      expect(results, everyElement(isTrue));
      expect(store.futuresPositions.length, 1);
      expect(store.futuresPositions.first.quantity, 3.0);
      expect(store.futuresPositions.first.avgPrice, closeTo(5802.0, 1e-6));
      expect(store.cashBalance, closeTo(99997.0, 1e-6));
      expect(store.history.length, 3);
    });

    test('persists margin metadata and survives JSON round-trip', () async {
      final pos = FuturesPaperPosition(
        contractId: 'c-mcl',
        symbol: 'MCLM27',
        quantity: 2,
        avgPrice: 70.50,
        multiplier: 100,
        lastPrice: 71.00,
        initialMarginPerContract: 650,
        maintenanceMarginPerContract: 585,
        tickSize: 0.01,
      );
      final restored = FuturesPaperPosition.fromJson(pos.toJson());
      expect(restored.contractId, 'c-mcl');
      expect(restored.initialMarginPerContract, 650);
      expect(restored.maintenanceMarginPerContract, 585);
      expect(restored.tickSize, 0.01);
      expect(restored.reservedInitialMargin, 1300);
      expect(restored.reservedMaintenanceMargin, 1170);
      expect(restored.openPnl, closeTo(100.0, 1e-6));

      // Legacy JSON without margin metadata falls back to canonical spec
      final legacy = FuturesPaperPosition.fromJson({
        'contractId': 'c-legacy',
        'symbol': 'MESH27',
        'quantity': 1,
        'avgPrice': 5800.0,
        'multiplier': 5.0,
        'lastPrice': 5801.0,
      });
      expect(legacy.resolvedInitialMarginPerContract, 1600.0);
      expect(legacy.resolvedMaintenanceMarginPerContract, 1440.0);
    });

    test('backward-compatible applyFuturesTrade delegates to ledger', () async {
      final userRef = firestore.collection('user').doc('u5');
      final ok = await store.applyFuturesTrade(
        contractId: 'c-mes',
        symbol: 'MESH27',
        side: 'buy',
        quantity: 1,
        price: 5800.0,
        multiplier: 5.0,
        userDocRef: userRef,
      );
      expect(ok, isTrue);
      expect(store.futuresPositions.first.quantity, 1.0);
      expect(store.futuresPositions.first.multiplier, 5.0);
    });

    test('rolls back cash, positions, and prepended history on commit failure',
        () async {
      final failingFirestore = _FailingBatchFirestore();
      final rollbackStore = PaperTradingStore(
        firestore: failingFirestore,
        isMarketOpen: () => true,
      );
      final userRef = failingFirestore.collection('user').doc('u6');

      // Seed one committed fill so we verify the prior entry survives rollback.
      final firstOk = await rollbackStore.executeFuturesOrder(
        contractId: 'c-mes',
        symbol: 'MESH27',
        side: 'buy',
        quantity: 1,
        price: 5800.0,
        commission: 2.0,
        userDocRef: userRef,
      );
      expect(firstOk, isTrue);
      final priorCash = rollbackStore.cashBalance;
      final priorHistoryId = rollbackStore.history.first['id'];

      failingFirestore.failNextBatch = true;
      String? rejectedReason;
      final secondOk = await rollbackStore.executeFuturesOrder(
        contractId: 'c-mnq',
        symbol: 'MNQH27',
        side: 'buy',
        quantity: 2,
        price: 20000.0,
        commission: 2.0,
        userDocRef: userRef,
        onRejected: (reason) => rejectedReason = reason,
      );

      expect(secondOk, isFalse);
      expect(rejectedReason, contains('Failed to persist paper futures trade'));
      expect(rollbackStore.cashBalance, closeTo(priorCash, 1e-6));
      expect(rollbackStore.futuresPositions.length, 1);
      expect(rollbackStore.futuresPositions.first.contractId, 'c-mes');
      expect(rollbackStore.history.length, 1);
      expect(rollbackStore.history.first['id'], priorHistoryId);
    });

    test('reports exact slipped and tick-snapped fill details on close',
        () async {
      final userRef = firestore.collection('user').doc('u7');
      await store.executeFuturesOrder(
        contractId: 'c-mes',
        symbol: 'MESH27',
        side: 'buy',
        quantity: 2,
        price: 5800.0,
        commission: 1.0,
        userDocRef: userRef,
      );

      double? reportedPrice;
      double? reportedPnl;
      double? reportedFee;
      final ok = await store.executeFuturesOrder(
        contractId: 'c-mes',
        symbol: 'MESH27',
        side: 'sell',
        quantity: 2,
        price: 5810.40,
        slippage: 0.20,
        commission: 1.50,
        reduceOnly: true,
        userDocRef: userRef,
        onFillDetails: ({
          required executedPrice,
          required realizedPnL,
          required totalFee,
        }) {
          reportedPrice = executedPrice;
          reportedPnl = realizedPnL;
          reportedFee = totalFee;
        },
      );

      expect(ok, isTrue);
      expect(reportedPrice, closeTo(5810.25, 1e-6));
      expect(reportedPnl, closeTo(102.50, 1e-6));
      expect(reportedFee, closeTo(3.0, 1e-6));
    });

    test('processMarginCalls liquidates futures on maintenance deficit',
        () async {
      final userRef = firestore.collection('user').doc('u8');
      // 6 ES contracts require 6 * $16,000 = $96,000 initial, $86,400 maint.
      await store.executeFuturesOrder(
        contractId: 'c-es',
        symbol: 'ESH27',
        side: 'buy',
        quantity: 6,
        price: 5800.0,
        commission: 0.0,
        userDocRef: userRef,
      );
      expect(store.futuresMaintenanceMarginReserved, closeTo(86400.0, 1e-6));

      // Drop ES by 60 points: 6 * (-60 * $50) = -$18,000 unrealized P&L.
      // Equity = $82,000 < $86,400 maintenance -> deficit $4,400.
      final liquidated = await store.processMarginCalls(
        stockPrices: const {},
        futuresPrices: const {'c-es': 5740.0},
        marketOpen: true,
      );

      expect(liquidated, isTrue);
      // 1 ES contract liquidated frees $14,400 maintenance, clearing deficit.
      expect(store.futuresPositions.length, 1);
      expect(store.futuresPositions.first.quantity, 5.0);
      expect(
        store.history.first['detail'],
        contains('Margin call: liquidated 1 ESH27'),
      );
    });
  });
}
