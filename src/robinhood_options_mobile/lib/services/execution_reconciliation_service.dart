import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';

/// Classification of a pending execution claim or tracked auto-managed
/// position after comparing local state against live broker records.
enum ExecutionReconciliationStatus {
  /// Broker order is filled or position matches the local expectation.
  matched,

  /// Broker order filled only a fraction of the requested quantity.
  partialFill,

  /// Previously tracked position is no longer held (closed externally).
  externallyClosed,

  /// Broker explicitly rejected, canceled, or expired the order with 0 fills.
  rejected,

  /// Ambiguous outcome (API error, timeout, or no matching broker record).
  /// Callers MUST NOT blindly retry live broker orders in this state.
  unknown,
}

/// Safe recovery action suggested for a reconciliation outcome.
///
/// None of these actions place or retry a live brokerage order.
enum ExecutionRecoveryAction {
  none,
  adopt,
  sync,
  dismiss,
}

/// Normalized execution claim from `agentic_trading_execution_claims` or
/// `futures_auto_trading_execution_claims`.
@immutable
class ReconciliationClaim {
  final String docId;
  final String collectionName;
  final String symbol;
  final String side; // 'BUY' | 'SELL'
  final double requestedQuantity;
  final String status; // 'attempted' | 'completed' | 'unknown' | 'failed'
  final DateTime? attemptedAt;
  final String? brokerOrderId;
  final bool isShortEntry;

  const ReconciliationClaim({
    required this.docId,
    required this.collectionName,
    required this.symbol,
    required this.side,
    required this.requestedQuantity,
    required this.status,
    this.attemptedAt,
    this.brokerOrderId,
    this.isShortEntry = false,
  });

  factory ReconciliationClaim.fromFirestore({
    required String docId,
    required String collectionName,
    required Map<String, dynamic> data,
  }) {
    final symbol = (data['symbol'] ?? data['contractId'] ?? '').toString();
    final side = (data['action'] ?? data['side'] ?? 'BUY')
        .toString()
        .trim()
        .toUpperCase();
    final qty = _parseDouble(data['quantity'] ?? data['requestedQuantity']);
    final status =
        (data['status'] ?? 'unknown').toString().trim().toLowerCase();
    final rawAt = data['attemptedAt'] ?? data['timestamp'] ?? data['createdAt'];
    DateTime? attemptedAt;
    if (rawAt is Timestamp) {
      attemptedAt = rawAt.toDate();
    } else if (rawAt is String) {
      attemptedAt = DateTime.tryParse(rawAt);
    }
    return ReconciliationClaim(
      docId: docId,
      collectionName: collectionName,
      symbol: symbol.trim().toUpperCase(),
      side: side == 'SELL' ? 'SELL' : 'BUY',
      requestedQuantity: qty > 0 ? qty : 0.0,
      status: status,
      attemptedAt: attemptedAt,
      brokerOrderId:
          data['orderId']?.toString() ?? data['brokerOrderId']?.toString(),
      isShortEntry: data['isShortEntry'] == true,
    );
  }
}

/// Normalized read-only broker order snapshot across heterogeneous schemas
/// (Robinhood, Schwab, Public.com, and upcoming Wave 1 brokers).
@immutable
class BrokerOrderSnapshot {
  final String orderId;
  final String symbol;
  final String side; // 'BUY' | 'SELL'
  final String state; // normalized lowercase (e.g. 'filled', 'rejected')
  final double requestedQuantity;
  final double filledQuantity;
  final double? avgFillPrice;
  final DateTime? updatedAt;

  const BrokerOrderSnapshot({
    required this.orderId,
    required this.symbol,
    required this.side,
    required this.state,
    required this.requestedQuantity,
    required this.filledQuantity,
    this.avgFillPrice,
    this.updatedAt,
  });

  bool get isFilled =>
      state == 'filled' ||
      state == 'executed' ||
      (requestedQuantity > 0 && filledQuantity >= requestedQuantity - 1e-6);

  bool get isPartialFill =>
      filledQuantity > 0 &&
      (requestedQuantity <= 0 || filledQuantity < requestedQuantity - 1e-6);

  bool get isRejectedOrCanceled =>
      state == 'rejected' ||
      state == 'canceled' ||
      state == 'cancelled' ||
      state == 'expired' ||
      state == 'failed';

  /// Parses common brokerage order maps into a normalized snapshot.
  factory BrokerOrderSnapshot.fromMap(Map<String, dynamic> map) {
    final orderId =
        (map['id'] ?? map['orderId'] ?? map['order_id'] ?? '').toString();
    final symbol = (map['symbol'] ??
            map['contractId'] ??
            map['contract_id'] ??
            map['instrumentSymbol'] ??
            '')
        .toString()
        .trim()
        .toUpperCase();
    final side = (map['side'] ?? map['action'] ?? map['instruction'] ?? 'BUY')
        .toString()
        .trim()
        .toUpperCase();
    final normalizedSide = side.contains('SELL') ? 'SELL' : 'BUY';
    final state = (map['state'] ?? map['status'] ?? 'unknown')
        .toString()
        .trim()
        .toLowerCase();
    final requested = _parseDouble(
      map['quantity'] ?? map['requestedQuantity'] ?? map['qty'],
    );
    final filled = _parseDouble(
      map['cumulative_quantity'] ??
          map['filledQuantity'] ??
          map['filled_quantity'] ??
          map['filledQty'] ??
          (state == 'filled' ? requested : 0.0),
    );
    final rawPrice = map['average_price'] ??
        map['avgFillPrice'] ??
        map['averagePrice'] ??
        map['price'];
    final avgPrice = rawPrice != null ? _parseDouble(rawPrice) : null;
    final rawTime = map['updated_at'] ?? map['updatedAt'] ?? map['created_at'];
    final updatedAt = rawTime is Timestamp
        ? rawTime.toDate()
        : (rawTime is String ? DateTime.tryParse(rawTime) : null);
    return BrokerOrderSnapshot(
      orderId: orderId,
      symbol: symbol,
      side: normalizedSide,
      state: state,
      requestedQuantity: requested > 0 ? requested : 0.0,
      filledQuantity: filled > 0 ? filled : 0.0,
      avgFillPrice: (avgPrice != null && avgPrice > 0) ? avgPrice : null,
      updatedAt: updatedAt,
    );
  }
}

/// Normalized read-only broker position snapshot.
@immutable
class BrokerPositionSnapshot {
  final String symbol;
  final double signedQuantity;
  final double? avgPrice;

  const BrokerPositionSnapshot({
    required this.symbol,
    required this.signedQuantity,
    this.avgPrice,
  });

  factory BrokerPositionSnapshot.fromMap(Map<String, dynamic> map) {
    final symbol = (map['symbol'] ??
            map['contractId'] ??
            map['contract_id'] ??
            map['rootSymbol'] ??
            '')
        .toString()
        .trim()
        .toUpperCase();
    final qty = _parseDouble(
      map['quantity'] ?? map['qty'] ?? map['signedQuantity'],
    );
    final rawAvg = map['average_buy_price'] ??
        map['avgTradePrice'] ??
        map['averagePrice'] ??
        map['avgPrice'];
    final avg = rawAvg != null ? _parseDouble(rawAvg) : null;
    return BrokerPositionSnapshot(
      symbol: symbol,
      signedQuantity: qty,
      avgPrice: (avg != null && avg > 0) ? avg : null,
    );
  }
}

/// Outcome of reconciling one execution claim or tracked position.
@immutable
class ReconciliationOutcome {
  final ReconciliationClaim claim;
  final ExecutionReconciliationStatus status;
  final ExecutionRecoveryAction suggestedAction;
  final String reason;
  final BrokerOrderSnapshot? matchedOrder;
  final BrokerPositionSnapshot? matchedPosition;

  /// Explicitly `false` for `unknown` / ambiguous outcomes to enforce the
  /// invariant that live broker submissions are never blindly retried.
  final bool shouldRetryOrder;

  const ReconciliationOutcome({
    required this.claim,
    required this.status,
    required this.suggestedAction,
    required this.reason,
    this.matchedOrder,
    this.matchedPosition,
    this.shouldRetryOrder = false,
  });

  bool get isActionable => suggestedAction != ExecutionRecoveryAction.none;
}

/// Aggregated result of a read-only reconciliation pass.
@immutable
class ReconciliationReport {
  final DateTime reconciledAt;
  final bool isPaperMode;
  final String? brokerageSource;
  final List<ReconciliationOutcome> outcomes;
  final String? errorMessage;

  const ReconciliationReport({
    required this.reconciledAt,
    required this.isPaperMode,
    this.brokerageSource,
    required this.outcomes,
    this.errorMessage,
  });

  int countByStatus(ExecutionReconciliationStatus status) =>
      outcomes.where((o) => o.status == status).length;

  bool get hasActionableItems => outcomes.any((o) => o.isActionable);
}

/// Read-only-first reconciliation engine comparing local pending execution
/// claims and tracked positions against live brokerage order/position state.
///
/// Key safety invariants:
/// - Never blindly retries ambiguous or `unknown`-outcome live submissions.
/// - Strictly isolates Paper mode from Live brokerage queries.
/// - Redacts URLs/secrets before emitting audit entries.
class ExecutionReconciliationService {
  const ExecutionReconciliationService._();

  /// Reconciles pending/unknown [claims] (and completed BUY claims checked for
  /// external closes when [checkCompletedPositions] is true) against
  /// [orders] and [positions].
  ///
  /// When [isPaperMode] is `true`, returns an empty isolated report without
  /// querying or mutating live brokerage state.
  static ReconciliationReport reconcileClaims({
    required List<ReconciliationClaim> claims,
    required List<BrokerOrderSnapshot> orders,
    required List<BrokerPositionSnapshot> positions,
    bool isPaperMode = false,
    String? brokerageSource,
    bool checkCompletedPositions = true,
    String? brokerError,
    DateTime? now,
  }) {
    final timestamp = now ?? DateTime.now();
    if (isPaperMode) {
      return ReconciliationReport(
        reconciledAt: timestamp,
        isPaperMode: true,
        brokerageSource: brokerageSource ?? 'paper',
        outcomes: const [],
      );
    }

    final outcomes = <ReconciliationOutcome>[];
    final safeBrokerError = brokerError != null
        ? AutoTradeGateAuditService.redactReason(brokerError)
        : null;

    final ordersById = <String, BrokerOrderSnapshot>{
      for (final o in orders)
        if (o.orderId.isNotEmpty) o.orderId: o,
    };
    final positionsBySymbol = <String, BrokerPositionSnapshot>{
      for (final p in positions)
        if (p.symbol.isNotEmpty) p.symbol: p,
    };

    for (final claim in claims) {
      if (claim.status == 'dismissed' || claim.status == 'failed') {
        continue;
      }

      if (safeBrokerError != null && safeBrokerError.isNotEmpty) {
        outcomes.add(
          ReconciliationOutcome(
            claim: claim,
            status: ExecutionReconciliationStatus.unknown,
            suggestedAction: ExecutionRecoveryAction.dismiss,
            reason: 'Broker reconciliation unavailable: $safeBrokerError. '
                'Do not retry until status is verified.',
            shouldRetryOrder: false,
          ),
        );
        continue;
      }

      final pos = positionsBySymbol[claim.symbol];
      if (claim.status == 'completed') {
        if (!checkCompletedPositions) continue;
        if (claim.side == 'BUY') {
          final isClosed = pos == null || pos.signedQuantity <= 1e-6;
          if (isClosed) {
            outcomes.add(
              ReconciliationOutcome(
                claim: claim,
                status: ExecutionReconciliationStatus.externallyClosed,
                suggestedAction: ExecutionRecoveryAction.sync,
                reason: '${claim.symbol} position is no longer open at broker; '
                    'likely closed externally.',
                matchedPosition: pos,
                shouldRetryOrder: false,
              ),
            );
          }
        } else if (claim.isShortEntry) {
          final isClosed = pos == null || pos.signedQuantity >= -1e-6;
          if (isClosed) {
            outcomes.add(
              ReconciliationOutcome(
                claim: claim,
                status: ExecutionReconciliationStatus.externallyClosed,
                suggestedAction: ExecutionRecoveryAction.sync,
                reason:
                    '${claim.symbol} short position is no longer open at broker; '
                    'likely closed externally.',
                matchedPosition: pos,
                shouldRetryOrder: false,
              ),
            );
          }
        }
        continue;
      }

      // Pending / attempted / unknown claim: match by orderId when provided.
      // Only fall back to symbol + side when brokerOrderId is absent, and
      // constrain candidates to orders updated at or after attemptedAt so
      // unrelated or undated historical orders are never misattributed.
      final hasOrderId =
          claim.brokerOrderId != null && claim.brokerOrderId!.isNotEmpty;
      BrokerOrderSnapshot? matched =
          hasOrderId ? ordersById[claim.brokerOrderId!] : null;
      if (matched == null && !hasOrderId) {
        final candidates = orders.where((o) {
          if (o.symbol != claim.symbol || o.side != claim.side) return false;
          if (claim.attemptedAt != null) {
            if (o.updatedAt == null) return false;
            return !o.updatedAt!.isBefore(claim.attemptedAt!);
          }
          return true;
        }).toList()
          ..sort((a, b) {
            // Prefer exact requestedQuantity match before newest timestamp.
            if (claim.requestedQuantity > 0) {
              final aExact =
                  (a.requestedQuantity - claim.requestedQuantity).abs() < 1e-6;
              final bExact =
                  (b.requestedQuantity - claim.requestedQuantity).abs() < 1e-6;
              if (aExact != bExact) return aExact ? -1 : 1;
            }
            return (b.updatedAt ?? DateTime(0))
                .compareTo(a.updatedAt ?? DateTime(0));
          });
        if (candidates.isNotEmpty) {
          matched = candidates.first;
        }
      }

      if (matched != null) {
        if (matched.isFilled) {
          outcomes.add(
            ReconciliationOutcome(
              claim: claim,
              status: ExecutionReconciliationStatus.matched,
              suggestedAction: ExecutionRecoveryAction.adopt,
              reason: 'Matched filled broker order ${matched.orderId} '
                  '(${matched.filledQuantity} ${claim.symbol}).',
              matchedOrder: matched,
              matchedPosition: pos,
              shouldRetryOrder: false,
            ),
          );
          continue;
        }
        if (matched.isPartialFill) {
          outcomes.add(
            ReconciliationOutcome(
              claim: claim,
              status: ExecutionReconciliationStatus.partialFill,
              suggestedAction: ExecutionRecoveryAction.sync,
              reason: 'Partial fill detected for ${claim.symbol}: '
                  '${matched.filledQuantity}/${matched.requestedQuantity}.',
              matchedOrder: matched,
              matchedPosition: pos,
              shouldRetryOrder: false,
            ),
          );
          continue;
        }
        if (matched.isRejectedOrCanceled) {
          outcomes.add(
            ReconciliationOutcome(
              claim: claim,
              status: ExecutionReconciliationStatus.rejected,
              suggestedAction: ExecutionRecoveryAction.dismiss,
              reason: 'Broker order ${matched.orderId} for ${claim.symbol} '
                  'ended in state "${matched.state}" with 0 fills.',
              matchedOrder: matched,
              matchedPosition: pos,
              shouldRetryOrder: false,
            ),
          );
          continue;
        }
      }

      // Fallback: only when no order record matched AND no explicit brokerOrderId
      // failed to resolve, check if the broker holds an open position for a
      // BUY claim. Never override a working/open matched order.
      if (matched == null &&
          !hasOrderId &&
          claim.side == 'BUY' &&
          pos != null &&
          pos.signedQuantity > 0) {
        outcomes.add(
          ReconciliationOutcome(
            claim: claim,
            status: ExecutionReconciliationStatus.matched,
            suggestedAction: ExecutionRecoveryAction.adopt,
            reason: 'Open broker position found for ${claim.symbol} '
                '(qty ${pos.signedQuantity}); adopt into local tracking.',
            matchedPosition: pos,
            shouldRetryOrder: false,
          ),
        );
        continue;
      }

      outcomes.add(
        ReconciliationOutcome(
          claim: claim,
          status: ExecutionReconciliationStatus.unknown,
          suggestedAction: ExecutionRecoveryAction.dismiss,
          reason: 'No definitive broker order or position found for '
              '${claim.symbol} (${claim.side}). Verify at broker before retrying.',
          matchedPosition: pos,
          shouldRetryOrder: false,
        ),
      );
    }

    return ReconciliationReport(
      reconciledAt: timestamp,
      isPaperMode: false,
      brokerageSource: brokerageSource,
      outcomes: outcomes,
      errorMessage: safeBrokerError,
    );
  }

  /// Converts reconciliation outcomes into redacted [AutoTradeGateDecision]
  /// records suitable for `AutoTradeGateAuditService`.
  static List<AutoTradeGateDecision> toAuditDecisions(
    ReconciliationReport report,
  ) {
    return report.outcomes
        .where((o) => o.status != ExecutionReconciliationStatus.matched)
        .map(
          (o) => AutoTradeGateDecision(
            symbol: o.claim.symbol.isNotEmpty ? o.claim.symbol : 'CYCLE',
            timestamp: report.reconciledAt,
            trigger: 'reconciliation',
            category: o.status == ExecutionReconciliationStatus.rejected
                ? AutoTradeGateCategory.riskGuard
                : AutoTradeGateCategory.other,
            passed: false,
            reason: AutoTradeGateAuditService.redactReason(
              '[${o.status.name}] ${o.reason}',
            ),
            action: o.claim.side,
            isPaperMode: report.isPaperMode,
            brokerageSource: report.brokerageSource,
          ),
        )
        .toList();
  }

  /// Applies a 1-tap recovery action (`adopt`, `sync`, or `dismiss`) strictly
  /// to the Firestore execution claim document. Never submits or retries a
  /// live brokerage order.
  static Future<bool> applyRecoveryAction({
    required DocumentReference? userDocRef,
    required ReconciliationOutcome outcome,
    required ExecutionRecoveryAction action,
  }) async {
    if (userDocRef == null || action == ExecutionRecoveryAction.none) {
      return false;
    }

    final String nextStatus;
    switch (action) {
      case ExecutionRecoveryAction.adopt:
        nextStatus = 'completed';
      case ExecutionRecoveryAction.sync:
        nextStatus = outcome.status.name;
      case ExecutionRecoveryAction.dismiss:
        nextStatus = 'dismissed';
      case ExecutionRecoveryAction.none:
        return false;
    }

    try {
      await userDocRef
          .collection(outcome.claim.collectionName)
          .doc(outcome.claim.docId)
          .set(
        {
          'status': nextStatus,
          'reconciledStatus': outcome.status.name,
          'recoveryAction': action.name,
          'reconciledReason':
              AutoTradeGateAuditService.redactReason(outcome.reason),
          'updatedAt': FieldValue.serverTimestamp(),
          if (action == ExecutionRecoveryAction.adopt)
            'completedAt': FieldValue.serverTimestamp(),
          if (outcome.matchedOrder != null)
            'brokerOrderId': outcome.matchedOrder!.orderId,
        },
        SetOptions(merge: true),
      );
      return true;
    } catch (e) {
      debugPrint(
        'Failed to apply reconciliation recovery action: '
        '${AutoTradeGateAuditService.redactReason(e.toString())}',
      );
      return false;
    }
  }
}

double _parseDouble(dynamic value) {
  if (value is num) {
    final d = value.toDouble();
    return d.isFinite ? d : 0.0;
  }
  if (value is String) {
    final d = double.tryParse(value);
    if (d != null && d.isFinite) return d;
  }
  return 0.0;
}
