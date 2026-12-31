import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/services/execution_reconciliation_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ExecutionReconciliationService.reconcileClaims', () {
    test('classifies matched, partialFill, rejected, externallyClosed, unknown',
        () {
      final claims = [
        const ReconciliationClaim(
          docId: 'c-filled',
          collectionName: 'agentic_trading_execution_claims',
          symbol: 'AAPL',
          side: 'BUY',
          requestedQuantity: 10,
          status: 'attempted',
          brokerOrderId: 'ord-1',
        ),
        const ReconciliationClaim(
          docId: 'c-partial',
          collectionName: 'agentic_trading_execution_claims',
          symbol: 'MSFT',
          side: 'BUY',
          requestedQuantity: 10,
          status: 'attempted',
          brokerOrderId: 'ord-2',
        ),
        const ReconciliationClaim(
          docId: 'c-rejected',
          collectionName: 'agentic_trading_execution_claims',
          symbol: 'TSLA',
          side: 'BUY',
          requestedQuantity: 5,
          status: 'attempted',
          brokerOrderId: 'ord-3',
        ),
        const ReconciliationClaim(
          docId: 'c-closed',
          collectionName: 'agentic_trading_execution_claims',
          symbol: 'NVDA',
          side: 'BUY',
          requestedQuantity: 4,
          status: 'completed',
        ),
        const ReconciliationClaim(
          docId: 'c-unknown',
          collectionName: 'futures_auto_trading_execution_claims',
          symbol: 'MESH27',
          side: 'BUY',
          requestedQuantity: 1,
          status: 'unknown',
        ),
      ];

      final orders = [
        BrokerOrderSnapshot.fromMap({
          'id': 'ord-1',
          'symbol': 'AAPL',
          'side': 'buy',
          'state': 'filled',
          'quantity': '10',
          'cumulative_quantity': '10',
          'average_price': '225.50',
        }),
        BrokerOrderSnapshot.fromMap({
          'orderId': 'ord-2',
          'symbol': 'MSFT',
          'action': 'BUY',
          'status': 'partially_filled',
          'requestedQuantity': 10,
          'filledQuantity': 4,
        }),
        BrokerOrderSnapshot.fromMap({
          'order_id': 'ord-3',
          'symbol': 'TSLA',
          'instruction': 'BUY',
          'status': 'rejected',
          'qty': 5,
          'filledQty': 0,
        }),
      ];

      final positions = [
        BrokerPositionSnapshot.fromMap({
          'symbol': 'AAPL',
          'quantity': '10',
          'average_buy_price': '225.50',
        }),
        BrokerPositionSnapshot.fromMap({
          'symbol': 'MSFT',
          'quantity': 4,
          'avgPrice': 420.0,
        }),
      ];

      final report = ExecutionReconciliationService.reconcileClaims(
        claims: claims,
        orders: orders,
        positions: positions,
        brokerageSource: 'robinhood',
      );

      expect(report.isPaperMode, isFalse);
      expect(report.outcomes.length, 5);

      final byId = {for (final o in report.outcomes) o.claim.docId: o};
      expect(
        byId['c-filled']!.status,
        ExecutionReconciliationStatus.matched,
      );
      expect(
        byId['c-filled']!.suggestedAction,
        ExecutionRecoveryAction.adopt,
      );
      expect(byId['c-filled']!.isActionable, isTrue);
      expect(report.hasActionableItems, isTrue);
      expect(
        byId['c-partial']!.status,
        ExecutionReconciliationStatus.partialFill,
      );
      expect(
        byId['c-partial']!.suggestedAction,
        ExecutionRecoveryAction.sync,
      );
      expect(
        byId['c-rejected']!.status,
        ExecutionReconciliationStatus.rejected,
      );
      expect(
        byId['c-rejected']!.suggestedAction,
        ExecutionRecoveryAction.dismiss,
      );
      expect(
        byId['c-closed']!.status,
        ExecutionReconciliationStatus.externallyClosed,
      );
      expect(
        byId['c-unknown']!.status,
        ExecutionReconciliationStatus.unknown,
      );
      // Safety invariant: never blindly retry ambiguous or unknown outcomes.
      expect(report.outcomes.every((o) => !o.shouldRetryOrder), isTrue);
    });

    test('isolates Paper mode from Live reconciliation', () {
      final report = ExecutionReconciliationService.reconcileClaims(
        claims: const [
          ReconciliationClaim(
            docId: 'c-paper',
            collectionName: 'agentic_trading_execution_claims',
            symbol: 'SPY',
            side: 'BUY',
            requestedQuantity: 1,
            status: 'attempted',
          ),
        ],
        orders: const [],
        positions: const [],
        isPaperMode: true,
      );

      expect(report.isPaperMode, isTrue);
      expect(report.outcomes, isEmpty);
      expect(report.hasActionableItems, isFalse);
    });

    test('falls back to unknown and redacts broker errors', () {
      final report = ExecutionReconciliationService.reconcileClaims(
        claims: const [
          ReconciliationClaim(
            docId: 'c-err',
            collectionName: 'agentic_trading_execution_claims',
            symbol: 'QQQ',
            side: 'BUY',
            requestedQuantity: 2,
            status: 'attempted',
          ),
        ],
        orders: const [],
        positions: const [],
        brokerError:
            'GET https://api.broker.example/orders?access_token=secret123 failed',
      );

      expect(report.outcomes.length, 1);
      final outcome = report.outcomes.first;
      expect(outcome.status, ExecutionReconciliationStatus.unknown);
      expect(outcome.shouldRetryOrder, isFalse);
      expect(outcome.reason, isNot(contains('secret123')));

      final decisions = ExecutionReconciliationService.toAuditDecisions(report);
      expect(decisions.length, 1);
      expect(decisions.first.trigger, 'reconciliation');
      expect(decisions.first.reason, isNot(contains('secret123')));
    });

    test('applies adopt, sync, and dismiss recovery actions in Firestore',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u1');
      final claim = const ReconciliationClaim(
        docId: 'c-adopt',
        collectionName: 'agentic_trading_execution_claims',
        symbol: 'AAPL',
        side: 'BUY',
        requestedQuantity: 1,
        status: 'attempted',
      );
      final outcome = ReconciliationOutcome(
        claim: claim,
        status: ExecutionReconciliationStatus.matched,
        suggestedAction: ExecutionRecoveryAction.adopt,
        reason: 'Matched filled order.',
        matchedOrder: BrokerOrderSnapshot.fromMap({
          'id': 'ord-99',
          'symbol': 'AAPL',
          'side': 'BUY',
          'state': 'filled',
          'quantity': 1,
          'filledQuantity': 1,
        }),
      );

      final adopted = await ExecutionReconciliationService.applyRecoveryAction(
        userDocRef: userRef,
        outcome: outcome,
        action: ExecutionRecoveryAction.adopt,
      );
      expect(adopted, isTrue);

      final snap = await userRef
          .collection('agentic_trading_execution_claims')
          .doc('c-adopt')
          .get();
      expect(snap.data()?['status'], 'completed');
      expect(snap.data()?['recoveryAction'], 'adopt');
      expect(snap.data()?['brokerOrderId'], 'ord-99');

      final synced = await ExecutionReconciliationService.applyRecoveryAction(
        userDocRef: userRef,
        outcome: ReconciliationOutcome(
          claim: claim,
          status: ExecutionReconciliationStatus.partialFill,
          suggestedAction: ExecutionRecoveryAction.sync,
          reason: 'Synced partial fill.',
        ),
        action: ExecutionRecoveryAction.sync,
      );
      expect(synced, isTrue);
      final snapSync = await userRef
          .collection('agentic_trading_execution_claims')
          .doc('c-adopt')
          .get();
      expect(snapSync.data()?['status'], 'partialFill');
      expect(snapSync.data()?['recoveryAction'], 'sync');

      final dismissed =
          await ExecutionReconciliationService.applyRecoveryAction(
        userDocRef: userRef,
        outcome: outcome,
        action: ExecutionRecoveryAction.dismiss,
      );
      expect(dismissed, isTrue);
      final snap2 = await userRef
          .collection('agentic_trading_execution_claims')
          .doc('c-adopt')
          .get();
      expect(snap2.data()?['status'], 'dismissed');
    });

    test('does not misattribute unmatched brokerOrderId or working orders', () {
      final attemptTime = DateTime.utc(2026, 12, 31, 15, 0);
      final report = ExecutionReconciliationService.reconcileClaims(
        claims: [
          ReconciliationClaim(
            docId: 'c-missing-id',
            collectionName: 'agentic_trading_execution_claims',
            symbol: 'AAPL',
            side: 'BUY',
            requestedQuantity: 5,
            status: 'attempted',
            brokerOrderId: 'ord-missing',
            attemptedAt: attemptTime,
          ),
          ReconciliationClaim(
            docId: 'c-working',
            collectionName: 'agentic_trading_execution_claims',
            symbol: 'GOOG',
            side: 'BUY',
            requestedQuantity: 2,
            status: 'attempted',
            brokerOrderId: 'ord-open',
            attemptedAt: attemptTime,
          ),
        ],
        orders: [
          BrokerOrderSnapshot.fromMap({
            'id': 'ord-old',
            'symbol': 'AAPL',
            'side': 'BUY',
            'state': 'filled',
            'quantity': 5,
            'filledQuantity': 5,
            'updatedAt': attemptTime
                .subtract(const Duration(hours: 2))
                .toIso8601String(),
          }),
          BrokerOrderSnapshot.fromMap({
            'id': 'ord-open',
            'symbol': 'GOOG',
            'side': 'BUY',
            'state': 'open',
            'quantity': 2,
            'filledQuantity': 0,
            'updatedAt': attemptTime.toIso8601String(),
          }),
        ],
        positions: [
          BrokerPositionSnapshot.fromMap({
            'symbol': 'AAPL',
            'quantity': 10,
          }),
          BrokerPositionSnapshot.fromMap({
            'symbol': 'GOOG',
            'quantity': 10,
          }),
        ],
      );

      final byId = {for (final o in report.outcomes) o.claim.docId: o};
      expect(
        byId['c-missing-id']!.status,
        ExecutionReconciliationStatus.unknown,
      );
      expect(byId['c-missing-id']!.shouldRetryOrder, isFalse);
      expect(
        byId['c-working']!.status,
        ExecutionReconciliationStatus.unknown,
      );
      expect(byId['c-working']!.shouldRetryOrder, isFalse);
    });

    test(
        'rejects undated orders, prefers exact quantity, and detects closed shorts',
        () {
      final attemptTime = DateTime.utc(2026, 12, 31, 15, 0);
      final report = ExecutionReconciliationService.reconcileClaims(
        claims: [
          ReconciliationClaim(
            docId: 'c-undated',
            collectionName: 'agentic_trading_execution_claims',
            symbol: 'META',
            side: 'BUY',
            requestedQuantity: 3,
            status: 'attempted',
            attemptedAt: attemptTime,
          ),
          ReconciliationClaim(
            docId: 'c-qty',
            collectionName: 'agentic_trading_execution_claims',
            symbol: 'AMD',
            side: 'BUY',
            requestedQuantity: 5,
            status: 'attempted',
            attemptedAt: attemptTime,
          ),
          const ReconciliationClaim(
            docId: 'c-short',
            collectionName: 'futures_auto_trading_execution_claims',
            symbol: 'MNQH27',
            side: 'SELL',
            requestedQuantity: 2,
            status: 'completed',
            isShortEntry: true,
          ),
          const ReconciliationClaim(
            docId: 'c-long-exit',
            collectionName: 'agentic_trading_execution_claims',
            symbol: 'SPY',
            side: 'SELL',
            requestedQuantity: 1,
            status: 'completed',
          ),
        ],
        orders: [
          BrokerOrderSnapshot.fromMap({
            'id': 'ord-undated',
            'symbol': 'META',
            'side': 'BUY',
            'state': 'filled',
            'quantity': 3,
            'filledQuantity': 3,
          }),
          BrokerOrderSnapshot.fromMap({
            'id': 'ord-amd-exact',
            'symbol': 'AMD',
            'side': 'BUY',
            'state': 'filled',
            'quantity': 5,
            'filledQuantity': 5,
            'updatedAt':
                attemptTime.add(const Duration(minutes: 1)).toIso8601String(),
          }),
          BrokerOrderSnapshot.fromMap({
            'id': 'ord-amd-newer-diff-qty',
            'symbol': 'AMD',
            'side': 'BUY',
            'state': 'filled',
            'quantity': 12,
            'filledQuantity': 12,
            'updatedAt':
                attemptTime.add(const Duration(minutes: 5)).toIso8601String(),
          }),
        ],
        positions: const [],
      );

      final byId = {for (final o in report.outcomes) o.claim.docId: o};
      expect(byId['c-undated']!.status, ExecutionReconciliationStatus.unknown);
      expect(byId['c-qty']!.matchedOrder?.orderId, 'ord-amd-exact');
      expect(
        byId['c-short']!.status,
        ExecutionReconciliationStatus.externallyClosed,
      );
      // Normal long-exit SELL claims must not false-positive as externallyClosed.
      expect(byId.containsKey('c-long-exit'), isFalse);
    });
  });
}
