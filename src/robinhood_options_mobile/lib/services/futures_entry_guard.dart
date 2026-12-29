/// Pure-Dart pre-entry safety guard for Futures Auto-Trading enforcing
/// expiration / First-Notice roll windows and margin utilization caps.
class FuturesEntryGuard {
  const FuturesEntryGuard._();

  static const Map<String, int> _monthCodes = {
    'F': 1, // Jan
    'G': 2, // Feb
    'H': 3, // Mar
    'J': 4, // Apr
    'K': 5, // May
    'M': 6, // Jun
    'N': 7, // Jul
    'Q': 8, // Aug
    'U': 9, // Sep
    'V': 10, // Oct
    'X': 11, // Nov
    'Z': 12, // Dec
  };

  /// Default roll/First-Notice buffer days before the estimated expiry.
  static const int defaultRollBufferDays = 5;

  /// Default maximum allowed margin utilization fraction (75%).
  static const double defaultMaxMarginUtilization = 0.75;

  /// Parses an approximate contract delivery month (1st of month, UTC) from a
  /// futures symbol like `/MNQH27:XCME`, `MESH27`, or `1OZG27`.
  /// Returns `null` if no recognized month+year code is present.
  static DateTime? parseContractMonth(String contractLabel) {
    final cleaned = contractLabel.trim().toUpperCase().split(':').first;
    final match = RegExp(r'([FGHJKMNQUVXZ])(\d{2})$').firstMatch(cleaned);
    if (match == null) return null;
    final month = _monthCodes[match.group(1)!];
    final yy = int.tryParse(match.group(2)!);
    if (month == null || yy == null) return null;
    return DateTime.utc(2000 + yy, month, 1);
  }

  /// Returns `true` when [contractLabel] or explicit [expiryDate] is within
  /// [rollBufferDays] of expiration / First Notice.
  static bool isWithinRollWindow({
    required String contractLabel,
    DateTime? expiryDate,
    DateTime? now,
    int rollBufferDays = defaultRollBufferDays,
  }) {
    final refNow = (now ?? DateTime.now()).toUtc();
    final target = expiryDate?.toUtc() ?? parseContractMonth(contractLabel);
    if (target == null) return false;
    final remaining = target.difference(refNow).inDays;
    return remaining <= rollBufferDays;
  }

  /// Evaluates whether a new futures entry is allowed given current margin
  /// utilization and contract expiration/roll proximity.
  static ({bool allowed, String? reason}) evaluate({
    required String contractLabel,
    DateTime? expiryDate,
    DateTime? now,
    required bool allowContractRollover,
    int rollBufferDays = defaultRollBufferDays,
    double usedMargin = 0.0,
    double totalEquity = 0.0,
    double maxMarginUtilization = defaultMaxMarginUtilization,
  }) {
    if (!allowContractRollover &&
        isWithinRollWindow(
          contractLabel: contractLabel,
          expiryDate: expiryDate,
          now: now,
          rollBufferDays: rollBufferDays,
        )) {
      return (
        allowed: false,
        reason: 'Contract $contractLabel is within $rollBufferDays days of '
            'expiration / First Notice (rollover guard active).',
      );
    }

    if (totalEquity > 0 && usedMargin > 0) {
      final utilization = usedMargin / totalEquity;
      if (utilization >= maxMarginUtilization) {
        final pct = (utilization * 100).toStringAsFixed(1);
        final capPct = (maxMarginUtilization * 100).toStringAsFixed(0);
        return (
          allowed: false,
          reason: 'Margin utilization $pct% exceeds $capPct% entry cap.',
        );
      }
    }

    return (allowed: true, reason: null);
  }
}
