import 'package:cloud_firestore/cloud_firestore.dart';

class TradeSignalNotification {
  final String id;
  final String symbol;
  final String signal; // BUY, SELL, HOLD
  final String interval;
  final double? price;
  final double? confidence;
  final DateTime timestamp;
  final String title;
  final String body;
  final bool read;
  final Map<String, dynamic>? indicators;
  final Map<String, dynamic>? data;

  TradeSignalNotification({
    required this.id,
    required this.symbol,
    required this.signal,
    required this.interval,
    this.price,
    this.confidence,
    required this.timestamp,
    required this.title,
    required this.body,
    required this.read,
    this.indicators,
    this.data,
  });

  /// Returns true when this notification represents a pending auto-trade
  /// approval request (including legacy Firestore records missing `data.type`).
  bool get isPendingApproval {
    final type = data?['type']?.toString();
    final eventType = data?['eventType']?.toString();
    return type == 'agentic_approval' ||
        type == 'pending_approval' ||
        type == 'auto_trade_approval' ||
        eventType == 'pending_approval' ||
        title.contains('Approval Needed');
  }

  /// Optional Firestore proposal identifier for approval deep links.
  String? get proposalId {
    final id = data?['proposalId']?.toString().trim();
    return (id != null && id.isNotEmpty) ? id : null;
  }

  /// Optional backend event subtype (e.g. `emergency_stop`, `daily_summary`).
  String? get eventType => data?['eventType']?.toString().trim();

  /// Returns true when this notification represents a macro regime shift alert.
  bool get isMacroAlert {
    final type = data?['type']?.toString();
    return type == 'macro_alert' ||
        type == 'macro_shift' ||
        title.contains('Macro Regime Shift');
  }

  /// Returns true when this notification represents an investor group chat message.
  bool get isGroupMessage => data?['type']?.toString() == 'group_message';

  /// Optional investor group identifier for group chat deep links.
  String? get groupId {
    final id = data?['groupId']?.toString().trim();
    return (id != null && id.isNotEmpty) ? id : null;
  }

  factory TradeSignalNotification.fromDocument(DocumentSnapshot doc) {
    // print(doc.data());
    final data = doc.data() as Map<String, dynamic>;
    final rawPayload = data['data'];
    return TradeSignalNotification(
      id: doc.id,
      symbol: data['symbol'] ?? '',
      signal: data['signal'] ?? '',
      interval: data['interval'] ?? '1d',
      price: (data['price'] as num?)?.toDouble(),
      confidence: (data['confidence'] as num?)?.toDouble(),
      timestamp: (data['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      title: data['title'] ?? '',
      body: data['body'] ?? '',
      read: data['read'] ?? false,
      indicators: data['indicators'] as Map<String, dynamic>?,
      data: rawPayload is Map ? Map<String, dynamic>.from(rawPayload) : null,
    );
  }
}
