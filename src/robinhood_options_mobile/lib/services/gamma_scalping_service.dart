import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

/// Action recommended by [GammaScalpingService.evaluate].
enum GammaScalpAction {
  hold('Neutral'),
  buyShares('Scalp BUY'),
  sellShares('Scalp SELL'),
  blocked('Guard Blocked');

  final String label;
  const GammaScalpAction(this.label);
}

/// Configuration for automated options gamma scalping & delta rebalancing.
class GammaScalpConfig {
  final bool enabled;

  /// Trigger an offsetting equity hedge when |netDelta| >= this threshold.
  final double deltaRebalanceThreshold;

  /// Desired residual neutral band (|projectedDelta| <= this value).
  final double targetNeutralBand;

  /// Hard cap on scalp round trips allowed per trading session.
  final int maxRoundTripsPerDay;

  /// Enforces Pattern Day Trader (PDT) rolling cap (< 4 day trades in 5 sessions).
  final bool enforcePdtGuard;

  /// Paper mode bypasses live account circuit breaker lockouts.
  final bool isPaperMode;

  const GammaScalpConfig({
    this.enabled = true,
    this.deltaRebalanceThreshold = 25.0,
    this.targetNeutralBand = 5.0,
    this.maxRoundTripsPerDay = 6,
    this.enforcePdtGuard = true,
    this.isPaperMode = true,
  });

  GammaScalpConfig copyWith({
    bool? enabled,
    double? deltaRebalanceThreshold,
    double? targetNeutralBand,
    int? maxRoundTripsPerDay,
    bool? enforcePdtGuard,
    bool? isPaperMode,
  }) {
    return GammaScalpConfig(
      enabled: enabled ?? this.enabled,
      deltaRebalanceThreshold:
          deltaRebalanceThreshold ?? this.deltaRebalanceThreshold,
      targetNeutralBand: targetNeutralBand ?? this.targetNeutralBand,
      maxRoundTripsPerDay: maxRoundTripsPerDay ?? this.maxRoundTripsPerDay,
      enforcePdtGuard: enforcePdtGuard ?? this.enforcePdtGuard,
      isPaperMode: isPaperMode ?? this.isPaperMode,
    );
  }
}

/// Single executed or simulated equity scalp logged against option theta decay.
class GammaScalpLedgerEntry {
  final DateTime timestamp;
  final String symbol;
  final GammaScalpAction side;
  final int shares;
  final double fillPrice;
  final double realizedScalpPnl;
  final double thetaDecayOffset;

  const GammaScalpLedgerEntry({
    required this.timestamp,
    required this.symbol,
    required this.side,
    required this.shares,
    required this.fillPrice,
    required this.realizedScalpPnl,
    required this.thetaDecayOffset,
  });

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'symbol': symbol,
        'side': side.name,
        'shares': shares,
        'fillPrice': fillPrice,
        'realizedScalpPnl': realizedScalpPnl,
        'thetaDecayOffset': thetaDecayOffset,
      };

  factory GammaScalpLedgerEntry.fromJson(Map<String, dynamic> json) {
    final sideName =
        json['side'] as String? ?? GammaScalpAction.sellShares.name;
    final parsedSide = GammaScalpAction.values.firstWhere(
      (a) => a.name == sideName,
      orElse: () => GammaScalpAction.sellShares,
    );
    return GammaScalpLedgerEntry(
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      symbol: (json['symbol'] as String? ?? 'SPY').trim(),
      side: parsedSide,
      shares: (json['shares'] as num?)?.toInt() ?? 0,
      fillPrice: (json['fillPrice'] as num?)?.toDouble() ?? 0.0,
      realizedScalpPnl: (json['realizedScalpPnl'] as num?)?.toDouble() ?? 0.0,
      thetaDecayOffset: (json['thetaDecayOffset'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Deterministic output produced by [GammaScalpingService.evaluate].
class GammaScalpEvaluation {
  final GammaScalpAction action;
  final String symbol;
  final int sharesToTrade;
  final double currentNetDelta;
  final double projectedNetDelta;
  final double rebalanceThreshold;
  final double cumulativeScalpPnl;
  final double cumulativeThetaDecay;
  final double netVolatilityCarry;
  final int roundTripsToday;
  final int maxRoundTripsPerDay;
  final List<GammaScalpLedgerEntry> recentEntries;
  final String rationale;
  final String? blockReason;

  const GammaScalpEvaluation({
    required this.action,
    required this.symbol,
    required this.sharesToTrade,
    required this.currentNetDelta,
    required this.projectedNetDelta,
    required this.rebalanceThreshold,
    required this.cumulativeScalpPnl,
    required this.cumulativeThetaDecay,
    required this.netVolatilityCarry,
    required this.roundTripsToday,
    required this.maxRoundTripsPerDay,
    required this.recentEntries,
    required this.rationale,
    this.blockReason,
  });
}

/// Pure on-device options gamma scalping & dynamic delta rebalancing engine.
///
/// Zero network calls, zero credential access, single-pass ledger aggregation.
class GammaScalpingService {
  const GammaScalpingService._();

  static const int _pdtRollingLimit = 3;
  static const String _ledgerPrefsKey = 'gamma_scalp_ledger_v1';
  static const int _maxStoredEntries = 50;

  /// Loads persisted gamma scalp ledger entries from local storage.
  static Future<List<GammaScalpLedgerEntry>> loadLedger() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_ledgerPrefsKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(GammaScalpLedgerEntry.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Appends a single scalp fill to local storage (bounded to 50 entries).
  static Future<List<GammaScalpLedgerEntry>> appendLedgerEntry(
    GammaScalpLedgerEntry entry,
  ) async {
    final existing = List<GammaScalpLedgerEntry>.of(await loadLedger())
      ..add(entry);
    final bounded = existing.length <= _maxStoredEntries
        ? existing
        : existing.sublist(existing.length - _maxStoredEntries);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _ledgerPrefsKey,
        jsonEncode(bounded.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Ignore storage write errors in restricted environments.
    }
    return bounded;
  }

  /// Removes the most recent scalp entry from local storage (used for Undo).
  static Future<List<GammaScalpLedgerEntry>> removeLastLedgerEntry() async {
    final existing = List<GammaScalpLedgerEntry>.of(await loadLedger());
    if (existing.isEmpty) return const [];
    existing.removeLast();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _ledgerPrefsKey,
        jsonEncode(existing.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Ignore storage write errors in restricted environments.
    }
    return existing;
  }

  /// Clears all locally persisted gamma scalp ledger entries.
  static Future<void> clearLedger() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_ledgerPrefsKey);
    } catch (_) {
      // Ignore storage write errors in restricted environments.
    }
  }

  /// Counts ledger entries logged on the same UTC calendar day as [now].
  static int countRoundTripsToday(
    List<GammaScalpLedgerEntry> ledger, {
    DateTime? now,
  }) {
    final ref = (now ?? DateTime.now()).toUtc();
    return ledger.where((e) {
      final ts = e.timestamp.toUtc();
      return ts.year == ref.year && ts.month == ref.month && ts.day == ref.day;
    }).length;
  }

  static GammaScalpEvaluation evaluate({
    required GammaScalpConfig config,
    required String symbol,
    required double currentNetDelta,
    double spotPrice = 0.0,
    List<GammaScalpLedgerEntry> ledger = const [],
    int roundTripsToday = 0,
    int rollingDayTrades5d = 0,
    bool isCircuitBreakerLocked = false,
  }) {
    final safeDelta = currentNetDelta.isFinite ? currentNetDelta : 0.0;
    final rawThreshold = config.deltaRebalanceThreshold.isFinite
        ? config.deltaRebalanceThreshold
        : 25.0;
    final safeThreshold = rawThreshold.clamp(5.0, 200.0);
    final rawBand =
        config.targetNeutralBand.isFinite ? config.targetNeutralBand : 5.0;
    final safeBand = rawBand.clamp(0.0, safeThreshold * 0.5);
    final safeMaxRoundTrips = math.max(1, config.maxRoundTripsPerDay);
    final safeRoundTrips = math.max(0, roundTripsToday);

    var scalpPnl = 0.0;
    var thetaDecay = 0.0;
    for (final entry in ledger) {
      if (entry.realizedScalpPnl.isFinite) {
        scalpPnl += entry.realizedScalpPnl;
      }
      if (entry.thetaDecayOffset.isFinite) {
        thetaDecay += entry.thetaDecayOffset.abs();
      }
    }
    final netCarry = scalpPnl - thetaDecay;
    final recent = ledger.length <= 5
        ? List<GammaScalpLedgerEntry>.of(ledger)
        : ledger.sublist(ledger.length - 5);

    GammaScalpEvaluation buildResult({
      required GammaScalpAction action,
      int shares = 0,
      double projected = 0.0,
      required String rationale,
      String? blockReason,
    }) {
      return GammaScalpEvaluation(
        action: action,
        symbol: symbol,
        sharesToTrade: shares,
        currentNetDelta: safeDelta,
        projectedNetDelta: projected,
        rebalanceThreshold: safeThreshold,
        cumulativeScalpPnl: scalpPnl,
        cumulativeThetaDecay: thetaDecay,
        netVolatilityCarry: netCarry,
        roundTripsToday: safeRoundTrips,
        maxRoundTripsPerDay: safeMaxRoundTrips,
        recentEntries: recent,
        rationale: rationale,
        blockReason: blockReason,
      );
    }

    if (!config.enabled) {
      return buildResult(
        action: GammaScalpAction.hold,
        projected: safeDelta,
        rationale: 'Gamma scalping monitor is paused.',
      );
    }

    if (safeDelta.abs() < safeThreshold) {
      return buildResult(
        action: GammaScalpAction.hold,
        projected: safeDelta,
        rationale:
            'Net delta (${safeDelta >= 0 ? '+' : ''}${safeDelta.toStringAsFixed(1)} Δ) is inside ±${safeThreshold.toStringAsFixed(0)} Δ band.',
      );
    }

    // Live circuit breaker block (Paper mode intentionally bypasses live lockouts).
    if (!config.isPaperMode && isCircuitBreakerLocked) {
      return buildResult(
        action: GammaScalpAction.blocked,
        projected: safeDelta,
        rationale: 'Scalp rebalance paused by Risk Circuit Breaker lockout.',
        blockReason: 'Risk Circuit Breaker active',
      );
    }

    if (safeRoundTrips >= safeMaxRoundTrips) {
      return buildResult(
        action: GammaScalpAction.blocked,
        projected: safeDelta,
        rationale:
            'Daily round-trip cap reached ($safeRoundTrips/$safeMaxRoundTrips).',
        blockReason: 'Max round trips reached',
      );
    }

    if (config.enforcePdtGuard &&
        !config.isPaperMode &&
        rollingDayTrades5d >= _pdtRollingLimit) {
      return buildResult(
        action: GammaScalpAction.blocked,
        projected: safeDelta,
        rationale:
            'PDT guard paused live rebalance ($rollingDayTrades5d day trades in 5 sessions).',
        blockReason: 'PDT guard limit',
      );
    }

    // Determine share quantity returning |delta| inside neutral band.
    final excessDelta = safeDelta.abs() - safeBand;
    final shares =
        excessDelta.isFinite && excessDelta > 0 ? excessDelta.ceil() : 0;
    if (shares <= 0) {
      return buildResult(
        action: GammaScalpAction.hold,
        projected: safeDelta,
        rationale: 'Already within neutral delta tolerance.',
      );
    }

    final isLongDrift = safeDelta > 0;
    final action =
        isLongDrift ? GammaScalpAction.sellShares : GammaScalpAction.buyShares;
    final projectedDelta =
        isLongDrift ? safeDelta - shares : safeDelta + shares;
    final sideWord = isLongDrift ? 'Sell' : 'Buy';
    final priceHint = (spotPrice.isFinite && spotPrice > 0)
        ? ' near \$${spotPrice.toStringAsFixed(2)}'
        : '';

    return buildResult(
      action: action,
      shares: shares,
      projected: projectedDelta,
      rationale:
          '$sideWord $shares $symbol shares$priceHint to reset delta from ${safeDelta.toStringAsFixed(1)} → ${projectedDelta.toStringAsFixed(1)} Δ.',
    );
  }
}
