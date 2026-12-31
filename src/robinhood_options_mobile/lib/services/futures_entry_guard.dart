import 'package:robinhood_options_mobile/services/futures_margin_risk_service.dart';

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

  static const Map<int, String> _codeByMonth = {
    1: 'F',
    2: 'G',
    3: 'H',
    4: 'J',
    5: 'K',
    6: 'M',
    7: 'N',
    8: 'Q',
    9: 'U',
    10: 'V',
    11: 'X',
    12: 'Z',
  };

  /// Standard active delivery months per futures root symbol.
  static const Map<String, List<int>> _deliveryMonthsByRoot = {
    // Quarterly Equity Index, Rates & FX
    'ES': [3, 6, 9, 12],
    'MES': [3, 6, 9, 12],
    'NQ': [3, 6, 9, 12],
    'MNQ': [3, 6, 9, 12],
    'YM': [3, 6, 9, 12],
    'MYM': [3, 6, 9, 12],
    'RTY': [3, 6, 9, 12],
    'M2K': [3, 6, 9, 12],
    'ZB': [3, 6, 9, 12],
    'ZN': [3, 6, 9, 12],
    'ZF': [3, 6, 9, 12],
    '6E': [3, 6, 9, 12],
    'M6E': [3, 6, 9, 12],
    '6B': [3, 6, 9, 12],
    'M6B': [3, 6, 9, 12],
    '6A': [3, 6, 9, 12],
    'M6A': [3, 6, 9, 12],
    '6J': [3, 6, 9, 12],
    'M6J': [3, 6, 9, 12],
    // Metals
    'GC': [2, 4, 6, 8, 10, 12],
    'MGC': [2, 4, 6, 8, 10, 12],
    '1OZ': [2, 4, 6, 8, 10, 12],
    'SI': [3, 5, 7, 9, 12],
    'SIL': [3, 5, 7, 9, 12],
    'SIC': [3, 5, 7, 9, 12],
    'HG': [3, 5, 7, 9, 12],
    'MHG': [3, 5, 7, 9, 12],
    // Grains
    'ZC': [3, 5, 7, 9, 12],
    'ZW': [3, 5, 7, 9, 12],
    'ZS': [1, 3, 5, 7, 8, 9, 11],
    // Monthly Energy & Crypto
    'CL': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
    'MCL': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
    'NG': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
    'MNG': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
    'BTC': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
    'MBT': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
    'ETH': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
    'MET': [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12],
  };

  /// Approximate single-contract notional, initial margin, and lower-margin
  /// micro equivalent for supported futures roots (descriptive planning estimates).
  static const Map<String, ({double notional, double margin, String? micro})>
      _estimatedContractSpecs = {
    // Micros
    'MES': (notional: 30000, margin: 1600, micro: null),
    'MNQ': (notional: 42000, margin: 2200, micro: null),
    'MYM': (notional: 21500, margin: 1100, micro: null),
    'M2K': (notional: 11000, margin: 750, micro: null),
    'MCL': (notional: 7000, margin: 650, micro: null),
    'MNG': (notional: 3500, margin: 450, micro: null),
    'MGC': (notional: 27000, margin: 1200, micro: null),
    '1OZ': (notional: 2700, margin: 200, micro: null),
    'SIL': (notional: 30000, margin: 2200, micro: null),
    'SIC': (notional: 3000, margin: 350, micro: null),
    'MHG': (notional: 10500, margin: 600, micro: null),
    'M6E': (notional: 13500, margin: 300, micro: null),
    'M6B': (notional: 8000, margin: 250, micro: null),
    'M6A': (notional: 6500, margin: 200, micro: null),
    'M6J': (notional: 8000, margin: 300, micro: null),
    'MBT': (notional: 9000, margin: 2500, micro: null),
    'MET': (notional: 3500, margin: 900, micro: null),
    // Standards
    'ES': (notional: 300000, margin: 16000, micro: 'MES'),
    'NQ': (notional: 420000, margin: 22000, micro: 'MNQ'),
    'YM': (notional: 215000, margin: 11000, micro: 'MYM'),
    'RTY': (notional: 110000, margin: 7500, micro: 'M2K'),
    'CL': (notional: 70000, margin: 6500, micro: 'MCL'),
    'NG': (notional: 35000, margin: 4500, micro: 'MNG'),
    'GC': (notional: 270000, margin: 12000, micro: 'MGC'),
    'SI': (notional: 150000, margin: 11000, micro: 'SIL'),
    'HG': (notional: 105000, margin: 6000, micro: 'MHG'),
    'ZB': (notional: 115000, margin: 4000, micro: null),
    'ZN': (notional: 110000, margin: 2500, micro: null),
    'ZF': (notional: 107000, margin: 1500, micro: null),
    'ZC': (notional: 22000, margin: 1500, micro: null),
    'ZW': (notional: 28000, margin: 2000, micro: null),
    'ZS': (notional: 50000, margin: 2500, micro: null),
    '6E': (notional: 135000, margin: 3000, micro: 'M6E'),
    '6B': (notional: 80000, margin: 2500, micro: 'M6B'),
    '6A': (notional: 65000, margin: 2000, micro: 'M6A'),
    '6J': (notional: 80000, margin: 3000, micro: 'M6J'),
    'BTC': (notional: 450000, margin: 120000, micro: 'MBT'),
    'ETH': (notional: 160000, margin: 40000, micro: 'MET'),
  };

  /// Returns the descriptive estimated notional, initial margin, and micro
  /// equivalent for [symbolOrRoot], or `null` if unknown.
  static ({double notional, double margin, String? micro})?
      estimatedContractSize(String symbolOrRoot) {
    return _estimatedContractSpecs[extractRoot(symbolOrRoot)];
  }

  static const Map<String, ({double multiplier, double tickSize})>
      _contractMechanicsByRoot = {
    // Micros
    'MES': (multiplier: 5.0, tickSize: 0.25),
    'MNQ': (multiplier: 2.0, tickSize: 0.25),
    'MYM': (multiplier: 0.5, tickSize: 1.0),
    'M2K': (multiplier: 5.0, tickSize: 0.10),
    'MCL': (multiplier: 100.0, tickSize: 0.01),
    'MNG': (multiplier: 1000.0, tickSize: 0.001),
    'MGC': (multiplier: 10.0, tickSize: 0.10),
    '1OZ': (multiplier: 1.0, tickSize: 0.25),
    'SIL': (multiplier: 1000.0, tickSize: 0.005),
    'SIC': (multiplier: 100.0, tickSize: 0.01),
    'MHG': (multiplier: 2500.0, tickSize: 0.0005),
    'M6E': (multiplier: 12500.0, tickSize: 0.00005),
    'M6B': (multiplier: 6250.0, tickSize: 0.0001),
    'M6A': (multiplier: 10000.0, tickSize: 0.0001),
    'M6J': (multiplier: 1250000.0, tickSize: 0.0000005),
    'MBT': (multiplier: 0.1, tickSize: 5.0),
    'MET': (multiplier: 0.1, tickSize: 0.50),
    // Standards
    'ES': (multiplier: 50.0, tickSize: 0.25),
    'NQ': (multiplier: 20.0, tickSize: 0.25),
    'YM': (multiplier: 5.0, tickSize: 1.0),
    'RTY': (multiplier: 50.0, tickSize: 0.10),
    'CL': (multiplier: 1000.0, tickSize: 0.01),
    'NG': (multiplier: 10000.0, tickSize: 0.001),
    'GC': (multiplier: 100.0, tickSize: 0.10),
    'SI': (multiplier: 5000.0, tickSize: 0.005),
    'HG': (multiplier: 25000.0, tickSize: 0.0005),
    'ZB': (multiplier: 1000.0, tickSize: 0.03125),
    'ZN': (multiplier: 1000.0, tickSize: 0.015625),
    'ZF': (multiplier: 1000.0, tickSize: 0.0078125),
    'ZC': (multiplier: 50.0, tickSize: 0.25),
    'ZW': (multiplier: 50.0, tickSize: 0.25),
    'ZS': (multiplier: 50.0, tickSize: 0.25),
    '6E': (multiplier: 125000.0, tickSize: 0.00005),
    '6B': (multiplier: 62500.0, tickSize: 0.0001),
    '6A': (multiplier: 100000.0, tickSize: 0.0001),
    '6J': (multiplier: 12500000.0, tickSize: 0.0000005),
    'BTC': (multiplier: 5.0, tickSize: 5.0),
    'ETH': (multiplier: 50.0, tickSize: 0.50),
  };

  /// Default maintenance-to-initial margin ratio shared with
  /// [FuturesMarginRiskService.defaultMaintenanceFactor].
  static const double defaultMaintenanceFactor =
      FuturesMarginRiskService.defaultMaintenanceFactor;

  /// Returns canonical contract multiplier, minimum tick size, and estimated
  /// initial/maintenance margin per contract for [symbolOrRoot], or `null` if
  /// the root is unknown.
  static ({
    double multiplier,
    double tickSize,
    double initialMargin,
    double maintenanceMargin,
  })? contractSpec(String symbolOrRoot) {
    final root = extractRoot(symbolOrRoot);
    final mechanics = _contractMechanicsByRoot[root];
    final size = _estimatedContractSpecs[root];
    if (mechanics == null || size == null) return null;
    return (
      multiplier: mechanics.multiplier,
      tickSize: mechanics.tickSize,
      initialMargin: size.margin,
      maintenanceMargin: size.margin * defaultMaintenanceFactor,
    );
  }

  /// Evaluates selected [contracts] against [maxNotional] and
  /// [availableBuyingPower], returning aggregate estimated margin (1x each),
  /// largest single-contract notional/margin, flagged roots, and suggested
  /// micro alternatives.
  static ({
    double totalMargin,
    double maxSingleNotional,
    double maxSingleMargin,
    List<String> overBudgetRoots,
    List<String> microSuggestions,
  }) evaluateContractsBudget({
    required List<String> contracts,
    required double maxNotional,
    required double availableBuyingPower,
  }) {
    var totalMargin = 0.0;
    var maxSingleNotional = 0.0;
    var maxSingleMargin = 0.0;
    final overBudgetRoots = <String>[];
    final microSuggestions = <String>{};

    for (final c in contracts) {
      final root = extractRoot(c);
      final spec = _estimatedContractSpecs[root];
      if (spec == null) continue;
      totalMargin += spec.margin;
      if (spec.notional > maxSingleNotional) maxSingleNotional = spec.notional;
      if (spec.margin > maxSingleMargin) maxSingleMargin = spec.margin;
      final exceedsNotional = maxNotional > 0 && spec.notional > maxNotional;
      final exceedsMargin =
          availableBuyingPower > 0 && spec.margin > availableBuyingPower;
      if ((exceedsNotional || exceedsMargin) &&
          !overBudgetRoots.contains(root)) {
        overBudgetRoots.add(root);
        if (spec.micro != null) microSuggestions.add(spec.micro!);
      }
    }

    return (
      totalMargin: totalMargin,
      maxSingleNotional: maxSingleNotional,
      maxSingleMargin: maxSingleMargin,
      overBudgetRoots: overBudgetRoots,
      microSuggestions: microSuggestions.toList(),
    );
  }

  /// Returns the normalized root of a futures symbol (e.g. `/MNQH27:XCME` -> `MNQ`).
  static String extractRoot(String symbol) {
    final cleaned =
        symbol.trim().toUpperCase().replaceAll('/', '').split(':').first;
    final match = RegExp(r'^(.+?)([FGHJKMNQUVXZ]\d{2})$').firstMatch(cleaned);
    return match != null ? match.group(1)! : cleaned;
  }

  /// Returns `true` when [contractSymbol] belongs to the futures [root].
  static bool matchesRoot(String contractSymbol, String root) {
    final targetRoot = extractRoot(root);
    if (targetRoot.isEmpty) return false;
    return extractRoot(contractSymbol) == targetRoot;
  }

  /// Resolves a bare root symbol (e.g. `MES`) to its active front-month dated
  /// contract symbol (e.g. `MESH27`) skipping months within [rollBufferDays].
  /// Already-dated symbols (e.g. `MESH27`, `1OZJ26`) are returned normalized.
  static String resolveActiveContractSymbol(
    String symbolOrRoot, {
    DateTime? now,
    int rollBufferDays = defaultRollBufferDays,
  }) {
    final cleaned =
        symbolOrRoot.trim().toUpperCase().replaceAll('/', '').split(':').first;
    if (cleaned.isEmpty) return '';
    if (parseContractMonth(cleaned) != null) return cleaned;

    final refNow = (now ?? DateTime.now()).toUtc();
    final cycle = _deliveryMonthsByRoot[cleaned] ?? const [3, 6, 9, 12];

    for (var yearOffset = 0; yearOffset <= 2; yearOffset++) {
      final year = refNow.year + yearOffset;
      final yy = (year % 100).toString().padLeft(2, '0');
      for (final month in cycle) {
        final target = DateTime.utc(year, month, 1);
        if (target.difference(refNow).inDays > rollBufferDays) {
          final code = _codeByMonth[month]!;
          return '$cleaned$code$yy';
        }
      }
    }
    return cleaned;
  }

  /// Maps futures roots to their shared underlying market name for overlap detection.
  static const Map<String, String> _underlyingByRoot = {
    'MES': 'S&P 500',
    'ES': 'S&P 500',
    'MNQ': 'Nasdaq-100',
    'NQ': 'Nasdaq-100',
    'MYM': 'Dow Jones',
    'YM': 'Dow Jones',
    'M2K': 'Russell 2000',
    'RTY': 'Russell 2000',
    'MCL': 'WTI Crude Oil',
    'CL': 'WTI Crude Oil',
    'MNG': 'Natural Gas',
    'NG': 'Natural Gas',
    'MGC': 'Gold',
    '1OZ': 'Gold',
    'GC': 'Gold',
    'SIL': 'Silver',
    'SIC': 'Silver',
    'SI': 'Silver',
    'MHG': 'Copper',
    'HG': 'Copper',
    'M6E': 'Euro/USD',
    '6E': 'Euro/USD',
    'M6B': 'GBP/USD',
    '6B': 'GBP/USD',
    'M6A': 'AUD/USD',
    '6A': 'AUD/USD',
    'M6J': 'JPY/USD',
    '6J': 'JPY/USD',
    'MBT': 'Bitcoin',
    'BTC': 'Bitcoin',
    'MET': 'Ether',
    'ETH': 'Ether',
  };

  /// Returns groups of active [contracts] from **distinct roots** that share
  /// the same underlying market (e.g. `MESH27` + `ESH27` for S&P 500, or
  /// `MGC` + `1OZ` for Gold). Multiple delivery months of the same root
  /// (e.g. `1OZG27` + `1OZJ27`) are not flagged as an overlap.
  static List<({String underlying, List<String> contracts})>
      findUnderlyingOverlaps(List<String> contracts) {
    final byUnderlying = <String, List<String>>{};
    final rootsByUnderlying = <String, Set<String>>{};
    for (final raw in contracts) {
      final cleaned =
          raw.trim().toUpperCase().replaceAll('/', '').split(':').first;
      if (cleaned.isEmpty) continue;
      final root = extractRoot(cleaned);
      final underlying = _underlyingByRoot[root] ?? root;
      final list = byUnderlying.putIfAbsent(underlying, () => <String>[]);
      if (!list.contains(cleaned)) {
        list.add(cleaned);
      }
      rootsByUnderlying.putIfAbsent(underlying, () => <String>{}).add(root);
    }
    return byUnderlying.entries
        .where((e) => (rootsByUnderlying[e.key]?.length ?? 0) > 1)
        .map((e) => (underlying: e.key, contracts: e.value))
        .toList();
  }

  /// Resolves the next active contract symbol for an expiring/dated [contract]
  /// (skipping months within [rollBufferDays]). Returns `null` if the contract
  /// does not need rolling or resolves to the same symbol.
  static String? suggestRollTarget(
    String contract, {
    DateTime? now,
    int rollBufferDays = defaultRollBufferDays,
  }) {
    final cleaned =
        contract.trim().toUpperCase().replaceAll('/', '').split(':').first;
    if (parseContractMonth(cleaned) == null) return null;
    if (!isWithinRollWindow(
      contractLabel: cleaned,
      now: now,
      rollBufferDays: rollBufferDays,
    )) {
      return null;
    }
    final root = extractRoot(cleaned);
    final next = resolveActiveContractSymbol(
      root,
      now: now,
      rollBufferDays: rollBufferDays,
    );
    return (next.isNotEmpty && next != cleaned) ? next : null;
  }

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
