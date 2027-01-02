import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/future_historicals.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/services/macro_event_blackout_service.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/futures_position_store.dart';
import 'package:robinhood_options_mobile/model/futures_strategy_config.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/services/agentic_approval_notification_service.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_background_service.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_brokerage_service_factory.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_run_journal.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/services/auto_trading_safety_guard.dart';
import 'package:robinhood_options_mobile/services/futures_entry_guard.dart';
import 'package:robinhood_options_mobile/services/futures_market_data_service.dart';
import 'package:robinhood_options_mobile/services/market_close_exit_tracker.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
import 'package:robinhood_options_mobile/services/strategy_drift_monitor_service.dart';

class FuturesAutoTradingProvider with ChangeNotifier {
  static final NumberFormat _priceFormat = NumberFormat.currency(
    symbol: '\$',
    decimalDigits: 2,
  );

  /// Formats a futures price with `$` and thousand separators (e.g. `$3,554.25`).
  @visibleForTesting
  static String formatExitPrice(double price) {
    if (!price.isFinite) return '—';
    return _priceFormat.format(price);
  }

  final FirebaseAnalytics _analytics;
  final RiskCircuitBreakerService? _riskCircuitBreakerService;
  final FuturesMarketDataService _marketDataService =
      FuturesMarketDataService();

  FuturesAutoTradingProvider({
    FirebaseAnalytics? analytics,
    RiskCircuitBreakerService? riskCircuitBreakerService,
  })  : _analytics = analytics ?? FirebaseAnalytics.instance,
        _riskCircuitBreakerService = riskCircuitBreakerService;

  FuturesTradingConfig _config =
      FuturesTradingConfig(strategyConfig: FuturesStrategyConfig());

  bool _isAutoTrading = false;
  bool _emergencyStopActivated = false;
  DateTime? _lastAutoTradeTime;
  Timer? _autoTradeTimer;
  DateTime? _nextAutoTradeTime;
  int _autoTradeCountdownSeconds = 0;

  final List<Map<String, dynamic>> _autoTradeHistory = [];
  final List<Map<String, dynamic>> _pendingOrders = [];
  final List<String> _activityLog = [];
  List<AutoTradeGateDecision> _gateDecisions = [];
  bool _gateDecisionsLoaded = false;

  List<AutoTradeGateDecision> get gateDecisions =>
      List.unmodifiable(_gateDecisions);

  /// Loads persisted Futures cycle gate decisions lazily.
  Future<void> loadGateDecisions({bool force = false}) async {
    if (_gateDecisionsLoaded && !force) return;
    _gateDecisionsLoaded = true;
    final loaded = await AutoTradeGateAuditService.load(
      key: AutoTradeGateAuditService.futuresStorageKey,
    );
    if (loaded.isEmpty && _gateDecisions.isEmpty) return;
    final merged = <AutoTradeGateDecision>[..._gateDecisions, ...loaded];
    merged.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    _gateDecisions = merged.length > AutoTradeGateAuditService.maxEntries
        ? merged.sublist(0, AutoTradeGateAuditService.maxEntries)
        : merged;
    notifyListeners();
  }

  /// Clears locally persisted Futures cycle gate decisions.
  Future<void> clearGateDecisions() async {
    _gateDecisions = [];
    await AutoTradeGateAuditService.clear(
      key: AutoTradeGateAuditService.futuresStorageKey,
    );
    notifyListeners();
  }

  void _recordGateDecision(AutoTradeGateDecision decision) {
    final combined = <AutoTradeGateDecision>[decision, ..._gateDecisions];
    combined.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    _gateDecisions = combined.length > AutoTradeGateAuditService.maxEntries
        ? combined.sublist(0, AutoTradeGateAuditService.maxEntries)
        : combined;
    unawaited(
      AutoTradeGateAuditService.recordBatch(
        [decision],
        key: AutoTradeGateAuditService.futuresStorageKey,
      ),
    );
  }

  final Map<String, Map<String, dynamic>> _latestSignals = {};
  static const String _highWaterMarksPrefsKey =
      'futures_trailing_high_water_marks_v1';
  static const String _emergencyStopPrefsKey = 'futures_emergency_stop_v1';
  bool _emergencyStopLoaded = false;
  final Map<String, double> _highWaterMarks = {}; // Tracking for Trailing Stop
  bool _highWaterMarksLoaded = false;
  final Map<String, Set<int>> _executedExitStages = {};
  final Map<String, int> _stalledCyclesByContract = {};
  final Set<String> _inFlightApprovalIds = {};
  final MarketCloseExitTracker _sessionCloseExitTracker =
      MarketCloseExitTracker(collectionName: 'futures_trading_exit_status');
  static const String _macroCachePrefsKey = 'futures_macro_assessment_v1';
  Map<String, dynamic>? _cachedMacroAssessment;
  Map<String, dynamic>? get cachedMacroAssessment => _cachedMacroAssessment;
  ExecutionDriftReport? _latestDriftReport;
  ExecutionDriftReport? get latestDriftReport => _latestDriftReport;

  /// Number of non-rejected Futures trades executed on the current local day.
  int get dailyTradeCount {
    final now = DateTime.now();
    var count = 0;
    for (final entry in _autoTradeHistory) {
      if (entry['rejected'] == true || entry['status'] == 'rejected') continue;
      final ts = DateTime.tryParse(entry['timestamp']?.toString() ?? '');
      if (ts != null &&
          ts.year == now.year &&
          ts.month == now.month &&
          ts.day == now.day) {
        count++;
      }
    }
    return count;
  }

  /// Whether the configured daily entry trade cap has been reached.
  bool get isDailyTradeLimitReached {
    final limit = _config.strategyConfig.dailyTradeLimit;
    return limit > 0 && dailyTradeCount >= limit;
  }

  /// Loads cached macro regime assessment from [SharedPreferences].
  Future<void> loadCachedMacroAssessment() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_macroCachePrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _cachedMacroAssessment = Map<String, dynamic>.from(decoded);
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Failed to load cached futures macro assessment: $e');
    }
  }

  /// Fetches and caches the current macro regime assessment from backend
  /// `getMacroAssessment` callable (falling back to cached state on failure).
  Future<Map<String, dynamic>?> fetchMacroAssessment() async {
    try {
      final callable =
          FirebaseFunctions.instance.httpsCallable('getMacroAssessment');
      final result = await callable.call({
        'marketIndexSymbol': _config.strategyConfig.marketIndexSymbol,
      });
      if (result.data is Map) {
        final data = Map<String, dynamic>.from(result.data as Map);
        _cachedMacroAssessment = data;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_macroCachePrefsKey, jsonEncode(data));
        notifyListeners();
        return data;
      }
    } catch (e) {
      _log('⚠️ Macro assessment fetch failed: $e');
    }
    return _cachedMacroAssessment;
  }

  /// Evaluates realized Futures execution drift against [baseline] and
  /// optionally auto-demotes live mode to Paper when drifting.
  Future<ExecutionDriftReport?> evaluateDriftAndAutoDemote({
    required DriftBaselineMetrics baseline,
    DocumentReference? userDocRef,
    double initialCapital = 10000.0,
  }) async {
    final realized = StrategyDriftMonitorService.computeRealizedMetrics(
      _autoTradeHistory,
      paperMode: _config.paperTradingMode,
      initialCapital: initialCapital,
    );
    final report = StrategyDriftMonitorService.evaluateDrift(
      realized,
      baseline,
    );
    _latestDriftReport = report;
    if (report.isDrifting &&
        !_config.paperTradingMode &&
        _config.autoDemoteToPaperOnDrift) {
      _log(
        '🛡️ Execution drift detected (${report.statusLabel}); '
        'auto-demoting Futures Auto-Trading to Paper mode.',
      );
      final demoted = _config.copyWith(paperTradingMode: true);
      if (userDocRef != null) {
        await updateConfig(demoted, userDocRef);
      } else {
        _config = demoted;
      }
    }
    notifyListeners();
    return report;
  }

  /// Non-mutating pre-flight simulation mirroring Stocks' `runDryRunCycle`.
  Future<DryRunSimulationResult> runDryRunCycle() async {
    final contracts = _config.strategyConfig.contractIds;
    final qualified = <String>[];
    for (final entry in _latestSignals.entries) {
      final signal = entry.value['signal']?.toString().toUpperCase();
      final strength =
          (entry.value['signalStrength'] as num?)?.toDouble() ?? 0.0;
      if ((signal == 'BUY' || signal == 'SELL') &&
          strength >= _config.strategyConfig.minSignalStrength) {
        qualified.add((entry.value['contractLabel'] ?? entry.key).toString());
      }
    }
    final riskGuardStatus = _emergencyStopActivated
        ? 'EMERGENCY_STOP'
        : (isDailyTradeLimitReached
            ? 'DAILY_LIMIT_REACHED'
            : (_config.strategyConfig.skipRiskGuard ? 'DISABLED' : 'READY'));
    return DryRunSimulationResult(
      success: !_emergencyStopActivated,
      signalsEvaluated: _latestSignals.length,
      qualifiedSignals: qualified.length,
      qualifiedSymbols: qualified,
      riskGuardStatus: riskGuardStatus,
      summary:
          'Evaluated ${contracts.length} contract${contracts.length == 1 ? '' : 's'}, '
          '${_latestSignals.length} cached signal${_latestSignals.length == 1 ? '' : 's'}, '
          '${qualified.length} qualified. Guard: $riskGuardStatus.',
      timestamp: DateTime.now(),
    );
  }

  /// Dispatches trade-lifecycle notifications & analytics honoring config flags.
  Future<void> _sendTradeNotification({
    required String eventType,
    required Map<String, dynamic> order,
  }) async {
    final shouldNotify = switch (eventType) {
      'buy' => _config.notifyOnBuy,
      'take_profit' => _config.notifyOnTakeProfit,
      'stop_loss' => _config.notifyOnStopLoss,
      'daily_summary' => _config.notifyDailySummary,
      _ => false,
    };
    if (!shouldNotify) return;
    final label =
        (order['contractLabel'] ?? order['symbol'] ?? order['contractId'] ?? '')
            .toString();
    _log('🔔 Notification [$eventType]: $label');
    try {
      await _analytics.logEvent(
        name: 'futures_trade_notification',
        parameters: {'event_type': eventType, 'contract': label},
      );
    } catch (_) {}
  }

  /// Records and notifies an end-of-day Futures auto-trading summary.
  Future<void> sendDailySummary(DocumentReference? userDocRef) async {
    if (!_config.notifyDailySummary) return;
    final tradesToday = dailyTradeCount;
    final pendingCount = _pendingOrders.length;
    await _sendTradeNotification(
      eventType: 'daily_summary',
      order: {
        'contractLabel': 'Daily Summary',
        'tradesToday': tradesToday,
        'pendingApprovals': pendingCount,
      },
    );
    _log(
      '📊 Futures daily summary: $tradesToday trade${tradesToday == 1 ? '' : 's'} today, '
      '$pendingCount pending approval${pendingCount == 1 ? '' : 's'}.',
    );
    if (userDocRef != null) {
      try {
        await userDocRef.collection('futures_daily_summaries').add({
          'tradesToday': tradesToday,
          'pendingApprovals': pendingCount,
          'paperMode': _config.paperTradingMode,
          'timestamp': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        _log('⚠️ Failed to persist futures daily summary: $e');
      }
    }
  }

  /// Loads the latest persisted session-close exit status record.
  Future<Map<String, dynamic>?> loadLatestSessionCloseExitStatus(
    DocumentReference? userDocRef,
  ) =>
      _sessionCloseExitTracker.loadLatest(userDocRef, onLog: _log);

  /// Atomically claims a session-close exit attempt for [trade].
  Future<bool> claimSessionCloseExitAttempt({
    required DocumentReference? userDocRef,
    required Map<String, dynamic> trade,
    required String tradeDocId,
    required DateTime tradingDate,
    required int quantity,
  }) async {
    final claimed = await _sessionCloseExitTracker.claimAttempt(
      userDocRef: userDocRef,
      trade: trade,
      tradeDocId: tradeDocId,
      tradingDate: tradingDate,
      quantity: quantity,
      onLog: _log,
    );
    return claimed != null;
  }

  /// Marks any missed session-close exits from prior sessions.
  Future<int> reconcileMissedSessionCloseExits({
    required DocumentReference? userDocRef,
    required List<Map<String, dynamic>> openTrades,
    DateTime? now,
  }) async {
    final effectiveNow = now ?? DateTime.now();
    var missedCount = 0;
    for (final trade in openTrades) {
      final id =
          (trade['firestoreId'] ?? trade['id'] ?? trade['contractId'] ?? '')
              .toString();
      if (id.isEmpty) continue;
      final result = await _sessionCloseExitTracker.markMissed(
        userDocRef: userDocRef,
        trade: trade,
        tradeDocId: id,
        tradingDate: effectiveNow,
        onLog: _log,
      );
      if (result != null) missedCount++;
    }
    return missedCount;
  }

  /// Approves multiple pending Futures proposals and returns a summary result.
  Future<BatchApprovalResult> batchApproveOrders({
    required List<Map<String, dynamic>> orders,
    required BuildContext context,
    required dynamic brokerageService,
    required DocumentReference? userDocRef,
  }) async {
    final successful = <String>[];
    final failed = <String>[];
    var dropped = 0;
    for (final order in List<Map<String, dynamic>>.from(orders)) {
      if (!_pendingOrders.contains(order)) {
        dropped++;
        continue;
      }
      if (!context.mounted) {
        dropped++;
        continue;
      }
      final label = (order['contractLabel'] ??
              order['symbol'] ??
              order['contractId'] ??
              'Contract')
          .toString();
      final beforeLen = _pendingOrders.length;
      await approvePendingOrder(
        order: order,
        context: context,
        brokerageService: brokerageService,
        userDocRef: userDocRef,
      );
      if (_pendingOrders.length < beforeLen) {
        successful.add(label);
      } else {
        failed.add(label);
      }
    }
    return BatchApprovalResult(
      totalRequested: orders.length,
      approvedCount: successful.length,
      failedCount: failed.length,
      droppedCount: dropped,
      successfulSymbols: successful,
      failedSymbols: failed,
    );
  }

  /// Rejects multiple pending Futures proposals in sequence.
  Future<void> batchRejectOrders({
    required List<Map<String, dynamic>> orders,
    required DocumentReference? userDocRef,
  }) async {
    for (final order in List<Map<String, dynamic>>.from(orders)) {
      if (!_pendingOrders.contains(order)) continue;
      await rejectPendingOrder(order, userDocRef);
    }
  }

  static const Duration cycleLeaseDuration = Duration(minutes: 5);

  /// Generates a deterministic Firestore document ID for idempotent Futures
  /// execution claims, mirroring Stock Auto-Trading.
  @visibleForTesting
  static String futuresExecutionClaimDocId({
    required String contractId,
    required String action,
    required String interval,
    String? timestamp,
  }) {
    final ts = timestamp ?? DateTime.now().toIso8601String().substring(0, 16);
    final raw = '${contractId}_${action.toUpperCase()}_${interval}_$ts';
    return raw.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  /// Acquires a Firestore cycle lease so overlapping timers or manual `Run Now`
  /// triggers cannot run concurrent Futures auto-trade cycles.
  @visibleForTesting
  static Future<bool> claimCycleLease({
    required DocumentReference? userDocRef,
    required String cycleId,
    DateTime? now,
    void Function(String)? onError,
  }) async {
    if (userDocRef == null) return true;
    final effectiveNow = now ?? DateTime.now();
    final leaseRef =
        userDocRef.collection('futures_auto_trading_locks').doc('active_cycle');
    try {
      return await userDocRef.firestore.runTransaction<bool>((tx) async {
        final snapshot = await tx.get(leaseRef);
        final data = snapshot.data();
        final expiresAtRaw = data?['expiresAt']?.toString();
        final expiresAt =
            expiresAtRaw != null ? DateTime.tryParse(expiresAtRaw) : null;
        if (expiresAt != null &&
            expiresAt.isAfter(effectiveNow) &&
            data?['cycleId'] != cycleId) {
          return false;
        }
        tx.set(
          leaseRef,
          {
            'cycleId': cycleId,
            'acquiredAt': effectiveNow.toIso8601String(),
            'expiresAt': effectiveNow.add(cycleLeaseDuration).toIso8601String(),
          },
          SetOptions(merge: true),
        );
        return true;
      });
    } catch (e) {
      onError?.call('⚠️ Failed to claim futures cycle lease: $e');
      return false;
    }
  }

  /// Releases the Firestore cycle lease held by [cycleId].
  @visibleForTesting
  static Future<void> releaseCycleLease({
    required DocumentReference? userDocRef,
    required String cycleId,
    void Function(String)? onError,
  }) async {
    if (userDocRef == null) return;
    final leaseRef =
        userDocRef.collection('futures_auto_trading_locks').doc('active_cycle');
    try {
      await userDocRef.firestore.runTransaction<void>((tx) async {
        final snapshot = await tx.get(leaseRef);
        if (snapshot.data()?['cycleId'] == cycleId) {
          tx.delete(leaseRef);
        }
      });
    } catch (e) {
      onError?.call('⚠️ Failed to release futures cycle lease: $e');
    }
  }

  /// Claims a single Futures signal/order execution inside a Firestore
  /// transaction so duplicate triggers cannot double-submit the same order.
  @visibleForTesting
  static Future<bool> claimFuturesSignalExecution({
    required DocumentReference? userDocRef,
    required String contractId,
    required String action,
    required String interval,
    String? timestamp,
    void Function(String)? onError,
  }) async {
    if (userDocRef == null) return true;
    final claimId = futuresExecutionClaimDocId(
      contractId: contractId,
      action: action,
      interval: interval,
      timestamp: timestamp,
    );
    final claimRef = userDocRef
        .collection('futures_auto_trading_execution_claims')
        .doc(claimId);
    try {
      return await userDocRef.firestore.runTransaction<bool>((tx) async {
        final snapshot = await tx.get(claimRef);
        final existing = snapshot.data();
        final status = existing?['status'];
        if (status == 'attempted' ||
            status == 'completed' ||
            status == 'unknown') {
          return false;
        }
        tx.set(
          claimRef,
          {
            'contractId': contractId,
            'action': action.toUpperCase(),
            'interval': interval,
            'status': 'attempted',
            'attemptedAt': FieldValue.serverTimestamp(),
            'attemptCount': ((existing?['attemptCount'] as num?) ?? 0) + 1,
            if (!snapshot.exists) 'createdAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
        return true;
      });
    } catch (e) {
      onError
          ?.call('⚠️ Failed to claim futures signal execution; skipping: $e');
      return false;
    }
  }

  /// Updates the lifecycle status (`completed` / `failed` / `unknown`) of a
  /// previously claimed Futures execution.
  @visibleForTesting
  static Future<void> updateFuturesSignalExecutionClaim({
    required DocumentReference? userDocRef,
    required String contractId,
    required String action,
    required String interval,
    String? timestamp,
    required String status,
    String? message,
    void Function(String)? onError,
  }) async {
    if (userDocRef == null) return;
    final claimId = futuresExecutionClaimDocId(
      contractId: contractId,
      action: action,
      interval: interval,
      timestamp: timestamp,
    );
    try {
      await userDocRef
          .collection('futures_auto_trading_execution_claims')
          .doc(claimId)
          .set(
        {
          'status': status,
          'updatedAt': FieldValue.serverTimestamp(),
          if (status == 'completed')
            'completedAt': FieldValue.serverTimestamp(),
          if (message != null) 'message': message,
        },
        SetOptions(merge: true),
      );
    } catch (e) {
      onError?.call('⚠️ Failed to update futures execution claim: $e');
    }
  }

  /// Evaluates Tiers 3–5 of the 5-tier sequential exit hierarchy for Futures:
  /// - Tier 5: Hard Catastrophic Stop (`movePct <= -catastrophicStopPercent`)
  /// - Tier 4: Macro Regime Stop (`enableMacroRegimeStop && isRiskOff`)
  /// - Tier 3: Stalled Session / Time Stop (`stalledCycles >= limit`)
  /// Returns the exit reason string when triggered, or `null` otherwise.
  @visibleForTesting
  static String? evaluateTieredExit({
    required FuturesStrategyConfig strategy,
    required double movePct,
    required bool isRiskOff,
    required int stalledCycles,
  }) {
    if (strategy.enableCatastrophicStop &&
        strategy.catastrophicStopPercent > 0 &&
        movePct <= -strategy.catastrophicStopPercent) {
      return 'Catastrophic Stop '
          '(${movePct.toStringAsFixed(2)}% <= '
          '-${strategy.catastrophicStopPercent.toStringAsFixed(1)}%)';
    }
    if (strategy.enableMacroRegimeStop && isRiskOff) {
      return 'Macro Regime Stop (Defensive/Risk-Off market regime)';
    }
    if (strategy.enableTimeThetaStop &&
        strategy.stalledSessionsStopLimit > 0 &&
        stalledCycles >= strategy.stalledSessionsStopLimit) {
      return 'Stalled Session Stop '
          '($stalledCycles >= ${strategy.stalledSessionsStopLimit} cycles)';
    }
    return null;
  }

  /// Resolves true account equity for risk-breaker drawdown math, preferring
  /// net liquidation value (`totalValue`), then `portfolioCash`, and falling
  /// back to `buyingPower` only when equity fields are absent.
  @visibleForTesting
  static double resolveAccountEquity(Account? account) {
    final total = account?.totalValue;
    if (total != null && total.isFinite && total > 0) return total;
    final cash = account?.portfolioCash;
    if (cash != null && cash.isFinite && cash > 0) return cash;
    final bp = account?.buyingPower;
    return (bp != null && bp.isFinite && bp > 0) ? bp : 0.0;
  }

  @visibleForTesting
  Map<String, double> get debugHighWaterMarks =>
      Map<String, double>.unmodifiable(_highWaterMarks);

  /// Loads persisted trailing-stop high-water marks from [SharedPreferences].
  Future<void> loadHighWaterMarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_highWaterMarksPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _highWaterMarks.clear();
          decoded.forEach((key, value) {
            final numVal = value is num
                ? value.toDouble()
                : double.tryParse(value?.toString() ?? '');
            if (numVal != null && numVal.isFinite && numVal > 0) {
              _highWaterMarks[key.toString()] = numVal;
            }
          });
        }
      }
      _highWaterMarksLoaded = true;
    } catch (e) {
      debugPrint('Failed to load futures high-water marks: $e');
    }
  }

  Future<void> _saveHighWaterMarks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _highWaterMarksPrefsKey,
        jsonEncode(_highWaterMarks),
      );
    } catch (e) {
      debugPrint('Failed to persist futures high-water marks: $e');
    }
  }

  void _updateHighWaterMark(String contractId, double value) {
    if (!value.isFinite || value <= 0) return;
    if (_highWaterMarks[contractId] == value) return;
    _highWaterMarks[contractId] = value;
    unawaited(_saveHighWaterMarks());
  }

  void _removeHighWaterMark(String contractId) {
    if (_highWaterMarks.remove(contractId) != null) {
      unawaited(_saveHighWaterMarks());
    }
  }

  /// Live-quote deviation threshold (%) matching Stock Auto-Trading BUY guard.
  static const double maxLiveQuoteDeviationPercent = 3.0;

  /// Returns `true` when [livePrice] deviates from [signalPrice] by more than
  /// [maxDeviationPercent] (default `3.0%`).
  static bool isLiveQuoteDeviationBlocked({
    required double signalPrice,
    required double livePrice,
    double maxDeviationPercent = maxLiveQuoteDeviationPercent,
  }) {
    return AutoTradingSafetyGuard.isLiveQuoteDeviationBlocked(
      signalPrice: signalPrice,
      livePrice: livePrice,
      maxDeviationFraction: maxDeviationPercent / 100.0,
    );
  }

  /// Applies [MacroRiskOffPolicy] to a proposed futures order quantity.
  /// Returns `0` when entries should be blocked.
  static int applyMacroRiskOffSizing({
    required int quantity,
    required MacroRiskOffPolicy policy,
    required double reduction,
    required bool isRiskOff,
  }) {
    return AutoTradingSafetyGuard.applyMacroRiskOffSizing(
      quantity: quantity,
      policy: policy,
      reduction: reduction,
      isRiskOff: isRiskOff,
    );
  }

  /// Computes realized P&L when closing [exitQty] contracts of an open
  /// position of signed size [currentQty] opened at [entryPrice].
  static double computeRealizedExitPnl({
    required double entryPrice,
    required double exitPrice,
    required double currentQty,
    required int exitQty,
    required double multiplier,
  }) {
    if (entryPrice <= 0 || exitPrice <= 0 || currentQty == 0 || exitQty <= 0) {
      return 0.0;
    }
    final effMult = multiplier > 0 ? multiplier : 1.0;
    return currentQty > 0
        ? (exitPrice - entryPrice) * exitQty * effMult
        : (entryPrice - exitPrice) * exitQty * effMult;
  }

  /// Evaluates dynamic ATR stop-loss / take-profit thresholds.
  /// Returns `'STOP_LOSS'`, `'TAKE_PROFIT'`, or `null`.
  static String? evaluateDynamicAtrExit({
    required double quantity,
    required double entryPrice,
    required double lastPrice,
    required double atrValue,
    required double atrStopMultiplier,
    required double atrProfitMultiplier,
  }) {
    if (quantity == 0 || entryPrice <= 0 || lastPrice <= 0 || atrValue <= 0) {
      return null;
    }
    final stopDist = atrValue * atrStopMultiplier;
    final profitDist = atrValue * atrProfitMultiplier;
    if (quantity > 0) {
      if (lastPrice <= entryPrice - stopDist) return 'STOP_LOSS';
      if (lastPrice >= entryPrice + profitDist) return 'TAKE_PROFIT';
    } else {
      if (lastPrice >= entryPrice + stopDist) return 'STOP_LOSS';
      if (lastPrice <= entryPrice - profitDist) return 'TAKE_PROFIT';
    }
    return null;
  }

  /// Converts Robinhood [FutureHistoricals] bars into a clean cache payload.
  static Map<String, dynamic>? buildHistoricalsCachePayload(
    FutureHistoricals? historicals,
  ) {
    final points = historicals?.historicals;
    if (points == null || points.isEmpty) return null;
    final timestamps = <int>[];
    final opens = <double>[];
    final highs = <double>[];
    final lows = <double>[];
    final closes = <double>[];
    final volumes = <double>[];
    for (final p in points) {
      final ts = p.beginsAt?.millisecondsSinceEpoch;
      final open = p.openPrice;
      final high = p.highPrice;
      final low = p.lowPrice;
      final close = p.closePrice;
      if (ts == null ||
          open == null ||
          high == null ||
          low == null ||
          close == null) {
        continue;
      }
      timestamps.add(ts ~/ 1000);
      opens.add(open);
      highs.add(high);
      lows.add(low);
      closes.add(close);
      volumes.add(p.volume.toDouble());
    }
    if (timestamps.isEmpty) return null;
    return {
      'timestamps': timestamps,
      'opens': opens,
      'highs': highs,
      'lows': lows,
      'closes': closes,
      'volumes': volumes,
      'source': 'robinhood',
    };
  }

  FuturesTradingConfig get config => _config;
  bool get isAutoTrading => _isAutoTrading;
  bool get emergencyStopActivated => _emergencyStopActivated;
  DateTime? get lastAutoTradeTime => _lastAutoTradeTime;
  DateTime? get nextAutoTradeTime => _nextAutoTradeTime;
  int get autoTradeCountdownSeconds => _autoTradeCountdownSeconds;
  List<Map<String, dynamic>> get autoTradeHistory => _autoTradeHistory;
  List<Map<String, dynamic>> get pendingOrders => _pendingOrders;
  List<String> get activityLog => _activityLog;
  Map<String, Map<String, dynamic>> get latestSignals =>
      Map.unmodifiable(_latestSignals);

  void clearLog() {
    _activityLog.clear();
    notifyListeners();
  }

  static const Map<String, String> _defaultYahooSymbolMap = {
    'ES': 'ES=F',
    'MES': 'MES=F',
    'NQ': 'NQ=F',
    'MNQ': 'MNQ=F',
    'YM': 'YM=F',
    'MYM': 'MYM=F',
    'RTY': 'RTY=F',
    'M2K': 'M2K=F',
    'CL': 'CL=F',
    'MCL': 'MCL=F',
    'GC': 'GC=F',
    'MGC': 'MGC=F',
    '1OZ': 'GC=F',
    'SI': 'SI=F',
    'SIL': 'SIL=F',
    'SIC': 'SI=F',
    'NG': 'NG=F',
    'MNG': 'NG=F',
    'HG': 'HG=F',
    'MHG': 'MHG=F',
    'ZB': 'ZB=F',
    'ZN': 'ZN=F',
    'ZF': 'ZF=F',
    'ZC': 'ZC=F',
    'ZW': 'ZW=F',
    'ZS': 'ZS=F',
    '6E': 'EURUSD=X',
    'M6E': 'EURUSD=X',
    '6B': 'GBPUSD=X',
    'M6B': 'GBPUSD=X',
    '6A': 'AUDUSD=X',
    'M6A': 'AUDUSD=X',
    '6J': 'JPYUSD=X',
    'M6J': 'JPYUSD=X',
    'MBT': 'BTC-USD',
    'MET': 'ETH-USD',
    'BTC': 'BTC-USD',
    'ETH': 'ETH-USD',
  };

  void _log(String message) {
    debugPrint(message);
    final now = DateTime.now();
    final timeStr =
        "${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}";
    _activityLog.insert(0, '[$timeStr] $message');
    if (_activityLog.length > 200) {
      _activityLog.removeLast();
    }
    notifyListeners();
  }

  bool _configLoaded = false;
  bool get hasLoadedConfig => _configLoaded;

  void loadConfigFromUser(FuturesTradingConfig? config) {
    _config =
        config ?? FuturesTradingConfig(strategyConfig: FuturesStrategyConfig());
    _configLoaded = true;
    _log('Futures config loaded');
    _analytics.logEvent(name: 'futures_auto_trading_config_loaded');
    notifyListeners();
  }

  Future<void> updateConfig(
    FuturesTradingConfig newConfig,
    DocumentReference userDocRef,
  ) async {
    _config = newConfig;
    _configLoaded = true;
    try {
      await userDocRef.update({
        'futuresTradingConfig': newConfig.toJson(),
      });
      _log('Settings saved');
      _analytics.logEvent(name: 'futures_auto_trading_config_updated');
    } catch (e) {
      _log('Failed to save settings: $e');
      _analytics.logEvent(
        name: 'futures_auto_trading_config_update_failed',
        parameters: {'error': e.toString()},
      );
    }
    unawaited(
      AgenticTradingBackgroundService.syncFuturesScheduling(
        enabled: AgenticTradingBackgroundService
            .canScheduleFuturesBackgroundAutoTrading(
          autoTradeEnabled: newConfig.autoTradeEnabled,
          hasContracts: newConfig.strategyConfig.contractIds.isNotEmpty,
          hasQuoteSource: true,
        ),
      ),
    );
    notifyListeners();
  }

  void initializeAutoTradeTimer() {
    final interval = _config.checkIntervalMinutes;
    _nextAutoTradeTime = DateTime.now().add(Duration(minutes: interval));
    _autoTradeCountdownSeconds = interval * 60;
    notifyListeners();
  }

  bool tickAutoTradeCountdown() {
    if (_nextAutoTradeTime == null) return false;
    final remaining = _nextAutoTradeTime!.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) {
      resetAutoTradeCountdownForNextCycle();
      return true;
    }
    _autoTradeCountdownSeconds = remaining;
    notifyListeners();
    return false;
  }

  void resetAutoTradeCountdownForNextCycle() {
    final interval = _config.checkIntervalMinutes;
    _nextAutoTradeTime = DateTime.now().add(Duration(minutes: interval));
    _autoTradeCountdownSeconds = interval * 60;
    notifyListeners();
  }

  /// Update the auto-trade countdown (called from settings widget to manually set countdown)
  void updateAutoTradeCountdown(DateTime nextTime, int secondsRemaining) {
    _nextAutoTradeTime = nextTime;
    _autoTradeCountdownSeconds = secondsRemaining;
    notifyListeners();
  }

  /// Loads persisted emergency stop state from SharedPreferences and Firestore.
  Future<void> loadEmergencyStopState({DocumentReference? userDocRef}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final localValue = prefs.getBool(_emergencyStopPrefsKey);
      if (localValue != null) {
        _emergencyStopActivated = localValue;
      }
      if (userDocRef != null) {
        final snap = await userDocRef.get();
        final data = snap.data() as Map<String, dynamic>?;
        final remoteValue = data?['futuresEmergencyStopActivated'];
        if (remoteValue is bool) {
          _emergencyStopActivated = remoteValue;
          await prefs.setBool(_emergencyStopPrefsKey, remoteValue);
        }
      }
      _emergencyStopLoaded = true;
    } catch (e) {
      debugPrint('Failed to load futures emergency stop state: $e');
    }
  }

  Future<void> _persistEmergencyStop(
    bool value, {
    DocumentReference? userDocRef,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_emergencyStopPrefsKey, value);
    } catch (e) {
      debugPrint('Failed to persist futures emergency stop locally: $e');
    }
    if (userDocRef != null) {
      try {
        await userDocRef.set(
          {'futuresEmergencyStopActivated': value},
          SetOptions(merge: true),
        );
      } catch (e) {
        _log('⚠️ Failed to persist futures emergency stop to Firestore: $e');
      }
    }
  }

  /// Activates emergency stop to halt all auto-trading
  void activateEmergencyStop({DocumentReference? userDocRef}) {
    _emergencyStopActivated = true;
    _emergencyStopLoaded = true;
    unawaited(_persistEmergencyStop(true, userDocRef: userDocRef));
    _analytics.logEvent(
      name: 'futures_auto_trading_emergency_stop',
      parameters: {'reason': 'manual_activation'},
    );
    _log('🛑 Emergency stop activated');
    notifyListeners();
  }

  /// Deactivates emergency stop to resume auto-trading
  void deactivateEmergencyStop({DocumentReference? userDocRef}) {
    _emergencyStopActivated = false;
    _emergencyStopLoaded = true;
    unawaited(_persistEmergencyStop(false, userDocRef: userDocRef));
    _analytics.logEvent(
        name: 'futures_auto_trading_emergency_stop_deactivated');
    _log('▶️ Emergency stop deactivated');
    notifyListeners();
  }

  @override
  void dispose() {
    _autoTradeTimer?.cancel();
    super.dispose();
  }

  /// Prepopulate Firestore cache for futures market data
  /// Reduces initial latency and avoids server rate limiting
  /// Call this at app startup or when configuring new contracts
  Future<void> prepopulateCacheForContracts({
    List<String>? contractIds,
    String interval = '1d',
  }) async {
    final symbols = contractIds ?? _config.strategyConfig.contractIds;
    if (symbols.isEmpty) {
      _log('No contracts configured for cache prepopulation');
      return;
    }

    _log('📥 Prepopulating cache for ${symbols.length} contracts...');
    final yahooSymbols = symbols
        .map((id) => _resolveYahooSymbol(
              contractId: id,
              contract: {'id': id},
            ))
        .toList();

    await _marketDataService.prepopulateCache(
      symbols: yahooSymbols,
      interval: interval,
    );
  }

  void startAutoTradeTimer({
    required BuildContext context,
    required dynamic brokerageService,
    DocumentReference? userDocRef,
  }) {
    if (_autoTradeTimer != null && _autoTradeTimer!.isActive) {
      _log('Auto-trade timer already running');
      return;
    }
    _autoTradeTimer?.cancel();
    initializeAutoTradeTimer();
    _log('Auto-trade timer started (${_config.checkIntervalMinutes} min)');
    _autoTradeTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      final countdownReachedZero = tickAutoTradeCountdown();
      if (!countdownReachedZero) return;
      await runAutoTradeCycle(
        context: context,
        brokerageService: brokerageService,
        userDocRef: userDocRef,
      );
    });
  }

  bool _isInAllowedSession() {
    final rules = _config.strategyConfig.sessionRules;
    if (!rules.enforceTradingWindow) {
      return true;
    }

    if (rules.tradingWindowStart == null || rules.tradingWindowEnd == null) {
      return true;
    }

    final now = DateTime.now();
    if (!rules.allowWeekend &&
        (now.weekday == DateTime.saturday || now.weekday == DateTime.sunday)) {
      return false;
    }

    final startParts = rules.tradingWindowStart!.split(':');
    final endParts = rules.tradingWindowEnd!.split(':');
    if (startParts.length != 2 || endParts.length != 2) return true;

    final start = DateTime(now.year, now.month, now.day,
        int.parse(startParts[0]), int.parse(startParts[1]));
    final end = DateTime(now.year, now.month, now.day, int.parse(endParts[0]),
        int.parse(endParts[1]));

    if (end.isBefore(start)) {
      return now.isAfter(start) || now.isBefore(end);
    }
    return now.isAfter(start) && now.isBefore(end);
  }

  String _resolveYahooSymbol({
    required String contractId,
    required Map<String, dynamic> contract,
  }) {
    final overrides = _config.strategyConfig.symbolOverrides;
    if (overrides.containsKey(contractId)) {
      return overrides[contractId]!;
    }
    final rawSymbol = contract['rootSymbol']?.toString() ??
        contract['symbol']?.toString() ??
        contract['displaySymbol']?.toString();
    String? root = rawSymbol;
    if (rawSymbol != null) {
      final cleaned = rawSymbol.replaceAll('/', '').split(':').first;
      final match =
          RegExp(r'^([A-Z0-9]{1,4})[FGHJKMNQUVXZ]\d{2}$').firstMatch(cleaned);
      root = match != null ? match.group(1) : cleaned;
    }
    if (root != null && overrides.containsKey(root)) {
      return overrides[root]!;
    }
    if (root != null && _defaultYahooSymbolMap.containsKey(root)) {
      return _defaultYahooSymbolMap[root]!;
    }
    return root ?? contractId;
  }

  Future<String?> _resolveFuturesAccountId({
    required dynamic brokerageService,
    required dynamic brokerageUser,
    required AccountStore accountStore,
  }) async {
    if (accountStore.items.isEmpty) return null;
    final account = accountStore.items.first;
    try {
      final accounts = await brokerageService.getFuturesAccounts(
        brokerageUser,
        account,
      );
      final futures = (accounts as List)
          .firstWhere((a) => a['accountType'] == 'FUTURES', orElse: () => null);
      return futures != null ? futures['id']?.toString() : null;
    } catch (e) {
      _log('⚠️ Failed to resolve futures account: $e');
      return null;
    }
  }

  Future<void> runAutoTradeCycle({
    required BuildContext context,
    required dynamic brokerageService,
    DocumentReference? userDocRef,
  }) async {
    if (_isAutoTrading) {
      _log('⚠️ Futures auto-trade already in progress');
      return;
    }

    if (!_config.autoTradeEnabled) {
      _log('Futures auto-trade disabled');
      return;
    }

    if (_emergencyStopActivated) {
      _log('🛑 Emergency stop is active, skipping cycle');
      _recordGateDecision(
        AutoTradeGateDecision(
          symbol: 'CYCLE',
          timestamp: DateTime.now().toUtc(),
          trigger: 'foreground',
          category: AutoTradeGateCategory.emergencyStop,
          passed: false,
          reason: 'Emergency stop is active',
          isPaperMode: _config.paperTradingMode,
        ),
      );
      return;
    }

    if (!_emergencyStopLoaded) {
      await loadEmergencyStopState(userDocRef: userDocRef);
      if (!context.mounted) return;
    }

    if (_emergencyStopActivated) {
      _log('🛑 Emergency stop is active; skipping futures auto-trade cycle');
      _recordGateDecision(
        AutoTradeGateDecision(
          symbol: 'CYCLE',
          timestamp: DateTime.now().toUtc(),
          trigger: 'foreground',
          category: AutoTradeGateCategory.emergencyStop,
          passed: false,
          reason: 'Emergency stop is active',
          isPaperMode: _config.paperTradingMode,
        ),
      );
      return;
    }

    if (!_isInAllowedSession()) {
      _log('Futures auto-trade blocked by session rules');
      _recordGateDecision(
        AutoTradeGateDecision(
          symbol: 'CYCLE',
          timestamp: DateTime.now().toUtc(),
          trigger: 'foreground',
          category: AutoTradeGateCategory.marketHours,
          passed: false,
          reason: 'Futures session closed or outside allowed hours',
          isPaperMode: _config.paperTradingMode,
        ),
      );
      return;
    }

    final now = DateTime.now();
    final cooldown = Duration(minutes: _config.autoTradeCooldownMinutes);
    final isEntryCooldownActive = _lastAutoTradeTime != null &&
        now.difference(_lastAutoTradeTime!) < cooldown;
    if (isEntryCooldownActive) {
      _log('⏳ Entry cooldown active — monitoring open SL/TP only');
      final remaining =
          (cooldown - now.difference(_lastAutoTradeTime!)).inMinutes;
      _recordGateDecision(
        AutoTradeGateDecision(
          symbol: 'CYCLE',
          timestamp: DateTime.now().toUtc(),
          trigger: 'foreground',
          category: AutoTradeGateCategory.cooldown,
          passed: false,
          reason:
              'Cooldown active (${remaining < 0 ? 0 : remaining} min remaining)',
          isPaperMode: _config.paperTradingMode,
        ),
      );
    }

    final cycleId = 'futures_${DateTime.now().microsecondsSinceEpoch}';
    final leaseAcquired = await claimCycleLease(
      userDocRef: userDocRef,
      cycleId: cycleId,
    );
    if (!leaseAcquired) {
      _log('⚠️ Futures auto-trade cycle lease held by another run; skipping');
      _recordGateDecision(
        AutoTradeGateDecision(
          symbol: 'CYCLE',
          timestamp: DateTime.now().toUtc(),
          trigger: 'foreground',
          category: AutoTradeGateCategory.other,
          passed: false,
          reason: 'Cycle lease held by another run',
          isPaperMode: _config.paperTradingMode,
        ),
      );
      return;
    }
    if (!context.mounted) {
      await releaseCycleLease(userDocRef: userDocRef, cycleId: cycleId);
      return;
    }

    _isAutoTrading = true;
    notifyListeners();

    try {
      final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
      final accountStore = Provider.of<AccountStore>(context, listen: false);
      final futuresStore =
          Provider.of<FuturesPositionStore>(context, listen: false);
      final paperStore = Provider.of<PaperTradingStore>(context, listen: false);

      final isPaperMode = _config.paperTradingMode;
      final currentUser = userStore.currentUser;
      final quoteUser = isPaperMode
          ? AgenticTradingProvider.resolvePaperQuoteUser(
              userStore: userStore,
              source: _config.paperQuoteSource,
            )
          : currentUser;
      final quoteService = (isPaperMode &&
              quoteUser != null &&
              currentUser != null &&
              quoteUser.source != currentUser.source)
          ? (AgenticTradingBrokerageServiceFactory.forSource(
                quoteUser.source,
              ) ??
              brokerageService)
          : brokerageService;
      if (!isPaperMode && currentUser == null) {
        _log('❌ Missing brokerage user for live futures trading');
        return;
      }

      final contractIds = _config.strategyConfig.contractIds;
      if (contractIds.isEmpty) {
        _log('⚠️ No futures contracts configured for auto-trade');
        return;
      }

      final futuresAccountId = !isPaperMode
          ? await _resolveFuturesAccountId(
              brokerageService: brokerageService,
              brokerageUser: currentUser,
              accountStore: accountStore,
            )
          : null;

      if (!isPaperMode && futuresAccountId == null) {
        _log('❌ No futures account available');
        return;
      }

      if (!isPaperMode &&
          !AutoTradingSafetyGuard.isLiveAccountPinMatched(
            pinnedAccount: _config.liveAccountPin,
            activeAccountId: futuresAccountId,
          )) {
        _log(
          '🛡️ Live account pin mismatch: expected ${_config.liveAccountPin}, '
          'active $futuresAccountId. Blocking live futures cycle.',
        );
        return;
      }

      if (!_highWaterMarksLoaded) {
        await loadHighWaterMarks();
      }

      final riskBreaker = _riskCircuitBreakerService;
      if (!isPaperMode && riskBreaker != null) {
        final primaryAccount =
            accountStore.items.isNotEmpty ? accountStore.items.first : null;
        final equity = resolveAccountEquity(primaryAccount);
        var dayPnL = 0.0;
        for (final pos in futuresStore.items) {
          if (pos is Map) {
            final unrealized =
                double.tryParse(pos['unrealizedGain']?.toString() ?? '0') ??
                    0.0;
            final realized =
                double.tryParse(pos['realizedGain']?.toString() ?? '0') ?? 0.0;
            dayPnL += unrealized + realized;
          }
        }
        final dayPnLPercent = equity > 0 ? (dayPnL / equity) * 100.0 : 0.0;
        final riskResult = riskBreaker.evaluateRisk(
          equity: equity,
          dayPnL: dayPnL,
          dayPnLPercent: dayPnLPercent,
        );
        if (!riskResult.allowed) {
          _log(
            '🛑 Risk circuit breaker blocked live futures cycle: '
            '${riskResult.reason}',
          );
          unawaited(
            AgenticTradingRunJournal.record(
              event: 'futures_cycle_blocked',
              trigger: 'foreground',
              reason: 'circuit_breaker',
            ),
          );
          return;
        }
      }

      final liveBuyingPower = accountStore.items.isNotEmpty
          ? (accountStore.items.first.buyingPower ?? 0.0)
          : 0.0;
      final portfolioState = <String, dynamic>{
        'buyingPower': isPaperMode ? paperStore.cashBalance : liveBuyingPower,
        'cashAvailable': isPaperMode ? paperStore.cashBalance : liveBuyingPower,
      };

      if (isPaperMode) {
        for (final pos in paperStore.futuresPositions) {
          portfolioState[pos.contractId] = {
            'symbol': pos.symbol,
            'quantity': pos.quantity,
            'price': pos.avgPrice,
            'avgPrice': pos.avgPrice,
            'lastPrice': pos.lastPrice,
            'multiplier': pos.multiplier,
          };
        }
      } else {
        for (final pos in futuresStore.items) {
          if (pos is Map && pos['contractId'] != null) {
            final qty =
                double.tryParse(pos['quantity']?.toString() ?? '0') ?? 0;
            final avg =
                double.tryParse(pos['avgTradePrice']?.toString() ?? '0') ??
                    double.tryParse(pos['lastTradePrice']?.toString() ?? '0') ??
                    0;
            portfolioState[pos['contractId'].toString()] = {
              'symbol':
                  (pos['symbol'] ?? pos['rootSymbol'] ?? pos['contractId'])
                      .toString(),
              'quantity': qty,
              'price': avg,
              'avgPrice': avg,
              'multiplier':
                  double.tryParse(pos['multiplier']?.toString() ?? '1') ?? 1.0,
            };
          }
        }
      }

      // --- RISK MANAGEMENT & EXIT LOGIC ---
      final strategy = _config.strategyConfig;
      final autoExitEnabled = strategy.autoExitEnabled;
      final autoExitBuffer = strategy.autoExitBufferMinutes;
      final rules = strategy.sessionRules;
      bool isNearingSessionClose = false;

      if (autoExitEnabled &&
          rules.enforceTradingWindow &&
          rules.tradingWindowEnd != null) {
        final now = DateTime.now();
        final endParts = rules.tradingWindowEnd!.split(':');
        if (endParts.length == 2) {
          final end = DateTime(now.year, now.month, now.day,
              int.parse(endParts[0]), int.parse(endParts[1]));
          final timeToClose = end.difference(now).inMinutes;
          if (timeToClose > 0 && timeToClose <= autoExitBuffer) {
            isNearingSessionClose = true;
            _log(
                '🕒 Nearing session close ($timeToClose min). Closing all open positions.');
          }
        }
      }

      // Track existing positions to decide if we need to close them
      final activePositionEntries = portfolioState.entries
          .where((e) => e.value is Map && (e.value as Map)['quantity'] != 0)
          .toList();

      if (activePositionEntries.isEmpty) {
        _log('📊 No futures positions to monitor for SL/TP');
      }

      for (final entry in activePositionEntries) {
        final contractId = entry.key;
        final positionData = entry.value as Map;
        final qty = (positionData['quantity'] as num).toDouble();
        if (qty == 0) continue;
        final avgPrice = (positionData['price'] as num).toDouble();
        final displayLabel = (positionData['symbol'] ?? contractId).toString();

        // Check if we should exit this position
        bool shouldExit = isNearingSessionClose;
        String exitReason = 'Session Close Auto-Exit';
        double? lastPrice;

        if (!shouldExit) {
          // Prefer cached quote; fall back to live quoteService fetch instead
          // of silently comparing avgPrice against itself.
          if (!context.mounted) return;
          final quoteStore = Provider.of<QuoteStore>(context, listen: false);
          final quote = quoteStore.items.cast<Quote?>().firstWhere(
                (q) => q?.symbol == contractId || q?.symbol == displayLabel,
                orElse: () => null,
              );
          lastPrice = quote?.lastTradePrice?.toDouble();
          if ((lastPrice == null || !lastPrice.isFinite || lastPrice <= 0) &&
              quoteUser != null) {
            try {
              lastPrice = await quoteService.getFuturesQuote(
                quoteUser,
                contractId,
              );
            } catch (e) {
              _log('⚠️ SL/TP live quote fetch failed for $displayLabel: $e');
            }
          }
          if (lastPrice == null || !lastPrice.isFinite || lastPrice <= 0) {
            _log(
              '⚠️ SL/TP skipped for $displayLabel: no live quote available',
            );
            continue;
          }

          double? lossThreshold;
          double? profitThreshold;

          // Catastrophic Stop (Tier 5 hard safety floor — checked even during cooldown)
          final movePct = avgPrice > 0
              ? ((lastPrice - avgPrice) / avgPrice) * 100.0 * (qty > 0 ? 1 : -1)
              : 0.0;
          final catastrophicReason = evaluateTieredExit(
            strategy: strategy,
            movePct: movePct,
            isRiskOff: false,
            stalledCycles: 0,
          );
          if (catastrophicReason != null) {
            shouldExit = true;
            exitReason = catastrophicReason;
          }

          // Stop Loss Check
          if (!shouldExit && strategy.stopLossPct > 0) {
            lossThreshold = qty > 0
                ? avgPrice * (1 - strategy.stopLossPct / 100)
                : avgPrice * (1 + strategy.stopLossPct / 100);
            if ((qty > 0 && lastPrice <= lossThreshold) ||
                (qty < 0 && lastPrice >= lossThreshold)) {
              shouldExit = true;
              exitReason =
                  'Stop Loss (${formatExitPrice(lastPrice)} vs ${formatExitPrice(lossThreshold)})';
            }
          }

          // Take Profit Check
          if (!shouldExit && strategy.takeProfitPct > 0) {
            profitThreshold = qty > 0
                ? avgPrice * (1 + strategy.takeProfitPct / 100)
                : avgPrice * (1 - strategy.takeProfitPct / 100);
            if ((qty > 0 && lastPrice >= profitThreshold) ||
                (qty < 0 && lastPrice <= profitThreshold)) {
              shouldExit = true;
              exitReason =
                  'Take Profit (${formatExitPrice(lastPrice)} vs ${formatExitPrice(profitThreshold)})';
            }
          }

          final slText = lossThreshold != null
              ? 'SL ${formatExitPrice(lossThreshold)}'
              : 'SL off';
          final tpText = profitThreshold != null
              ? 'TP ${formatExitPrice(profitThreshold)}'
              : 'TP off';
          _log(
            '🛡️ SL/TP $displayLabel: ${formatExitPrice(lastPrice)} '
            '($slText · $tpText · ${movePct >= 0 ? '+' : ''}${movePct.toStringAsFixed(2)}%)',
          );

          // Trailing Stop Check (initial tracking) & Stalled Session tracking
          final prevHighWater = _highWaterMarks[contractId];
          final madeNewHigh = prevHighWater == null ||
              (qty > 0 && lastPrice > prevHighWater) ||
              (qty < 0 && lastPrice < prevHighWater);
          if (madeNewHigh) {
            _stalledCyclesByContract[contractId] = 0;
          } else {
            _stalledCyclesByContract[contractId] =
                (_stalledCyclesByContract[contractId] ?? 0) + 1;
          }

          if (strategy.trailingStopEnabled) {
            if (!_highWaterMarks.containsKey(contractId)) {
              _updateHighWaterMark(contractId, avgPrice);
            }
            if (qty > 0) {
              if (lastPrice > _highWaterMarks[contractId]!) {
                _updateHighWaterMark(contractId, lastPrice);
              }
            } else if (qty < 0) {
              if (lastPrice < _highWaterMarks[contractId]!) {
                _updateHighWaterMark(contractId, lastPrice);
              }
            }
          }
        }

        if (shouldExit) {
          final exitFillPrice =
              (lastPrice != null && lastPrice.isFinite && lastPrice > 0)
                  ? lastPrice
                  : avgPrice;
          _log('🛑 Risk Exit for $displayLabel: $exitReason');
          final exitMultiplier =
              (positionData['multiplier'] as num?)?.toDouble() ?? 1.0;
          final realizedExitPnl = computeRealizedExitPnl(
            entryPrice: avgPrice,
            exitPrice: exitFillPrice,
            currentQty: qty,
            exitQty: qty.abs().round(),
            multiplier: exitMultiplier,
          );
          final exitOrder = {
            'contractId': contractId,
            'contractLabel': displayLabel,
            'symbol': displayLabel,
            'action': qty > 0 ? 'SELL' : 'BUY',
            'quantity': qty.abs(),
            'entryPrice': avgPrice,
            'price': exitFillPrice,
            'multiplier': exitMultiplier,
            'reduceOnly': true,
            'pnl': realizedExitPnl,
            'timestamp': DateTime.now().toIso8601String(),
            'proposal': {
              'action': qty > 0 ? 'SELL' : 'BUY',
              'reason': exitReason
            },
          };

          final executed = await _executeOrder(
            order: exitOrder,
            isPaperMode: isPaperMode,
            brokerageService: brokerageService,
            brokerageUser: currentUser,
            futuresAccountId: futuresAccountId,
            paperStore: paperStore,
            userDocRef: userDocRef,
          );
          if (executed) {
            await _recordHistory(exitOrder, userDocRef);
            _lastAutoTradeTime = DateTime.now();
            _removeHighWaterMark(contractId);

            // Update portfolioState locally so we don't try to open another one this cycle
            portfolioState[contractId] = {'quantity': 0, 'price': 0};
          }
        }
      }
      // --- END RISK MANAGEMENT ---

      if (isEntryCooldownActive) {
        return;
      }
      if (isDailyTradeLimitReached) {
        _log(
          '⏸️ Daily trade limit reached '
          '($dailyTradeCount/${_config.strategyConfig.dailyTradeLimit}) '
          '— monitoring open SL/TP only',
        );
        return;
      }

      final fetchedContracts = quoteUser != null
          ? await quoteService.getFuturesContractsBySymbols(
              quoteUser,
              contractIds,
            )
          : const <dynamic>[];
      final usedFallbackContracts = fetchedContracts.isEmpty;
      final contracts = usedFallbackContracts
          ? contractIds.map((id) => {'id': id, 'symbol': id}).toList()
          : fetchedContracts;

      final quoteSourceLabel = (quoteUser != null && !usedFallbackContracts)
          ? quoteUser.source.name.toUpperCase()
          : (quoteUser != null
              ? '${quoteUser.source.name.toUpperCase()}→FALLBACK'
              : 'FALLBACK');
      _log(
        '▶️ Checking ${contracts.length} contract${contracts.length == 1 ? '' : 's'} '
        '(${isPaperMode ? 'PAPER · quotes: $quoteSourceLabel' : 'LIVE'})...',
      );
      for (final contract in contracts) {
        if (contract == null) continue;
        final contractId = contract['id']?.toString();
        if (contractId == null) continue;

        final contractLabel = contract['symbol']?.toString() ??
            contract['displaySymbol']?.toString() ??
            contractId;
        final yahooSymbol = _resolveYahooSymbol(
          contractId: contractId,
          contract: contract,
        );
        final multiplier =
            double.tryParse(contract['multiplier']?.toString() ?? '1') ?? 1.0;
        _log(
          '🔎 $contractLabel → $yahooSymbol '
          '(${_config.strategyConfig.interval})',
        );

        // Prepopulate Firestore cache with market data (preferring Robinhood
        // futures historicals when available to avoid Yahoo 429 limits).
        Map<String, dynamic>? rhBarPayload;
        if (quoteUser != null) {
          try {
            final iv = _config.strategyConfig.interval;
            final span = (iv == '1d' || iv == '1wk' || iv == '1mo')
                ? ChartDateSpan.year
                : (iv == '1h' ? ChartDateSpan.month : ChartDateSpan.day);
            final rhHistoricals = await quoteService.getFuturesHistoricals(
              quoteUser,
              contractId,
              chartDateSpanFilter: span,
            );
            rhBarPayload = buildHistoricalsCachePayload(rhHistoricals);
            if (rhBarPayload != null) {
              _log(
                '📥 Preloaded ${(rhBarPayload['timestamps'] as List).length} '
                'Robinhood bars for $contractLabel',
              );
            }
          } catch (_) {
            // Best-effort prefetch; backend market-data pipeline remains fallback.
          }
        }
        unawaited(_marketDataService.getMarketData(
          symbol: yahooSymbol,
          smaPeriodFast: _config.strategyConfig.smaPeriodFast,
          smaPeriodSlow: _config.strategyConfig.smaPeriodSlow,
          interval: _config.strategyConfig.interval,
        ));

        // Also prepopulate market index data for regime analysis
        final marketIndexSymbol = _config.strategyConfig.marketIndexSymbol;
        unawaited(_marketDataService.getMarketData(
          symbol: marketIndexSymbol,
          smaPeriodFast: _config.strategyConfig.smaPeriodFast,
          smaPeriodSlow: _config.strategyConfig.smaPeriodSlow,
          interval: '1d',
        ));

        final functions = FirebaseFunctions.instance;
        final callable = functions.httpsCallable('getFuturesSignals');
        HttpsCallableResult<dynamic> result;
        try {
          result = await callable.call({
            'symbol': yahooSymbol,
            'contractId': contractId,
            'interval': _config.strategyConfig.interval,
            'portfolioState': portfolioState,
            if (rhBarPayload != null) 'marketDataOverride': rhBarPayload,
            'config': {
              'tradeQuantity': _config.strategyConfig.tradeQuantity,
              'maxContracts': _config.strategyConfig.maxContracts,
              'maxNotional': _config.strategyConfig.maxNotional,
              'maxDailyLoss': _config.strategyConfig.maxDailyLoss,
              'minSignalStrength': _config.strategyConfig.minSignalStrength,
              'rsiPeriod': _config.strategyConfig.rsiPeriod,
              'rocPeriod': _config.strategyConfig.rocPeriod,
              'smaPeriodFast': _config.strategyConfig.smaPeriodFast,
              'smaPeriodSlow': _config.strategyConfig.smaPeriodSlow,
              'marketIndexSymbol': _config.strategyConfig.marketIndexSymbol,
              'enabledIndicators': _config.strategyConfig.enabledIndicators,
              'enableDynamicPositionSizing':
                  _config.strategyConfig.enableDynamicPositionSizing,
              'riskPerTrade': _config.strategyConfig.riskPerTrade,
              'atrMultiplier': _config.strategyConfig.atrMultiplier,
              'contractMultiplier': multiplier,
              'stopLossPct': _config.strategyConfig.stopLossPct,
              'takeProfitPct': _config.strategyConfig.takeProfitPct,
              'trailingStopEnabled': _config.strategyConfig.trailingStopEnabled,
              'trailingStopAtrMultiplier':
                  _config.strategyConfig.trailingStopAtrMultiplier,
              'skipRiskGuard': _config.strategyConfig.skipRiskGuard,
              'multiIntervalAnalysis':
                  _config.strategyConfig.multiIntervalAnalysis,
              'requireAllIndicatorsGreen':
                  _config.strategyConfig.requireAllIndicatorsGreen,
              'macroRiskOffPolicy':
                  _config.strategyConfig.macroRiskOffPolicy.name,
              'riskOffSizeReduction':
                  _config.strategyConfig.riskOffSizeReduction,
              'macroEventBlackoutEnabled':
                  _config.strategyConfig.macroEventBlackoutEnabled,
              'macroPreEventMinutes':
                  _config.strategyConfig.macroPreEventMinutes,
              'macroPostEventMinutes':
                  _config.strategyConfig.macroPostEventMinutes,
            },
          });
        } catch (e) {
          _log('❌ $contractLabel → $yahooSymbol call failed: $e');
          continue;
        }

        final data = Map<String, dynamic>.from(result.data as Map);

        final snapshotMulti = data['multiIndicatorResult'] is Map
            ? Map<String, dynamic>.from(data['multiIndicatorResult'] as Map)
            : const <String, dynamic>{};
        final snapshotProposal = data['proposal'] is Map
            ? Map<String, dynamic>.from(data['proposal'] as Map)
            : const <String, dynamic>{};
        final snapshotIndicators = snapshotMulti['indicators'] is Map
            ? Map<String, dynamic>.from(snapshotMulti['indicators'] as Map)
            : const <String, dynamic>{};
        var buyVotes = 0;
        var sellVotes = 0;
        var holdVotes = 0;
        final indicatorSignals = <String, String>{};
        for (final entry in snapshotIndicators.entries) {
          final v = entry.value;
          final sig = v is Map
              ? (v['signal']?.toString().toUpperCase() ?? 'HOLD')
              : 'HOLD';
          indicatorSignals[entry.key] = sig;
          if (sig == 'BUY') {
            buyVotes++;
          } else if (sig == 'SELL') {
            sellVotes++;
          } else {
            holdVotes++;
          }
        }
        _latestSignals[contractId] = {
          'contractId': contractId,
          'contractLabel': contractLabel,
          'symbol': yahooSymbol,
          'interval': _config.strategyConfig.interval,
          'status': data['status']?.toString() ?? 'unknown',
          'reason': data['reason']?.toString() ??
              snapshotProposal['reason']?.toString() ??
              '',
          'signal': snapshotProposal['action']?.toString() ??
              snapshotMulti['overallSignal']?.toString() ??
              'HOLD',
          'signalStrength':
              (snapshotMulti['signalStrength'] as num?)?.toDouble() ?? 0.0,
          'buyCount': buyVotes,
          'sellCount': sellVotes,
          'holdCount': holdVotes,
          'price': (snapshotProposal['price'] as num?)?.toDouble() ?? 0.0,
          'notional': (snapshotProposal['notional'] as num?)?.toDouble() ?? 0.0,
          'maxNotional': _config.strategyConfig.maxNotional,
          'dataSource': data['dataSource']?.toString() ??
              (rhBarPayload != null ? 'robinhood_override' : 'unknown'),
          'barCount': (data['barCount'] as num?)?.toInt() ??
              ((rhBarPayload?['closes'] as List?)?.length ?? 0),
          'indicatorSignals': indicatorSignals,
          'updatedAt': DateTime.now().toIso8601String(),
        };
        notifyListeners();

        // --- TRAILING STOP LOGIC (AFTER SIGNAL RETRIEVAL) ---
        final multiIndicator = data['multiIndicatorResult'] != null
            ? Map<String, dynamic>.from(data['multiIndicatorResult'] as Map)
            : null;
        final indicators = multiIndicator != null
            ? Map<String, dynamic>.from(multiIndicator['indicators'] as Map)
            : null;
        final atrValue = indicators != null && indicators['atr'] != null
            ? (indicators['atr']['value'] as num?)?.toDouble()
            : null;

        final position = portfolioState[contractId];
        final currentQty =
            position != null ? (position['quantity'] as num).toDouble() : 0.0;
        final currentPrice = (data['proposal'] != null)
            ? (data['proposal']['price'] as num).toDouble()
            : 0.0;

        if (strategy.macroEventBlackoutEnabled) {
          final blackout = MacroEventBlackoutService.evaluateBlackout(
            enabled: true,
            preEventMinutes: strategy.macroPreEventMinutes,
            postEventMinutes: strategy.macroPostEventMinutes,
          );
          if (blackout.isBlocked) {
            _log(
              '⏸️ $contractLabel blocked by macro blackout: '
              '${blackout.rejectionReason ?? 'Tier-1 macro catalyst'}',
            );
            continue;
          }
        }

        if (currentQty != 0 &&
            strategy.dynamicAtrStopsEnabled &&
            atrValue != null) {
          final atrExit = evaluateDynamicAtrExit(
            quantity: currentQty,
            entryPrice: (position?['price'] as num?)?.toDouble() ?? 0.0,
            lastPrice: currentPrice,
            atrValue: atrValue,
            atrStopMultiplier: strategy.atrStopMultiplier,
            atrProfitMultiplier: strategy.atrProfitMultiplier,
          );
          if (atrExit != null) {
            _log('🛑 Dynamic ATR $atrExit for $contractLabel @ $currentPrice');
            final entryPx = (position?['price'] as num?)?.toDouble() ?? 0.0;
            final realizedExitPnl = computeRealizedExitPnl(
              entryPrice: entryPx,
              exitPrice: currentPrice,
              currentQty: currentQty.toDouble(),
              exitQty: currentQty.abs().round(),
              multiplier: multiplier,
            );
            final exitOrder = {
              'contractId': contractId,
              'contractLabel': contractLabel,
              'symbol': contractLabel,
              'yahooSymbol': yahooSymbol,
              'action': currentQty > 0 ? 'SELL' : 'BUY',
              'quantity': currentQty.abs(),
              'entryPrice': entryPx,
              'price': currentPrice,
              'multiplier': multiplier,
              'pnl': realizedExitPnl,
              'timestamp': DateTime.now().toIso8601String(),
              'proposal': {
                'action': currentQty > 0 ? 'SELL' : 'BUY',
                'reason': 'Dynamic ATR $atrExit',
              },
            };
            final executed = await _executeOrder(
              order: exitOrder,
              isPaperMode: isPaperMode,
              brokerageService: brokerageService,
              brokerageUser: currentUser,
              futuresAccountId: futuresAccountId,
              paperStore: paperStore,
              userDocRef: userDocRef,
            );
            if (executed) {
              await _recordHistory(exitOrder, userDocRef);
              _lastAutoTradeTime = DateTime.now();
              _removeHighWaterMark(contractId);
              _executedExitStages.remove(contractId);
              portfolioState[contractId] = {'quantity': 0, 'price': 0};
            }
            continue;
          }
        }

        if (currentQty != 0 &&
            strategy.enablePartialExits &&
            strategy.exitStages.isNotEmpty) {
          final entryPrice = (position?['price'] as num?)?.toDouble() ?? 0.0;
          if (entryPrice > 0 && currentPrice > 0) {
            final gainPct = currentQty > 0
                ? ((currentPrice - entryPrice) / entryPrice) * 100
                : ((entryPrice - currentPrice) / entryPrice) * 100;
            final done = _executedExitStages.putIfAbsent(
              contractId,
              () => <int>{},
            );
            var remainingAbsQty = currentQty.abs().toInt();
            for (var s = 0; s < strategy.exitStages.length; s++) {
              final stage = strategy.exitStages[s];
              if (!done.contains(s) &&
                  remainingAbsQty > 0 &&
                  gainPct >= stage.profitTargetPercent) {
                final exitQty =
                    (remainingAbsQty * (stage.quantityPercent / 100.0))
                        .floor()
                        .clamp(1, remainingAbsQty);
                done.add(s);
                _log(
                  '🎯 Partial exit stage ${s + 1} for $contractLabel '
                  '($exitQty ctr / ${stage.quantityPercent.toStringAsFixed(0)}% @ '
                  '+${gainPct.toStringAsFixed(2)}%)',
                );
                final partialPnl = computeRealizedExitPnl(
                  entryPrice: entryPrice,
                  exitPrice: currentPrice,
                  currentQty: currentQty.toDouble(),
                  exitQty: exitQty,
                  multiplier: multiplier,
                );
                final partialOrder = {
                  'contractId': contractId,
                  'contractLabel': contractLabel,
                  'symbol': contractLabel,
                  'yahooSymbol': yahooSymbol,
                  'action': currentQty > 0 ? 'SELL' : 'BUY',
                  'quantity': exitQty,
                  'entryPrice': entryPrice,
                  'price': currentPrice,
                  'multiplier': multiplier,
                  'pnl': partialPnl,
                  'timestamp': DateTime.now().toIso8601String(),
                  'proposal': {
                    'action': currentQty > 0 ? 'SELL' : 'BUY',
                    'reason':
                        'Partial exit stage ${s + 1} (+${gainPct.toStringAsFixed(2)}%)',
                  },
                };
                final executed = await _executeOrder(
                  order: partialOrder,
                  isPaperMode: isPaperMode,
                  brokerageService: brokerageService,
                  brokerageUser: currentUser,
                  futuresAccountId: futuresAccountId,
                  paperStore: paperStore,
                  userDocRef: userDocRef,
                );
                if (!executed) continue;
                await _recordHistory(partialOrder, userDocRef);
                _lastAutoTradeTime = DateTime.now();
                remainingAbsQty -= exitQty;
                final signedRemaining = currentQty > 0
                    ? remainingAbsQty.toDouble()
                    : -remainingAbsQty.toDouble();
                portfolioState[contractId] = {
                  ...?((portfolioState[contractId] as Map?)
                      ?.cast<String, dynamic>()),
                  'quantity': signedRemaining,
                  'price': entryPrice,
                };
                if (remainingAbsQty <= 0) {
                  _removeHighWaterMark(contractId);
                  _executedExitStages.remove(contractId);
                }
              }
            }
          }
        }

        if (currentQty != 0 &&
            strategy.trailingStopEnabled &&
            atrValue != null) {
          final lastPrice = currentPrice;
          final trailEntryPxForGuard =
              (position?['price'] as num?)?.toDouble() ?? 0.0;
          final hasScaleMismatch = trailEntryPxForGuard > 0 &&
              lastPrice > 0 &&
              (lastPrice / trailEntryPxForGuard > 2.0 ||
                  trailEntryPxForGuard / lastPrice > 2.0);
          if (hasScaleMismatch) {
            _log(
              '⚠️ Skipping trailing stop for $contractLabel: price scale '
              'mismatch (last $lastPrice vs entry $trailEntryPxForGuard)',
            );
            _recordGateDecision(
              AutoTradeGateDecision(
                symbol: contractLabel,
                timestamp: DateTime.now().toUtc(),
                trigger: 'foreground',
                category: AutoTradeGateCategory.quoteDeviation,
                passed: false,
                reason:
                    'Trailing stop skipped: price scale mismatch ($lastPrice vs $trailEntryPxForGuard)',
                isPaperMode: isPaperMode,
              ),
            );
            continue;
          }

          final prevHwm = _highWaterMarks[contractId];
          if (prevHwm == null ||
              (prevHwm > 0 &&
                  lastPrice > 0 &&
                  (lastPrice / prevHwm > 2.0 || prevHwm / lastPrice > 2.0))) {
            _updateHighWaterMark(contractId, lastPrice);
          }

          if (currentQty > 0) {
            if (lastPrice > _highWaterMarks[contractId]!) {
              _updateHighWaterMark(contractId, lastPrice);
            }
          } else if (currentQty < 0) {
            if (lastPrice < _highWaterMarks[contractId]!) {
              _updateHighWaterMark(contractId, lastPrice);
            }
          }

          final stopDist = atrValue * strategy.trailingStopAtrMultiplier;
          final trailPrice = currentQty > 0
              ? _highWaterMarks[contractId]! - stopDist
              : _highWaterMarks[contractId]! + stopDist;

          if ((currentQty > 0 && lastPrice <= trailPrice) ||
              (currentQty < 0 && lastPrice >= trailPrice)) {
            _log(
                '🛑 Trailing Stop triggered for $contractId @ $lastPrice (Trail Price: $trailPrice)');
            final trailEntryPx =
                (position?['price'] as num?)?.toDouble() ?? 0.0;
            final trailPnl = computeRealizedExitPnl(
              entryPrice: trailEntryPx,
              exitPrice: lastPrice,
              currentQty: currentQty.toDouble(),
              exitQty: currentQty.abs().round(),
              multiplier: multiplier,
            );
            final exitOrder = {
              'contractId': contractId,
              'contractLabel': contractLabel,
              'symbol': contractLabel,
              'yahooSymbol': yahooSymbol,
              'action': currentQty > 0 ? 'SELL' : 'BUY',
              'quantity': currentQty.abs(),
              'entryPrice': trailEntryPx,
              'price': lastPrice,
              'multiplier': multiplier,
              'pnl': trailPnl,
              'timestamp': DateTime.now().toIso8601String(),
              'proposal': {
                'action': currentQty > 0 ? 'SELL' : 'BUY',
                'reason': 'Trailing Stop ($lastPrice reached $trailPrice)'
              },
            };
            final executed = await _executeOrder(
              order: exitOrder,
              isPaperMode: isPaperMode,
              brokerageService: brokerageService,
              brokerageUser: currentUser,
              futuresAccountId: futuresAccountId,
              paperStore: paperStore,
              userDocRef: userDocRef,
            );
            if (executed) {
              await _recordHistory(exitOrder, userDocRef);
              _lastAutoTradeTime = DateTime.now();
              _removeHighWaterMark(contractId);
              portfolioState[contractId] = {'quantity': 0, 'price': 0};
            }
            continue; // Skip this contract for further actions this cycle
          }
        }
        // --- END TRAILING STOP LOGIC ---

        // --- TIERED EXIT CHECK (Macro Regime / Stalled Session) ---
        if (currentQty != 0) {
          final isRiskOffForExit =
              (data['marketRegime']?.toString().contains('BEAR') ?? false);
          final entryPrice = (position?['price'] as num?)?.toDouble() ?? 0.0;
          final movePct = entryPrice > 0 && currentPrice > 0
              ? ((currentPrice - entryPrice) / entryPrice) *
                  100.0 *
                  (currentQty > 0 ? 1 : -1)
              : 0.0;
          final tieredExitReason = evaluateTieredExit(
            strategy: strategy,
            movePct: movePct,
            isRiskOff: isRiskOffForExit,
            stalledCycles: _stalledCyclesByContract[contractId] ?? 0,
          );
          if (tieredExitReason != null) {
            _log('🛑 $tieredExitReason for $contractLabel @ $currentPrice');
            final exitFillPx = currentPrice > 0 ? currentPrice : entryPrice;
            final tieredPnl = computeRealizedExitPnl(
              entryPrice: entryPrice,
              exitPrice: exitFillPx,
              currentQty: currentQty.toDouble(),
              exitQty: currentQty.abs().round(),
              multiplier: multiplier,
            );
            final exitOrder = {
              'contractId': contractId,
              'contractLabel': contractLabel,
              'symbol': contractLabel,
              'yahooSymbol': yahooSymbol,
              'action': currentQty > 0 ? 'SELL' : 'BUY',
              'quantity': currentQty.abs(),
              'entryPrice': entryPrice,
              'price': exitFillPx,
              'multiplier': multiplier,
              'pnl': tieredPnl,
              'timestamp': DateTime.now().toIso8601String(),
              'proposal': {
                'action': currentQty > 0 ? 'SELL' : 'BUY',
                'reason': tieredExitReason,
              },
            };
            final executed = await _executeOrder(
              order: exitOrder,
              isPaperMode: isPaperMode,
              brokerageService: brokerageService,
              brokerageUser: currentUser,
              futuresAccountId: futuresAccountId,
              paperStore: paperStore,
              userDocRef: userDocRef,
            );
            if (executed) {
              await _recordHistory(exitOrder, userDocRef);
              _lastAutoTradeTime = DateTime.now();
              _removeHighWaterMark(contractId);
              _executedExitStages.remove(contractId);
              _stalledCyclesByContract.remove(contractId);
            }
            portfolioState[contractId] = {'quantity': 0, 'price': 0};
            continue;
          }
        }
        // --- END TIERED EXIT CHECK ---

        if (data['status'] != 'approved') {
          final status = data['status']?.toString() ?? 'skipped';
          final reason = data['reason']?.toString() ??
              (data['proposal'] is Map
                  ? (data['proposal'] as Map)['reason']?.toString()
                  : null);
          _log(
            '⏭️ $contractLabel → $yahooSymbol: $status'
            '${reason != null && reason.isNotEmpty ? ' ($reason)' : ''}',
          );
          final decisionReason = reason != null && reason.isNotEmpty
              ? reason
              : 'Skipped by signal engine ($status)';
          _recordGateDecision(
            AutoTradeGateDecision(
              symbol: contractLabel,
              timestamp: DateTime.now().toUtc(),
              trigger: 'foreground',
              category: AutoTradeGateAuditService.classifyReason(
                passed: false,
                reason: decisionReason,
                signalMap: data,
              ),
              passed: false,
              reason: decisionReason,
              isPaperMode: isPaperMode,
            ),
          );
          continue;
        }

        final proposal = Map<String, dynamic>.from(data['proposal'] as Map);
        final action = proposal['action']?.toString() ?? 'HOLD';

        // --- POSITION MANAGEMENT ---
        // Don't duplicate positions of the same side
        if (action == 'BUY' && currentQty > 0) {
          _log('Skipping $contractLabel Signal: Already LONG');
          _recordGateDecision(
            AutoTradeGateDecision(
              symbol: contractLabel,
              timestamp: DateTime.now().toUtc(),
              trigger: 'foreground',
              category: AutoTradeGateCategory.duplicatePosition,
              passed: false,
              reason: 'Skipped BUY: already LONG',
              isPaperMode: isPaperMode,
            ),
          );
          continue;
        }
        if (action == 'SELL' && currentQty < 0) {
          _log('Skipping $contractLabel Signal: Already SHORT');
          _recordGateDecision(
            AutoTradeGateDecision(
              symbol: contractLabel,
              timestamp: DateTime.now().toUtc(),
              trigger: 'foreground',
              category: AutoTradeGateCategory.duplicatePosition,
              passed: false,
              reason: 'Skipped SELL: already SHORT',
              isPaperMode: isPaperMode,
            ),
          );
          continue;
        }

        if (action == 'HOLD') {
          _log('⏸️ $contractLabel → $yahooSymbol: HOLD');
          _recordGateDecision(
            AutoTradeGateDecision(
              symbol: contractLabel,
              timestamp: DateTime.now().toUtc(),
              trigger: 'foreground',
              category: AutoTradeGateCategory.consensus,
              passed: false,
              reason: proposal['reason']?.toString() ?? 'Signal is HOLD',
              isPaperMode: isPaperMode,
            ),
          );
          continue;
        }
        // --- END POSITION MANAGEMENT ---

        // Pre-entry expiration/First-Notice & margin utilization guard
        final expiryRaw = contract['expirationDate'] ?? contract['expiryDate'];
        final expiryDate = expiryRaw is String
            ? DateTime.tryParse(expiryRaw)
            : (expiryRaw is DateTime ? expiryRaw : null);
        final primaryAcc =
            accountStore.items.isNotEmpty ? accountStore.items.first : null;
        final accountEq = resolveAccountEquity(primaryAcc);
        final marginUsed = !isPaperMode && accountEq > 0
            ? (accountEq - (primaryAcc?.buyingPower ?? accountEq))
                .clamp(0.0, double.infinity)
            : 0.0;
        final guardResult = FuturesEntryGuard.evaluate(
          contractLabel: contractLabel,
          expiryDate: expiryDate,
          allowContractRollover: strategy.allowContractRollover,
          usedMargin: marginUsed,
          totalEquity: accountEq,
        );
        if (!guardResult.allowed) {
          _log('🛡️ Entry guard blocked $contractLabel: ${guardResult.reason}');
          _recordGateDecision(
            AutoTradeGateDecision(
              symbol: contractLabel,
              timestamp: DateTime.now().toUtc(),
              trigger: 'foreground',
              category: AutoTradeGateCategory.riskGuard,
              passed: false,
              reason: guardResult.reason ?? 'Blocked by FuturesEntryGuard',
              isPaperMode: isPaperMode,
            ),
          );
          continue;
        }

        double? liveContractPrice;
        if (quoteUser != null) {
          try {
            liveContractPrice = await quoteService.getFuturesQuote(
              quoteUser,
              contractId,
            );
          } catch (e) {
            _log('⚠️ Live quote fetch failed for $contractLabel: $e');
          }
        }
        final signalPrice = (proposal['price'] as num?)?.toDouble() ?? 0.0;
        if (!isPaperMode &&
            liveContractPrice != null &&
            liveContractPrice > 0 &&
            AutoTradingSafetyGuard.shouldAutoDemoteToPaperOnDrift(
              enabled: _config.autoDemoteToPaperOnDrift,
              signalPrice: signalPrice,
              livePrice: liveContractPrice,
            )) {
          final pct =
              (((liveContractPrice - signalPrice).abs() / signalPrice) * 100)
                  .toStringAsFixed(2);
          _log(
            '🛡️ Auto-demoting Futures Auto-Trading to Paper mode: '
            'live quote drift $pct% (>5%) on $contractLabel.',
          );
          final demotedConfig = _config.copyWith(paperTradingMode: true);
          if (userDocRef != null) {
            await updateConfig(demotedConfig, userDocRef);
          } else {
            _config = demotedConfig;
            notifyListeners();
          }
          continue;
        }
        if ((action == 'BUY' || action == 'SELL') &&
            liveContractPrice != null &&
            liveContractPrice > 0 &&
            isLiveQuoteDeviationBlocked(
              signalPrice: signalPrice,
              livePrice: liveContractPrice,
            )) {
          final pct =
              (((liveContractPrice - signalPrice).abs() / signalPrice) * 100)
                  .toStringAsFixed(2);
          _log(
            '🛡️ $action guard blocked $contractLabel: live quote '
            '$liveContractPrice deviates $pct% from signal $signalPrice (>3%)',
          );
          _recordGateDecision(
            AutoTradeGateDecision(
              symbol: contractLabel,
              timestamp: DateTime.now().toUtc(),
              trigger: 'foreground',
              category: AutoTradeGateCategory.quoteDeviation,
              passed: false,
              reason: 'Live quote deviates $pct% from signal (>3%)',
              isPaperMode: isPaperMode,
            ),
          );
          continue;
        }

        final isRiskOff =
            (data['marketRegime']?.toString().contains('BEAR') ?? false);
        final serverAlreadyAppliedRiskOff = data['macroRiskOffApplied'] == true;
        final rawQty = (proposal['quantity'] as num?)?.toInt() ?? 1;
        final adjustedQty = serverAlreadyAppliedRiskOff
            ? rawQty
            : applyMacroRiskOffSizing(
                quantity: rawQty,
                policy: strategy.macroRiskOffPolicy,
                reduction: strategy.riskOffSizeReduction,
                isRiskOff: isRiskOff,
              );
        if (adjustedQty <= 0) {
          _log(
            '🛡️ Macro Risk-Off policy blocked entry for $contractLabel',
          );
          _recordGateDecision(
            AutoTradeGateDecision(
              symbol: contractLabel,
              timestamp: DateTime.now().toUtc(),
              trigger: 'foreground',
              category: AutoTradeGateCategory.macroRiskOff,
              passed: false,
              reason: 'Blocked by Macro Risk-Off policy',
              isPaperMode: isPaperMode,
            ),
          );
          continue;
        }

        final resolvedPrice =
            (liveContractPrice != null && liveContractPrice > 0)
                ? liveContractPrice
                : proposal['price'];

        final order = {
          'contractId': contractId,
          'contractLabel': contractLabel,
          'symbol': contractLabel,
          'yahooSymbol': yahooSymbol,
          'action': action,
          'quantity': adjustedQty,
          'price': resolvedPrice,
          'multiplier': multiplier,
          'timestamp': DateTime.now().toIso8601String(),
          if (multiIndicator != null) 'multiIndicatorResult': multiIndicator,
          if (indicators != null) 'indicators': indicators,
          if (multiIndicator?['signalStrength'] != null)
            'signalStrength': multiIndicator!['signalStrength'],
          if (data['reason'] != null) 'reason': data['reason'],
          if (data['assessment'] != null) 'assessment': data['assessment'],
          if (data['macroAssessment'] != null)
            'macroAssessment': data['macroAssessment'],
          'proposal': {
            ...proposal,
            'quantity': adjustedQty,
            'price': resolvedPrice,
            if (liveContractPrice != null && liveContractPrice > 0)
              'quoteSource': quoteUser!.source.name,
          },
        };

        if (_config.requireApproval) {
          final existingIndex = _pendingOrders.indexWhere((o) =>
              (o['contractId'] == contractId ||
                  (o['symbol'] != null && o['symbol'] == yahooSymbol)) &&
              (o['action'] as String?)?.toUpperCase() == action.toUpperCase());

          if (existingIndex != -1) {
            final existingOrder = _pendingOrders[existingIndex];
            final existingPrice = (existingOrder['price'] as num?)?.toDouble();
            final newPrice = (resolvedPrice as num?)?.toDouble();
            final existingQuantity = existingOrder['quantity'];
            final newQuantity = adjustedQty;

            final bool needsUpdate =
                existingPrice != newPrice || existingQuantity != newQuantity;

            if (needsUpdate) {
              existingOrder['price'] = resolvedPrice;
              existingOrder['quantity'] = adjustedQty;
              existingOrder['multiplier'] = multiplier;
              existingOrder['proposal'] = order['proposal'];
              existingOrder['timestamp'] = DateTime.now().toIso8601String();

              if (userDocRef != null) {
                await _updatePendingOrderInFirestore(userDocRef, existingOrder);
              }
              notifyListeners();
              _log('🕒 Futures order pending approval updated: $contractId');
            } else {
              _log(
                  'ℹ️ Futures pending order for $contractId unchanged, skipping duplicate');
            }
          } else {
            _pendingOrders.insert(0, order);
            if (userDocRef != null) {
              await _addPendingOrderToFirestore(userDocRef, order);
            }
            notifyListeners();
            _log('🕒 Futures order pending approval: $contractId');
            unawaited(
              AgenticTradingRunJournal.record(
                event: 'futures_order_queued',
                trigger: 'foreground',
                reason: '$action $contractId',
              ),
            );
            unawaited(
              AgenticApprovalNotificationService
                  .showPendingApprovalNotification(
                pendingOrder: {
                  ...order,
                  'symbol': contractLabel,
                  'paperMode': isPaperMode,
                },
              ),
            );
          }
        } else {
          final executed = await _executeOrder(
            order: order,
            isPaperMode: isPaperMode,
            brokerageService: brokerageService,
            brokerageUser: currentUser,
            futuresAccountId: futuresAccountId,
            paperStore: paperStore,
            userDocRef: userDocRef,
          );
          if (!executed) continue;
          await _recordHistory(order, userDocRef);
          await _sendTradeNotification(
            eventType: action == 'BUY' ? 'buy' : 'stop_loss',
            order: order,
          );
          _lastAutoTradeTime = DateTime.now();
          unawaited(
            AgenticTradingRunJournal.record(
              event: 'futures_order_executed',
              trigger: 'foreground',
              reason: '$action $contractId',
            ),
          );
        }
      }
    } catch (e) {
      _log('❌ Futures auto-trade error: $e');
    } finally {
      await releaseCycleLease(userDocRef: userDocRef, cycleId: cycleId);
      _isAutoTrading = false;
      notifyListeners();
    }
  }

  Future<bool> _executeOrder({
    required Map<String, dynamic> order,
    required bool isPaperMode,
    required dynamic brokerageService,
    required dynamic brokerageUser,
    required String? futuresAccountId,
    required PaperTradingStore paperStore,
    DocumentReference? userDocRef,
  }) async {
    if (isPaperMode) {
      await paperStore.ensureLoaded();
      final contractId = (order['contractId'] ?? '').toString();
      final symbol =
          (order['contractLabel'] ?? order['symbol'] ?? contractId).toString();
      final qty = order['quantity'] is num
          ? (order['quantity'] as num).toInt()
          : int.tryParse(order['quantity']?.toString() ?? '') ?? 0;
      final price = order['price'] is num
          ? (order['price'] as num).toDouble()
          : double.tryParse(order['price']?.toString() ?? '') ?? 0.0;
      final multiplier = order['multiplier'] is num
          ? (order['multiplier'] as num).toDouble()
          : double.tryParse(order['multiplier']?.toString() ?? '') ?? 0.0;
      if (contractId.isEmpty || qty <= 0 || price <= 0) {
        _log('⚠️ Skipping invalid paper futures trade for $symbol');
        return false;
      }
      final spec = FuturesEntryGuard.contractSpec(symbol);
      final persisted = await paperStore.executeFuturesOrder(
        contractId: contractId,
        symbol: symbol,
        side: order['action'] == 'SELL' ? 'sell' : 'buy',
        quantity: qty,
        price: price,
        multiplier: multiplier > 0 ? multiplier : spec?.multiplier,
        tickSize: spec?.tickSize,
        initialMarginPerContract: spec?.initialMargin,
        maintenanceMarginPerContract: spec?.maintenanceMargin,
        reduceOnly: order['reduceOnly'] == true,
        userDocRef: userDocRef,
        onRejected: (reason) =>
            _log('🛡️ Paper futures order rejected for $symbol: $reason'),
        onFillDetails: ({
          required executedPrice,
          required realizedPnL,
          required totalFee,
        }) {
          order['price'] = executedPrice;
          if (order.containsKey('pnl')) {
            order['pnl'] = realizedPnL - totalFee;
          }
        },
      );
      if (!persisted) {
        _log('❌ Failed to persist paper futures trade for $symbol');
        return false;
      }
      _log('🧪 Paper futures trade executed: $symbol ($qty @ $price)');
      return true;
    }

    if (futuresAccountId == null) {
      _log('❌ Missing futures account for live order');
      return false;
    }

    final rawPrice = (order['price'] as num?)?.toDouble() ?? 0.0;
    final action = order['action'] == 'SELL' ? 'SELL' : 'BUY';
    final collaredPrice = AutoTradingSafetyGuard.resolveCollaredLimitPrice(
      action: action,
      referencePrice: rawPrice,
    );
    final useLimitOrder = collaredPrice > 0;

    await brokerageService.placeFuturesOrder(
      brokerageUser,
      futuresAccountId,
      order['contractId'] as String,
      action,
      (order['quantity'] as num).toInt(),
      price: useLimitOrder ? collaredPrice : rawPrice,
      orderType: useLimitOrder ? 'LIMIT' : 'MARKET',
      timeInForce: useLimitOrder ? 'DAY' : 'GTC',
    );

    _log('✅ Futures order executed: ${order['contractId']}');
    return true;
  }

  Future<void> approvePendingOrder({
    required Map<String, dynamic> order,
    required BuildContext context,
    required dynamic brokerageService,
    required DocumentReference? userDocRef,
  }) async {
    final approvalKey = (order['firestoreId'] ??
            '${order['contractId']}_${order['action']}_${order['timestamp']}')
        .toString();
    if (!_inFlightApprovalIds.add(approvalKey)) {
      _log(
          '⚠️ Approval already in progress for $approvalKey; ignoring duplicate');
      return;
    }

    final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
    final userStore = Provider.of<BrokerageUserStore>(context, listen: false);
    final accountStore = Provider.of<AccountStore>(context, listen: false);

    try {
      final isPaperMode = _config.paperTradingMode;
      final futuresAccountId = !isPaperMode
          ? await _resolveFuturesAccountId(
              brokerageService: brokerageService,
              brokerageUser: userStore.currentUser,
              accountStore: accountStore,
            )
          : null;

      if (!isPaperMode &&
          !AutoTradingSafetyGuard.isLiveAccountPinMatched(
            pinnedAccount: _config.liveAccountPin,
            activeAccountId: futuresAccountId,
          )) {
        _log(
          '🛡️ Live account pin mismatch on approval for ${order['contractId']}.',
        );
        return;
      }

      if (!isPaperMode && userStore.currentUser != null) {
        final contractId = order['contractId'] as String?;
        final storedPrice = (order['price'] as num?)?.toDouble() ?? 0.0;
        if (contractId != null && storedPrice > 0) {
          try {
            final livePrice = await brokerageService.getFuturesQuote(
              userStore.currentUser,
              contractId,
            );
            if (livePrice is double &&
                isLiveQuoteDeviationBlocked(
                  signalPrice: storedPrice,
                  livePrice: livePrice,
                )) {
              _log(
                '🛡️ Approval blocked for $contractId: live quote $livePrice '
                'deviates >3% from stored price $storedPrice.',
              );
              return;
            }
          } catch (e) {
            _log('⚠️ Approval quote check failed for $contractId: $e');
            return;
          }
        }
      }

      final claimed = await claimFuturesSignalExecution(
        userDocRef: userDocRef,
        contractId: (order['contractId'] ?? '').toString(),
        action: (order['action'] ?? 'BUY').toString(),
        interval:
            (order['interval'] ?? _config.strategyConfig.interval).toString(),
        timestamp: order['timestamp']?.toString(),
      );
      if (!claimed) {
        _log(
          '🛡️ Duplicate execution claim blocked approval for '
          '${order['contractId']}.',
        );
        return;
      }

      final executed = await _executeOrder(
        order: order,
        isPaperMode: isPaperMode,
        brokerageService: brokerageService,
        brokerageUser: userStore.currentUser,
        futuresAccountId: futuresAccountId,
        paperStore: paperStore,
        userDocRef: userDocRef,
      );
      if (!executed) {
        await updateFuturesSignalExecutionClaim(
          userDocRef: userDocRef,
          contractId: (order['contractId'] ?? '').toString(),
          action: (order['action'] ?? 'BUY').toString(),
          interval:
              (order['interval'] ?? _config.strategyConfig.interval).toString(),
          timestamp: order['timestamp']?.toString(),
          status: 'failed',
        );
        return;
      }
      await updateFuturesSignalExecutionClaim(
        userDocRef: userDocRef,
        contractId: (order['contractId'] ?? '').toString(),
        action: (order['action'] ?? 'BUY').toString(),
        interval:
            (order['interval'] ?? _config.strategyConfig.interval).toString(),
        timestamp: order['timestamp']?.toString(),
        status: 'completed',
      );

      _pendingOrders.remove(order);
      if (userDocRef != null) {
        await _removePendingOrderFromFirestore(userDocRef, order);
      }
      await _recordHistory(order, userDocRef);
      _lastAutoTradeTime = DateTime.now();
      notifyListeners();
    } finally {
      _inFlightApprovalIds.remove(approvalKey);
    }
  }

  Future<void> rejectPendingOrder(
      Map<String, dynamic> order, DocumentReference? userDocRef) async {
    _pendingOrders.remove(order);
    if (userDocRef != null) {
      await _removePendingOrderFromFirestore(userDocRef, order);
    }
    await _recordHistory(
      {
        ...order,
        'status': 'rejected',
        'rejected': true,
        'rejectedAt': DateTime.now().toIso8601String(),
      },
      userDocRef,
    );
    notifyListeners();
  }

  Future<void> _recordHistory(
      Map<String, dynamic> order, DocumentReference? userDocRef) async {
    final tradeRecord = {
      ...order,
      'timestamp': DateTime.now().toIso8601String(),
    };
    _autoTradeHistory.insert(0, tradeRecord);
    if (_autoTradeHistory.length > 200) {
      _autoTradeHistory.removeRange(200, _autoTradeHistory.length);
    }
    if (userDocRef != null) {
      await userDocRef
          .collection('futures_auto_trade_history')
          .add(tradeRecord);
    }
    notifyListeners();
  }

  Future<void> loadAutoTradeHistoryFromFirestore(
      DocumentReference? userDocRef) async {
    if (userDocRef == null) return;
    try {
      final snapshot = await userDocRef
          .collection('futures_auto_trade_history')
          .orderBy('timestamp', descending: true)
          .limit(100)
          .get();
      _autoTradeHistory
        ..clear()
        ..addAll(snapshot.docs.map((doc) => doc.data()));
      notifyListeners();
    } catch (e) {
      _log('❌ Failed to load futures auto-trade history: $e');
    }
  }

  Future<void> loadPendingOrdersFromFirestore(
      DocumentReference? userDocRef) async {
    if (userDocRef == null) return;
    try {
      final snapshot = await userDocRef
          .collection('futures_pending_orders')
          .orderBy('timestamp', descending: true)
          .get();
      _pendingOrders.clear();
      for (final doc in snapshot.docs) {
        final data = doc.data();
        data['firestoreId'] = doc.id;

        final contractId = data['contractId'];
        final symbol = data['symbol'];
        final action = (data['action'] as String?)?.toUpperCase();

        final existingIndex = _pendingOrders.indexWhere((o) =>
            (o['contractId'] == contractId ||
                (symbol != null && o['symbol'] == symbol)) &&
            (o['action'] as String?)?.toUpperCase() == action);

        if (existingIndex != -1) {
          // Keep the newest (snapshot is ordered descending by timestamp)
          // and delete older duplicate from Firestore
          doc.reference.delete().catchError((e) {
            _log('❌ Failed to delete duplicate futures pending order: $e');
          });
        } else {
          _pendingOrders.add(data);
        }
      }
      notifyListeners();
    } catch (e) {
      _log('❌ Failed to load futures pending orders: $e');
    }
  }

  Future<void> _addPendingOrderToFirestore(
      DocumentReference userDocRef, Map<String, dynamic> order) async {
    final payload = jsonDecode(jsonEncode(order)) as Map<String, dynamic>;
    final docRef =
        await userDocRef.collection('futures_pending_orders').add(payload);
    order['firestoreId'] = docRef.id;
  }

  Future<void> _updatePendingOrderInFirestore(
      DocumentReference userDocRef, Map<String, dynamic> order) async {
    try {
      final firestoreId = order['firestoreId'] as String?;
      if (firestoreId == null) {
        await _addPendingOrderToFirestore(userDocRef, order);
        return;
      }
      final payload = jsonDecode(jsonEncode(order)) as Map<String, dynamic>;
      await userDocRef
          .collection('futures_pending_orders')
          .doc(firestoreId)
          .update(payload);
      _log('💾 Updated futures pending order in Firestore: $firestoreId');
    } catch (e) {
      _log('❌ Failed to update futures pending order in Firestore: $e');
    }
  }

  Future<void> _removePendingOrderFromFirestore(
      DocumentReference userDocRef, Map<String, dynamic> order) async {
    final firestoreId = order['firestoreId'] as String?;
    if (firestoreId == null) return;
    await userDocRef
        .collection('futures_pending_orders')
        .doc(firestoreId)
        .delete();
  }
}
