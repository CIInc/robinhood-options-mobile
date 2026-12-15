import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';

/// Result of evaluating an automated equity entry against an upcoming earnings
/// blackout window.
class EarningsBlackoutResult {
  final bool isBlocked;
  final String? rejectionReason;
  final DateTime? nextEarningsDate;
  final String? timing; // 'am', 'pm', or null
  final String sessionLabel; // 'Before Open', 'After Close', 'TBD'
  final int? daysUntil;

  const EarningsBlackoutResult({
    required this.isBlocked,
    this.rejectionReason,
    this.nextEarningsDate,
    this.timing,
    this.sessionLabel = 'TBD',
    this.daysUntil,
  });

  bool get isBlackoutActive => isBlocked;
}

/// Action recommended by the Pre-Earnings IV Expansion Harvester.
enum PreEarningsHarvesterAction {
  none,
  enterCalendarSpread,
  enterLongStraddle,
  exitBeforeAnnouncement,
}

/// Evaluation result for the opt-in Pre-Earnings IV Expansion Harvester.
class PreEarningsIvHarvesterSignal {
  final String symbol;
  final PreEarningsHarvesterAction action;
  final DateTime? nextEarningsDate;
  final String sessionLabel;
  final int? daysUntil;
  final int? hoursUntil;
  final DateTime? mandatoryExitAt;
  final String rationale;

  const PreEarningsIvHarvesterSignal({
    required this.symbol,
    required this.action,
    this.nextEarningsDate,
    this.sessionLabel = 'TBD',
    this.daysUntil,
    this.hoursUntil,
    this.mandatoryExitAt,
    required this.rationale,
  });

  bool get shouldEnter =>
      action == PreEarningsHarvesterAction.enterCalendarSpread ||
      action == PreEarningsHarvesterAction.enterLongStraddle;

  bool get shouldExit =>
      action == PreEarningsHarvesterAction.exitBeforeAnnouncement;
}

/// Pure, deterministic service for Earnings Blackout Gate checks and
/// Pre-Earnings IV Expansion Harvester evaluation.
class EarningsBlackoutService {
  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Extracts the nearest upcoming earnings `(date, timing)` from raw brokerage
  /// earnings records (`instrument.earningsObj` / `service.getEarnings()`).
  static (DateTime?, String?) extractNextEarnings(
    List<dynamic>? rawEarnings, {
    DateTime? now,
  }) {
    if (rawEarnings == null || rawEarnings.isEmpty) return (null, null);
    final today = _dateOnly(now ?? DateTime.now());
    DateTime? earliestDate;
    String? earliestTiming;

    for (final item in rawEarnings) {
      if (item is! Map) continue;
      final report = item['report'];
      if (report is! Map) continue;
      final dateStr = report['date']?.toString();
      if (dateStr == null || dateStr.isEmpty) continue;
      final parsed = DateTime.tryParse(dateStr);
      if (parsed == null) continue;
      final day = _dateOnly(parsed);
      if (!day.isBefore(today)) {
        if (earliestDate == null || day.isBefore(_dateOnly(earliestDate))) {
          earliestDate = parsed;
          earliestTiming = report['timing']?.toString().toLowerCase().trim();
        }
      }
    }
    return (earliestDate, earliestTiming);
  }

  /// Normalizes earnings timing into `'Before Open'`, `'After Close'`, or `'TBD'`.
  static String formatSessionLabel(String? timing) {
    final t = timing?.toLowerCase().trim();
    if (t == 'am' || t == 'bmo' || t == 'before open') {
      return 'Before Open';
    }
    if (t == 'pm' || t == 'amc' || t == 'after close') {
      return 'After Close';
    }
    return 'TBD';
  }

  /// Resolves the approximate announcement timestamp in local/market wall time
  /// (`09:30` for BMO, `16:00` for AMC/unspecified).
  static DateTime resolveAnnouncementDateTime(
    DateTime earningsDate,
    String? timing,
  ) {
    final t = timing?.toLowerCase().trim();
    final isBmo = t == 'am' || t == 'bmo' || t == 'before open';
    return DateTime(
      earningsDate.year,
      earningsDate.month,
      earningsDate.day,
      isBmo ? 9 : 16,
      isBmo ? 30 : 0,
    );
  }

  /// Evaluates whether [nextEarningsDate] falls inside the pre-earnings
  /// blackout window `[0, blackoutDays]`.
  static EarningsBlackoutResult evaluateBlackout({
    required bool enabled,
    required int blackoutDays,
    DateTime? nextEarningsDate,
    String? timing,
    DateTime? now,
    bool failClosedOnMissingDate = false,
  }) {
    final current = now ?? DateTime.now();
    final sessionLabel = formatSessionLabel(timing);

    if (!enabled) {
      final int? daysUntil = nextEarningsDate != null
          ? _dateOnly(nextEarningsDate).difference(_dateOnly(current)).inDays
          : null;
      return EarningsBlackoutResult(
        isBlocked: false,
        nextEarningsDate: nextEarningsDate,
        timing: timing,
        sessionLabel: sessionLabel,
        daysUntil: daysUntil,
      );
    }

    if (nextEarningsDate == null) {
      if (failClosedOnMissingDate) {
        return const EarningsBlackoutResult(
          isBlocked: true,
          rejectionReason: 'Earnings date unavailable (fail-closed)',
          sessionLabel: 'TBD',
        );
      }
      return const EarningsBlackoutResult(
        isBlocked: false,
        sessionLabel: 'TBD',
      );
    }

    final today = _dateOnly(current);
    final reportDay = _dateOnly(nextEarningsDate);
    final daysUntil = reportDay.difference(today).inDays;
    final clampedWindow = blackoutDays < 0 ? 0 : blackoutDays;

    if (daysUntil >= 0 && daysUntil <= clampedWindow) {
      // If report is today and was BMO after 09:30, announcement already passed.
      final isBmo = timing?.toLowerCase().trim() == 'am' ||
          timing?.toLowerCase().trim() == 'bmo';
      if (daysUntil == 0 && isBmo && current.hour >= 10) {
        return EarningsBlackoutResult(
          isBlocked: false,
          nextEarningsDate: nextEarningsDate,
          timing: timing,
          sessionLabel: sessionLabel,
          daysUntil: 0,
        );
      }
      final unit = daysUntil == 1 ? 'day' : 'days';
      return EarningsBlackoutResult(
        isBlocked: true,
        rejectionReason: 'Earnings announcement in $daysUntil $unit',
        nextEarningsDate: nextEarningsDate,
        timing: timing,
        sessionLabel: sessionLabel,
        daysUntil: daysUntil,
      );
    }

    return EarningsBlackoutResult(
      isBlocked: false,
      nextEarningsDate: nextEarningsDate,
      timing: timing,
      sessionLabel: sessionLabel,
      daysUntil: daysUntil,
    );
  }

  /// Evaluates the opt-in Pre-Earnings IV Expansion Harvester for [symbol].
  ///
  /// Enters a Calendar Spread or Long Straddle 10–14 days prior to earnings
  /// when historical #301 metrics are available, and flags a mandatory exit
  /// 24 hours prior to the announcement to avoid binary gap risk.
  static PreEarningsIvHarvesterSignal evaluatePreEarningsIvHarvester({
    required String symbol,
    required bool enabled,
    DateTime? nextEarningsDate,
    String? timing,
    EarningsMoveAnalysis? analysis,
    bool hasOpenHarvesterPosition = false,
    int entryMinDays = 10,
    int entryMaxDays = 14,
    int exitHoursBefore = 24,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final sessionLabel = formatSessionLabel(timing);

    if (!enabled) {
      return PreEarningsIvHarvesterSignal(
        symbol: symbol,
        action: PreEarningsHarvesterAction.none,
        nextEarningsDate: nextEarningsDate,
        sessionLabel: sessionLabel,
        rationale: 'Pre-Earnings IV Expansion Harvester is disabled.',
      );
    }

    if (nextEarningsDate == null) {
      return PreEarningsIvHarvesterSignal(
        symbol: symbol,
        action: PreEarningsHarvesterAction.none,
        sessionLabel: sessionLabel,
        rationale: 'No confirmed upcoming earnings date for $symbol.',
      );
    }

    final announcementAt =
        resolveAnnouncementDateTime(nextEarningsDate, timing);
    final mandatoryExitAt =
        announcementAt.subtract(Duration(hours: exitHoursBefore));
    final hoursUntil = announcementAt.difference(current).inHours;
    final daysUntil =
        _dateOnly(nextEarningsDate).difference(_dateOnly(current)).inDays;

    if (hasOpenHarvesterPosition && hoursUntil <= exitHoursBefore) {
      return PreEarningsIvHarvesterSignal(
        symbol: symbol,
        action: PreEarningsHarvesterAction.exitBeforeAnnouncement,
        nextEarningsDate: nextEarningsDate,
        sessionLabel: sessionLabel,
        daysUntil: daysUntil,
        hoursUntil: hoursUntil,
        mandatoryExitAt: mandatoryExitAt,
        rationale:
            'Mandatory pre-earnings exit triggered ($hoursUntil h to $sessionLabel report); closing before binary gap.',
      );
    }

    if (!hasOpenHarvesterPosition &&
        daysUntil >= entryMinDays &&
        daysUntil <= entryMaxDays) {
      final straddle = analysis?.straddleEstimate;
      final summary = analysis?.summary;
      final bool preferStraddle = straddle != null &&
          straddle.recommendedStrategy ==
              StraddleStrategyRecommendation.buyStraddleOrStrangle;
      final action = preferStraddle
          ? PreEarningsHarvesterAction.enterLongStraddle
          : PreEarningsHarvesterAction.enterCalendarSpread;
      final strategyName = preferStraddle ? 'Long Straddle' : 'Calendar Spread';
      final impliedText = straddle != null
          ? '±${straddle.impliedMovePct.toStringAsFixed(1)}%'
          : 'N/A';
      final histCount = summary?.quartersWithRealizedMoves ?? 0;

      return PreEarningsIvHarvesterSignal(
        symbol: symbol,
        action: action,
        nextEarningsDate: nextEarningsDate,
        sessionLabel: sessionLabel,
        daysUntil: daysUntil,
        hoursUntil: hoursUntil,
        mandatoryExitAt: mandatoryExitAt,
        rationale:
            '$strategyName pre-earnings IV expansion window ($daysUntil d to $sessionLabel; implied move $impliedText, $histCount Q history). Auto-exits ${exitHoursBefore}h pre-report.',
      );
    }

    return PreEarningsIvHarvesterSignal(
      symbol: symbol,
      action: PreEarningsHarvesterAction.none,
      nextEarningsDate: nextEarningsDate,
      sessionLabel: sessionLabel,
      daysUntil: daysUntil,
      hoursUntil: hoursUntil,
      mandatoryExitAt: mandatoryExitAt,
      rationale: daysUntil < entryMinDays
          ? 'Inside ${entryMinDays}d pre-earnings window ($daysUntil d remaining); skipping new IV harvester entry.'
          : 'Outside $entryMinDays–${entryMaxDays}d pre-earnings entry window ($daysUntil d remaining).',
    );
  }
}
