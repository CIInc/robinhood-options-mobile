import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';

/// Shared execution-safety utilities for Stock and Futures automated trading.
///
/// Centralizes quote-deviation guards, macro risk-off sizing, live account
/// pinning, drift auto-demotion, and collared limit-price computation so
/// Stock and Futures providers stay behaviorally aligned.
class AutoTradingSafetyGuard {
  const AutoTradingSafetyGuard._();

  /// Maximum allowed deviation between a stored signal price and a live quote
  /// before an automated or approved entry order is blocked (3%).
  static const double defaultMaxQuoteDeviation = 0.03;

  /// Drift threshold at which live execution automatically demotes back to
  /// paper trading when `autoDemoteToPaperOnDrift` is enabled (5%).
  static const double defaultDriftDemotionThreshold = 0.05;

  /// Returns `true` when [livePrice] deviates from [signalPrice] by more than
  /// [maxDeviationFraction]. Returns `false` if [signalPrice] is non-positive
  /// or [livePrice] is non-positive (use [isQuoteDeviationBlockedFailClosed]
  /// when invalid/missing prices must block execution).
  static bool isLiveQuoteDeviationBlocked({
    required double signalPrice,
    required double livePrice,
    double maxDeviationFraction = defaultMaxQuoteDeviation,
  }) {
    if (!signalPrice.isFinite ||
        !livePrice.isFinite ||
        signalPrice <= 0 ||
        livePrice <= 0) {
      return false;
    }
    final deviation = (livePrice - signalPrice).abs() / signalPrice;
    return deviation > maxDeviationFraction;
  }

  /// Fail-closed variant of [isLiveQuoteDeviationBlocked] that blocks
  /// execution whenever either price is non-finite or non-positive, or when
  /// the live quote deviates from [signalPrice] by more than
  /// [maxDeviationFraction].
  static bool isQuoteDeviationBlockedFailClosed({
    required double signalPrice,
    required double livePrice,
    double maxDeviationFraction = defaultMaxQuoteDeviation,
  }) {
    if (!signalPrice.isFinite ||
        !livePrice.isFinite ||
        signalPrice <= 0 ||
        livePrice <= 0) {
      return true;
    }
    final deviation = (livePrice - signalPrice).abs() / signalPrice;
    return deviation > maxDeviationFraction;
  }

  /// Returns `true` when drift auto-demotion is enabled and [livePrice] has
  /// drifted beyond [driftThresholdFraction] from [signalPrice].
  static bool shouldAutoDemoteToPaperOnDrift({
    required bool enabled,
    required double signalPrice,
    required double livePrice,
    double driftThresholdFraction = defaultDriftDemotionThreshold,
  }) {
    if (!enabled || signalPrice <= 0 || livePrice <= 0) return false;
    final deviation = (livePrice - signalPrice).abs() / signalPrice;
    return deviation > driftThresholdFraction;
  }

  /// Adjusts an entry order [quantity] according to the active
  /// [MacroRiskOffPolicy] when [isRiskOff] is `true`.
  static int applyMacroRiskOffSizing({
    required int quantity,
    required MacroRiskOffPolicy policy,
    required double reduction,
    required bool isRiskOff,
  }) {
    if (!isRiskOff || quantity <= 0) return quantity;
    switch (policy) {
      case MacroRiskOffPolicy.ignore:
        return quantity;
      case MacroRiskOffPolicy.blockEntries:
        return 0;
      case MacroRiskOffPolicy.reduceSize:
        final clamped = reduction.clamp(0.1, 0.9);
        final scaled = (quantity * (1.0 - clamped)).floor();
        return scaled < 1 ? 1 : scaled;
    }
  }

  /// Validates that [activeAccountId] matches [pinnedAccount] when a live
  /// account pin is configured. Returns `true` when no pin is set.
  ///
  /// Matches either the full normalized identifier (e.g. `public:pub-acc-1` or
  /// `RH-5QR24141`) or a brokerage prefix pin (e.g. `schwab` matching
  /// `schwab:12345`), preventing accidental substring collisions.
  static bool isLiveAccountPinMatched({
    required String? pinnedAccount,
    required String? activeAccountId,
  }) {
    final pin = pinnedAccount?.trim().toLowerCase();
    if (pin == null || pin.isEmpty) return true;
    final active = activeAccountId?.trim().toLowerCase();
    if (active == null || active.isEmpty) return false;
    if (active == pin) return true;
    if (!pin.contains(':') && active.startsWith('$pin:')) return true;
    return false;
  }

  /// Computes a collared limit price around [referencePrice] to protect live
  /// orders from excessive slippage in thin sessions.
  static double resolveCollaredLimitPrice({
    required String action,
    required double referencePrice,
    double slippageBufferFraction = 0.0025,
  }) {
    if (referencePrice <= 0) return 0;
    final isSell = action.toUpperCase() == 'SELL';
    final raw = isSell
        ? referencePrice * (1.0 - slippageBufferFraction)
        : referencePrice * (1.0 + slippageBufferFraction);
    return double.parse(raw.toStringAsFixed(4));
  }
}
