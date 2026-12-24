/// Non-UI models for bounded, privacy-safe notification delivery observability
/// and deterministic content-experiment summaries.
///
/// Explicitly distinguishes provider acceptance (FCM) and Firestore queue writes
/// (`mail_queue`, `sms_queue`, `webhook_queue`, in-app history) from confirmed
/// device delivery or display.
class NotificationChannelHealth {
  final String channel;
  final int attempted;
  final int providerAccepted;
  final int queued;
  final int suppressed;
  final int failed;
  final double? providerAcceptRate;
  final String status;

  const NotificationChannelHealth({
    required this.channel,
    required this.attempted,
    required this.providerAccepted,
    required this.queued,
    required this.suppressed,
    required this.failed,
    required this.providerAcceptRate,
    required this.status,
  });

  factory NotificationChannelHealth.fromJson(Map<String, dynamic> json) {
    return NotificationChannelHealth(
      channel: json['channel'] as String? ?? 'unknown',
      attempted: (json['attempted'] as num?)?.toInt() ?? 0,
      providerAccepted: (json['providerAccepted'] as num?)?.toInt() ?? 0,
      queued: (json['queued'] as num?)?.toInt() ?? 0,
      suppressed: (json['suppressed'] as num?)?.toInt() ?? 0,
      failed: (json['failed'] as num?)?.toInt() ?? 0,
      providerAcceptRate: (json['providerAcceptRate'] as num?)?.toDouble(),
      status: json['status'] as String? ?? 'no_traffic',
    );
  }

  Map<String, dynamic> toJson() => {
        'channel': channel,
        'attempted': attempted,
        'providerAccepted': providerAccepted,
        'queued': queued,
        'suppressed': suppressed,
        'failed': failed,
        'providerAcceptRate': providerAcceptRate,
        'status': status,
      };
}

/// Retention policy metadata returned by `getNotificationDeliveryHealth`.
class NotificationRetentionMetadata {
  final int policyDays;
  final String pruningSchedule;
  final String ttlField;

  const NotificationRetentionMetadata({
    this.policyDays = 30,
    this.pruningSchedule = 'every 24 hours',
    this.ttlField = 'expiresAt',
  });

  factory NotificationRetentionMetadata.fromJson(Map<String, dynamic> json) {
    return NotificationRetentionMetadata(
      policyDays: (json['policyDays'] as num?)?.toInt() ?? 30,
      pruningSchedule: json['pruningSchedule'] as String? ?? 'every 24 hours',
      ttlField: json['ttlField'] as String? ?? 'expiresAt',
    );
  }

  Map<String, dynamic> toJson() => {
        'policyDays': policyDays,
        'pruningSchedule': pruningSchedule,
        'ttlField': ttlField,
      };
}

/// Aggregate outcome summary for a single notification content experiment.
class NotificationExperimentSummary {
  final String experimentId;
  final Map<String, Map<String, int>> variants;

  const NotificationExperimentSummary({
    required this.experimentId,
    required this.variants,
  });

  factory NotificationExperimentSummary.fromJson(Map<String, dynamic> json) {
    final rawVariants = json['variants'];
    final parsed = <String, Map<String, int>>{};
    if (rawVariants is Map) {
      rawVariants.forEach((variantKey, metricsValue) {
        if (metricsValue is Map) {
          final inner = <String, int>{};
          metricsValue.forEach((k, v) {
            if (v is num) {
              inner[k.toString()] = v.toInt();
            }
          });
          parsed[variantKey.toString()] = inner;
        }
      });
    }
    return NotificationExperimentSummary(
      experimentId: json['experimentId'] as String? ?? '',
      variants: parsed,
    );
  }

  Map<String, dynamic> toJson() => {
        'experimentId': experimentId,
        'variants': variants,
      };
}

/// Top-level diagnostic health summary returned by
/// `getNotificationDeliveryHealth`.
class NotificationDeliveryHealth {
  static const String providerAcceptedOrQueuedBoundary =
      'provider_accepted_or_queued_only';

  final int windowDays;
  final DateTime generatedAt;
  final String deliveryBoundary;
  final bool confirmedDeviceDisplaySupported;
  final NotificationRetentionMetadata retention;
  final int attempted;
  final int providerAccepted;
  final int queued;
  final int suppressed;
  final int failed;
  final Map<String, int> suppressedBreakdown;
  final List<NotificationChannelHealth> channels;
  final Map<String, int> failureCategories;
  final List<NotificationExperimentSummary> experiments;
  final bool killSwitchActive;

  const NotificationDeliveryHealth({
    required this.windowDays,
    required this.generatedAt,
    required this.deliveryBoundary,
    required this.confirmedDeviceDisplaySupported,
    required this.retention,
    required this.attempted,
    required this.providerAccepted,
    required this.queued,
    required this.suppressed,
    required this.failed,
    required this.suppressedBreakdown,
    required this.channels,
    required this.failureCategories,
    required this.experiments,
    required this.killSwitchActive,
  });

  factory NotificationDeliveryHealth.fromJson(Map<String, dynamic> json) {
    final totals = (json['totals'] is Map)
        ? Map<String, dynamic>.from(json['totals'] as Map)
        : <String, dynamic>{};

    final rawSuppressed = totals['suppressedBreakdown'];
    final suppressedBreakdown = <String, int>{};
    if (rawSuppressed is Map) {
      rawSuppressed.forEach((k, v) {
        if (v is num) {
          suppressedBreakdown[k.toString()] = v.toInt();
        }
      });
    }

    final rawFailures = json['failureCategories'];
    final failureCategories = <String, int>{};
    if (rawFailures is Map) {
      rawFailures.forEach((k, v) {
        if (v is num) {
          failureCategories[k.toString()] = v.toInt();
        }
      });
    }

    final rawChannels = json['channels'] as List<dynamic>? ?? const [];
    final channels = rawChannels
        .whereType<Map>()
        .map(
          (item) => NotificationChannelHealth.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList();

    final rawExperiments = json['experiments'] as List<dynamic>? ?? const [];
    final experiments = rawExperiments
        .whereType<Map>()
        .map(
          (item) => NotificationExperimentSummary.fromJson(
            Map<String, dynamic>.from(item),
          ),
        )
        .toList();

    final retentionJson = (json['retention'] is Map)
        ? Map<String, dynamic>.from(json['retention'] as Map)
        : <String, dynamic>{};

    final rawGeneratedAt = json['generatedAt'] as String?;
    final generatedAt = rawGeneratedAt != null
        ? DateTime.tryParse(rawGeneratedAt) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)
        : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    return NotificationDeliveryHealth(
      windowDays: (json['windowDays'] as num?)?.toInt() ?? 7,
      generatedAt: generatedAt,
      deliveryBoundary: json['deliveryBoundary'] as String? ??
          providerAcceptedOrQueuedBoundary,
      confirmedDeviceDisplaySupported:
          json['confirmedDeviceDisplaySupported'] as bool? ?? false,
      retention: NotificationRetentionMetadata.fromJson(retentionJson),
      attempted: (totals['attempted'] as num?)?.toInt() ?? 0,
      providerAccepted: (totals['providerAccepted'] as num?)?.toInt() ?? 0,
      queued: (totals['queued'] as num?)?.toInt() ?? 0,
      suppressed: (totals['suppressed'] as num?)?.toInt() ?? 0,
      failed: (totals['failed'] as num?)?.toInt() ?? 0,
      suppressedBreakdown: suppressedBreakdown,
      channels: channels,
      failureCategories: failureCategories,
      experiments: experiments,
      killSwitchActive: json['killSwitchActive'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'windowDays': windowDays,
        'generatedAt': generatedAt.toUtc().toIso8601String(),
        'deliveryBoundary': deliveryBoundary,
        'confirmedDeviceDisplaySupported': confirmedDeviceDisplaySupported,
        'retention': retention.toJson(),
        'totals': {
          'attempted': attempted,
          'providerAccepted': providerAccepted,
          'queued': queued,
          'suppressed': suppressed,
          'failed': failed,
          'suppressedBreakdown': suppressedBreakdown,
        },
        'channels': channels.map((c) => c.toJson()).toList(),
        'failureCategories': failureCategories,
        'experiments': experiments.map((e) => e.toJson()).toList(),
        'killSwitchActive': killSwitchActive,
      };
}

/// Deterministic content-experiment assignment result (copy/formatting only).
class NotificationExperimentAssignment {
  final String experimentId;
  final String variant;
  final bool assigned;
  final String reason;

  const NotificationExperimentAssignment({
    required this.experimentId,
    required this.variant,
    required this.assigned,
    required this.reason,
  });

  /// Deterministic FNV-1a bucketing for client-side copy metadata preview.
  /// Always falls back to `'control'` when opted out or kill switch is active.
  static NotificationExperimentAssignment assign({
    required String userId,
    String experimentId = 'trade_signal_copy_v1',
    bool contentExperimentsEnabled = true,
    bool experimentOptOut = false,
    bool killSwitchActive = false,
    int trafficPercent = 50,
  }) {
    if (killSwitchActive) {
      return NotificationExperimentAssignment(
        experimentId: experimentId,
        variant: 'control',
        assigned: false,
        reason: 'kill_switch',
      );
    }
    if (experimentOptOut || !contentExperimentsEnabled) {
      return NotificationExperimentAssignment(
        experimentId: experimentId,
        variant: 'control',
        assigned: false,
        reason: 'opted_out',
      );
    }
    final input = '$experimentId:$userId';
    var hash = 0x811c9dc5;
    for (var i = 0; i < input.length; i++) {
      hash ^= input.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final bucket = hash % 100;
    final variant = bucket < trafficPercent ? 'concise' : 'control';
    return NotificationExperimentAssignment(
      experimentId: experimentId,
      variant: variant,
      assigned: true,
      reason: 'assigned',
    );
  }
}
