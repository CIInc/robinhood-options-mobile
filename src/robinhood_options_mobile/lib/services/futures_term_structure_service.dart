import 'dart:math' as math;

/// Curve shape derived from front-to-back futures contract pricing.
enum FuturesCurveRegime {
  contango('Contango'),
  backwardation('Backwardation'),
  flat('Flat');

  final String label;
  const FuturesCurveRegime(this.label);
}

/// Countdown urgency around expiration / First Notice date.
enum FuturesRollUrgency {
  normal('On Track'),
  soon('Roll Soon'),
  critical('Roll Urgent');

  final String label;
  const FuturesRollUrgency(this.label);
}

/// Single futures contract point along a term-structure curve.
class FuturesContractPoint {
  final String symbol;
  final String root;
  final DateTime expirationDate;
  final DateTime? firstNoticeDate;
  final double price;
  final int openInterest;

  const FuturesContractPoint({
    required this.symbol,
    required this.root,
    required this.expirationDate,
    this.firstNoticeDate,
    required this.price,
    this.openInterest = 0,
  });
}

/// Output of [FuturesTermStructureService.analyzeCurve].
class FuturesRollPlan {
  final String root;
  final List<FuturesContractPoint> sortedContracts;
  final FuturesContractPoint? frontContract;
  final FuturesContractPoint? backContract;
  final FuturesCurveRegime regime;
  final double spreadDollars;
  final double spreadPercent;
  final double annualizedRollYieldPercent;
  final int? daysToExpiration;
  final int? daysToFirstNotice;
  final FuturesRollUrgency urgency;
  final String rollAction;
  final String rationale;

  const FuturesRollPlan({
    required this.root,
    required this.sortedContracts,
    this.frontContract,
    this.backContract,
    required this.regime,
    required this.spreadDollars,
    required this.spreadPercent,
    required this.annualizedRollYieldPercent,
    this.daysToExpiration,
    this.daysToFirstNotice,
    required this.urgency,
    required this.rollAction,
    required this.rationale,
  });

  bool get hasCurve => frontContract != null && backContract != null;
}

/// Pure on-device futures term-structure & calendar roll planner.
///
/// Computes contango/backwardation spread, annualized roll yield,
/// expiration/First Notice countdown urgency, and guided roll actions.
class FuturesTermStructureService {
  const FuturesTermStructureService._();

  static const int _criticalDaysThreshold = 7;
  static const int _soonDaysThreshold = 21;

  static FuturesRollPlan analyzeCurve({
    required String root,
    required List<FuturesContractPoint> contracts,
    bool isShortPosition = false,
    DateTime? now,
  }) {
    final ref = (now ?? DateTime.now()).toUtc();
    final valid = contracts
        .where((c) => c.price.isFinite && c.price > 0)
        .toList()
      ..sort((a, b) => a.expirationDate.compareTo(b.expirationDate));

    if (valid.length < 2) {
      final only = valid.isNotEmpty ? valid.first : null;
      final dte = only?.expirationDate.toUtc().difference(ref).inDays;
      final dfn = only?.firstNoticeDate?.toUtc().difference(ref).inDays;
      final urgency = _computeUrgency(dte, dfn);
      return FuturesRollPlan(
        root: root,
        sortedContracts: valid,
        frontContract: only,
        backContract: null,
        regime: FuturesCurveRegime.flat,
        spreadDollars: 0.0,
        spreadPercent: 0.0,
        annualizedRollYieldPercent: 0.0,
        daysToExpiration: dte,
        daysToFirstNotice: dfn,
        urgency: urgency,
        rollAction: 'Need ≥ 2 contract months to plan roll',
        rationale: only != null
            ? 'Only ${only.symbol} available along the $root curve.'
            : 'No priced futures contracts available for $root.',
      );
    }

    final front = valid.first;
    final back = valid[1];
    final spreadDollars = back.price - front.price;
    final spreadPercent = (spreadDollars / front.price) * 100.0;

    final gapDays = math.max(
      1,
      back.expirationDate
          .toUtc()
          .difference(front.expirationDate.toUtc())
          .inDays,
    );
    // Long futures roll yield: positive in backwardation (back < front),
    // negative in contango (back > front).
    final rawRollYield = -spreadPercent * (365.0 / gapDays);
    final annualizedRollYield = rawRollYield.isFinite ? rawRollYield : 0.0;

    final FuturesCurveRegime regime;
    if (spreadPercent.abs() < 0.10) {
      regime = FuturesCurveRegime.flat;
    } else if (spreadDollars > 0) {
      regime = FuturesCurveRegime.contango;
    } else {
      regime = FuturesCurveRegime.backwardation;
    }

    final dte = front.expirationDate.toUtc().difference(ref).inDays;
    final dfn = front.firstNoticeDate?.toUtc().difference(ref).inDays;
    final urgency = _computeUrgency(dte, dfn);

    final rollAction = isShortPosition
        ? 'Buy ${front.symbol} / Sell ${back.symbol}'
        : 'Sell ${front.symbol} / Buy ${back.symbol}';

    final regimeDesc = switch (regime) {
      FuturesCurveRegime.contango =>
        'Back month trades above front (+${spreadPercent.toStringAsFixed(2)}%); long carry drag.',
      FuturesCurveRegime.backwardation =>
        'Back month trades below front (${spreadPercent.toStringAsFixed(2)}%); favorable long roll yield.',
      FuturesCurveRegime.flat =>
        'Front and back months trade nearly flat (${spreadPercent.toStringAsFixed(2)}%).',
    };

    return FuturesRollPlan(
      root: root,
      sortedContracts: valid,
      frontContract: front,
      backContract: back,
      regime: regime,
      spreadDollars: spreadDollars,
      spreadPercent: spreadPercent,
      annualizedRollYieldPercent: annualizedRollYield,
      daysToExpiration: dte,
      daysToFirstNotice: dfn,
      urgency: urgency,
      rollAction: rollAction,
      rationale: regimeDesc,
    );
  }

  static FuturesRollUrgency _computeUrgency(int? dte, int? dfn) {
    final earliest = [
      if (dte != null) dte,
      if (dfn != null) dfn,
    ];
    if (earliest.isEmpty) return FuturesRollUrgency.normal;
    final minDays = earliest.reduce(math.min);
    if (minDays <= _criticalDaysThreshold) return FuturesRollUrgency.critical;
    if (minDays <= _soonDaysThreshold) return FuturesRollUrgency.soon;
    return FuturesRollUrgency.normal;
  }
}
