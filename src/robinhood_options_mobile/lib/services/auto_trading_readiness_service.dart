import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_background_service.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';

enum PreFlightCheckStatus {
  pass,
  warning,
  fail,
  info,
}

enum PreFlightRemediationType {
  openBackgroundSettings,
  linkBrokerage,
  switchQuoteSource,
  enableIndicator,
  fundAccount,
}

class PreFlightCheckItem {
  final String id;
  final String title;
  final String subtitle;
  final PreFlightCheckStatus status;
  final String? remediationLabel;
  final PreFlightRemediationType? remediationType;

  const PreFlightCheckItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.status,
    this.remediationLabel,
    this.remediationType,
  });

  bool get isBlocking => status == PreFlightCheckStatus.fail;
}

class PreFlightReadinessReport {
  final List<PreFlightCheckItem> checks;
  final BackgroundExecutionReadiness backgroundReadiness;
  final DateTime checkedAt;

  const PreFlightReadinessReport({
    required this.checks,
    required this.backgroundReadiness,
    required this.checkedAt,
  });

  bool get hasBlockingFailures => checks.any((c) => c.isBlocking);

  bool get hasWarnings =>
      checks.any((c) => c.status == PreFlightCheckStatus.warning);

  int get passCount => checks
      .where((c) =>
          c.status == PreFlightCheckStatus.pass ||
          c.status == PreFlightCheckStatus.info)
      .length;
}

/// Evaluates all pre-flight prerequisites before enabling automated trading.
class AutoTradingReadinessService {
  static final _currencyFormat = NumberFormat.simpleCurrency();

  static Future<PreFlightReadinessReport> runChecks({
    required AgenticTradingConfig config,
    required BrokerageUserStore brokerageUserStore,
    AccountStore? accountStore,
    PaperTradingStore? paperTradingStore,
    bool isAgenticTradingEnabled = true,
    bool hasExternalService = false,
    Future<BackgroundExecutionReadiness> Function()? inspectPlatformReadiness,
    TradingSession Function()? getCurrentTradingSession,
    bool Function({
      required bool allowPreMarket,
      required bool allowAfterHours,
    })? isTradingSessionAllowed,
  }) async {
    final checks = <PreFlightCheckItem>[];
    final showBalances = accountStore?.showBalances ?? true;

    // 1. Brokerage & OAuth Token Validity
    checks.add(
      _evaluateOAuthToken(
        config: config,
        brokerageUserStore: brokerageUserStore,
        hasExternalService: hasExternalService,
      ),
    );

    // 2. Uninvested Cash & Buying Power
    checks.add(
      _evaluateBuyingPower(
        config: config,
        accountStore: accountStore,
        paperTradingStore: paperTradingStore,
        showBalances: showBalances,
      ),
    );

    // 3. Live Quote Feed & Entry Criteria
    checks.add(
      _evaluateQuoteFeedAndCriteria(
        config: config,
        brokerageUserStore: brokerageUserStore,
        isAgenticTradingEnabled: isAgenticTradingEnabled,
        hasExternalService: hasExternalService,
      ),
    );

    // 4. Background Task & OEM Battery Readiness
    final backgroundReadiness = await (inspectPlatformReadiness ??
        AgenticTradingBackgroundService.inspectPlatformReadiness)();
    checks.add(_evaluateBackgroundReadiness(backgroundReadiness));

    // 5. Market Session Status
    final session =
        (getCurrentTradingSession ?? MarketHours.getCurrentTradingSession)();
    final sessionAllowed =
        (isTradingSessionAllowed ?? MarketHours.isTradingSessionAllowed)(
      allowPreMarket: config.allowPreMarketTrading,
      allowAfterHours: config.allowAfterHoursTrading,
    );
    checks.add(
      _evaluateMarketSession(
        session: session,
        sessionAllowed: sessionAllowed,
      ),
    );

    return PreFlightReadinessReport(
      checks: checks,
      backgroundReadiness: backgroundReadiness,
      checkedAt: DateTime.now(),
    );
  }

  static PreFlightCheckItem _evaluateOAuthToken({
    required AgenticTradingConfig config,
    required BrokerageUserStore brokerageUserStore,
    required bool hasExternalService,
  }) {
    if (config.paperTradingMode) {
      final quoteUser = AgenticTradingProvider.resolvePaperQuoteUser(
        userStore: brokerageUserStore,
        source: config.paperQuoteSource,
      );
      if (quoteUser == null) {
        final hasAlternative = brokerageUserStore.items.any(
          (user) =>
              AgenticTradingProvider.supportsAutoTradingBrokerage(user.source),
        );
        return PreFlightCheckItem(
          id: 'oauth_token',
          title: 'Brokerage & Quote Session',
          subtitle: hasAlternative
              ? 'Pinned Paper quote source is unavailable. Switch to Automatic or link the selected brokerage.'
              : 'Connect a Robinhood or Schwab account to supply live market quotes.',
          status: PreFlightCheckStatus.fail,
          remediationLabel:
              hasAlternative ? 'Use Automatic Source' : 'Link Brokerage',
          remediationType: hasAlternative
              ? PreFlightRemediationType.switchQuoteSource
              : PreFlightRemediationType.linkBrokerage,
        );
      }
      return _inspectCredentialsForUser(
        user: quoteUser,
        isLiveMode: false,
      );
    }

    final selected = brokerageUserStore.currentUser;
    if (selected == null) {
      return const PreFlightCheckItem(
        id: 'oauth_token',
        title: 'Brokerage OAuth Token',
        subtitle: 'No active brokerage account selected for Live execution.',
        status: PreFlightCheckStatus.fail,
        remediationLabel: 'Link Brokerage',
        remediationType: PreFlightRemediationType.linkBrokerage,
      );
    }

    final supported =
        AgenticTradingProvider.supportsAutoTradingBrokerage(selected.source);
    if (!supported && !hasExternalService) {
      return PreFlightCheckItem(
        id: 'oauth_token',
        title: 'Brokerage OAuth Token',
        subtitle:
            '${_brokerageDisplayName(selected.source)} does not support live automated execution. Select Robinhood, Schwab, or Public.com.',
        status: PreFlightCheckStatus.fail,
        remediationLabel: 'Switch Account',
        remediationType: PreFlightRemediationType.linkBrokerage,
      );
    }

    return _inspectCredentialsForUser(
      user: selected,
      isLiveMode: true,
    );
  }

  static PreFlightCheckItem _inspectCredentialsForUser({
    required BrokerageUser user,
    required bool isLiveMode,
  }) {
    final title =
        isLiveMode ? 'Brokerage OAuth Token' : 'Brokerage & Quote Session';
    final sourceLabel = _brokerageDisplayName(user.source);
    final creds = user.oauth2Client?.credentials;

    if (creds != null) {
      if (creds.isExpired && !creds.canRefresh) {
        return PreFlightCheckItem(
          id: 'oauth_token',
          title: title,
          subtitle:
              '$sourceLabel session expired and cannot auto-refresh. Re-authenticate before proceeding.',
          status: isLiveMode
              ? PreFlightCheckStatus.fail
              : PreFlightCheckStatus.warning,
          remediationLabel: 'Reconnect',
          remediationType: PreFlightRemediationType.linkBrokerage,
        );
      }
      return PreFlightCheckItem(
        id: 'oauth_token',
        title: title,
        subtitle: creds.isExpired
            ? '$sourceLabel token ready (will auto-refresh on next cycle).'
            : '$sourceLabel OAuth session valid & active.',
        status: PreFlightCheckStatus.pass,
      );
    }

    if (user.credentials != null && user.credentials!.isNotEmpty) {
      return PreFlightCheckItem(
        id: 'oauth_token',
        title: title,
        subtitle: '$sourceLabel credentials loaded & ready.',
        status: PreFlightCheckStatus.pass,
      );
    }

    return PreFlightCheckItem(
      id: 'oauth_token',
      title: title,
      subtitle:
          'Unable to verify active OAuth token for $sourceLabel; reconnect if requests fail.',
      status: PreFlightCheckStatus.warning,
      remediationLabel: 'Reconnect',
      remediationType: PreFlightRemediationType.linkBrokerage,
    );
  }

  static PreFlightCheckItem _evaluateBuyingPower({
    required AgenticTradingConfig config,
    required AccountStore? accountStore,
    required PaperTradingStore? paperTradingStore,
    required bool showBalances,
  }) {
    final minRecommended = config.strategyConfig.positionSizingMode ==
            PositionSizingMode.targetDollar
        ? config.strategyConfig.targetDollarAllocation
        : 100.0;

    if (config.paperTradingMode) {
      if (paperTradingStore == null) {
        return const PreFlightCheckItem(
          id: 'buying_power',
          title: 'Buying Power & Cash Buffer',
          subtitle: 'Paper ledger initializes automatically on first cycle.',
          status: PreFlightCheckStatus.info,
        );
      }
      final cash = paperTradingStore.cashBalance;
      final formattedCash =
          showBalances ? _currencyFormat.format(cash) : '••••';
      if (cash <= 0) {
        return const PreFlightCheckItem(
          id: 'buying_power',
          title: 'Buying Power & Cash Buffer',
          subtitle:
              'Paper cash balance is \$0.00. Reset Paper ledger to trade.',
          status: PreFlightCheckStatus.fail,
          remediationLabel: 'Fund Paper',
          remediationType: PreFlightRemediationType.fundAccount,
        );
      }
      if (cash < minRecommended) {
        return PreFlightCheckItem(
          id: 'buying_power',
          title: 'Buying Power & Cash Buffer',
          subtitle:
              'Paper cash ($formattedCash) is below target sizing (${_currencyFormat.format(minRecommended)}).',
          status: PreFlightCheckStatus.warning,
        );
      }
      return PreFlightCheckItem(
        id: 'buying_power',
        title: 'Buying Power & Cash Buffer',
        subtitle: 'Paper cash buffer verified ($formattedCash available).',
        status: PreFlightCheckStatus.pass,
      );
    }

    final account = accountStore != null && accountStore.items.isNotEmpty
        ? accountStore.items.first
        : null;
    if (account == null) {
      return const PreFlightCheckItem(
        id: 'buying_power',
        title: 'Buying Power & Cash Buffer',
        subtitle:
            'Live account balances have not synced yet. Confirm buying power in your brokerage.',
        status: PreFlightCheckStatus.warning,
      );
    }

    final bp = account.buyingPower ?? account.portfolioCash ?? 0.0;
    final formattedBp = showBalances ? _currencyFormat.format(bp) : '••••';
    if (bp <= 0) {
      return const PreFlightCheckItem(
        id: 'buying_power',
        title: 'Buying Power & Cash Buffer',
        subtitle:
            'Available buying power is \$0.00. Deposit funds before enabling Live trading.',
        status: PreFlightCheckStatus.fail,
      );
    }
    if (bp < minRecommended) {
      return PreFlightCheckItem(
        id: 'buying_power',
        title: 'Buying Power & Cash Buffer',
        subtitle:
            'Buying power ($formattedBp) is below target sizing (${_currencyFormat.format(minRecommended)}).',
        status: PreFlightCheckStatus.warning,
      );
    }
    return PreFlightCheckItem(
      id: 'buying_power',
      title: 'Buying Power & Cash Buffer',
      subtitle: 'Live buying power verified ($formattedBp available).',
      status: PreFlightCheckStatus.pass,
    );
  }

  static PreFlightCheckItem _evaluateQuoteFeedAndCriteria({
    required AgenticTradingConfig config,
    required BrokerageUserStore brokerageUserStore,
    required bool isAgenticTradingEnabled,
    required bool hasExternalService,
  }) {
    final hasQuoteSource = config.paperTradingMode
        ? AgenticTradingProvider.resolvePaperQuoteUser(
              userStore: brokerageUserStore,
              source: config.paperQuoteSource,
            ) !=
            null
        : (brokerageUserStore.currentUser != null &&
            (AgenticTradingProvider.supportsAutoTradingBrokerage(
                    brokerageUserStore.currentUser?.source) ||
                hasExternalService));

    if (!hasQuoteSource) {
      return PreFlightCheckItem(
        id: 'quote_feed',
        title: 'Live Quote Feed & Signals',
        subtitle: 'No supported quote feed is available on this device.',
        status: PreFlightCheckStatus.fail,
        remediationLabel:
            config.paperTradingMode ? 'Use Automatic Source' : 'Link Brokerage',
        remediationType: config.paperTradingMode
            ? PreFlightRemediationType.switchQuoteSource
            : PreFlightRemediationType.linkBrokerage,
      );
    }

    final strategy = config.strategyConfig;
    final hasEntryCriteria = (config.tradingMode == TradingMode.reasoning &&
            isAgenticTradingEnabled) ||
        strategy.enabledIndicators.values.any((enabled) => enabled) ||
        strategy.customIndicators.isNotEmpty;

    if (!hasEntryCriteria) {
      return const PreFlightCheckItem(
        id: 'quote_feed',
        title: 'Live Quote Feed & Signals',
        subtitle:
            'No entry indicators or Gemini Reasoning AI enabled. Select an archetype or enable an indicator.',
        status: PreFlightCheckStatus.fail,
        remediationLabel: 'Select Archetype',
        remediationType: PreFlightRemediationType.enableIndicator,
      );
    }

    final modeLabel = config.tradingMode == TradingMode.reasoning
        ? 'Gemini AI'
        : 'Systematic';
    return PreFlightCheckItem(
      id: 'quote_feed',
      title: 'Live Quote Feed & Signals',
      subtitle: 'Live quote feed connected • $modeLabel entry criteria ready.',
      status: PreFlightCheckStatus.pass,
    );
  }

  static PreFlightCheckItem _evaluateBackgroundReadiness(
      BackgroundExecutionReadiness readiness) {
    if (readiness.platform == 'unsupported') {
      return const PreFlightCheckItem(
        id: 'background_execution',
        title: 'Background Task & Battery',
        subtitle:
            'Platform background scheduling unavailable here; cycles run while app is active.',
        status: PreFlightCheckStatus.info,
      );
    }

    if (readiness.isReady) {
      return PreFlightCheckItem(
        id: 'background_execution',
        title: 'Background Task & Battery',
        subtitle:
            '${_platformDisplayName(readiness.platform)} background scheduler & battery permissions ready.',
        status: PreFlightCheckStatus.pass,
      );
    }

    return PreFlightCheckItem(
      id: 'background_execution',
      title: 'Background Task & Battery',
      subtitle: readiness.remediationHint ?? readiness.statusSummary,
      status: PreFlightCheckStatus.warning,
      remediationLabel: readiness.canOpenSettings ? 'Open Settings' : null,
      remediationType: readiness.canOpenSettings
          ? PreFlightRemediationType.openBackgroundSettings
          : null,
    );
  }

  static PreFlightCheckItem _evaluateMarketSession({
    required TradingSession session,
    required bool sessionAllowed,
  }) {
    switch (session) {
      case TradingSession.regular:
        return const PreFlightCheckItem(
          id: 'market_session',
          title: 'Market Session Status',
          subtitle: 'US Regular Market is OPEN (9:30 AM – 4:00 PM ET).',
          status: PreFlightCheckStatus.pass,
        );
      case TradingSession.preMarket:
        return PreFlightCheckItem(
          id: 'market_session',
          title: 'Market Session Status',
          subtitle: sessionAllowed
              ? 'Pre-Market session active and enabled in your settings.'
              : 'Pre-Market active; entries will begin at 9:30 AM ET Regular open.',
          status: sessionAllowed
              ? PreFlightCheckStatus.pass
              : PreFlightCheckStatus.info,
        );
      case TradingSession.afterHours:
        return PreFlightCheckItem(
          id: 'market_session',
          title: 'Market Session Status',
          subtitle: sessionAllowed
              ? 'After-Hours session active and enabled in your settings.'
              : 'After-Hours active; entries will queue for next Regular open.',
          status: sessionAllowed
              ? PreFlightCheckStatus.pass
              : PreFlightCheckStatus.info,
        );
      case TradingSession.closed:
        return const PreFlightCheckItem(
          id: 'market_session',
          title: 'Market Session Status',
          subtitle:
              'US Market is currently closed. Auto-trading will run at next session open.',
          status: PreFlightCheckStatus.info,
        );
    }
  }

  static String _brokerageDisplayName(BrokerageSource source) =>
      switch (source) {
        BrokerageSource.robinhood => 'Robinhood',
        BrokerageSource.schwab => 'Schwab',
        BrokerageSource.public => 'Public.com',
        BrokerageSource.fidelity => 'Fidelity',
        BrokerageSource.paper => 'Paper',
        BrokerageSource.demo => 'Demo',
        BrokerageSource.plaid => 'Plaid',
      };

  static String _platformDisplayName(String platform) =>
      switch (platform.toLowerCase()) {
        'ios' => 'iOS',
        'android' => 'Android',
        'macos' => 'macOS',
        _ => platform.toUpperCase(),
      };
}
