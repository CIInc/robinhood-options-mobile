import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/services/futures_entry_guard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/futures_strategy_config.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_background_service.dart';
import 'package:robinhood_options_mobile/services/auto_trading_safety_guard.dart';
import 'package:robinhood_options_mobile/services/futures_readiness_service.dart';
import 'package:robinhood_options_mobile/widgets/shared/futures_parity_settings_section.dart';

void main() {
  group('FuturesTradingConfig & FuturesStrategyConfig parity serialization',
      () {
    test('defaults match safe values and round-trip JSON cleanly', () {
      final initial = FuturesTradingConfig(
        strategyConfig: FuturesStrategyConfig(contractIds: const ['1OZJ27']),
      );
      expect(initial.paperTradingMode, isTrue);
      expect(initial.paperQuoteSource, PaperQuoteSource.selectedBrokerage);
      expect(initial.autoDemoteToPaperOnDrift, isTrue);
      expect(initial.uiMode, AgenticTradingUiMode.simplified);
      expect(
        initial.strategyConfig.macroRiskOffPolicy,
        MacroRiskOffPolicy.reduceSize,
      );
      expect(initial.strategyConfig.macroEventBlackoutEnabled, isTrue);
      expect(initial.strategyConfig.dynamicAtrStopsEnabled, isFalse);
      expect(initial.strategyConfig.enablePartialExits, isFalse);

      final updated = initial.copyWith(
        paperTradingMode: true,
        paperQuoteSource: PaperQuoteSource.robinhood,
        liveAccountPin: 'RH-5QR24141',
        autoDemoteToPaperOnDrift: false,
        uiMode: AgenticTradingUiMode.quantPro,
        strategyConfig: initial.strategyConfig.copyWith(
          macroRiskOffPolicy: MacroRiskOffPolicy.blockEntries,
          riskOffSizeReduction: 0.7,
          macroEventBlackoutEnabled: false,
          dynamicAtrStopsEnabled: true,
          atrStopMultiplier: 2.0,
          atrProfitMultiplier: 4.0,
          enablePartialExits: true,
          exitStages: [
            ExitStage(profitTargetPercent: 2.0, quantityPercent: 50),
            ExitStage(profitTargetPercent: 4.0, quantityPercent: 50),
          ],
        ),
      );

      final parsed = FuturesTradingConfig.fromJson(updated.toJson());
      expect(parsed.paperQuoteSource, PaperQuoteSource.robinhood);
      expect(parsed.liveAccountPin, 'RH-5QR24141');
      expect(parsed.autoDemoteToPaperOnDrift, isFalse);
      expect(parsed.uiMode, AgenticTradingUiMode.quantPro);
      expect(
        parsed.strategyConfig.macroRiskOffPolicy,
        MacroRiskOffPolicy.blockEntries,
      );
      expect(parsed.strategyConfig.macroEventBlackoutEnabled, isFalse);
      expect(parsed.strategyConfig.dynamicAtrStopsEnabled, isTrue);
      expect(parsed.strategyConfig.exitStages, hasLength(2));
    });
  });

  group('FuturesReadinessService', () {
    test('reports ready when contracts, paper mode, caps & guards are valid',
        () {
      final config = FuturesTradingConfig(
        paperTradingMode: true,
        strategyConfig: FuturesStrategyConfig(
          contractIds: const ['1OZJ27'],
          maxDailyLoss: 500,
          maxNotional: 10000,
          skipRiskGuard: false,
          macroEventBlackoutEnabled: true,
        ),
      );
      expect(FuturesReadinessService.isReady(config), isTrue);
      expect(
        FuturesReadinessService.evaluate(config).every((c) => c.passed),
        isTrue,
      );
    });

    test('flags missing live account pin and disabled RiskGuard', () {
      final config = FuturesTradingConfig(
        paperTradingMode: false,
        strategyConfig: FuturesStrategyConfig(
          contractIds: const [],
          skipRiskGuard: true,
        ),
      );
      final checks = FuturesReadinessService.evaluate(config);
      expect(FuturesReadinessService.isReady(config), isFalse);
      expect(checks.firstWhere((c) => c.id == 'contracts').passed, isFalse);
      expect(checks.firstWhere((c) => c.id == 'account_mode').passed, isFalse);
      expect(checks.firstWhere((c) => c.id == 'risk_guard').passed, isFalse);
    });
  });

  group('FuturesParitySettingsSection widget tests', () {
    testWidgets('switches Simplified -> Quant Pro and toggles exits on 320px',
        (tester) async {
      var config = FuturesTradingConfig(
        paperTradingMode: true,
        strategyConfig: FuturesStrategyConfig(contractIds: const ['1OZJ27']),
      );
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => FuturesParitySettingsSection(
                  config: config,
                  onChanged: (next) => setState(() => config = next),
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Safe Start Readiness'), findsOneWidget);
      expect(find.text('5/5 ready'), findsOneWidget);
      expect(find.text('Dynamic ATR TP/SL'), findsNothing);

      await tester.tap(find.text('Switch to Quant Pro'));
      await tester.pumpAndSettle();

      expect(config.uiMode, AgenticTradingUiMode.quantPro);
      expect(find.text('Quant Pro Mode Active'), findsOneWidget);
      expect(find.text('Dynamic ATR TP/SL'), findsOneWidget);

      await tester.ensureVisible(find.text('Dynamic ATR TP/SL'));
      await tester.tap(find.text('Dynamic ATR TP/SL'));
      await tester.pumpAndSettle();
      expect(config.strategyConfig.dynamicAtrStopsEnabled, isTrue);

      await tester.ensureVisible(find.text('Catastrophic Stop (Tier 5)'));
      await tester.tap(find.text('Catastrophic Stop (Tier 5)'));
      await tester.pumpAndSettle();
      expect(config.strategyConfig.enableCatastrophicStop, isTrue);
      expect(find.text('Daily Trade Limit'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('AutoTradingSafetyGuard', () {
    test('checks quote deviation, drift demotion, pin, and collared limit', () {
      expect(
        AutoTradingSafetyGuard.isLiveQuoteDeviationBlocked(
          signalPrice: 100.0,
          livePrice: 103.5,
        ),
        isTrue,
      );
      expect(
        AutoTradingSafetyGuard.shouldAutoDemoteToPaperOnDrift(
          enabled: true,
          signalPrice: 100.0,
          livePrice: 106.0,
        ),
        isTrue,
      );
      expect(
        AutoTradingSafetyGuard.shouldAutoDemoteToPaperOnDrift(
          enabled: false,
          signalPrice: 100.0,
          livePrice: 106.0,
        ),
        isFalse,
      );
      expect(
        AutoTradingSafetyGuard.isLiveAccountPinMatched(
          pinnedAccount: 'RH-5QR24141',
          activeAccountId: 'RH-5QR24141',
        ),
        isTrue,
      );
      expect(
        AutoTradingSafetyGuard.isLiveAccountPinMatched(
          pinnedAccount: 'RH-5QR24141',
          activeAccountId: 'RH-99999999',
        ),
        isFalse,
      );
      expect(
        AutoTradingSafetyGuard.isLiveAccountPinMatched(
          pinnedAccount: '241',
          activeAccountId: 'RH-5QR24141',
        ),
        isFalse,
      );
      expect(
        AutoTradingSafetyGuard.isLiveAccountPinMatched(
          pinnedAccount: 'schwab',
          activeAccountId: 'schwab:acct-99',
        ),
        isTrue,
      );
      expect(
        AutoTradingSafetyGuard.isQuoteDeviationBlockedFailClosed(
          signalPrice: 0,
          livePrice: 100.0,
        ),
        isTrue,
      );
      expect(
        AutoTradingSafetyGuard.isQuoteDeviationBlockedFailClosed(
          signalPrice: 100.0,
          livePrice: double.nan,
        ),
        isTrue,
      );
      expect(
        AutoTradingSafetyGuard.isQuoteDeviationBlockedFailClosed(
          signalPrice: 100.0,
          livePrice: 101.0,
        ),
        isFalse,
      );
      expect(
        FuturesAutoTradingProvider.resolveAccountEquity(
          Account(
            'https://api.robinhood.com/accounts/1/',
            5000,
            '12345',
            'margin',
            20000,
            'option_level_3',
            0,
            0,
            0,
            totalValue: 12500,
          ),
        ),
        12500,
      );
      expect(
        FuturesAutoTradingProvider.resolveAccountEquity(
          Account(
            'https://api.robinhood.com/accounts/2/',
            5000,
            '12346',
            'margin',
            20000,
            'option_level_3',
            0,
            0,
            0,
          ),
        ),
        5000,
      );
      expect(
        FuturesEntryGuard.parseContractMonth('/MNQH27:XCME'),
        DateTime.utc(2027, 3, 1),
      );
      expect(
        FuturesEntryGuard.evaluate(
          contractLabel: '/1OZG27:XCEC',
          now: DateTime.utc(2027, 1, 29),
          allowContractRollover: false,
        ).allowed,
        isFalse,
      );
      expect(
        FuturesEntryGuard.evaluate(
          contractLabel: '/MNQH27:XCME',
          now: DateTime.utc(2026, 12, 28),
          allowContractRollover: false,
          usedMargin: 8000,
          totalEquity: 10000,
        ).allowed,
        isFalse,
      );
      expect(
        AutoTradingSafetyGuard.resolveCollaredLimitPrice(
          action: 'BUY',
          referencePrice: 5000.0,
        ),
        equals(5012.5),
      );
      expect(
        AutoTradingSafetyGuard.resolveCollaredLimitPrice(
          action: 'SELL',
          referencePrice: 5000.0,
        ),
        equals(4987.5),
      );
      expect(
        AgenticTradingBackgroundService.canScheduleFuturesBackgroundAutoTrading(
          autoTradeEnabled: true,
          hasContracts: true,
          hasQuoteSource: true,
        ),
        isTrue,
      );
      expect(
        AgenticTradingBackgroundService.canScheduleFuturesBackgroundAutoTrading(
          autoTradeEnabled: true,
          hasContracts: false,
          hasQuoteSource: true,
        ),
        isFalse,
      );
    });
  });

  test('FuturesTradingConfig round-trips tradingMode safely', () {
    final config = FuturesTradingConfig(
      tradingMode: TradingMode.reasoning,
      strategyConfig: FuturesStrategyConfig(contractIds: const ['ES']),
    );
    final parsed = FuturesTradingConfig.fromJson(config.toJson());
    expect(parsed.tradingMode, TradingMode.reasoning);
  });

  group('5-tier exits & idempotent execution claims', () {
    test('evaluateTieredExit prioritizes Catastrophic, Macro, then Stalled',
        () {
      final strategy = FuturesStrategyConfig(
        enableCatastrophicStop: true,
        catastrophicStopPercent: 30.0,
        enableMacroRegimeStop: true,
        enableTimeThetaStop: true,
        stalledSessionsStopLimit: 5,
      );
      expect(
        FuturesAutoTradingProvider.evaluateTieredExit(
          strategy: strategy,
          movePct: -35.0,
          isRiskOff: true,
          stalledCycles: 10,
        ),
        contains('Catastrophic Stop'),
      );
      expect(
        FuturesAutoTradingProvider.evaluateTieredExit(
          strategy: strategy,
          movePct: -5.0,
          isRiskOff: true,
          stalledCycles: 10,
        ),
        contains('Macro Regime Stop'),
      );
      expect(
        FuturesAutoTradingProvider.evaluateTieredExit(
          strategy: strategy,
          movePct: -1.0,
          isRiskOff: false,
          stalledCycles: 5,
        ),
        contains('Stalled Session Stop'),
      );
      expect(
        FuturesAutoTradingProvider.evaluateTieredExit(
          strategy: strategy,
          movePct: 2.0,
          isRiskOff: false,
          stalledCycles: 2,
        ),
        isNull,
      );
    });

    test('FuturesStrategyConfig round-trips 5-tier exit settings', () {
      final strategy = FuturesStrategyConfig(
        enableTimeThetaStop: true,
        stalledSessionsStopLimit: 8,
        enableMacroRegimeStop: true,
        enableCatastrophicStop: true,
        catastrophicStopPercent: 40.0,
        dailyTradeLimit: 6,
      );
      final parsed = FuturesStrategyConfig.fromJson(strategy.toJson());
      expect(parsed.enableTimeThetaStop, isTrue);
      expect(parsed.stalledSessionsStopLimit, 8);
      expect(parsed.enableMacroRegimeStop, isTrue);
      expect(parsed.enableCatastrophicStop, isTrue);
      expect(parsed.catastrophicStopPercent, 40.0);
      expect(parsed.dailyTradeLimit, 6);
    });

    test('cycle lease and execution claim prevent duplicate execution',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userDocRef = firestore.collection('user').doc('u1');
      final now = DateTime.utc(2026, 12, 28, 12, 0);

      expect(
        await FuturesAutoTradingProvider.claimCycleLease(
          userDocRef: userDocRef,
          cycleId: 'c1',
          now: now,
        ),
        isTrue,
      );
      expect(
        await FuturesAutoTradingProvider.claimCycleLease(
          userDocRef: userDocRef,
          cycleId: 'c2',
          now: now.add(const Duration(minutes: 1)),
        ),
        isFalse,
      );
      await FuturesAutoTradingProvider.releaseCycleLease(
        userDocRef: userDocRef,
        cycleId: 'c1',
      );
      expect(
        await FuturesAutoTradingProvider.claimCycleLease(
          userDocRef: userDocRef,
          cycleId: 'c2',
          now: now.add(const Duration(minutes: 1)),
        ),
        isTrue,
      );

      expect(
        await FuturesAutoTradingProvider.claimFuturesSignalExecution(
          userDocRef: userDocRef,
          contractId: '/1OZG27:XCEC',
          action: 'BUY',
          interval: '1h',
          timestamp: '2026-12-28T12:00',
        ),
        isTrue,
      );
      expect(
        await FuturesAutoTradingProvider.claimFuturesSignalExecution(
          userDocRef: userDocRef,
          contractId: '/1OZG27:XCEC',
          action: 'BUY',
          interval: '1h',
          timestamp: '2026-12-28T12:00',
        ),
        isFalse,
      );
    });
  });

  group('FuturesEntryGuard front-month resolver & root matching', () {
    test('resolves quarterly micro root to active front month', () {
      // Dec 30, 2026 -> Jan 1 is <5d away, March 1, 2027 (H27) is next quarterly.
      final now = DateTime.utc(2026, 12, 30);
      expect(
        FuturesEntryGuard.resolveActiveContractSymbol('MES', now: now),
        'MESH27',
      );
      expect(
        FuturesEntryGuard.resolveActiveContractSymbol('mnq', now: now),
        'MNQH27',
      );
    });

    test('skips month within rollBufferDays', () {
      // Feb 26, 2027 -> Mar 1 is 3 days away (<= 5), rolls to Jun 2027 (M27).
      final now = DateTime.utc(2027, 2, 26);
      expect(
        FuturesEntryGuard.resolveActiveContractSymbol('MES', now: now),
        'MESM27',
      );
      // Monthly contract (CL) rolls from Mar 1 to Apr 1 (J27).
      expect(
        FuturesEntryGuard.resolveActiveContractSymbol('CL', now: now),
        'CLJ27',
      );
    });

    test('leaves already-dated symbols intact', () {
      expect(
        FuturesEntryGuard.resolveActiveContractSymbol('/MESH27:XCME'),
        'MESH27',
      );
      expect(
        FuturesEntryGuard.resolveActiveContractSymbol('1OZJ26'),
        '1OZJ26',
      );
    });

    test('matchesRoot avoids false prefix collisions', () {
      expect(FuturesEntryGuard.matchesRoot('MESH27', 'MES'), isTrue);
      expect(FuturesEntryGuard.matchesRoot('MESH27', 'ES'), isFalse);
      expect(FuturesEntryGuard.matchesRoot('ES', 'ES'), isTrue);
      expect(FuturesEntryGuard.matchesRoot('ETHH27', 'ES'), isFalse);
      expect(FuturesEntryGuard.matchesRoot('/MNQH27:XCME', 'MNQ'), isTrue);
    });

    test('suggestRollTarget detects expiring contracts and rolls forward', () {
      // Dec 30, 2026 -> Jan 1, 2027 (F27) is 2 days away (<= 5).
      final now = DateTime.utc(2026, 12, 30);
      expect(
        FuturesEntryGuard.suggestRollTarget('MBTF27', now: now),
        'MBTG27',
      );
      expect(
        FuturesEntryGuard.suggestRollTarget('MESH27', now: now),
        isNull,
      );
    });

    test('findUnderlyingOverlaps flags distinct roots sharing an underlying',
        () {
      final overlaps = FuturesEntryGuard.findUnderlyingOverlaps([
        'MESH27',
        'ESH27',
        '1OZG27',
        '1OZJ27',
        'MNQH27',
      ]);
      // Only MES + ES share S&P 500; 1OZG27 + 1OZJ27 share the same root (1OZ).
      expect(overlaps.length, 1);
      expect(overlaps.single.underlying, 'S&P 500');
      expect(overlaps.single.contracts, ['MESH27', 'ESH27']);
    });
  });
}
