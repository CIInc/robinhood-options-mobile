import 'package:robinhood_options_mobile/model/futures_strategy_config.dart';

/// Individual readiness check result for Futures Auto-Trading Safe Start.
class FuturesReadinessCheck {
  final String id;
  final String title;
  final String detail;
  final bool passed;

  const FuturesReadinessCheck({
    required this.id,
    required this.title,
    required this.detail,
    required this.passed,
  });
}

/// Evaluates the 5-point Safe Start readiness checklist for
/// [FuturesTradingConfig], mirroring Stock Auto-Trading safeguards.
class FuturesReadinessService {
  const FuturesReadinessService._();

  static List<FuturesReadinessCheck> evaluate(FuturesTradingConfig config) {
    final strategy = config.strategyConfig;
    final hasContracts = strategy.contractIds.isNotEmpty;
    final hasSafeAccount = config.paperTradingMode ||
        (config.liveAccountPin != null &&
            config.liveAccountPin!.trim().isNotEmpty);
    final hasBoundedRisk =
        strategy.maxDailyLoss > 0 && strategy.maxNotional > 0;
    final riskGuardOn = !strategy.skipRiskGuard;
    final macroBlackoutOn = strategy.macroEventBlackoutEnabled;

    return [
      FuturesReadinessCheck(
        id: 'contracts',
        title: 'Contracts Configured',
        detail: hasContracts
            ? '${strategy.contractIds.length} contract(s) selected'
            : 'Add at least one futures contract to monitor.',
        passed: hasContracts,
      ),
      FuturesReadinessCheck(
        id: 'account_mode',
        title: 'Execution Mode & Account Pin',
        detail: config.paperTradingMode
            ? 'Paper mode active (simulated fills)'
            : (hasSafeAccount
                ? 'Live account pinned: ${config.liveAccountPin}'
                : 'Pin a live account or switch to Paper mode.'),
        passed: hasSafeAccount,
      ),
      FuturesReadinessCheck(
        id: 'risk_caps',
        title: 'Daily Loss & Notional Caps',
        detail: hasBoundedRisk
            ? 'Daily max loss & notional caps are active.'
            : 'Set positive maxDailyLoss and maxNotional caps.',
        passed: hasBoundedRisk,
      ),
      FuturesReadinessCheck(
        id: 'risk_guard',
        title: 'RiskGuard Protection',
        detail: riskGuardOn
            ? 'Pre-trade RiskGuard checks enabled.'
            : 'RiskGuard is bypassed (skipRiskGuard = true).',
        passed: riskGuardOn,
      ),
      FuturesReadinessCheck(
        id: 'macro_blackout',
        title: 'Macro Catalyst Blackout',
        detail: macroBlackoutOn
            ? 'Paused -${strategy.macroPreEventMinutes}m / +${strategy.macroPostEventMinutes}m around Tier-1 prints.'
            : 'Macro blackout is disabled for Tier-1 news events.',
        passed: macroBlackoutOn,
      ),
    ];
  }

  static bool isReady(FuturesTradingConfig config) {
    return evaluate(config).every((c) => c.passed);
  }
}
