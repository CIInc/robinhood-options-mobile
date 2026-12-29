import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';

/// Manages idempotent market-close exit status claims and transitions
/// (`attempted` → `completed` / `missed`) in Firestore with local fallback.
class MarketCloseExitTracker {
  MarketCloseExitTracker({
    this.collectionName = 'agentic_trading_exit_status',
  });

  final String collectionName;
  final Set<String> _claimedIds = {};

  /// Computes a deterministic Firestore document ID for a trade on [tradingDate].
  static String statusDocId({
    required String tradeDocId,
    required DateTime tradingDate,
  }) {
    final date = MarketHours.calendarDateKey(tradingDate);
    return '${date}_$tradeDocId';
  }

  /// Loads the most recently updated exit status record from [userDocRef].
  Future<Map<String, dynamic>?> loadLatest(
    DocumentReference? userDocRef, {
    void Function(String message)? onLog,
  }) async {
    if (userDocRef == null) return null;
    try {
      final snapshot = await userDocRef
          .collection(collectionName)
          .orderBy('updatedAt', descending: true)
          .limit(1)
          .get();
      return snapshot.docs.isEmpty ? null : snapshot.docs.first.data();
    } catch (error) {
      onLog?.call('Failed to load market-close exit status: $error');
      return null;
    }
  }

  /// Atomically claims an exit attempt for [trade] on [tradingDate].
  /// Returns the updated status record map if claimed, or `null` otherwise.
  Future<Map<String, dynamic>?> claimAttempt({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> trade,
    required String tradeDocId,
    required DateTime tradingDate,
    required int quantity,
    void Function(String message)? onLog,
  }) async {
    final id = statusDocId(tradeDocId: tradeDocId, tradingDate: tradingDate);
    final record = <String, dynamic>{
      'symbol': trade['symbol'],
      'tradeId': tradeDocId,
      'tradingDate': MarketHours.calendarDateKey(tradingDate),
      'status': 'attempted',
      'quantity': quantity,
      'paperMode': trade['paperMode'] == true,
      'attemptedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (userDocRef == null) {
      if (!_claimedIds.add(id)) return null;
      return {
        ...record,
        'status': 'attempted',
        'updatedAt': DateTime.now().toIso8601String(),
      };
    }
    try {
      final statusRef = userDocRef.collection(collectionName).doc(id);
      final claimed = await userDocRef.firestore.runTransaction<bool>(
        (transaction) async {
          final snapshot = await transaction.get(statusRef);
          if (snapshot.exists) return false;
          transaction.set(statusRef, record);
          return true;
        },
      );
      if (!claimed) return null;
      _claimedIds.add(id);
      return {
        ...record,
        'status': 'attempted',
        'updatedAt': DateTime.now().toIso8601String(),
      };
    } on FirebaseException catch (error) {
      if (error.code == 'already-exists' || error.code == '6') return null;
      onLog?.call('Failed to claim market-close exit attempt: $error');
      return null;
    } catch (error) {
      onLog?.call('Failed to claim market-close exit attempt: $error');
      return null;
    }
  }

  /// Updates an existing exit status record and returns the merged local map.
  Future<Map<String, dynamic>> updateStatus({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> trade,
    required String tradeDocId,
    required DateTime tradingDate,
    required String status,
    Map<String, dynamic>? previousStatus,
    String? message,
    void Function(String message)? onLog,
  }) async {
    final id = statusDocId(tradeDocId: tradeDocId, tradingDate: tradingDate);
    final data = <String, dynamic>{
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
      if (status == 'completed') 'completedAt': FieldValue.serverTimestamp(),
      if (message != null) 'message': message,
    };
    if (userDocRef != null) {
      try {
        await userDocRef
            .collection(collectionName)
            .doc(id)
            .set(data, SetOptions(merge: true));
      } catch (error) {
        onLog?.call('Failed to update market-close exit status: $error');
      }
    }
    return {
      ...?previousStatus,
      ...data,
      'status': status,
      'symbol': trade['symbol'],
      'tradingDate': MarketHours.calendarDateKey(tradingDate),
      if (message != null) 'message': message,
      'updatedAt': DateTime.now().toIso8601String(),
    };
  }

  /// Transitions an unconfirmed exit to `missed`. Returns the new status map
  /// if the transition occurred, or `null` if already completed/missed.
  Future<Map<String, dynamic>?> markMissed({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> trade,
    required String tradeDocId,
    required DateTime tradingDate,
    void Function(String message)? onLog,
  }) async {
    final id = statusDocId(tradeDocId: tradeDocId, tradingDate: tradingDate);
    if (userDocRef == null) return null;
    final statusRef = userDocRef.collection(collectionName).doc(id);
    try {
      final changed = await userDocRef.firestore.runTransaction<bool>(
        (transaction) async {
          final snapshot = await transaction.get(statusRef);
          final currentStatus = snapshot.data()?['status'];
          if (currentStatus == 'completed' || currentStatus == 'missed') {
            return false;
          }
          transaction.set(
            statusRef,
            {
              'symbol': trade['symbol'],
              'tradeId': tradeDocId,
              'tradingDate': MarketHours.calendarDateKey(tradingDate),
              'status': 'missed',
              'quantity': trade['quantity'],
              'paperMode': trade['paperMode'] == true,
              'message': currentStatus == 'attempted'
                  ? 'An exit was attempted but not confirmed before market close.'
                  : 'No exit cycle was confirmed before market close.',
              'updatedAt': FieldValue.serverTimestamp(),
            },
            SetOptions(merge: true),
          );
          return true;
        },
      );
      if (!changed) return null;
      return {
        'symbol': trade['symbol'],
        'tradeId': tradeDocId,
        'tradingDate': MarketHours.calendarDateKey(tradingDate),
        'status': 'missed',
        'quantity': trade['quantity'],
        'paperMode': trade['paperMode'] == true,
        'message': 'No confirmed market-close exit was recorded.',
        'updatedAt': DateTime.now().toIso8601String(),
      };
    } catch (error) {
      onLog?.call('Failed to mark market-close exit missed: $error');
      return null;
    }
  }
}
