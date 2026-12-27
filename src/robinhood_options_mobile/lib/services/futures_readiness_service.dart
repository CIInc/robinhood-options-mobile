import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/futures_strategy_config.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';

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

/// Evaluates the Safe Start readiness checklist for [FuturesTradingConfig],
/// mirroring Stock Auto-Trading safeguards (plus optional live OAuth and
/// buying-power/margin checks when stores are supplied).
class FuturesReadinessService {
  const FuturesReadinessService._();

  static List<FuturesReadinessCheck> evaluate(
    FuturesTradingConfig config, {
    BrokerageUserStore? brokerageUserStore,
    AccountStore? accountStore,
    PaperTradingStore? paperTradingStore,
    double? estimatedInitialMargin,
  }) {
    final strategy = config.strategyConfig;
    final hasContracts = strategy.contractIds.isNotEmpty;
    final hasSafeAccount = config.paperTradingMode ||
        (config.liveAccountPin != null &&
            config.liveAccountPin!.trim().isNotEmpty);
    final hasBoundedRisk =
        strategy.maxDailyLoss > 0 && strategy.maxNotional > 0;
    final riskGuardOn = !strategy.skipRiskGuard;
    final macroBlackoutOn = strategy.macroEventBlackoutEnabled;

    final checks = <FuturesReadinessCheck>[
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

    // Optional live OAuth session check
    if (brokerageUserStore != null) {
      final user = brokerageUserStore.currentUser;
      final creds = user?.oauth2Client?.credentials;
      final tokenValid = user != null &&
          (creds == null || !creds.isExpired || creds.canRefresh);
      checks.add(
        FuturesReadinessCheck(
          id: 'oauth_session',
          title: 'Brokerage Session',
          detail: user == null
              ? 'Connect a brokerage account for live futures quotes.'
              : (tokenValid
                  ? 'OAuth session active or auto-refreshable.'
                  : 'OAuth token expired and cannot auto-refresh.'),
          passed: config.paperTradingMode ? true : tokenValid,
        ),
      );
    }

    // Optional buying power / initial margin check
    if (accountStore != null || paperTradingStore != null) {
      final available = config.paperTradingMode
          ? (paperTradingStore?.cashBalance ?? 0.0)
          : (accountStore?.items.isNotEmpty == true
              ? (accountStore!.items.first.buyingPower ?? 0.0)
              : 0.0);
      final requiredMargin = estimatedInitialMargin ?? 0.0;
      final funded = available > 0 && available >= requiredMargin;
      checks.add(
        FuturesReadinessCheck(
          id: 'buying_power',
          title: 'Buying Power & Margin Buffer',
          detail: funded
              ? 'Available funds cover estimated margin requirement.'
              : 'Insufficient buying power or initial margin buffer.',
          passed: funded,
        ),
      );
    }

    return checks;
  }

  static bool isReady(
    FuturesTradingConfig config, {
    BrokerageUserStore? brokerageUserStore,
    AccountStore? accountStore,
    PaperTradingStore? paperTradingStore,
    double? estimatedInitialMargin,
  }) {
    return evaluate(
      config,
      brokerageUserStore: brokerageUserStore,
      accountStore: accountStore,
      paperTradingStore: paperTradingStore,
      estimatedInitialMargin: estimatedInitialMargin,
    ).every((c) => c.passed);
  }
}
