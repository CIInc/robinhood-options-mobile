import 'package:intl/intl.dart';

/// Tier-1 market-wide scheduled macroeconomic catalysts.
enum MacroCatalystType {
  fomc,
  cpi,
  pce,
  nfp,
  opex;

  String get code => name.toUpperCase();

  String get displayName {
    switch (this) {
      case MacroCatalystType.fomc:
        return 'FOMC Rate Decision';
      case MacroCatalystType.cpi:
        return 'US CPI Release';
      case MacroCatalystType.pce:
        return 'Core PCE Print';
      case MacroCatalystType.nfp:
        return 'Non-Farm Payrolls';
      case MacroCatalystType.opex:
        return 'Triple Witching OPEX';
    }
  }

  static MacroCatalystType fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final value in MacroCatalystType.values) {
      if (value.name == normalized) return value;
    }
    if (normalized.contains('fomc') || normalized.contains('fed')) {
      return MacroCatalystType.fomc;
    }
    if (normalized.contains('cpi')) return MacroCatalystType.cpi;
    if (normalized.contains('pce')) return MacroCatalystType.pce;
    if (normalized.contains('nfp') || normalized.contains('payroll')) {
      return MacroCatalystType.nfp;
    }
    return MacroCatalystType.opex;
  }
}

/// A scheduled Tier-1 macroeconomic catalyst with UTC & Eastern Time metadata.
class MacroCatalystEvent {
  final MacroCatalystType type;
  final String label;
  final DateTime scheduledAtUtc;
  final String source;
  final DateTime? fetchedAtUtc;
  final bool isStale;

  const MacroCatalystEvent({
    required this.type,
    required this.label,
    required this.scheduledAtUtc,
    this.source = 'Deterministic US Macro Calendar',
    this.fetchedAtUtc,
    this.isStale = false,
  });

  String get easternTimeLabel =>
      MacroEventBlackoutService.formatEasternTimestamp(scheduledAtUtc);

  Map<String, dynamic> toMap() => {
        'type': type.code,
        'label': label,
        'scheduledAtMs': scheduledAtUtc.toUtc().millisecondsSinceEpoch,
        'scheduledAtIso': scheduledAtUtc.toUtc().toIso8601String(),
        'easternTimeLabel': easternTimeLabel,
        'source': source,
        if (fetchedAtUtc != null)
          'fetchedAtMs': fetchedAtUtc!.toUtc().millisecondsSinceEpoch,
        'isStale': isStale,
      };

  factory MacroCatalystEvent.fromMap(
    Map<String, dynamic> map, {
    String fallbackSource = 'macroAssessment Cache',
    DateTime? fallbackFetchedAtUtc,
    bool isStale = false,
  }) {
    final rawMs = map['scheduledAtMs'];
    DateTime? scheduled;
    if (rawMs is num) {
      scheduled = DateTime.fromMillisecondsSinceEpoch(
        rawMs.toInt(),
        isUtc: true,
      );
    } else if (map['scheduledAtIso'] != null) {
      scheduled = DateTime.tryParse(map['scheduledAtIso'].toString())?.toUtc();
    }
    scheduled ??= DateTime.now().toUtc();

    final rawFetched = map['fetchedAtMs'];
    final fetched = rawFetched is num
        ? DateTime.fromMillisecondsSinceEpoch(rawFetched.toInt(), isUtc: true)
        : fallbackFetchedAtUtc;

    final type = MacroCatalystType.fromString(map['type']?.toString());
    return MacroCatalystEvent(
      type: type,
      label: map['label']?.toString().isNotEmpty == true
          ? map['label'].toString()
          : type.displayName,
      scheduledAtUtc: scheduled.toUtc(),
      source: map['source']?.toString().isNotEmpty == true
          ? map['source'].toString()
          : fallbackSource,
      fetchedAtUtc: fetched,
      isStale: (map['isStale'] as bool?) ?? isStale,
    );
  }
}

/// Resolution result for upcoming macro catalysts including provenance.
class MacroCatalystSchedule {
  final List<MacroCatalystEvent> events;
  final String provenanceLabel;
  final bool isFromCache;
  final bool isStaleFallback;
  final DateTime? updatedAtUtc;

  const MacroCatalystSchedule({
    required this.events,
    required this.provenanceLabel,
    required this.isFromCache,
    required this.isStaleFallback,
    this.updatedAtUtc,
  });
}

/// Result of evaluating an automated entry or UI state against Tier-1 macro
/// catalyst blackout windows.
class MacroBlackoutResult {
  final bool isBlocked;
  final bool isApproaching;
  final MacroCatalystEvent? activeEvent;
  final MacroCatalystEvent? nextEvent;
  final int? minutesUntilNext;
  final int? minutesSinceActive;
  final DateTime? windowStartUtc;
  final DateTime? windowEndUtc;
  final String? rejectionReason;
  final String provenanceLabel;
  final bool isStaleFallback;

  const MacroBlackoutResult({
    required this.isBlocked,
    required this.isApproaching,
    this.activeEvent,
    this.nextEvent,
    this.minutesUntilNext,
    this.minutesSinceActive,
    this.windowStartUtc,
    this.windowEndUtc,
    this.rejectionReason,
    this.provenanceLabel = 'Deterministic US Macro Calendar',
    this.isStaleFallback = false,
  });

  bool get isBlackoutActive => isBlocked;

  MacroCatalystEvent? get highlightEvent => activeEvent ?? nextEvent;

  String get countdownLabel {
    final target = activeEvent ?? nextEvent;
    if (target == null) return '';
    if (activeEvent != null && minutesSinceActive != null) {
      if (minutesSinceActive! < 0) {
        return 'In ${minutesSinceActive!.abs()}m';
      }
      if (minutesSinceActive! == 0) {
        return 'Live Now';
      }
      return '${minutesSinceActive}m post-print';
    }
    final mins = minutesUntilNext;
    if (mins == null) return '';
    if (mins <= 0) return 'Live Now';
    if (mins < 60) return 'In ${mins}m';
    final hours = mins ~/ 60;
    final remMins = mins % 60;
    if (hours < 24) {
      return remMins > 0 ? 'In ${hours}h ${remMins}m' : 'In ${hours}h';
    }
    final days = hours ~/ 24;
    final remHours = hours % 24;
    return remHours > 0 ? 'In ${days}d ${remHours}h' : 'In ${days}d';
  }
}

/// Pure, deterministic service for Tier-1 US Macro Catalyst scheduling,
/// Eastern Time (`America/New_York`) DST-aware windowing, and pre-entry
/// blackout gating (`FOMC`, `CPI`, `PCE`, `NFP`, `OPEX`).
class MacroEventBlackoutService {
  static const Duration cacheFreshnessWindow = Duration(days: 7);
  static const Duration approachingThreshold = Duration(hours: 24);

  /// Returns `true` when [utc] falls inside US Eastern Daylight Time (EDT):
  /// 2nd Sunday of March at 07:00 UTC (2:00 AM EST) until
  /// 1st Sunday of November at 06:00 UTC (2:00 AM EDT).
  static bool isUsEasternDst(DateTime utc) {
    final u = utc.toUtc();
    final year = u.year;
    final dstStart = _nthSundayOfMonthUtc(year, DateTime.march, 2, 7);
    final dstEnd = _nthSundayOfMonthUtc(year, DateTime.november, 1, 6);
    return !u.isBefore(dstStart) && u.isBefore(dstEnd);
  }

  static DateTime _nthSundayOfMonthUtc(
    int year,
    int month,
    int nth,
    int hourUtc,
  ) {
    final first = DateTime.utc(year, month, 1, hourUtc);
    final offsetToSunday = (DateTime.sunday - first.weekday) % 7;
    final day = 1 + offsetToSunday + (nth - 1) * 7;
    return DateTime.utc(year, month, day, hourUtc);
  }

  /// Eastern Time offset from UTC in hours (`-4` EDT, `-5` EST).
  static int easternOffsetHours(DateTime utc) => isUsEasternDst(utc) ? -4 : -5;

  /// Converts an Eastern Time wall-clock timestamp to UTC.
  static DateTime easternToUtc(
    int year,
    int month,
    int day,
    int hourEt,
    int minuteEt,
  ) {
    // Initial EST estimate (-5h), then verify whether the resulting instant
    // is actually in EDT (-4h).
    final estGuess = DateTime.utc(year, month, day, hourEt + 5, minuteEt);
    if (isUsEasternDst(estGuess)) {
      return DateTime.utc(year, month, day, hourEt + 4, minuteEt);
    }
    return estGuess;
  }

  /// Formats [utc] in Eastern Time as `'MMM d · h:mm a ET'`.
  static String formatEasternTimestamp(DateTime utc) {
    final u = utc.toUtc();
    final etWall = u.add(Duration(hours: easternOffsetHours(u)));
    final formatted = DateFormat('MMM d · h:mm a').format(etWall);
    return '$formatted ET';
  }

  /// Generates deterministic Tier-1 US macro catalyst timestamps over
  /// `[now - 1 day, now + horizonDays]`.
  static List<MacroCatalystEvent> generateUpcomingCatalysts({
    DateTime? now,
    int horizonDays = 45,
  }) {
    final currentUtc = (now ?? DateTime.now()).toUtc();
    final windowStart = currentUtc.subtract(const Duration(days: 1));
    final windowEnd = currentUtc.add(Duration(days: horizonDays));
    final events = <MacroCatalystEvent>[];

    // Cover months spanning windowStart..windowEnd
    var cursor = DateTime.utc(windowStart.year, windowStart.month, 1);
    final endMonth = DateTime.utc(windowEnd.year, windowEnd.month, 1);

    while (!cursor.isAfter(endMonth)) {
      final year = cursor.year;
      final month = cursor.month;

      // 1. Non-Farm Payrolls (NFP): 1st Friday of month at 8:30 AM ET
      // (shifted to 2nd Friday if 1st Friday is Jan 1 or Jul 4).
      var nfpDay = _nthWeekdayOfMonth(year, month, DateTime.friday, 1);
      if ((month == 1 && nfpDay == 1) || (month == 7 && nfpDay == 4)) {
        nfpDay += 7;
      }
      events.add(MacroCatalystEvent(
        type: MacroCatalystType.nfp,
        label: MacroCatalystType.nfp.displayName,
        scheduledAtUtc: easternToUtc(year, month, nfpDay, 8, 30),
        fetchedAtUtc: currentUtc,
      ));

      // 2. US CPI: typically 2nd Wednesday (or 12th-14th weekday) at 8:30 AM ET
      final cpiDay = _nthWeekdayOfMonth(year, month, DateTime.wednesday, 2);
      events.add(MacroCatalystEvent(
        type: MacroCatalystType.cpi,
        label: MacroCatalystType.cpi.displayName,
        scheduledAtUtc: easternToUtc(year, month, cpiDay, 8, 30),
        fetchedAtUtc: currentUtc,
      ));

      // 3. Core PCE: last Friday of month at 8:30 AM ET
      final pceDay = _lastWeekdayOfMonth(year, month, DateTime.friday);
      events.add(MacroCatalystEvent(
        type: MacroCatalystType.pce,
        label: MacroCatalystType.pce.displayName,
        scheduledAtUtc: easternToUtc(year, month, pceDay, 8, 30),
        fetchedAtUtc: currentUtc,
      ));

      // 4. Triple/Quadruple Witching OPEX: 3rd Friday of Mar, Jun, Sep, Dec at 4:00 PM ET
      if (month == 3 || month == 6 || month == 9 || month == 12) {
        final opexDay = _nthWeekdayOfMonth(year, month, DateTime.friday, 3);
        events.add(MacroCatalystEvent(
          type: MacroCatalystType.opex,
          label: MacroCatalystType.opex.displayName,
          scheduledAtUtc: easternToUtc(year, month, opexDay, 16, 0),
          fetchedAtUtc: currentUtc,
        ));
      }

      // 5. FOMC Rate Decision: 8 scheduled meetings/year (Jan, Mar, May, Jun, Jul, Sep, Nov, Dec)
      // Modeled on 3rd Wednesday (or 1st Wednesday in May/Nov) at 2:00 PM ET.
      if (const {1, 3, 5, 6, 7, 9, 11, 12}.contains(month)) {
        final nth = (month == 5 || month == 11) ? 1 : 3;
        final fomcDay =
            _nthWeekdayOfMonth(year, month, DateTime.wednesday, nth);
        events.add(MacroCatalystEvent(
          type: MacroCatalystType.fomc,
          label: MacroCatalystType.fomc.displayName,
          scheduledAtUtc: easternToUtc(year, month, fomcDay, 14, 0),
          fetchedAtUtc: currentUtc,
        ));
      }

      cursor = DateTime.utc(year, month + 1, 1);
    }

    events.removeWhere(
      (e) =>
          e.scheduledAtUtc.isBefore(windowStart) ||
          e.scheduledAtUtc.isAfter(windowEnd),
    );
    events.sort((a, b) => a.scheduledAtUtc.compareTo(b.scheduledAtUtc));
    return events;
  }

  static int _nthWeekdayOfMonth(int year, int month, int weekday, int nth) {
    final first = DateTime.utc(year, month, 1);
    final offset = (weekday - first.weekday + 7) % 7;
    return 1 + offset + (nth - 1) * 7;
  }

  static int _lastWeekdayOfMonth(int year, int month, int weekday) {
    final last = DateTime.utc(year, month + 1, 0);
    final offset = (last.weekday - weekday + 7) % 7;
    return last.day - offset;
  }

  /// Resolves the active catalyst schedule from cached `macroAssessment`
  /// events when fresh, or falls back deterministically to the built-in US
  /// macro calendar with explicit provenance.
  static MacroCatalystSchedule resolveSchedule({
    List<MacroCatalystEvent>? cachedEvents,
    String? cachedSource,
    DateTime? cachedUpdatedAt,
    DateTime? now,
  }) {
    final currentUtc = (now ?? DateTime.now()).toUtc();
    final hasCached = cachedEvents != null && cachedEvents.isNotEmpty;
    final isFresh = hasCached &&
        cachedUpdatedAt != null &&
        currentUtc.difference(cachedUpdatedAt.toUtc()) <= cacheFreshnessWindow;

    if (isFresh) {
      final sorted = List<MacroCatalystEvent>.from(cachedEvents)
        ..sort((a, b) => a.scheduledAtUtc.compareTo(b.scheduledAtUtc));
      return MacroCatalystSchedule(
        events: sorted,
        provenanceLabel: cachedSource?.isNotEmpty == true
            ? cachedSource!
            : 'macroAssessment Cache',
        isFromCache: true,
        isStaleFallback: false,
        updatedAtUtc: cachedUpdatedAt.toUtc(),
      );
    }

    final fallback = generateUpcomingCatalysts(now: currentUtc);
    return MacroCatalystSchedule(
      events: fallback,
      provenanceLabel: hasCached
          ? 'Deterministic Calendar (Stale Cache Fallback)'
          : 'Deterministic US Macro Calendar',
      isFromCache: false,
      isStaleFallback: hasCached,
      updatedAtUtc: currentUtc,
    );
  }

  /// Evaluates whether [now] falls inside a Tier-1 macro catalyst blackout
  /// window (`[event - preEventMinutes, event + postEventMinutes]`).
  static MacroBlackoutResult evaluateBlackout({
    required bool enabled,
    int preEventMinutes = 60,
    int postEventMinutes = 30,
    List<MacroCatalystEvent>? catalysts,
    List<MacroCatalystEvent>? cachedEvents,
    String? cachedSource,
    DateTime? cachedUpdatedAt,
    DateTime? now,
  }) {
    final currentUtc = (now ?? DateTime.now()).toUtc();
    final safePre = preEventMinutes < 0 ? 0 : preEventMinutes;
    final safePost = postEventMinutes < 0 ? 0 : postEventMinutes;

    late final List<MacroCatalystEvent> events;
    late final String provenanceLabel;
    late final bool isStaleFallback;

    if (catalysts != null) {
      events = List<MacroCatalystEvent>.from(catalysts)
        ..sort((a, b) => a.scheduledAtUtc.compareTo(b.scheduledAtUtc));
      provenanceLabel =
          events.isNotEmpty ? events.first.source : 'Custom Catalyst Schedule';
      isStaleFallback = events.any((e) => e.isStale);
    } else {
      final schedule = resolveSchedule(
        cachedEvents: cachedEvents,
        cachedSource: cachedSource,
        cachedUpdatedAt: cachedUpdatedAt,
        now: currentUtc,
      );
      events = schedule.events;
      provenanceLabel = schedule.provenanceLabel;
      isStaleFallback = schedule.isStaleFallback;
    }

    MacroCatalystEvent? activeEvent;
    DateTime? activeWindowStart;
    DateTime? activeWindowEnd;
    int? minutesSinceActive;

    MacroCatalystEvent? nextEvent;
    int? minutesUntilNext;

    for (final event in events) {
      final start = event.scheduledAtUtc.subtract(Duration(minutes: safePre));
      final end = event.scheduledAtUtc.add(Duration(minutes: safePost));

      if (!currentUtc.isBefore(start) && !currentUtc.isAfter(end)) {
        activeEvent = event;
        activeWindowStart = start;
        activeWindowEnd = end;
        minutesSinceActive =
            currentUtc.difference(event.scheduledAtUtc).inMinutes;
        break;
      }

      if (event.scheduledAtUtc.isAfter(currentUtc) && nextEvent == null) {
        nextEvent = event;
        minutesUntilNext =
            event.scheduledAtUtc.difference(currentUtc).inMinutes;
      }
    }

    final isApproaching = activeEvent != null ||
        (nextEvent != null &&
            nextEvent.scheduledAtUtc.difference(currentUtc) <=
                approachingThreshold);

    if (enabled && activeEvent != null) {
      return MacroBlackoutResult(
        isBlocked: true,
        isApproaching: true,
        activeEvent: activeEvent,
        nextEvent: nextEvent ?? activeEvent,
        minutesUntilNext: 0,
        minutesSinceActive: minutesSinceActive,
        windowStartUtc: activeWindowStart,
        windowEndUtc: activeWindowEnd,
        rejectionReason:
            'Macro Catalyst Blackout: ${activeEvent.label} (${activeEvent.easternTimeLabel}, window -${safePre}m/+${safePost}m)',
        provenanceLabel: provenanceLabel,
        isStaleFallback: isStaleFallback,
      );
    }

    return MacroBlackoutResult(
      isBlocked: false,
      isApproaching: isApproaching,
      activeEvent: activeEvent,
      nextEvent: nextEvent,
      minutesUntilNext: minutesUntilNext,
      minutesSinceActive: minutesSinceActive,
      windowStartUtc: activeWindowStart,
      windowEndUtc: activeWindowEnd,
      provenanceLabel: provenanceLabel,
      isStaleFallback: isStaleFallback,
    );
  }
}
