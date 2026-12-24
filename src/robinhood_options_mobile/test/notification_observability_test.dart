import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/notification_delivery_observability.dart';
import 'package:robinhood_options_mobile/services/notification_observability_service.dart';

void main() {
  group('NotificationDeliveryHealth model', () {
    test('parses and serializes delivery health summary accurately', () {
      final raw = <String, dynamic>{
        'windowDays': 7,
        'generatedAt': '2026-12-22T12:00:00.000Z',
        'deliveryBoundary': 'provider_accepted_or_queued_only',
        'confirmedDeviceDisplaySupported': false,
        'retention': {
          'policyDays': 30,
          'pruningSchedule': 'every 24 hours',
          'ttlField': 'expiresAt',
        },
        'totals': {
          'attempted': 20,
          'providerAccepted': 15,
          'queued': 4,
          'suppressed': 3,
          'failed': 1,
          'suppressedBreakdown': {
            'suppressed_quiet_hours': 2,
            'suppressed_critical_gate': 1,
          },
        },
        'channels': [
          {
            'channel': 'push',
            'attempted': 16,
            'providerAccepted': 15,
            'queued': 0,
            'suppressed': 2,
            'failed': 1,
            'providerAcceptRate': 0.9375,
            'status': 'degraded',
          },
          {
            'channel': 'email',
            'attempted': 4,
            'providerAccepted': 0,
            'queued': 4,
            'suppressed': 1,
            'failed': 0,
            'providerAcceptRate': 1.0,
            'status': 'healthy',
          },
        ],
        'failureCategories': {
          'unregistered_token': 1,
        },
        'experiments': [
          {
            'experimentId': 'trade_signal_copy_v1',
            'variants': {
              'control': {'provider_accepted': 7},
              'concise': {'provider_accepted': 8},
            },
          },
        ],
        'killSwitchActive': false,
      };

      final parsed = NotificationDeliveryHealth.fromJson(raw);
      expect(parsed.windowDays, 7);
      expect(
        parsed.deliveryBoundary,
        NotificationDeliveryHealth.providerAcceptedOrQueuedBoundary,
      );
      expect(parsed.confirmedDeviceDisplaySupported, isFalse);
      expect(parsed.retention.policyDays, 30);
      expect(parsed.attempted, 20);
      expect(parsed.providerAccepted, 15);
      expect(parsed.queued, 4);
      expect(parsed.suppressed, 3);
      expect(parsed.failed, 1);
      expect(parsed.channels.length, 2);
      expect(parsed.channels.first.status, 'degraded');
      expect(parsed.failureCategories['unregistered_token'], 1);
      expect(parsed.experiments.first.experimentId, 'trade_signal_copy_v1');

      final roundTrip = NotificationDeliveryHealth.fromJson(parsed.toJson());
      expect(roundTrip.providerAccepted, 15);
      expect(roundTrip.queued, 4);
      expect(roundTrip.retention.ttlField, 'expiresAt');
    });
  });

  group('NotificationExperimentAssignment', () {
    test('is deterministic and respects opt-out and kill switch', () {
      final first = NotificationExperimentAssignment.assign(userId: 'u-123');
      final second = NotificationExperimentAssignment.assign(userId: 'u-123');
      expect(first.variant, second.variant);
      expect(first.assigned, isTrue);
      expect(first.reason, 'assigned');

      final optedOut = NotificationExperimentAssignment.assign(
        userId: 'u-123',
        experimentOptOut: true,
      );
      expect(optedOut.variant, 'control');
      expect(optedOut.assigned, isFalse);
      expect(optedOut.reason, 'opted_out');

      final disabled = NotificationExperimentAssignment.assign(
        userId: 'u-123',
        contentExperimentsEnabled: false,
      );
      expect(disabled.variant, 'control');
      expect(disabled.reason, 'opted_out');

      final killed = NotificationExperimentAssignment.assign(
        userId: 'u-123',
        killSwitchActive: true,
      );
      expect(killed.variant, 'control');
      expect(killed.assigned, isFalse);
      expect(killed.reason, 'kill_switch');
    });
  });

  group('NotificationObservabilityService', () {
    test('validates input bounds and invokes callable with filters', () async {
      Map<String, dynamic>? captured;
      final service = NotificationObservabilityService(
        caller: (params) async {
          captured = params;
          return {
            'windowDays': params['days'],
            'generatedAt': '2026-12-22T12:00:00.000Z',
            'deliveryBoundary': 'provider_accepted_or_queued_only',
            'confirmedDeviceDisplaySupported': false,
            'retention': {'policyDays': 30},
            'totals': {'attempted': 5, 'providerAccepted': 5},
            'channels': [],
            'failureCategories': {},
            'experiments': [],
            'killSwitchActive': false,
          };
        },
      );

      final result = await service.getDeliveryHealth(
        days: 14,
        channel: 'push',
        experimentId: 'trade_signal_copy_v1',
      );
      expect(captured, {
        'days': 14,
        'channel': 'push',
        'experimentId': 'trade_signal_copy_v1',
      });
      expect(result.windowDays, 14);
      expect(result.providerAccepted, 5);

      expect(
        () => service.getDeliveryHealth(days: 0),
        throwsArgumentError,
      );
      expect(
        () => service.getDeliveryHealth(days: 31),
        throwsArgumentError,
      );
      expect(
        () => service.getDeliveryHealth(channel: 'invalid'),
        throwsArgumentError,
      );
      expect(
        () => service.getDeliveryHealth(experimentId: 'BAD-ID!'),
        throwsArgumentError,
      );
    });
  });
}
