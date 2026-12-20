import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_background_service.dart';
import 'package:robinhood_options_mobile/services/auto_trading_readiness_service.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';
import 'package:robinhood_options_mobile/widgets/auto_trading_safe_start_wizard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_mocks.dart';

void main() {
  setUpAll(() async {
    await setupFirebaseMocks();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  AgenticTradingConfig buildConfig({
    bool paperTradingMode = true,
    Map<String, bool>? enabledIndicators,
  }) {
    return AgenticTradingConfig(
      paperTradingMode: paperTradingMode,
      strategyConfig: TradeStrategyConfig(
        totalCapitalBudgetPercent: 0.50,
        dailyTradeLimit: 5,
        enabledIndicators: enabledIndicators ??
            {
              'priceMovement': true,
              'marketDirection': true,
            },
      ),
    );
  }

  group('AutoTradingReadinessService Tests (#345)', () {
    test('returns all clear when Paper quote source, cash, market & bg ready',
        () async {
      final userStore = BrokerageUserStore([], 0);
      userStore.addOrUpdate(
        BrokerageUser(
            BrokerageSource.robinhood, 'paper_tester', 'token_json', null),
      );
      final accountStore = AccountStore();
      final paperStore = PaperTradingStore(firestore: FakeFirebaseFirestore());

      final report = await AutoTradingReadinessService.runChecks(
        config: buildConfig(paperTradingMode: true),
        brokerageUserStore: userStore,
        accountStore: accountStore,
        paperTradingStore: paperStore,
        inspectPlatformReadiness: () async =>
            const BackgroundExecutionReadiness(
          platform: 'android',
          isReady: true,
          statusSummary: 'Ready',
        ),
        getCurrentTradingSession: () => TradingSession.regular,
        isTradingSessionAllowed: ({
          required allowPreMarket,
          required allowAfterHours,
        }) =>
            true,
      );

      expect(report.hasBlockingFailures, isFalse);
      expect(report.hasWarnings, isFalse);
      expect(report.checks.length, 5);
      expect(
        report.checks.every((c) => c.status == PreFlightCheckStatus.pass),
        isTrue,
      );
    });

    test('flags blocking failure when no Robinhood or Schwab account is linked',
        () async {
      final userStore = BrokerageUserStore([], 0);
      final report = await AutoTradingReadinessService.runChecks(
        config: buildConfig(paperTradingMode: true),
        brokerageUserStore: userStore,
        inspectPlatformReadiness: () async =>
            BackgroundExecutionReadiness.unsupported(),
        getCurrentTradingSession: () => TradingSession.closed,
        isTradingSessionAllowed: ({
          required allowPreMarket,
          required allowAfterHours,
        }) =>
            false,
      );

      expect(report.hasBlockingFailures, isTrue);
      final oauthCheck = report.checks.firstWhere((c) => c.id == 'oauth_token');
      expect(oauthCheck.status, PreFlightCheckStatus.fail);
      expect(
          oauthCheck.remediationType, PreFlightRemediationType.linkBrokerage);
    });

    test(
        'surfaces 1-tap remediation when OEM battery optimization restricts bg',
        () async {
      final userStore = BrokerageUserStore([], 0);
      userStore.addOrUpdate(
        BrokerageUser(
            BrokerageSource.schwab, 'schwab_tester', 'token_json', null),
      );

      final report = await AutoTradingReadinessService.runChecks(
        config: buildConfig(paperTradingMode: true),
        brokerageUserStore: userStore,
        inspectPlatformReadiness: () async =>
            const BackgroundExecutionReadiness(
          platform: 'android',
          isReady: false,
          ignoringBatteryOptimizations: false,
          canOpenSettings: true,
          remediationHint: 'Disable battery optimization for RealizeAlpha.',
          statusSummary: 'Restricted',
        ),
        getCurrentTradingSession: () => TradingSession.closed,
        isTradingSessionAllowed: ({
          required allowPreMarket,
          required allowAfterHours,
        }) =>
            false,
      );

      expect(report.hasBlockingFailures, isFalse);
      expect(report.hasWarnings, isTrue);
      final bgCheck =
          report.checks.firstWhere((c) => c.id == 'background_execution');
      expect(bgCheck.status, PreFlightCheckStatus.warning);
      expect(
        bgCheck.remediationType,
        PreFlightRemediationType.openBackgroundSettings,
      );
      expect(bgCheck.remediationLabel, 'Open Settings');
    });

    test('respects AccountStore balance privacy masking in buying power check',
        () async {
      SharedPreferences.setMockInitialValues({'show_balances': false});
      final accountStore = AccountStore();
      accountStore.toggleShowBalances();
      expect(accountStore.showBalances, isFalse);

      final userStore = BrokerageUserStore([], 0);
      userStore.addOrUpdate(
        BrokerageUser(
            BrokerageSource.robinhood, 'masked_user', 'token_json', null),
      );
      final paperStore = PaperTradingStore(firestore: FakeFirebaseFirestore());

      final report = await AutoTradingReadinessService.runChecks(
        config: buildConfig(paperTradingMode: true),
        brokerageUserStore: userStore,
        accountStore: accountStore,
        paperTradingStore: paperStore,
        inspectPlatformReadiness: () async =>
            BackgroundExecutionReadiness.unsupported(),
        getCurrentTradingSession: () => TradingSession.regular,
        isTradingSessionAllowed: ({
          required allowPreMarket,
          required allowAfterHours,
        }) =>
            true,
      );

      final bpCheck = report.checks.firstWhere((c) => c.id == 'buying_power');
      expect(bpCheck.subtitle, contains('••••'));
      expect(bpCheck.subtitle, isNot(contains('\$100,000')));
    });
  });

  group('AutoTradingSafeStartWizard Widget Tests (#345)', () {
    Widget wrapWizard({
      required Widget child,
      required AgenticTradingProvider provider,
      required BrokerageUserStore userStore,
      double width = 412,
    }) {
      return MultiProvider(
        providers: [
          ChangeNotifierProvider<AgenticTradingProvider>.value(value: provider),
          ChangeNotifierProvider<BrokerageUserStore>.value(value: userStore),
          ChangeNotifierProvider<AccountStore>(create: (_) => AccountStore()),
          ChangeNotifierProvider<PortfolioStore>(
              create: (_) => PortfolioStore()),
          ChangeNotifierProvider<PaperTradingStore>(
            create: (_) =>
                PaperTradingStore(firestore: FakeFirebaseFirestore()),
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(width, 840)),
            child: Scaffold(body: child),
          ),
        ),
      );
    }

    testWidgets(
        'walks through all 4 steps, runs dry-run cycle, and enables Paper mode',
        (tester) async {
      final provider = AgenticTradingProvider();
      final userStore = BrokerageUserStore([], 0);
      userStore.addOrUpdate(
        BrokerageUser(
            BrokerageSource.robinhood, 'wizard_user', 'token_json', null),
      );

      SafeStartWizardResult? result;
      var dryRunInvoked = false;

      await tester.pumpWidget(
        wrapWizard(
          provider: provider,
          userStore: userStore,
          child: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await AutoTradingSafeStartWizard.show(
                    context,
                    initialConfig: buildConfig(paperTradingMode: true),
                    runChecksOverride: (_) async => PreFlightReadinessReport(
                      checkedAt: DateTime.now(),
                      backgroundReadiness:
                          BackgroundExecutionReadiness.unsupported(),
                      checks: const [
                        PreFlightCheckItem(
                          id: 'oauth_token',
                          title: 'Brokerage & Quote Session',
                          subtitle: 'Robinhood session ready.',
                          status: PreFlightCheckStatus.pass,
                        ),
                      ],
                    ),
                    runDryRunOverride: (_) async {
                      dryRunInvoked = true;
                      return DryRunSimulationResult(
                        success: true,
                        signalsEvaluated: 12,
                        qualifiedSignals: 3,
                        qualifiedSymbols: const ['AAPL', 'MSFT', 'NVDA'],
                        riskGuardStatus: 'All RiskGuard gates clear',
                        summary: 'Evaluated 12 signals • 3 matched threshold.',
                        timestamp: DateTime.now(),
                      );
                    },
                  );
                },
                child: const Text('Launch Wizard'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Launch Wizard'));
      await tester.pumpAndSettle();

      // Step 1: Account & Execution Mode
      expect(find.text('Safe Start Readiness Wizard'), findsOneWidget);
      expect(find.textContaining('Step 1 of 4'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('safe-start-next-button')));
      await tester.pumpAndSettle();

      // Step 2: Strategy & Capital Budget
      expect(find.textContaining('Step 2 of 4'), findsOneWidget);
      expect(find.text('Conservative Core'), findsOneWidget);

      final hapticEvents = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            hapticEvents.add(call);
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.ensureVisible(find.text('25%'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '25%'));
      await tester.pump();

      expect(hapticEvents, hasLength(1));
      expect(
          hapticEvents.single.arguments, 'HapticFeedbackType.selectionClick');
      expect(
        tester
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, '25%'),
            )
            .selected,
        isTrue,
      );

      await tester.tap(find.byKey(const ValueKey('safe-start-next-button')));
      await tester.pumpAndSettle();

      // Step 3: Automated Pre-Flight Health Check
      expect(find.textContaining('Step 3 of 4'), findsOneWidget);
      expect(find.text('Brokerage & Quote Session'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('safe-start-next-button')));
      await tester.pumpAndSettle();

      // Step 4: Dry-Run Simulation & Enable
      expect(find.textContaining('Step 4 of 4'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('safe-start-dry-run-button')));
      await tester.pumpAndSettle();

      expect(dryRunInvoked, isTrue);
      expect(find.byKey(const ValueKey('safe-start-dry-run-result')),
          findsOneWidget);
      expect(find.text('Signals: 12'), findsOneWidget);
      expect(find.text('Qualified: 3'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('safe-start-enable-button')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.confirmed, isTrue);
      expect(result!.paperTradingMode, isTrue);
      expect(result!.dryRunResult?.signalsEvaluated, 12);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });

    testWidgets(
        'requires Live risk acknowledgement and runs 1-tap background remediation',
        (tester) async {
      final provider = AgenticTradingProvider();
      final userStore = BrokerageUserStore([], 0);
      userStore.addOrUpdate(
        BrokerageUser(
            BrokerageSource.robinhood, 'live_user', 'token_json', null),
      );
      var settingsOpened = false;
      var checkCount = 0;

      await tester.pumpWidget(
        wrapWizard(
          provider: provider,
          userStore: userStore,
          width: 320, // Narrow mobile viewport check
          child: AutoTradingSafeStartWizard(
            initialConfig: buildConfig(paperTradingMode: true),
            openBackgroundSettingsOverride: () async {
              settingsOpened = true;
              return true;
            },
            runChecksOverride: (_) async {
              checkCount++;
              return PreFlightReadinessReport(
                checkedAt: DateTime.now(),
                backgroundReadiness: BackgroundExecutionReadiness.unsupported(),
                checks: [
                  PreFlightCheckItem(
                    id: 'background_execution',
                    title: 'Background Task & Battery',
                    subtitle: checkCount == 1
                        ? 'Battery optimization restricted.'
                        : 'Background permissions ready.',
                    status: checkCount == 1
                        ? PreFlightCheckStatus.warning
                        : PreFlightCheckStatus.pass,
                    remediationLabel: checkCount == 1 ? 'Open Settings' : null,
                    remediationType: checkCount == 1
                        ? PreFlightRemediationType.openBackgroundSettings
                        : null,
                  ),
                ],
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Select Live mode -> Next disabled until risk checkbox is checked
      await tester.tap(find.byKey(const ValueKey('safe-start-live-mode-card')));
      await tester.pumpAndSettle();

      final nextBtnBefore = tester.widget<FilledButton>(
        find.byKey(const ValueKey('safe-start-next-button')),
      );
      expect(nextBtnBefore.onPressed, isNull);

      await tester
          .tap(find.byKey(const ValueKey('safe-start-live-ack-checkbox')));
      await tester.pumpAndSettle();

      final nextBtnAfter = tester.widget<FilledButton>(
        find.byKey(const ValueKey('safe-start-next-button')),
      );
      expect(nextBtnAfter.onPressed, isNotNull);

      // Advance to Step 2 -> Step 3
      await tester.tap(find.byKey(const ValueKey('safe-start-next-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('safe-start-next-button')));
      await tester.pumpAndSettle();

      // Trigger 1-tap remediation
      await tester
          .tap(find.byKey(const ValueKey('remediate-background_execution')));
      await tester.pumpAndSettle();
      expect(settingsOpened, isTrue);
      expect(find.text('Background permissions ready.'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      provider.dispose();
    });

    test('formats Public.com brokerage label and iOS platform casing cleanly',
        () async {
      final userStore = BrokerageUserStore([], 0);
      userStore.addOrUpdate(
        BrokerageUser(
            BrokerageSource.public, 'public_tester', 'token_json', null),
      );
      final report = await AutoTradingReadinessService.runChecks(
        config: buildConfig(paperTradingMode: true),
        brokerageUserStore: userStore,
        inspectPlatformReadiness: () async =>
            const BackgroundExecutionReadiness(
          platform: 'ios',
          isReady: true,
          statusSummary: 'Ready',
        ),
        getCurrentTradingSession: () => TradingSession.closed,
        isTradingSessionAllowed: ({
          required allowPreMarket,
          required allowAfterHours,
        }) =>
            false,
      );

      final oauthCheck = report.checks.firstWhere((c) => c.id == 'oauth_token');
      expect(oauthCheck.subtitle, 'Public.com credentials loaded & ready.');
      final bgCheck =
          report.checks.firstWhere((c) => c.id == 'background_execution');
      expect(
        bgCheck.subtitle,
        'iOS background scheduler & battery permissions ready.',
      );
    });

    test('AgenticTradingProvider.runDryRunCycle is non-mutating', () async {
      final provider = AgenticTradingProvider();
      final result = await provider.runDryRunCycle(
        configOverride: buildConfig(paperTradingMode: true),
      );
      expect(result.success, isTrue);
      expect(result.riskGuardStatus, 'All RiskGuard gates clear');
      expect(provider.dailyTradeCount, 0);
      provider.dispose();
    });
  });
}
