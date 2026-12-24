import 'package:cloud_functions/cloud_functions.dart';
import 'package:robinhood_options_mobile/model/notification_delivery_observability.dart';

/// Non-UI client service for retrieving privacy-safe aggregate notification
/// delivery health metrics from the `getNotificationDeliveryHealth` callable.
class NotificationObservabilityService {
  static const int minWindowDays = 1;
  static const int maxWindowDays = 30;
  static const List<String> allowedChannels = [
    'push',
    'in_app',
    'email',
    'sms',
    'webhook',
  ];

  final Future<Map<String, dynamic>> Function(Map<String, dynamic> params)
      _caller;

  NotificationObservabilityService({
    FirebaseFunctions? functions,
    Future<Map<String, dynamic>> Function(Map<String, dynamic> params)? caller,
  }) : _caller = caller ??
            ((params) async {
              final fns = functions ?? FirebaseFunctions.instance;
              final result =
                  await fns.httpsCallable('getNotificationDeliveryHealth').call(
                        params,
                      );
              final raw = result.data;
              if (raw is Map) {
                return Map<String, dynamic>.from(raw);
              }
              throw StateError(
                'Unexpected response type from getNotificationDeliveryHealth.',
              );
            });

  /// Fetch bounded aggregate delivery health for the requested window.
  ///
  /// Throws [ArgumentError] if [days], [channel], or [experimentId] are invalid.
  Future<NotificationDeliveryHealth> getDeliveryHealth({
    int days = 7,
    String? channel,
    String? experimentId,
  }) async {
    if (days < minWindowDays || days > maxWindowDays) {
      throw RangeError.range(
        days,
        minWindowDays,
        maxWindowDays,
        'days',
      );
    }
    if (channel != null && !allowedChannels.contains(channel)) {
      throw ArgumentError.value(
        channel,
        'channel',
        'Must be one of: ${allowedChannels.join(', ')}',
      );
    }
    if (experimentId != null &&
        !RegExp(r'^[a-z0-9_]{3,64}$').hasMatch(experimentId)) {
      throw ArgumentError.value(
        experimentId,
        'experimentId',
        'Must match ^[a-z0-9_]{3,64}\$',
      );
    }

    final params = <String, dynamic>{'days': days};
    if (channel != null) {
      params['channel'] = channel;
    }
    if (experimentId != null) {
      params['experimentId'] = experimentId;
    }

    final data = await _caller(params);
    return NotificationDeliveryHealth.fromJson(data);
  }
}
