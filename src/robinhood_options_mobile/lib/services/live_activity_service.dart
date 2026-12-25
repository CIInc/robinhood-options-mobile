import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/services/home_widget_service.dart';

/// Service managing iOS ActivityKit Live Activities and Dynamic Island widgets
/// for real-time option positions and 0DTE trailing stops.
class LiveActivityService {
  static const MethodChannel _channel =
      MethodChannel('com.realizealpha.live_activity');

  static final LiveActivityService instance = LiveActivityService._internal();
  factory LiveActivityService() => instance;

  LiveActivityService._internal();

  /// Visible for testing to inject mock channel or test state
  @visibleForTesting
  LiveActivityService.withChannel(MethodChannel channel) {
    // testing constructor
  }

  final Map<String, OptionLiveActivitySession> _activeSessions = {};
  bool _balancesMasked = false;

  bool get balancesMasked => _balancesMasked;

  final ValueNotifier<Map<String, OptionLiveActivitySession>>
      activeSessionsNotifier =
      ValueNotifier<Map<String, OptionLiveActivitySession>>({});

  /// Updates global balance-masking state and immediately pushes masked or
  /// unmasked payloads for all active Live Activity sessions.
  Future<void> setBalancesMasked(bool masked) async {
    _balancesMasked = masked;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      for (final session in _activeSessions.values) {
        try {
          await _channel.invokeMethod<void>(
            'updateLiveActivity',
            session.toChannelPayload(maskBalances: _balancesMasked),
          );
        } catch (e) {
          debugPrint(
              'LiveActivityService: Failed to sync privacy mask for ${session.positionId}: $e');
        }
      }
    }
    _notifyListeners();
  }

  /// Checks if iOS Live Activities are supported and enabled on the current device.
  Future<bool> isSupported() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) {
      return false;
    }
    try {
      final bool? enabled =
          await _channel.invokeMethod<bool>('areActivitiesEnabled');
      return enabled ?? false;
    } on PlatformException catch (e) {
      debugPrint('LiveActivityService: areActivitiesEnabled error: $e');
      return false;
    } catch (e) {
      debugPrint('LiveActivityService: unexpected error checking support: $e');
      return false;
    }
  }

  /// Checks if an option position is currently tracked by an active Live Activity.
  bool isPositionTracked(String positionId) {
    return _activeSessions.containsKey(positionId);
  }

  /// Returns the active tracking session for a position if one exists.
  OptionLiveActivitySession? getSession(String positionId) {
    return _activeSessions[positionId];
  }

  /// Returns a list of all current tracking sessions.
  List<OptionLiveActivitySession> getAllSessions() {
    return _activeSessions.values.toList();
  }

  /// Starts a Live Activity for the specified option position.
  Future<OptionLiveActivitySession?> startOptionPositionActivity(
    OptionAggregatePosition position, {
    double trailingStopPercent = 0.0,
    double? initialPeakPrice,
  }) async {
    try {
      OptionLiveActivitySession session =
          OptionLiveActivitySession.fromPosition(
        position,
        trailingStopPercent: trailingStopPercent,
        customInitialPeakPrice: initialPeakPrice,
      );

      String? activityId;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final payload = session.toChannelPayload(maskBalances: _balancesMasked);
        activityId =
            await _channel.invokeMethod<String>('startLiveActivity', payload);
      } else {
        // Mock activity ID for non-iOS platforms (e.g. testing / demo / mac)
        activityId = 'mock_activity_${position.id}';
      }

      if (activityId != null) {
        session = session.copyWithActivityId(activityId);
      }

      _activeSessions[position.id] = session;
      _notifyListeners();
      debugPrint(
          'LiveActivityService: Started activity for ${position.symbol} (ID: $activityId)');
      return session;
    } on PlatformException catch (e) {
      debugPrint('LiveActivityService: Failed to start Live Activity: $e');
      return null;
    } catch (e) {
      debugPrint('LiveActivityService: Unexpected error starting activity: $e');
      return null;
    }
  }

  /// Updates an active Live Activity session with refreshed quote/market data.
  Future<OptionLiveActivitySession?> updateOptionPositionActivity(
    String positionId,
    OptionAggregatePosition position,
  ) async {
    final existingSession = _activeSessions[positionId];
    if (existingSession == null) return null;

    try {
      final updatedSession = existingSession.copyWithUpdatedPosition(position);

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _channel.invokeMethod<void>(
          'updateLiveActivity',
          updatedSession.toChannelPayload(maskBalances: _balancesMasked),
        );
      }

      _activeSessions[positionId] = updatedSession;
      _notifyListeners();
      return updatedSession;
    } on PlatformException catch (e) {
      debugPrint('LiveActivityService: Failed to update Live Activity: $e');
      return existingSession;
    } catch (e) {
      debugPrint('LiveActivityService: Unexpected error updating activity: $e');
      return existingSession;
    }
  }

  /// Starts a Live Activity for the specified futures position.
  Future<OptionLiveActivitySession?> startFuturesPositionActivity(
    Map<String, dynamic> position, {
    double trailingStopPercent = 0.0,
    double? initialPeakPrice,
  }) async {
    try {
      OptionLiveActivitySession session =
          OptionLiveActivitySession.fromFuturesPosition(
        position,
        trailingStopPercent: trailingStopPercent,
        customInitialPeakPrice: initialPeakPrice,
      );

      String? activityId;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final payload = session.toChannelPayload(maskBalances: _balancesMasked);
        activityId =
            await _channel.invokeMethod<String>('startLiveActivity', payload);
      } else {
        activityId = 'mock_futures_activity_${session.positionId}';
      }

      if (activityId != null) {
        session = session.copyWithActivityId(activityId);
      }

      _activeSessions[session.positionId] = session;
      _notifyListeners();
      debugPrint(
          'LiveActivityService: Started futures activity for ${session.symbol} (ID: $activityId)');
      return session;
    } on PlatformException catch (e) {
      debugPrint(
          'LiveActivityService: Failed to start futures Live Activity: $e');
      return null;
    } catch (e) {
      debugPrint(
          'LiveActivityService: Unexpected error starting futures activity: $e');
      return null;
    }
  }

  /// Updates an active futures Live Activity session with refreshed data.
  Future<OptionLiveActivitySession?> updateFuturesPositionActivity(
    String positionId,
    Map<String, dynamic> position,
  ) async {
    final existingSession = _activeSessions[positionId];
    if (existingSession == null) return null;

    try {
      final updatedSession =
          existingSession.copyWithUpdatedFuturesPosition(position);

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _channel.invokeMethod<void>(
          'updateLiveActivity',
          updatedSession.toChannelPayload(maskBalances: _balancesMasked),
        );
      }

      _activeSessions[positionId] = updatedSession;
      _notifyListeners();
      return updatedSession;
    } on PlatformException catch (e) {
      debugPrint(
          'LiveActivityService: Failed to update futures Live Activity: $e');
      return existingSession;
    } catch (e) {
      debugPrint(
          'LiveActivityService: Unexpected error updating futures activity: $e');
      return existingSession;
    }
  }

  /// Starts a Live Activity tracking an active Auto-Trade ATR trailing-stop
  /// / profit-ratchet session.
  Future<OptionLiveActivitySession?> startAutoTradeAtrStopActivity({
    required String positionId,
    required String symbol,
    required double currentPrice,
    required double averageEntryPrice,
    required double quantity,
    required double atrValue,
    double atrStopMultiplier = 1.5,
    double? peakPrice,
    String ratchetPhase = 'Normal',
    bool isShort = false,
  }) async {
    try {
      var session = OptionLiveActivitySession.forAutoTradeAtrStop(
        positionId: positionId,
        symbol: symbol,
        currentPrice: currentPrice,
        averageEntryPrice: averageEntryPrice,
        quantity: quantity,
        atrValue: atrValue,
        atrStopMultiplier: atrStopMultiplier,
        peakPrice: peakPrice,
        ratchetPhase: ratchetPhase,
        isShort: isShort,
      );

      String? activityId;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        activityId = await _channel.invokeMethod<String>(
          'startLiveActivity',
          session.toChannelPayload(maskBalances: _balancesMasked),
        );
      } else {
        activityId = 'mock_atr_activity_$positionId';
      }
      if (activityId != null) {
        session = session.copyWithActivityId(activityId);
      }
      _activeSessions[positionId] = session;
      _notifyListeners();
      return session;
    } catch (e) {
      debugPrint(
          'LiveActivityService: Failed to start ATR stop Live Activity: $e');
      return null;
    }
  }

  /// Starts a Live Activity tracking a 0DTE option expiration countdown.
  Future<OptionLiveActivitySession?> startZeroDteCountdownActivity(
    OptionAggregatePosition position, {
    required DateTime expirationTimestamp,
    double trailingStopPercent = 10.0,
    double? initialPeakPrice,
  }) async {
    try {
      var session = OptionLiveActivitySession.forZeroDteCountdown(
        position,
        expirationTimestamp: expirationTimestamp,
        trailingStopPercent: trailingStopPercent,
        customInitialPeakPrice: initialPeakPrice,
      );

      String? activityId;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        activityId = await _channel.invokeMethod<String>(
          'startLiveActivity',
          session.toChannelPayload(maskBalances: _balancesMasked),
        );
      } else {
        activityId = 'mock_0dte_activity_${position.id}';
      }
      if (activityId != null) {
        session = session.copyWithActivityId(activityId);
      }
      _activeSessions[position.id] = session;
      _notifyListeners();
      return session;
    } catch (e) {
      debugPrint(
          'LiveActivityService: Failed to start 0DTE countdown activity: $e');
      return null;
    }
  }

  /// Starts a Live Activity for a pending Auto-Trade approval proposal.
  Future<OptionLiveActivitySession?> startPendingApprovalActivity({
    required String proposalId,
    required String symbol,
    required String actionLabel,
    required double currentPrice,
    required double estimatedValue,
    required DateTime expiresAt,
    String strategy = 'Approval Required',
  }) async {
    try {
      var session = OptionLiveActivitySession.forPendingApproval(
        proposalId: proposalId,
        symbol: symbol,
        actionLabel: actionLabel,
        currentPrice: currentPrice,
        estimatedValue: estimatedValue,
        expiresAt: expiresAt,
        strategy: strategy,
      );

      String? activityId;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        activityId = await _channel.invokeMethod<String>(
          'startLiveActivity',
          session.toChannelPayload(maskBalances: _balancesMasked),
        );
      } else {
        activityId = 'mock_approval_activity_$proposalId';
      }
      if (activityId != null) {
        session = session.copyWithActivityId(activityId);
      }
      _activeSessions[proposalId] = session;
      _notifyListeners();
      return session;
    } catch (e) {
      debugPrint('LiveActivityService: Failed to start approval activity: $e');
      return null;
    }
  }

  /// Starts a Live Activity for a multi-leg combo / spread position.
  Future<OptionLiveActivitySession?> startComboSpreadActivity({
    required String comboId,
    required String symbol,
    required String strategy,
    required String expirationDate,
    required int dte,
    required double quantity,
    required bool isCredit,
    required double netEntryPrice,
    required double netMarkPrice,
    required double breakevenDistancePercent,
    double trailingStopPercent = 15.0,
  }) async {
    try {
      var session = OptionLiveActivitySession.forComboSpread(
        comboId: comboId,
        symbol: symbol,
        strategy: strategy,
        expirationDate: expirationDate,
        dte: dte,
        quantity: quantity,
        isCredit: isCredit,
        netEntryPrice: netEntryPrice,
        netMarkPrice: netMarkPrice,
        breakevenDistancePercent: breakevenDistancePercent,
        trailingStopPercent: trailingStopPercent,
      );

      String? activityId;
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        activityId = await _channel.invokeMethod<String>(
          'startLiveActivity',
          session.toChannelPayload(maskBalances: _balancesMasked),
        );
      } else {
        activityId = 'mock_combo_activity_$comboId';
      }
      if (activityId != null) {
        session = session.copyWithActivityId(activityId);
      }
      _activeSessions[comboId] = session;
      _notifyListeners();
      return session;
    } catch (e) {
      debugPrint(
          'LiveActivityService: Failed to start combo spread activity: $e');
      return null;
    }
  }

  /// Updates trailing stop percentage for an existing active session.
  Future<OptionLiveActivitySession?> updateTrailingStopPercent(
    String positionId,
    double newPercent,
  ) async {
    final existingSession = _activeSessions[positionId];
    if (existingSession == null) return null;

    try {
      final updatedSession =
          existingSession.copyWithTrailingStopPercent(newPercent);

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _channel.invokeMethod<void>(
          'updateLiveActivity',
          updatedSession.toChannelPayload(maskBalances: _balancesMasked),
        );
      }

      _activeSessions[positionId] = updatedSession;
      _notifyListeners();
      return updatedSession;
    } on PlatformException catch (e) {
      debugPrint('LiveActivityService: Failed to update stop percent: $e');
      return existingSession;
    } catch (e) {
      debugPrint('LiveActivityService: Unexpected error: $e');
      return existingSession;
    }
  }

  /// Ends a Live Activity session for an option position.
  Future<bool> endOptionPositionActivity(String positionId) async {
    final existingSession = _activeSessions[positionId];
    if (existingSession == null) return false;

    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        await _channel.invokeMethod<void>('endLiveActivity', {
          'positionId': positionId,
          'activityId': existingSession.activityId,
        });
      }

      _activeSessions.remove(positionId);
      _notifyListeners();
      debugPrint(
          'LiveActivityService: Ended activity for position: $positionId');
      return true;
    } on PlatformException catch (e) {
      debugPrint('LiveActivityService: Failed to end Live Activity: $e');
      _activeSessions.remove(positionId);
      _notifyListeners();
      return false;
    } catch (e) {
      debugPrint('LiveActivityService: Unexpected error ending activity: $e');
      _activeSessions.remove(positionId);
      _notifyListeners();
      return false;
    }
  }

  /// Returns true when trailing-stop alerts are currently snoozed via the
  /// iOS/Android widget action.
  Future<bool> isTrailingStopSnoozed({DateTime? now}) async {
    final until = await HomeWidgetService.readTrailingStopSnoozeUntil(now: now);
    return until != null;
  }

  /// Automatically dismisses expired `pendingApproval` and `zeroDteCountdown`
  /// Live Activity sessions. Returns the number of sessions ended.
  Future<int> cleanupExpiredActivities({DateTime? now}) async {
    final ref = now ?? DateTime.now();
    final expiredIds = <String>[];
    for (final entry in _activeSessions.entries) {
      final session = entry.value;
      final isExpirable =
          session.sessionKind == LiveActivitySessionKind.pendingApproval ||
              session.sessionKind == LiveActivitySessionKind.zeroDteCountdown;
      final expiry = session.expirationTimestamp;
      if (isExpirable && expiry != null && !expiry.isAfter(ref)) {
        expiredIds.add(entry.key);
      }
    }
    for (final id in expiredIds) {
      await endOptionPositionActivity(id);
    }
    return expiredIds.length;
  }

  /// Ends all active Live Activities.
  Future<void> endAllActivities() async {
    final positionIds = _activeSessions.keys.toList();
    for (final id in positionIds) {
      await endOptionPositionActivity(id);
    }
  }

  void _notifyListeners() {
    activeSessionsNotifier.value = Map.unmodifiable(_activeSessions);
  }

  @visibleForTesting
  void clearInternalState() {
    _activeSessions.clear();
    _notifyListeners();
  }
}
