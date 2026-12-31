import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Normalized gate categories explaining why an automated trading cycle
/// passed or skipped a symbol (or halted the entire cycle).
enum AutoTradeGateCategory {
  accepted(
    label: 'Passed',
    shortLabel: 'Passed',
    description: 'Signal cleared all pre-trade entry gates.',
  ),
  signalStrength(
    label: 'Signal Strength',
    shortLabel: 'Strength',
    description: 'Composite indicator score fell below the minimum threshold.',
  ),
  consensus(
    label: 'Indicator Consensus',
    shortLabel: 'Consensus',
    description: 'Required indicators did not agree on a BUY entry.',
  ),
  macroBlackout(
    label: 'Macro Blackout',
    shortLabel: 'Macro',
    description: 'Blocked by an active Tier-1 macro catalyst blackout window.',
  ),
  sectorVelocity(
    label: 'Sector Velocity',
    shortLabel: 'Sector',
    description: 'Blocked by weak sector breadth or velocity alignment.',
  ),
  earningsBlackout(
    label: 'Earnings Blackout',
    shortLabel: 'Earnings',
    description: 'Blocked by an upcoming or recent earnings blackout window.',
  ),
  macroRiskOff(
    label: 'Macro Risk-Off',
    shortLabel: 'Risk-Off',
    description: 'Blocked by defensive RISK_OFF macro regime policy.',
  ),
  riskGuard(
    label: 'RiskGuard Cap',
    shortLabel: 'RiskGuard',
    description: 'Blocked by position size, concentration, or capital limits.',
  ),
  quoteDeviation(
    label: 'Quote Deviation',
    shortLabel: 'Quote',
    description: 'Live quote drifted beyond the 3% entry guard or failed.',
  ),
  cooldown(
    label: 'Cooldown / Limit',
    shortLabel: 'Cooldown',
    description: 'Daily trade limit or post-trade cooldown prevented entry.',
  ),
  duplicatePosition(
    label: 'Already Held',
    shortLabel: 'Held',
    description: 'Dropped because a position or pending order already exists.',
  ),
  marketHours(
    label: 'Market Hours',
    shortLabel: 'Hours',
    description: 'Market is closed or outside the allowed trading session.',
  ),
  emergencyStop(
    label: 'Emergency Stop',
    shortLabel: 'E-Stop',
    description: 'Halted because Emergency Stop is active or unavailable.',
  ),
  other(
    label: 'Other Gate',
    shortLabel: 'Other',
    description: 'Skipped by another execution or validation condition.',
  );

  final String label;
  final String shortLabel;
  final String description;

  const AutoTradeGateCategory({
    required this.label,
    required this.shortLabel,
    required this.description,
  });

  bool get isBlocked => this != AutoTradeGateCategory.accepted;
}

/// Time windows supported by the Cycle Decision Audit inspector.
enum AutoTradeAuditWindow {
  last24h(label: '24h', duration: Duration(hours: 24)),
  last7d(label: '7d', duration: Duration(days: 7)),
  all(label: 'All', duration: null);

  final String label;
  final Duration? duration;

  const AutoTradeAuditWindow({required this.label, required this.duration});
}

/// Immutable, redacted audit record for a single symbol or cycle gate decision.
@immutable
class AutoTradeGateDecision {
  final String symbol;
  final DateTime timestamp;
  final String trigger;
  final AutoTradeGateCategory category;
  final bool passed;
  final String reason;
  final String? action;
  final double? signalStrength;
  final bool? isPaperMode;
  final String? brokerageSource;
  final bool isSample;

  const AutoTradeGateDecision({
    required this.symbol,
    required this.timestamp,
    required this.trigger,
    required this.category,
    required this.passed,
    required this.reason,
    this.action,
    this.signalStrength,
    this.isPaperMode,
    this.brokerageSource,
    this.isSample = false,
  });

  Map<String, dynamic> toJson() => {
        'symbol': symbol,
        'timestamp': timestamp.toUtc().toIso8601String(),
        'trigger': trigger,
        'category': category.name,
        'passed': passed,
        'reason': reason,
        if (action != null) 'action': action,
        if (signalStrength != null && signalStrength!.isFinite)
          'signalStrength': signalStrength,
        if (isPaperMode != null) 'isPaperMode': isPaperMode,
        if (brokerageSource != null) 'brokerageSource': brokerageSource,
      };

  static AutoTradeGateDecision? fromJson(Map<String, dynamic> json) {
    final symbolRaw = json['symbol']?.toString().trim().toUpperCase();
    final tsRaw = json['timestamp']?.toString();
    final ts = tsRaw != null ? DateTime.tryParse(tsRaw)?.toUtc() : null;
    if (symbolRaw == null || symbolRaw.isEmpty || ts == null) return null;

    final passed = json['passed'] == true;
    final categoryName = json['category']?.toString();
    final parsedCategory = AutoTradeGateCategory.values.firstWhere(
      (c) => c.name == categoryName,
      orElse: () => AutoTradeGateCategory.other,
    );
    final reason = AutoTradeGateAuditService.redactReason(
      json['reason']?.toString() ??
          (passed ? 'Passed all entry gates' : parsedCategory.description),
    );
    // Automatically upgrade legacy "other" entries when classifier rules improve.
    final category = parsedCategory == AutoTradeGateCategory.other && !passed
        ? AutoTradeGateAuditService.classifyReason(
            passed: false,
            reason: reason,
          )
        : parsedCategory;
    final trigger = AutoTradeGateAuditService._bounded(
      (json['trigger']?.toString() ?? 'foreground').trim(),
      16,
    );
    final strengthNum = json['signalStrength'];
    final strength = strengthNum is num && strengthNum.isFinite
        ? strengthNum.toDouble()
        : null;
    final modeField = json['isPaperMode'];
    final isPaperMode = modeField is bool ? modeField : null;
    final brokerRaw = json['brokerageSource']?.toString().trim();

    return AutoTradeGateDecision(
      symbol: AutoTradeGateAuditService._bounded(symbolRaw, 16),
      timestamp: ts,
      trigger: trigger.isEmpty ? 'foreground' : trigger,
      category: category,
      passed: passed,
      reason: reason,
      action: json['action']?.toString().trim().toUpperCase(),
      signalStrength: strength,
      isPaperMode: isPaperMode,
      brokerageSource: brokerRaw != null && brokerRaw.isNotEmpty
          ? AutoTradeGateAuditService._bounded(brokerRaw, 24)
          : null,
    );
  }
}

/// Consecutive identical decisions collapsed into a single display row so
/// repeated after-hours/weekend cycle blocks do not flood the audit feed.
@immutable
class GroupedGateDecision {
  final AutoTradeGateDecision latest;
  final DateTime oldestTimestamp;
  final int count;

  const GroupedGateDecision({
    required this.latest,
    required this.oldestTimestamp,
    required this.count,
  });

  bool get isGrouped => count > 1;
}

/// Aggregated gate counts and filtered decisions for the audit UI.
@immutable
class AutoTradeGateSummary {
  final int totalEvaluated;
  final int passedCount;
  final int blockedCount;
  final List<MapEntry<AutoTradeGateCategory, int>> blockedBreakdown;
  final AutoTradeGateCategory? topBlocker;
  final List<AutoTradeGateDecision> decisions;
  final List<GroupedGateDecision> groupedDecisions;
  final bool isSampleData;

  const AutoTradeGateSummary({
    required this.totalEvaluated,
    required this.passedCount,
    required this.blockedCount,
    required this.blockedBreakdown,
    required this.topBlocker,
    required this.decisions,
    required this.groupedDecisions,
    required this.isSampleData,
  });

  double get blockRatePercent =>
      totalEvaluated == 0 ? 0.0 : (blockedCount / totalEvaluated) * 100.0;
}

/// Pure Dart classifier, redactor, aggregator, and bounded local store for
/// automated trading cycle gate decisions ("Why Didn't It Trade?").
class AutoTradeGateAuditService {
  const AutoTradeGateAuditService._();

  static const String storageKey = 'autoTradeGateAuditDecisions';
  static const String futuresStorageKey = 'futuresAutoTradeGateAuditDecisions';
  static const int maxEntries = 100;
  static const int maxCycleEntries = 20;
  static const int maxReasonLength = 140;

  static final RegExp _currencyPattern = RegExp(
    r'-?\$[\d,]+(?:\.\d{1,2})?',
  );

  /// Replaces dollar amounts (e.g. `$61,440.00`, `-$120`) with a privacy mask
  /// when `AccountStore.showBalances` is disabled.
  static String maskCurrencyAmounts(String reason) {
    return reason.replaceAll(_currencyPattern, '••••••');
  }

  static final RegExp _urlPattern = RegExp(
    r'https?://\S+',
    caseSensitive: false,
  );
  static final RegExp _secretParamPattern = RegExp(
    r'(access_token|refresh_token|api[_-]?key|token|secret|authorization)\s*[:=]\s*\S+',
    caseSensitive: false,
  );
  static final RegExp _whitespacePattern = RegExp(r'\s+');

  /// Strips URLs, secret-like key/value pairs, and excess length so diagnostic
  /// strings are safe for local persistence and display.
  static String redactReason(String raw) {
    var cleaned = raw.replaceAll(_urlPattern, '[redacted-url]');
    cleaned = cleaned.replaceAllMapped(
      _secretParamPattern,
      (m) => '${m.group(1)}=[redacted]',
    );
    cleaned = cleaned.replaceAll(_whitespacePattern, ' ').trim();
    if (cleaned.isEmpty) return 'No reason recorded';
    return _bounded(cleaned, maxReasonLength);
  }

  /// Classifies a raw rejection reason and optional signal metadata map into a
  /// normalized [AutoTradeGateCategory].
  static AutoTradeGateCategory classifyReason({
    required bool passed,
    String? reason,
    Map<String, dynamic>? signalMap,
  }) {
    if (passed) return AutoTradeGateCategory.accepted;

    if (signalMap != null) {
      if (signalMap['macroBlackoutActive'] == true) {
        return AutoTradeGateCategory.macroBlackout;
      }
      if (signalMap['earningsBlackoutActive'] == true) {
        return AutoTradeGateCategory.earningsBlackout;
      }
      if (signalMap['sectorBreadthBlocked'] == true) {
        return AutoTradeGateCategory.sectorVelocity;
      }
    }

    final lower = (reason ?? '').toLowerCase();
    if (lower.isEmpty) return AutoTradeGateCategory.other;

    if (lower.contains('emergency stop')) {
      return AutoTradeGateCategory.emergencyStop;
    }
    if (lower.contains('market closed') ||
        lower.contains('market is closed') ||
        lower.contains('market hours') ||
        lower.contains('outside trading hours') ||
        lower.contains('regular trading hours')) {
      return AutoTradeGateCategory.marketHours;
    }
    if (lower.contains('macro blackout') ||
        lower.contains('catalyst blackout') ||
        lower.contains('cpi') ||
        lower.contains('fomc') ||
        lower.contains('nfp')) {
      return AutoTradeGateCategory.macroBlackout;
    }
    if (lower.contains('earnings blackout') || lower.contains('earnings')) {
      return AutoTradeGateCategory.earningsBlackout;
    }
    if (lower.contains('sector') &&
        (lower.contains('breadth') ||
            lower.contains('velocity') ||
            lower.contains('weak') ||
            lower.contains('blocked'))) {
      return AutoTradeGateCategory.sectorVelocity;
    }
    if (lower.contains('risk_off') || lower.contains('risk-off')) {
      return AutoTradeGateCategory.macroRiskOff;
    }
    if (lower.contains('deviation') ||
        lower.contains('live quote') ||
        lower.contains('quote fetch')) {
      return AutoTradeGateCategory.quoteDeviation;
    }
    if (lower.contains('already held') ||
        lower.contains('duplicate') ||
        lower.contains('position exists')) {
      return AutoTradeGateCategory.duplicatePosition;
    }
    if (lower.contains('cooldown') ||
        lower.contains('daily trade limit') ||
        lower.contains('daily limit')) {
      return AutoTradeGateCategory.cooldown;
    }
    if (lower.contains('riskguard') ||
        lower.contains('concentration') ||
        lower.contains('max position') ||
        lower.contains('buying power') ||
        lower.contains('circuit breaker') ||
        lower.contains('capital budget')) {
      return AutoTradeGateCategory.riskGuard;
    }
    if (lower.contains('strength ') ||
        lower.contains('no enabled indicators') ||
        lower.contains('below threshold')) {
      return AutoTradeGateCategory.signalStrength;
    }
    if (lower.contains('not buy') ||
        lower.contains('consensus') ||
        lower.contains('indicator') ||
        lower.contains('not all')) {
      return AutoTradeGateCategory.consensus;
    }

    return AutoTradeGateCategory.other;
  }

  /// Converts a processed signal map from `AgenticTradingProvider` into an
  /// [AutoTradeGateDecision].
  static AutoTradeGateDecision fromSignalMap(
    Map<String, dynamic> signalMap, {
    String trigger = 'foreground',
    DateTime? fallbackTimestamp,
    bool? isPaperMode,
    String? brokerageSource,
  }) {
    final symbolRaw = (signalMap['symbol'] ?? 'UNKNOWN').toString().trim();
    final symbol = symbolRaw.isEmpty ? 'UNKNOWN' : symbolRaw.toUpperCase();
    final status = (signalMap['processedStatus'] ?? '').toString();
    final passed = status.toLowerCase() == 'accepted';
    final rawReason = signalMap['rejectionReason']?.toString();
    final category = classifyReason(
      passed: passed,
      reason: rawReason,
      signalMap: signalMap,
    );

    DateTime? ts;
    final tsField = signalMap['processedAt'] ?? signalMap['timestamp'];
    if (tsField is DateTime) {
      ts = tsField.toUtc();
    } else if (tsField is String) {
      ts = DateTime.tryParse(tsField)?.toUtc();
    } else if (tsField is int) {
      ts = DateTime.fromMillisecondsSinceEpoch(tsField, isUtc: true);
    }
    ts ??= (fallbackTimestamp ?? DateTime.now()).toUtc();

    double? strength;
    final multi = signalMap['multiIndicatorResult'];
    if (multi is Map) {
      final rawStrength = multi['signalStrength'];
      if (rawStrength is num && rawStrength.isFinite) {
        strength = rawStrength.toDouble();
      }
    }

    final action = signalMap['action']?.toString().trim().toUpperCase();
    final reason = passed
        ? 'Passed all enabled entry gates'
        : redactReason(rawReason ?? category.description);

    return AutoTradeGateDecision(
      symbol: _bounded(symbol, 16),
      timestamp: ts,
      trigger: _bounded(trigger, 16),
      category: category,
      passed: passed,
      reason: reason,
      action: action != null && action.isNotEmpty ? _bounded(action, 8) : null,
      signalStrength: strength,
      isPaperMode: isPaperMode,
      brokerageSource: brokerageSource != null && brokerageSource.isNotEmpty
          ? _bounded(brokerageSource, 24)
          : null,
    );
  }

  /// Converts an in-memory `signalProcessingHistory` list into typed decisions.
  static List<AutoTradeGateDecision> fromSignalProcessingHistory(
    List<Map<String, dynamic>> history, {
    String trigger = 'foreground',
    DateTime? fallbackTimestamp,
    bool? isPaperMode,
    String? brokerageSource,
  }) {
    return history
        .map(
          (entry) => fromSignalMap(
            entry,
            trigger: trigger,
            fallbackTimestamp: fallbackTimestamp,
            isPaperMode: isPaperMode,
            brokerageSource: brokerageSource,
          ),
        )
        .toList(growable: false);
  }

  /// Collapses consecutive identical `(symbol, category, reason, trigger)`
  /// entries from a newest-first list into [GroupedGateDecision] rows.
  static List<GroupedGateDecision> collapseConsecutive(
    List<AutoTradeGateDecision> sortedNewestFirst,
  ) {
    if (sortedNewestFirst.isEmpty) return const [];
    final groups = <GroupedGateDecision>[];
    for (final entry in sortedNewestFirst) {
      if (groups.isNotEmpty) {
        final prev = groups.last;
        final matches = prev.latest.symbol == entry.symbol &&
            prev.latest.category == entry.category &&
            prev.latest.passed == entry.passed &&
            (entry.category == AutoTradeGateCategory.marketHours ||
                prev.latest.reason == entry.reason);
        if (matches) {
          groups[groups.length - 1] = GroupedGateDecision(
            latest: prev.latest,
            oldestTimestamp: entry.timestamp.isBefore(prev.oldestTimestamp)
                ? entry.timestamp
                : prev.oldestTimestamp,
            count: prev.count + 1,
          );
          continue;
        }
      }
      groups.add(
        GroupedGateDecision(
          latest: entry,
          oldestTimestamp: entry.timestamp,
          count: 1,
        ),
      );
    }
    return groups;
  }

  /// Aggregates [decisions] within [window], optionally filtering by
  /// [categoryFilter], [symbolQuery], and [paperModeFilter].
  ///
  /// When [paperModeFilter] is non-null, legacy entries with `isPaperMode == null`
  /// remain visible so users do not lose pre-upgrade audit records.
  static AutoTradeGateSummary summarize(
    List<AutoTradeGateDecision> decisions, {
    AutoTradeAuditWindow window = AutoTradeAuditWindow.last7d,
    AutoTradeGateCategory? categoryFilter,
    String symbolQuery = '',
    bool? paperModeFilter,
    DateTime? now,
    bool isSampleData = false,
  }) {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final cutoff = window.duration != null
        ? referenceNow.subtract(window.duration!)
        : null;

    final inWindow = decisions.where((d) {
      if (cutoff != null && d.timestamp.toUtc().isBefore(cutoff)) return false;
      if (paperModeFilter != null &&
          d.isPaperMode != null &&
          d.isPaperMode != paperModeFilter) {
        return false;
      }
      return true;
    }).toList();

    int passedCount = 0;
    int blockedCount = 0;
    final counts = <AutoTradeGateCategory, int>{};

    for (final decision in inWindow) {
      if (decision.passed) {
        passedCount++;
      } else {
        blockedCount++;
        counts[decision.category] = (counts[decision.category] ?? 0) + 1;
      }
    }

    final breakdown = counts.entries.toList()
      ..sort((a, b) {
        final cmp = b.value.compareTo(a.value);
        if (cmp != 0) return cmp;
        return a.key.label.compareTo(b.key.label);
      });

    final query = symbolQuery.trim().toUpperCase();
    final filtered = inWindow.where((d) {
      if (categoryFilter != null && d.category != categoryFilter) return false;
      if (query.isNotEmpty && !d.symbol.contains(query)) return false;
      return true;
    }).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    return AutoTradeGateSummary(
      totalEvaluated: inWindow.length,
      passedCount: passedCount,
      blockedCount: blockedCount,
      blockedBreakdown: breakdown,
      topBlocker: breakdown.isNotEmpty ? breakdown.first.key : null,
      decisions: filtered,
      groupedDecisions: collapseConsecutive(filtered),
      isSampleData: isSampleData,
    );
  }

  /// Loads persisted audit decisions from [SharedPreferences], newest first.
  static Future<List<AutoTradeGateDecision>> load({
    String key = storageKey,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final results = <AutoTradeGateDecision>[];
      for (final item in decoded) {
        if (item is Map) {
          final parsed =
              AutoTradeGateDecision.fromJson(Map<String, dynamic>.from(item));
          if (parsed != null) results.add(parsed);
        }
      }
      results.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return results;
    } catch (_) {
      return const [];
    }
  }

  /// Sorts newest-first and trims to at most [totalLimit], capping
  /// `CYCLE` / `marketHours` entries at [cycleLimit] so off-hours polling
  /// does not evict actionable symbol-level decisions.
  static List<AutoTradeGateDecision> trimWithCycleBudget(
    List<AutoTradeGateDecision> decisions, {
    int totalLimit = maxEntries,
    int cycleLimit = maxCycleEntries,
  }) {
    final sorted = List<AutoTradeGateDecision>.from(decisions)
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final kept = <AutoTradeGateDecision>[];
    int cycleCount = 0;
    for (final entry in sorted) {
      if (kept.length >= totalLimit) break;
      final isCycleNoise = entry.symbol == 'CYCLE' ||
          entry.category == AutoTradeGateCategory.marketHours;
      if (isCycleNoise) {
        if (cycleCount >= cycleLimit) continue;
        cycleCount++;
      }
      kept.add(entry);
    }
    return kept;
  }

  /// Appends [newDecisions] and persists at most [maxEntries] newest records,
  /// reserving capacity so `CYCLE` / `marketHours` entries cannot crowd out
  /// symbol-level diagnostics.
  static Future<List<AutoTradeGateDecision>> recordBatch(
    List<AutoTradeGateDecision> newDecisions, {
    String key = storageKey,
  }) async {
    if (newDecisions.isEmpty) return load(key: key);
    final existing = await load(key: key);
    final combined = <AutoTradeGateDecision>[
      ...newDecisions.where((d) => !d.isSample),
      ...existing,
    ];
    final trimmed = trimWithCycleBudget(combined);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode(trimmed.map((d) => d.toJson()).toList(growable: false)),
      );
    } catch (_) {
      // Best-effort local audit persistence; never block trading flow.
    }
    return trimmed;
  }

  static Future<void> clear({String key = storageKey}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {
      // Ignore storage clear failures.
    }
  }

  /// Representative PII-free sample decisions for Demo Mode and empty previews.
  static List<AutoTradeGateDecision> demoDecisions({DateTime? now}) {
    final t = (now ?? DateTime.now()).toUtc();
    return [
      AutoTradeGateDecision(
        symbol: 'NVDA',
        timestamp: t.subtract(const Duration(minutes: 18)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.sectorVelocity,
        passed: false,
        reason: 'Sector velocity negative (XLK breadth 34% < 50% minimum)',
        action: 'BUY',
        signalStrength: 68.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'AAPL',
        timestamp: t.subtract(const Duration(minutes: 18)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.signalStrength,
        passed: false,
        reason: 'Strength 58.3% < 65% minimum threshold',
        action: 'BUY',
        signalStrength: 58.3,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'MSFT',
        timestamp: t.subtract(const Duration(hours: 2)),
        trigger: 'background',
        category: AutoTradeGateCategory.earningsBlackout,
        passed: false,
        reason: 'Earnings blackout active (2 sessions before release)',
        action: 'BUY',
        signalStrength: 74.5,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'AMD',
        timestamp: t.subtract(const Duration(hours: 3)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.quoteDeviation,
        passed: false,
        reason: 'Live quote deviated 3.8% from signal price (> 3.0% guard)',
        action: 'BUY',
        signalStrength: 79.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'SPY',
        timestamp: t.subtract(const Duration(hours: 4)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.accepted,
        passed: true,
        reason: 'Passed all enabled entry gates',
        action: 'BUY',
        signalStrength: 81.2,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'TSLA',
        timestamp: t.subtract(const Duration(hours: 5)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.macroBlackout,
        passed: false,
        reason: 'Tier-1 macro blackout active (FOMC Rate Decision window)',
        action: 'BUY',
        signalStrength: 71.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'META',
        timestamp: t.subtract(const Duration(hours: 6)),
        trigger: 'background',
        category: AutoTradeGateCategory.signalStrength,
        passed: false,
        reason: 'Strength 54.0% < 65% minimum threshold',
        action: 'BUY',
        signalStrength: 54.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'AMZN',
        timestamp: t.subtract(const Duration(days: 2)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.riskGuard,
        passed: false,
        reason: 'RiskGuard blocked entry: max portfolio concentration reached',
        action: 'BUY',
        signalStrength: 76.4,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'QQQ',
        timestamp: t.subtract(const Duration(days: 3)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.duplicatePosition,
        passed: false,
        reason: 'Dropped pending BUY for QQQ: position already held',
        action: 'BUY',
        signalStrength: 72.1,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'GOOGL',
        timestamp: t.subtract(const Duration(days: 4)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.cooldown,
        passed: false,
        reason: 'Daily trade limit reached (3/3 entries today)',
        action: 'BUY',
        signalStrength: 69.5,
        isSample: true,
      ),
    ];
  }

  /// Representative PII-free sample Futures decisions for Demo Mode previews.
  static List<AutoTradeGateDecision> futuresDemoDecisions({DateTime? now}) {
    final t = (now ?? DateTime.now()).toUtc();
    return [
      AutoTradeGateDecision(
        symbol: '/NQH27',
        timestamp: t.subtract(const Duration(minutes: 14)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.riskGuard,
        passed: false,
        reason:
            'Margin guard blocked entry: contract initial margin exceeds cap',
        action: 'BUY',
        signalStrength: 74.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: '/ESH27',
        timestamp: t.subtract(const Duration(minutes: 28)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.signalStrength,
        passed: false,
        reason: 'Strength 56.0% < 65% minimum threshold',
        action: 'BUY',
        signalStrength: 56.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: '/GCH27',
        timestamp: t.subtract(const Duration(hours: 1)),
        trigger: 'background',
        category: AutoTradeGateCategory.quoteDeviation,
        passed: false,
        reason: 'Live quote deviated 3.4% from signal price (> 3.0% guard)',
        action: 'BUY',
        signalStrength: 78.5,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: '/CLH27',
        timestamp: t.subtract(const Duration(hours: 2)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.cooldown,
        passed: false,
        reason: 'Cooldown active (18 min remaining)',
        action: 'BUY',
        signalStrength: 69.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: '/MES',
        timestamp: t.subtract(const Duration(hours: 3)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.accepted,
        passed: true,
        reason: 'Passed all enabled futures entry gates',
        action: 'BUY',
        signalStrength: 82.0,
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: 'CYCLE',
        timestamp: t.subtract(const Duration(hours: 4)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.marketHours,
        passed: false,
        reason: 'Futures session closed or outside allowed hours',
        isSample: true,
      ),
      AutoTradeGateDecision(
        symbol: '/MNQH27',
        timestamp: t.subtract(const Duration(days: 1)),
        trigger: 'foreground',
        category: AutoTradeGateCategory.duplicatePosition,
        passed: false,
        reason: 'Skipped BUY for /MNQH27: position already held',
        action: 'BUY',
        signalStrength: 71.2,
        isSample: true,
      ),
    ];
  }

  static String _bounded(String value, int maxLength) =>
      value.length <= maxLength ? value : value.substring(0, maxLength);
}
